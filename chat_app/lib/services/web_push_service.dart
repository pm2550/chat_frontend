import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_constants.dart';
import 'auth_service.dart';
import 'web_push_platform.dart';
import 'web_push_platform_stub.dart'
    if (dart.library.js_interop) 'web_push_platform_web.dart' as platform;

class WebPushStatus {
  const WebPushStatus({
    required this.supported,
    required this.standalone,
    required this.permission,
    required this.configured,
    this.subscribed = false,
    this.message,
  });

  final bool supported;
  final bool standalone;
  final String permission;
  final bool configured;

  /// 这个浏览器现在是否真的持有推送订阅。
  final bool subscribed;
  final String? message;

  bool get canRequest => supported && configured;

  /// 通知权限只说明"允许弹通知"；有订阅，服务器才有地方可推。两样都有才算开启。
  bool get enabled => permission == 'granted' && subscribed;
}

/// 登录后要不要主动提醒用户开通知，以及提醒哪一种。
enum WebPushPrompt {
  /// 不用提醒：已经开了、用户自己关的、刚点过"以后再说"，或这个环境根本用不了。
  none,

  /// 还没问过通知权限：给一个"开启"按钮，点了才弹浏览器的权限框。
  enable,

  /// iPhone / iPad 直接用浏览器打开：要先添加到主屏幕。
  addToHomeScreen,

  /// 用户拒绝过权限：网页没法再问，只能引导去浏览器/系统设置里放开。
  blocked,
}

class WebPushActionResult {
  const WebPushActionResult({
    required this.success,
    required this.message,
    required this.status,
  });

  final bool success;
  final String message;
  final WebPushStatus status;
}

class WebPushService {
  WebPushService({
    AuthService? authService,
    WebPushPlatform? platformBackend,
  })  : _authService = authService ?? AuthService(),
        _platform = platformBackend ?? platform.createWebPushPlatform();

  /// 跟随登录状态自动同步订阅用的那一个实例。
  static final WebPushService shared = WebPushService();

  /// 用户在设置里手动关掉后台推送后记下，之后不再替他自动订阅。
  @visibleForTesting
  static const String optOutKey = 'pmchat.webPush.optOut';

  /// 点了"以后再说"之后，到这个时间点之前不再提醒（毫秒时间戳）。
  @visibleForTesting
  static const String promptSnoozedUntilKey =
      'pmchat.webPush.promptSnoozedUntil';

  /// "以后再说"之后隔多久再提醒一次。
  static const Duration promptSnooze = Duration(days: 7);

  /// 订阅状态每变一次就加一（开启、关闭、自动补订阅），提醒卡据此刷新自己。
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  final AuthService _authService;
  final WebPushPlatform _platform;
  bool _authListenerAttached = false;

  /// 现在该给用户看哪一种开通知的提醒。不会弹权限框，也不会订阅。
  Future<WebPushPrompt> promptToShow({DateTime? now}) async {
    final appleBrowserTab = !_platform.isSupported &&
        _platform.isAppleMobile &&
        !_platform.isStandalone;
    if (!_platform.isSupported && !appleBrowserTab) return WebPushPrompt.none;
    if (await _isPromptSnoozed(now ?? DateTime.now())) {
      return WebPushPrompt.none;
    }
    if (appleBrowserTab) return WebPushPrompt.addToHomeScreen;
    switch (_platform.permission) {
      case 'denied':
        return WebPushPrompt.blocked;
      case 'default':
        final keyInfo = await _fetchPublicKey();
        return keyInfo.configured ? WebPushPrompt.enable : WebPushPrompt.none;
      default:
        // 权限已经给了：订阅由 syncForSession 负责；没订阅说明是用户自己关的。
        return WebPushPrompt.none;
    }
  }

  /// 用户点了"以后再说 / 知道了"：过 [promptSnooze] 再提醒。
  Future<void> snoozePrompt({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      promptSnoozedUntilKey,
      (now ?? DateTime.now()).add(promptSnooze).millisecondsSinceEpoch,
    );
  }

  Future<bool> _isPromptSnoozed(DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    final until = prefs.getInt(promptSnoozedUntilKey);
    return until != null && now.millisecondsSinceEpoch < until;
  }

  Future<WebPushStatus> getStatus() async {
    final keyInfo = await _fetchPublicKey();
    return _status(keyInfo.configured);
  }

  Future<WebPushActionResult> enable() async {
    final keyInfo = await _fetchPublicKey();
    if (!_platform.isSupported) {
      return _result(false, '当前浏览器不支持 Web Push。', keyInfo.configured);
    }
    if (!keyInfo.configured || keyInfo.publicKey.isEmpty) {
      return _result(false, '服务器还没有配置 Web Push 密钥。', false);
    }
    await _setOptedOut(false);
    final error = await _subscribeAndRegister(keyInfo.publicKey);
    changes.value++;
    return _result(error == null, error ?? '后台推送已开启。', true);
  }

  Future<WebPushActionResult> disable() async {
    await _setOptedOut(true);
    final result = await _platform.unsubscribe();
    changes.value++;
    final endpoint = result['endpoint']?.toString();
    if (endpoint != null && endpoint.isNotEmpty) {
      await _authService.authenticatedRequest(
        'POST',
        ApiConstants.webPushUnsubscribe,
        body: {'endpoint': endpoint},
      );
    }
    return WebPushActionResult(
      success: true,
      message: '后台推送已关闭。',
      status: await getStatus(),
    );
  }

  /// 登录进到主界面后调用：通知权限已经给过、用户也没有手动关掉，就确保这个浏览器
  /// 有订阅，并把它登记到当前账号名下。
  ///
  /// 每次都重新登记：订阅跟着浏览器走，同一个浏览器换了账号、或服务器那边的记录
  /// 没了，靠这一步对齐。不会弹权限框；没给过权限的要用户自己去开。
  Future<void> syncForSession() async {
    try {
      if (!_platform.isSupported) return;
      _attachAuthListener();
      if (!_authService.isAuthenticated) return;
      if (_platform.permission != 'granted') return;
      if (await _isOptedOut()) return;
      final keyInfo = await _fetchPublicKey();
      if (!keyInfo.configured || keyInfo.publicKey.isEmpty) return;
      final error = await _subscribeAndRegister(keyInfo.publicKey);
      changes.value++;
      if (error != null) debugPrint('Web Push sync skipped: $error');
    } catch (error) {
      debugPrint('Web Push sync failed: $error');
    }
  }

  /// 订阅（已有就沿用）并登记到服务器。成功返回 null，失败返回给用户看的原因。
  Future<String?> _subscribeAndRegister(String publicKey) async {
    final subscription = await _platform.subscribe(publicKey);
    if (subscription['ok'] != true) {
      return _reasonToMessage(subscription['reason']);
    }
    final endpoint = subscription['endpoint']?.toString();
    final keys = subscription['keys'];
    if (endpoint == null || endpoint.isEmpty || keys is! Map) {
      return '浏览器返回的订阅信息不完整。';
    }
    final response = await _authService.authenticatedRequest(
      'POST',
      ApiConstants.webPushSubscribe,
      body: {
        'endpoint': endpoint,
        'keys': {
          'p256dh': keys['p256dh']?.toString() ?? '',
          'auth': keys['auth']?.toString() ?? '',
        },
        'userAgent': subscription['userAgent']?.toString(),
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) return null;
    return '订阅保存失败：${response.statusCode}';
  }

  void _attachAuthListener() {
    if (_authListenerAttached) return;
    _authListenerAttached = true;
    _authService.addListener(() {
      // 退出登录或会话失效：撤掉这个浏览器的订阅，否则它还会继续弹上一个账号的消息。
      // 这时已经没有登录凭据，没法通知服务器；推送服务会告诉服务器订阅已失效。
      if (!_authService.isAuthenticated && !_authService.isLoading) {
        unawaited(_releaseSubscription());
      }
    });
  }

  Future<void> _releaseSubscription() async {
    try {
      await _platform.unsubscribe();
    } catch (error) {
      debugPrint('Web Push release failed: $error');
    }
  }

  Future<bool> _isOptedOut() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(optOutKey) ?? false;
  }

  Future<void> _setOptedOut(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      await prefs.setBool(optOutKey, true);
    } else {
      await prefs.remove(optOutKey);
    }
  }

  Future<_VapidKeyInfo> _fetchPublicKey() async {
    try {
      final response = await _authService.authenticatedRequest(
        'GET',
        ApiConstants.webPushVapidPublicKey,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const _VapidKeyInfo('', false);
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final data = decoded is Map ? decoded['data'] : null;
      if (data is Map) {
        return _VapidKeyInfo(
          data['publicKey']?.toString() ?? '',
          data['configured'] == true,
        );
      }
    } catch (error) {
      debugPrint('Web Push public key error: $error');
    }
    return const _VapidKeyInfo('', false);
  }

  Future<WebPushActionResult> _result(
    bool success,
    String message,
    bool configured,
  ) async {
    return WebPushActionResult(
      success: success,
      message: message,
      status: await _status(configured),
    );
  }

  Future<WebPushStatus> _status(bool configured) async {
    final subscribed = await _hasSubscription();
    return WebPushStatus(
      supported: _platform.isSupported,
      standalone: _platform.isStandalone,
      permission: _platform.permission,
      configured: configured,
      subscribed: subscribed,
      message: _statusMessage(configured: configured, subscribed: subscribed),
    );
  }

  Future<bool> _hasSubscription() async {
    if (!_platform.isSupported) return false;
    try {
      final current = await _platform.currentSubscription();
      final endpoint = current['endpoint']?.toString();
      return current['ok'] == true && endpoint != null && endpoint.isNotEmpty;
    } catch (error) {
      debugPrint('Web Push subscription lookup failed: $error');
      return false;
    }
  }

  String _statusMessage({required bool configured, required bool subscribed}) {
    if (!_platform.isSupported) {
      return '当前浏览器不支持后台推送。iPhone/iPad 需要 iOS 16.4+，'
          '先用 Safari 添加到主屏幕，再从主屏幕图标打开。';
    }
    if (!configured) {
      return '服务器 Web Push 密钥未配置。';
    }
    if (_platform.permission == 'denied') {
      return '浏览器已拒绝通知权限，请到系统或浏览器设置里重新允许。';
    }
    if (_platform.permission == 'granted') {
      return subscribed
          ? '后台推送已开启，关掉页面也能收到新消息。'
          : '通知权限已允许，但这台设备还没有开启后台推送，点击开启。';
    }
    return '点击开启后，浏览器会弹出通知权限确认。';
  }

  String _reasonToMessage(Object? reason) {
    switch (reason?.toString()) {
      case 'permission_denied':
        return '你拒绝了浏览器通知权限。';
      case 'unsupported':
        return '当前浏览器不支持 Web Push。';
      case 'service_worker_unavailable':
        return 'Service Worker 尚未准备好，请刷新后重试。';
      default:
        return '开启后台推送失败。';
    }
  }
}

class _VapidKeyInfo {
  const _VapidKeyInfo(this.publicKey, this.configured);

  final String publicKey;
  final bool configured;
}
