import 'package:chat_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BuildContext pageContext;

  Widget harness() {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            pageContext = context;
            return const Center(child: Text('page'));
          },
        ),
      ),
    );
  }

  tearDown(PMMessageBanner.dismiss);

  testWidgets('shows the chat title, message preview and avatar',
      (tester) async {
    await tester.pumpWidget(harness());

    PMMessageBanner.show(
      pageContext,
      title: '周末爬山群',
      body: '明早七点地铁口见',
      leading: const PMUserAvatar.raw(fallbackText: '周末爬山群', isGroup: true),
    );
    await tester.pumpAndSettle();

    final banner = find.byType(PMMessageBannerCard);
    expect(banner, findsOneWidget);
    expect(find.descendant(of: banner, matching: find.text('周末爬山群')),
        findsOneWidget);
    expect(find.descendant(of: banner, matching: find.text('明早七点地铁口见')),
        findsOneWidget);
    expect(find.descendant(of: banner, matching: find.byType(PMUserAvatar)),
        findsOneWidget);
    // 贴着屏幕顶部，不是底部的 SnackBar。
    expect(tester.getTopLeft(banner).dy, lessThan(40));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('goes away on its own after the display time', (tester) async {
    await tester.pumpWidget(harness());

    PMMessageBanner.show(pageContext, title: 'Alice', body: '在吗');
    await tester.pumpAndSettle();
    expect(find.byType(PMMessageBannerCard), findsOneWidget);

    await tester.pump(PMMessageBanner.defaultDuration);
    await tester.pumpAndSettle();

    expect(find.byType(PMMessageBannerCard), findsNothing);
  });

  testWidgets('tap runs the action and closes the banner', (tester) async {
    await tester.pumpWidget(harness());
    var taps = 0;

    PMMessageBanner.show(
      pageContext,
      title: 'Alice',
      body: '在吗',
      onTap: () => taps++,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('在吗'));
    await tester.pumpAndSettle();

    expect(taps, 1);
    expect(find.byType(PMMessageBannerCard), findsNothing);
  });

  testWidgets('close button dismisses without running the action',
      (tester) async {
    await tester.pumpWidget(harness());
    var taps = 0;

    PMMessageBanner.show(
      pageContext,
      title: 'Alice',
      body: '在吗',
      onTap: () => taps++,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    expect(taps, 0);
    expect(find.byType(PMMessageBannerCard), findsNothing);
  });

  testWidgets('swiping up dismisses it', (tester) async {
    await tester.pumpWidget(harness());

    PMMessageBanner.show(pageContext, title: 'Alice', body: '在吗');
    await tester.pumpAndSettle();
    await tester.fling(
        find.byType(PMMessageBannerCard), const Offset(0, -200), 1000);
    await tester.pumpAndSettle();

    expect(find.byType(PMMessageBannerCard), findsNothing);
  });

  testWidgets('a newer message replaces the one on screen and restarts the '
      'timer', (tester) async {
    await tester.pumpWidget(harness());

    PMMessageBanner.show(pageContext, title: 'Alice', body: '第一条');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    PMMessageBanner.show(pageContext, title: 'Bob', body: '第二条');
    await tester.pumpAndSettle();

    expect(find.byType(PMMessageBannerCard), findsOneWidget);
    expect(find.text('第一条'), findsNothing);
    expect(find.text('第二条'), findsOneWidget);

    // 第一条本该在这时收起；第二条才显示了 2 秒，应该还在。
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('第二条'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(PMMessageBannerCard), findsNothing);
  });

  testWidgets('taps outside the banner still reach the page', (tester) async {
    var pageTaps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            pageContext = context;
            return Align(
              alignment: Alignment.bottomCenter,
              child: TextButton(
                onPressed: () => pageTaps++,
                child: const Text('页面按钮'),
              ),
            );
          },
        ),
      ),
    ));

    PMMessageBanner.show(pageContext, title: 'Alice', body: '在吗');
    await tester.pumpAndSettle();
    await tester.tap(find.text('页面按钮'));
    await tester.pump();

    expect(pageTaps, 1);
    expect(find.byType(PMMessageBannerCard), findsOneWidget);
  });
}
