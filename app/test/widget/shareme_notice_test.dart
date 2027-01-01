import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/util/ui/snackbar.dart';
import 'package:localsend_app/widget/shareme/notice.dart';

// The short messages at the bottom: none of them has to be cleared away, and none is in the way.

void main() {
  /// A page with a row of buttons at the bottom, over which the notices appear
  Future<BuildContext> open(WidgetTester tester, {Size size = const Size(393, 873), double textScale = 1, VoidCallback? onPage}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShareMeTheme(Brightness.light),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: NoticeSpot(bottom: 100, child: child!),
        ),
        home: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPage,
            child: const Center(child: Text('page')),
          ),
        ),
      ),
    );
    return tester.element(find.text('page'));
  }

  Future<void> wait(WidgetTester tester, Duration time) async {
    for (var t = Duration.zero; t < time; t += const Duration(milliseconds: 100)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('With a button, too, it goes away by itself', (tester) async {
    final context = await open(tester);
    showNotice(context, 'Queued', note: 'Goes out later', action: 'Undo', onAction: () {});
    await wait(tester, const Duration(milliseconds: 1000));
    expect(find.text('Queued'), findsOneWidget);
    expect(find.text('Goes out later'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await wait(tester, const Duration(seconds: 5));
    expect(find.text('Queued'), findsNothing);
  });

  testWidgets('Its button does what it says, once, and the notice is done', (tester) async {
    final context = await open(tester);
    var done = 0;
    showNotice(context, 'Queued', action: 'Undo', onAction: () => done++);
    await wait(tester, const Duration(milliseconds: 800));
    await tester.tap(find.text('Queued'));
    await wait(tester, const Duration(milliseconds: 100));
    expect(done, 0, reason: 'only the button undoes');
    await tester.tap(find.text('Undo'));
    await wait(tester, const Duration(milliseconds: 800));
    expect(done, 1);
    expect(find.text('Queued'), findsNothing);
  });

  testWidgets('Where the whole of it is the button, a tap on the text is enough', (tester) async {
    final context = await open(tester);
    var done = 0;
    showNotice(context, 'A photo', action: 'View', onAction: () => done++, tapAnywhere: true);
    await wait(tester, const Duration(milliseconds: 800));
    await tester.tap(find.text('A photo'));
    await wait(tester, const Duration(milliseconds: 800));
    expect(done, 1);
  });

  testWidgets('The newest one takes the place of the one before, also of those that follow in quick succession', (tester) async {
    final context = await open(tester);
    for (final text in ['one', 'two', 'three']) {
      context.showSnackBar(text);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await wait(tester, const Duration(milliseconds: 900));
    expect(find.text('three'), findsOneWidget);
    expect(find.text('one'), findsNothing);
    expect(find.text('two'), findsNothing);
    await wait(tester, const Duration(seconds: 5));
    expect(find.text('three'), findsNothing);
    expect(find.text('two'), findsNothing);
  });

  testWidgets('It stays clear of what is below it, and on a wide page one can click beside it', (tester) async {
    var clicks = 0;
    final context = await open(tester, size: const Size(1200, 800), onPage: () => clicks++);
    showNotice(context, 'A message that is long enough to take up all the room there is for it ' * 3, action: 'View', onAction: () {});
    await wait(tester, const Duration(milliseconds: 900));
    final box = tester.getRect(find.ancestor(of: find.text('View'), matching: find.byType(DecoratedBox)).first);
    expect(box.width, lessThanOrEqualTo(440));
    expect(box.center.dx, closeTo(600, 1));
    expect(box.bottom, lessThanOrEqualTo(700));
    await tester.tapAt(Offset(300, box.center.dy));
    await tester.tapAt(const Offset(600, 740));
    await tester.pump();
    expect(clicks, 2);
    await wait(tester, const Duration(seconds: 5));
  });

  testWidgets('With large text everything still fits', (tester) async {
    final context = await open(tester, size: const Size(360, 700), textScale: 2);
    showNotice(
      context,
      '128 张照片',
      note: '来自 一台名字特别特别长的书房电脑',
      picture: const SizedBox.square(dimension: 42),
      action: '在相册里看',
      onAction: () {},
    );
    await wait(tester, const Duration(milliseconds: 900));
    expect(tester.takeException(), isNull);
    expect(find.text('在相册里看'), findsOneWidget);
    await wait(tester, const Duration(seconds: 5));
  });
}
