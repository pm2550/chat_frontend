import 'package:chat_app/services/auth_service.dart';
import 'package:chat_app/services/web_push_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_web_push.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('getStatus reflects browser support and server VAPID configuration',
      () async {
    final backend = FakeWebPushBackend();
    final service = WebPushService(
      authService: AuthService.test(httpClient: backend.client),
      platformBackend: FakeWebPushPlatform(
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
    final backend = FakeWebPushBackend();
    final platform = FakeWebPushPlatform(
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
    final backend = FakeWebPushBackend();
    final platform = FakeWebPushPlatform(
      supported: true,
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
    final backend = FakeWebPushBackend();
    final platform = FakeWebPushPlatform(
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
    final backend = FakeWebPushBackend();
    final platform = FakeWebPushPlatform(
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
      final backend = FakeWebPushBackend();
      final platform = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
      );
      final service = WebPushService(
        authService: await signedInWebPushAuth(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(platform.hasSubscription, isTrue);
      expect(backend.subscribed.single['endpoint'], 'https://push.example/sub');
    });

    test('re-registers an existing subscription with the backend', () async {
      final backend = FakeWebPushBackend();
      final platform = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
        subscribed: true,
      );
      final service = WebPushService(
        authService: await signedInWebPushAuth(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(backend.subscribed, hasLength(1));
    });

    test('never prompts: does nothing until permission was granted', () async {
      final backend = FakeWebPushBackend();
      final platform = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'default',
      );
      final service = WebPushService(
        authService: await signedInWebPushAuth(backend),
        platformBackend: platform,
      );

      await service.syncForSession();

      expect(platform.subscribeCalls, 0);
      expect(backend.requests, isEmpty);
    });

    test('does nothing when signed out or on an unsupported browser', () async {
      final backend = FakeWebPushBackend();
      final signedOut = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
      );
      await WebPushService(
        authService: AuthService.test(httpClient: backend.client),
        platformBackend: signedOut,
      ).syncForSession();

      final unsupported = FakeWebPushPlatform(
        supported: false,
        permissionValue: 'granted',
      );
      await WebPushService(
        authService: await signedInWebPushAuth(backend),
        platformBackend: unsupported,
      ).syncForSession();

      expect(signedOut.subscribeCalls, 0);
      expect(unsupported.subscribeCalls, 0);
      expect(backend.requests, isEmpty);
    });

    test('respects a user who switched background push off', () async {
      final backend = FakeWebPushBackend();
      final platform = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
        subscribed: true,
      );
      final service = WebPushService(
        authService: await signedInWebPushAuth(backend),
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
      final backend = FakeWebPushBackend();
      final platform = FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
      );
      final auth = await signedInWebPushAuth(backend);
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

  group('promptToShow', () {
    WebPushService serviceFor(
      FakeWebPushPlatform platform, {
      FakeWebPushBackend? backend,
    }) {
      return WebPushService(
        authService:
            AuthService.test(httpClient: (backend ?? FakeWebPushBackend()).client),
        platformBackend: platform,
      );
    }

    test('offers to enable when the browser was never asked', () async {
      final service = serviceFor(FakeWebPushPlatform(supported: true));

      expect(await service.promptToShow(), WebPushPrompt.enable);
    });

    test('stays quiet when the server cannot send web push', () async {
      final service = serviceFor(
        FakeWebPushPlatform(supported: true),
        backend: FakeWebPushBackend(configured: false),
      );

      expect(await service.promptToShow(), WebPushPrompt.none);
    });

    test('explains how to unblock after the permission was denied', () async {
      final service = serviceFor(
        FakeWebPushPlatform(supported: true, permissionValue: 'denied'),
      );

      expect(await service.promptToShow(), WebPushPrompt.blocked);
    });

    test('stays quiet once permission is granted, subscribed or switched off',
        () async {
      final subscribed = serviceFor(FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
        subscribed: true,
      ));
      final switchedOff = serviceFor(FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
      ));

      expect(await subscribed.promptToShow(), WebPushPrompt.none);
      expect(await switchedOff.promptToShow(), WebPushPrompt.none);
    });

    test('iPhone in a browser tab is told to add to the Home Screen', () async {
      final safariTab = serviceFor(FakeWebPushPlatform(
        supported: false,
        appleMobile: true,
      ));
      // 已经添加到主屏幕但系统太旧：没有可以让用户做的事，不打扰。
      final oldStandalone = serviceFor(FakeWebPushPlatform(
        supported: false,
        appleMobile: true,
        standalone: true,
      ));
      final otherUnsupported =
          serviceFor(FakeWebPushPlatform(supported: false));

      expect(await safariTab.promptToShow(), WebPushPrompt.addToHomeScreen);
      expect(await oldStandalone.promptToShow(), WebPushPrompt.none);
      expect(await otherUnsupported.promptToShow(), WebPushPrompt.none);
    });

    test('"later" hides the prompt for a week, then it comes back', () async {
      final service = serviceFor(FakeWebPushPlatform(supported: true));
      final now = DateTime(2026, 12, 15, 12);

      await service.snoozePrompt(now: now);

      expect(
        await service.promptToShow(now: now.add(const Duration(days: 6))),
        WebPushPrompt.none,
      );
      expect(
        await service.promptToShow(now: now.add(const Duration(days: 8))),
        WebPushPrompt.enable,
      );
    });
  });
}
