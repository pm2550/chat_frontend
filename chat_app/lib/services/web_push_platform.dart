abstract class WebPushPlatform {
  bool get isSupported;
  bool get isStandalone;

  /// iPhone / iPad 上的浏览器：要先"添加到主屏幕"才有后台推送。
  bool get isAppleMobile;
  String get permission;

  /// 这个浏览器当前的推送订阅；没有订阅时 `endpoint` 为 null。不会弹权限框。
  Future<Map<String, dynamic>> currentSubscription();

  Future<Map<String, dynamic>> subscribe(String vapidPublicKey);

  Future<Map<String, dynamic>> unsubscribe();
}
