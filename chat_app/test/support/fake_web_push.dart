import 'dart:convert';

import 'package:chat_app/constants/api_constants.dart';
import 'package:chat_app/services/auth_service.dart';
import 'package:chat_app/services/web_push_platform.dart';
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

/// 一个已登录的 [AuthService]，请求都落到 [backend]。会重置 SharedPreferences。
Future<AuthService> signedInWebPushAuth(FakeWebPushBackend backend) async {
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

/// 假的 Web Push 后端：记下收到的订阅/退订请求。
class FakeWebPushBackend {
  FakeWebPushBackend({this.configured = true});

  final bool configured;
  final List<String> requests = [];
  final List<Map<String, dynamic>> subscribed = [];
  final List<String> unsubscribed = [];

  late final MockClient client = MockClient((request) async {
    final url = request.url.toString();
    requests.add(url);
    if (url == ApiConstants.webPushVapidPublicKey) {
      return _json({
        'code': 200,
        'data': {
          'publicKey': configured ? 'public-key' : '',
          'configured': configured,
        },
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

/// 假的浏览器推送环境。
class FakeWebPushPlatform implements WebPushPlatform {
  FakeWebPushPlatform({
    required this.supported,
    this.standalone = false,
    this.appleMobile = false,
    String permissionValue = 'default',
    bool subscribed = false,
    this.subscribeFailure,
  })  : _permission = permissionValue,
        hasSubscription = subscribed;

  final bool supported;
  final bool standalone;
  final bool appleMobile;

  /// 订阅时返回的失败原因；`permission_denied` 表示用户在权限框里点了拒绝。
  final String? subscribeFailure;

  /// 设了它，订阅就一直等到它完成——模拟权限框弹着没人回答。
  Future<void>? subscribeGate;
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
  bool get isAppleMobile => appleMobile;

  @override
  String get permission => _permission;

  @override
  Future<Map<String, dynamic>> currentSubscription() async =>
      hasSubscription ? _payload : {'ok': true, 'endpoint': null};

  @override
  Future<Map<String, dynamic>> subscribe(String vapidPublicKey) async {
    subscribeCalls++;
    seenVapidKey = vapidPublicKey;
    final gate = subscribeGate;
    if (gate != null) await gate;
    if (subscribeFailure != null) {
      if (subscribeFailure == 'permission_denied') _permission = 'denied';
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
