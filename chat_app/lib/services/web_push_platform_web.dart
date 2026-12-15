import 'dart:convert';
import 'dart:js_interop';

import 'web_push_platform.dart';

WebPushPlatform createWebPushPlatform() => WebBrowserPushPlatform();

@JS('pmchatWebPushIsSupported')
external bool _isSupported();

@JS('pmchatWebPushIsStandalone')
external bool _isStandalone();

@JS('pmchatWebPushIsAppleMobile')
external bool _isAppleMobile();

@JS('pmchatWebPushPermission')
external JSString _permission();

@JS('pmchatWebPushCurrentSubscription')
external JSPromise<JSAny?> _currentSubscription();

@JS('pmchatWebPushSubscribe')
external JSPromise<JSAny?> _subscribe(JSString vapidPublicKey);

@JS('pmchatWebPushUnsubscribe')
external JSPromise<JSAny?> _unsubscribe();

@JS('JSON.stringify')
external JSString _jsonStringify(JSAny? value);

class WebBrowserPushPlatform implements WebPushPlatform {
  @override
  bool get isSupported => _guardBool(() => _isSupported());

  @override
  bool get isStandalone => _guardBool(() => _isStandalone());

  @override
  bool get isAppleMobile => _guardBool(() => _isAppleMobile());

  @override
  String get permission {
    try {
      return _permission().toDart;
    } catch (_) {
      return 'unsupported';
    }
  }

  @override
  Future<Map<String, dynamic>> currentSubscription() =>
      _guardCall(() => _currentSubscription());

  @override
  Future<Map<String, dynamic>> subscribe(String vapidPublicKey) =>
      _guardCall(() => _subscribe(vapidPublicKey.toJS));

  @override
  Future<Map<String, dynamic>> unsubscribe() =>
      _guardCall(() => _unsubscribe());

  /// 页面外壳里的函数缺失或抛错时，返回一个明确的失败结果，不让调用方崩掉。
  Future<Map<String, dynamic>> _guardCall(
    JSPromise<JSAny?> Function() call,
  ) async {
    try {
      return _asStringKeyMap(await call().toDart);
    } catch (_) {
      return {'ok': false, 'reason': 'unavailable'};
    }
  }

  bool _guardBool(bool Function() callback) {
    try {
      return callback();
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _asStringKeyMap(JSAny? value) {
    try {
      final encoded = _jsonStringify(value).toDart;
      final decoded = jsonDecode(encoded);
      if (decoded is Map) {
        return decoded.map((key, item) => MapEntry(key.toString(), item));
      }
    } catch (_) {
      // Fall through to a structured failure value.
    }
    return {'ok': false, 'reason': 'invalid_result'};
  }
}
