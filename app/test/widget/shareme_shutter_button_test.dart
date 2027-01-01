import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The round send button of the phone's home screen and the buttons beside it
void main() {
  late int taps;
  setUp(() => taps = 0);

  Future<void> show(WidgetTester tester, Widget button, {double text = 1, Brightness brightness = Brightness.light}) => tester.pumpWidget(
    MaterialApp(
      theme: buildShareMeTheme(brightness),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Material(child: Center(child: button)),
      ),
    ),
  );

  Widget send({String label = '发送', bool quiet = false, bool off = false}) =>
      ShutterButton(icon: quiet ? LucideIcons.x : LucideIcons.arrowUp, label: label, quiet: quiet, onTap: off ? null : () => taps++);

  /// How large the button is inside its ring
  double given(WidgetTester tester) =>
      tester.widget<ScaleTransition>(find.descendant(of: find.byType(AnimatedScale), matching: find.byType(ScaleTransition)).first).scale.value;

  testWidgets('It gives way as soon as a finger is on it, and is tapped when the finger lifts', (tester) async {
    await show(tester, send());
    expect(given(tester), 1);

    final finger = await tester.startGesture(tester.getCenter(find.byType(ShutterButton)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(given(tester), lessThan(0.9));
    expect(taps, 0);

    await finger.up();
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(given(tester), 1);
  });

  testWidgets('Its name is one line of the same height, with a number in it, too', (tester) async {
    for (final label in ['发送', '发送 3 张']) {
      await show(tester, send(label: label), text: 1.25);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.text(label)).height, moreOrLessEquals(18 * 1.25, epsilon: 0.5));
      final strut = tester.widget<Text>(find.text(label)).strutStyle!;
      expect(strut.forceStrutHeight, isTrue, reason: 'on a phone numbers come in a font that is higher');
    }
  });

  testWidgets('A finger that moves away does not mean it', (tester) async {
    await show(tester, send());
    final finger = await tester.startGesture(tester.getCenter(find.byType(ShutterButton)));
    await tester.pump(const Duration(milliseconds: 100));
    await finger.moveBy(const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(given(tester), 1);
    await finger.up();
    await tester.pumpAndSettle();
    expect(taps, 0);
  });

  testWidgets('On photos a touch beside the ring belongs to the photo there, also while there is nothing to send', (tester) async {
    var photo = 0;
    for (final off in [false, true]) {
      photo = taps = 0;
      await show(
        tester,
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => photo++),
            ),
            ShutterButton(icon: LucideIcons.arrowUp, label: '发送 3 张', raised: true, onTap: off ? null : () => taps++),
          ],
        ),
      );
      final ring = tester.getTopLeft(find.byType(ShutterButton)) + const Offset(ShutterButton.width / 2, ShutterButton.size / 2);
      for (final beside in const [Offset(56, 0), Offset(-56, 0), Offset(60, -34), Offset(-38, 34)]) {
        await tester.tapAt(ring + beside);
      }
      expect((photo, taps), (4, 0));

      await tester.tapAt(ring);
      await tester.tapAt(ring + const Offset(38, 0));
      await tester.tap(find.text('发送 3 张'));
      expect((photo, taps), (4, off ? 0 : 3));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Its name belongs to it, for the finger and for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, send(label: '发送 3 张'));
    await tester.tap(find.text('发送 3 张'));
    expect(taps, 1);
    expect(
      tester.getSemantics(find.text('发送 3 张')),
      matchesSemantics(
        label: '发送 3 张',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('Where there is nothing to send it neither gives way nor does anything', (tester) async {
    await show(tester, send(off: true));
    final finger = await tester.startGesture(tester.getCenter(find.byType(ShutterButton)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(given(tester), 1);
    await finger.up();
    await tester.pumpAndSettle();
    expect(taps, 0);
  });

  testWidgets('It stays where it is while it turns into the one that stops the send', (tester) async {
    await show(tester, send());
    final before = tester.getRect(find.byType(AnimatedContainer).first);
    await show(tester, send(label: '取消', quiet: true));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getRect(find.byType(AnimatedContainer).first), before);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    expect(taps, 1);
  });

  for (final brightness in Brightness.values) {
    testWidgets('A long name and large letters keep within its width (${brightness.name})', (tester) async {
      await show(tester, send(label: 'Allow access to photos'), text: 2, brightness: brightness);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ShutterButton)).width, ShutterButton.width);
      expect(tester.getRect(find.byType(FittedBox)).width, lessThanOrEqualTo(ShutterButton.width));
    });
  }

  testWidgets('The buttons beside it give way, too, and tell a tap from a long press', (tester) async {
    var held = 0;
    await show(tester, SideButton(icon: LucideIcons.file, label: '文件', onTap: () => taps++, onLongPress: () => held++));
    final finger = await tester.startGesture(tester.getCenter(find.byType(SideButton)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(given(tester), lessThan(0.95));
    await tester.pump(const Duration(milliseconds: 600));
    await finger.up();
    await tester.pumpAndSettle();
    expect((taps, held), (0, 1));
    await tester.tap(find.text('文件'));
    expect((taps, held), (1, 1));
  });
}
