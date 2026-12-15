import 'dart:convert';

import 'package:chat_app/constants/api_constants.dart';
import 'package:chat_app/services/auth_service.dart';
import 'package:chat_app/services/web_push_platform.dart';
import 'package:chat_app/services/web_push_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = {
  'id': 1,
  'username': 'alice',
  'email': 'alice@example.com',
  'displayName': 'Alice',
  'createdAt': '2026-06-05T00:00:00Z',
  'roles': ['USER'],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('getStatus reflects browser support and server VAPID configuration',
      () async {
    final auth = AuthService.test(
      httpClient: MockClient((request) async {
        expect(request.url.toString(), ApiConstants.webPushVapidPublicKey);
        return _json({
          'code': 200,
          'data': {'publicKey': 'public-key', 'configured': true},
        });
      }),
    );
    final service = WebPushService(
      authService: auth,
      platformBackend: _FakeWebPushPlatform(
        supported: true,
        standalone: true,
        permissionValue: 'default',
      ),
    );

    final status = await service.getStatus();

    expect(status.supported, isTrue);
    expect(status.standalone, isTrue);
    expect(status.configured, isTrue);
    expect(status.canRequest, isTrue);
    expect(status.enabled, isFalse);
  });

  test('enable subscribes with VAPID key and posts endpoint keys to backend',
      () async {
    final backend = _FakeBackend();
    final platform = _FakeWebPushPlatform(
      supported: true,
      standalone: true,
      permissionValue: 'default',
    );
    final service = WebPushService(
      authService: AuthService.test(httpClient: backend.client),
      platformBackend: platform,
    );

    final result = await service.enable();

    expect(result.success, isTrue);
    expect(result.status.enabled, isTrue);
    expect(platform.seenVapidKey, 'public-key');
    final postedBody = backend.subscribed.single;
    expect(postedBody['endpoint'], 'https://push.example/sub');
    expect(postedBody['keys']['p256dh'], 'p256dh-key');
    expect(postedBody['keys']['auth'], 'auth-secret');
  });

  test(
      'notification permission without a subscription is not shown as enabled, '
      'and enabling from that state subscribes', () async {
    // 先点过"桌面消息通知"的浏览器：权限已给，但从没订阅过。
    final backend = _FakeBackend();
    final platform = _FakeWebPushPlatform(
      supported: true,
      standalone: false,
      permissionValue: 'granted',
    );
    final service = WebPushService(
      authService: AuthService.test(httpClient: backend.client),
      platformBackend: platform,
    );

    final before = await service.getStatus();
    expect(before.permission, 'granted');
    expect(before.subscribed, isFalse);
    expect(before.enabled, isFalse);
    expect(before.canRequest, isTrue);

    final result = await service.enable();

    expect(result.success, isTrue);
    expect(result.status.enabled, isTrue);
    expect(backend.subscribed, hasLength(1));
    expect(platform.unsubscribeCalls, 0);
  });

  test('a failed subscription is reported and stays off', () async {
    final backend = _FakeBackend();
    final platform = _FakeWebPushPlatform(
      supported: true,
      standalone: true,
      permissionValue: 'granted',
      subscribeFailure: 'service_worker_unavailable',
    );
    final service = WebPushService(
      authService: AuthService.test(httpClient: backend.client),
      platformBackend: platform,
    );

    final result = await service.enable();

    expect(result.success, isFalse);
    expect(result.status.enabled, isFalse);
    expect(backend.subscribed, isEmpty);
  });

  test('disable removes the subscription and tells the backend', () async {
    final backend = _FakeBackend();
    final platform = _FakeWebPushPlatform(
      supported: true,
      standalone: true,
      permissionValue: 'granted',
      subscribed: true,
    );
    final service = WebPushService(
      authService: AuthService.test(httpClient: backend.client),
      platformBackend: platform,
    );

    final result = await service.disable();

    // 浏览器权限还在，但订阅没了，开关必须显示为关。
    expect(result.status.permission, 'granted');
    expect(result.status.enabled, isFalse);
    expect(backend.unsubscribed, ['https://push.example/sub']);
  });

  group('syncForSession', () {
    test('subscribes a signed-in browser that already granted permission',
        () async {
      final backend = _FakeBackend();
      final platform = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'granted',
      );
      final service = WebPushService(
        authService: await _signedIn(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(platform.hasSubscription, isTrue);
      expect(backend.subscribed.single['endpoint'], 'https://push.example/sub');
    });

    test('re-registers an existing subscription with the backend', () async {
      final backend = _FakeBackend();
      final platform = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'granted',
        subscribed: true,
      );
      final service = WebPushService(
        authService: await _signedIn(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(backend.subscribed, hasLength(1));
    });

    test('never prompts: does nothing until permission was granted', () async {
      final backend = _FakeBackend();
      final platform = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'default',
      );
      final service = WebPushService(
        authService: await _signedIn(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(platform.subscribeCalls, 0);
      expect(backend.requests, isEmpty);
    });

    test('does nothing when signed out or on an unsupported browser', () async {
      final backend = _FakeBackend();
      final signedOut = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'granted',
      );
      await WebPushService(
        authService: AuthService.test(httpClient: backend.client),
        platformBackend: signedOut,
      ).syncForSession();

      final unsupported = _FakeWebPushPlatform(
        supported: false,
        standalone: false,
        permissionValue: 'granted',
      );
      await WebPushService(
        authService: await _signedIn(backend),
        platformBackend: unsupported,
      ).syncForSession();

      expect(signedOut.subscribeCalls, 0);
      expect(unsupported.subscribeCalls, 0);
      expect(backend.requests, isEmpty);
    });

    test('respects a user who switched background push off', () async {
      final backend = _FakeBackend();
      final platform = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'granted',
        subscribed: true,
      );
      final service = WebPushService(
        authService: await _signedIn(backend),
        platformBackend: platform,
      );

      await service.disable();
      await service.syncForSession();

      expect(platform.hasSubscription, isFalse);
      expect(backend.subscribed, isEmpty);

      // 用户自己再打开，之后又恢复自动同步。
      await service.enable();
      backend.subscribed.clear();
      await service.syncForSession();

      expect(platform.hasSubscription, isTrue);
      expect(backend.subscribed, hasLength(1));
    });

    test('drops the browser subscription when the session ends', () async {
      final backend = _FakeBackend();
      final platform = _FakeWebPushPlatform(
        supported: true,
        standalone: false,
        permissionValue: 'granted',
      );
      final auth = await _signedIn(backend);
      final service = WebPushService(
        authService: auth,
        platformBackend: platform,
      );
      await service.syncForSession();
      expect(platform.hasSubscription, isTrue);

      await auth.clearLocalSession();
      await pumpEventQueue();

      expect(platform.hasSubscription, isFalse);
      // 退出不等于用户关掉推送：下次登录还要能自动订阅回来。
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(WebPushService.optOutKey), isNull);
    });
  });
}

Future<AuthService> _signedIn(_FakeBackend backend) async {
  SharedPreferences.setMockInitialValues({
    'access_token': 'access',
    'refresh_token': 'refresh',
    'user_data': jsonEncode(_user),
  });
  final service = AuthService.test(httpClient: backend.client);
  await service.initialize(validateInBackground: false);
  expect(service.isAuthenticated, isTrue);
  return service;
}

http.Response _json(Map<String, dynamic> body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class _FakeBackend {
  final List<String> requests = [];
  final List<Map<String, dynamic>> subscribed = [];
  final List<String> unsubscribed = [];

  late final MockClient client = MockClient((request) async {
    final url = request.url.toString();
    requests.add(url);
    if (url == ApiConstants.webPushVapidPublicKey) {
      return _json({
        'code': 200,
        'data': {'publicKey': 'public-key', 'configured': true},
      });
    }
    if (url == ApiConstants.webPushSubscribe) {
      subscribed.add(jsonDecode(request.body) as Map<String, dynamic>);
      return _json({'code': 200, 'data': null});
    }
    if (url == ApiConstants.webPushUnsubscribe) {
      unsubscribed.add(
        (jsonDecode(request.body) as Map<String, dynamic>)['endpoint']
            as String,
      );
      return _json({'code': 200, 'data': null});
    }
    return http.Response('not found', 404);
  });
}

class _FakeWebPushPlatform implements WebPushPlatform {
  _FakeWebPushPlatform({
    required this.supported,
    required this.standalone,
    required String permissionValue,
    bool subscribed = false,
    this.subscribeFailure,
  })  : _permission = permissionValue,
        hasSubscription = subscribed;

  final bool supported;
  final bool standalone;
  final String? subscribeFailure;
  String _permission;
  bool hasSubscription;
  String? seenVapidKey;
  int subscribeCalls = 0;
  int unsubscribeCalls = 0;

  Map<String, dynamic> get _payload => {
        'ok': true,
        'endpoint': 'https://push.example/sub',
        'keys': {
          'p256dh': 'p256dh-key',
          'auth': 'auth-secret',
        },
        'userAgent': 'unit-test',
      };

  @override
  bool get isSupported => supported;

  @override
  bool get isStandalone => standalone;

  @override
  String get permission => _permission;

  @override
  Future<Map<String, dynamic>> currentSubscription() async =>
      hasSubscription ? _payload : {'ok': true, 'endpoint': null};

  @override
  Future<Map<String, dynamic>> subscribe(String vapidPublicKey) async {
    subscribeCalls++;
    seenVapidKey = vapidPublicKey;
    if (subscribeFailure != null) {
      return {'ok': false, 'reason': subscribeFailure};
    }
    _permission = 'granted';
    hasSubscription = true;
    return _payload;
  }

  // 和真实浏览器一样：取消订阅不会收回通知权限。
  @override
  Future<Map<String, dynamic>> unsubscribe() async {
    unsubscribeCalls++;
    if (!hasSubscription) return {'ok': true, 'endpoint': null};
    hasSubscription = false;
    return _payload;
  }
}
