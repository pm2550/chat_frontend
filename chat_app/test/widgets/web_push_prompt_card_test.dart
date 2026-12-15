import 'dart:async';

import 'package:chat_app/services/auth_service.dart';
import 'package:chat_app/services/web_push_service.dart';
import 'package:chat_app/widgets/web_push_prompt_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_web_push.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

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

  // 会话列表在桌面布局里只有 300 像素宽，卡片必须在这个宽度下排得开。
  Future<void> pumpCard(WidgetTester tester, WebPushService service) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: WebPushPromptCard(service: service),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('takes no space when there is nothing to ask', (tester) async {
    await pumpCard(
      tester,
      serviceFor(FakeWebPushPlatform(
        supported: true,
        permissionValue: 'granted',
        subscribed: true,
      )),
    );

    expect(find.text('开启消息通知'), findsNothing);
    expect(tester.getSize(find.byType(WebPushPromptCard)).height, 0);
  });

  testWidgets('"开启通知" subscribes this browser and the card goes away',
      (tester) async {
    final backend = FakeWebPushBackend();
    final platform = FakeWebPushPlatform(supported: true);
    await pumpCard(tester, serviceFor(platform, backend: backend));

    expect(find.text('开启消息通知'), findsOneWidget);
    // 只有用户点了才去要权限。
    expect(platform.subscribeCalls, 0);

    await tester.tap(find.text('开启通知'));
    await tester.pumpAndSettle();

    expect(platform.hasSubscription, isTrue);
    expect(backend.subscribed, hasLength(1));
    expect(find.text('开启消息通知'), findsNothing);
  });

  testWidgets('"以后再说" hides the card and it stays hidden next time',
      (tester) async {
    final platform = FakeWebPushPlatform(supported: true);
    final service = serviceFor(platform);
    await pumpCard(tester, service);

    await tester.tap(find.text('以后再说'));
    await tester.pumpAndSettle();

    expect(find.text('开启消息通知'), findsNothing);
    expect(platform.subscribeCalls, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpCard(tester, service);
    expect(find.text('开启消息通知'), findsNothing);
  });

  testWidgets('denying the browser prompt switches to the unblock hint',
      (tester) async {
    final platform = FakeWebPushPlatform(
      supported: true,
      subscribeFailure: 'permission_denied',
    );
    await pumpCard(tester, serviceFor(platform));

    await tester.tap(find.text('开启通知'));
    await tester.pumpAndSettle();

    expect(find.text('消息通知被浏览器拦住了'), findsOneWidget);
    expect(find.text('开启通知'), findsNothing);
  });

  testWidgets('another failure keeps the card and says what went wrong',
      (tester) async {
    final platform = FakeWebPushPlatform(
      supported: true,
      subscribeFailure: 'service_worker_unavailable',
    );
    await pumpCard(tester, serviceFor(platform));

    await tester.tap(find.text('开启通知'));
    await tester.pumpAndSettle();

    expect(find.text('开启消息通知'), findsOneWidget);
    expect(find.text('Service Worker 尚未准备好，请刷新后重试。'), findsOneWidget);
  });

  testWidgets('can still be dismissed while the browser prompt is unanswered',
      (tester) async {
    final gate = Completer<void>();
    final platform = FakeWebPushPlatform(supported: true)
      ..subscribeGate = gate.future;
    await pumpCard(tester, serviceFor(platform));

    await tester.tap(find.text('开启通知'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(platform.subscribeCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.text('以后再说'));
    await tester.pump();
    expect(find.text('开启消息通知'), findsNothing);

    // 用户后来还是在权限框里点了允许：订阅照常完成，卡片不再冒出来。
    gate.complete();
    await tester.pumpAndSettle();
    expect(platform.hasSubscription, isTrue);
    expect(find.text('开启消息通知'), findsNothing);
  });

  testWidgets('iPhone browser tab shows the two Add to Home Screen steps',
      (tester) async {
    await pumpCard(
      tester,
      serviceFor(FakeWebPushPlatform(supported: false, appleMobile: true)),
    );

    expect(find.text('添加到主屏幕，才能收到消息通知'), findsOneWidget);
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
    expect(find.byIcon(Icons.add_box_outlined), findsOneWidget);
    expect(find.text('开启通知'), findsNothing);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('添加到主屏幕，才能收到消息通知'), findsNothing);
  });

  testWidgets('refreshes when notifications are turned on elsewhere',
      (tester) async {
    final platform = FakeWebPushPlatform(supported: true);
    final service = serviceFor(platform);
    await pumpCard(tester, service);
    expect(find.text('开启消息通知'), findsOneWidget);

    // 比如在设置页里把开关打开了。
    await tester.runAsync(service.enable);
    await tester.pumpAndSettle();

    expect(find.text('开启消息通知'), findsNothing);
  });
}
