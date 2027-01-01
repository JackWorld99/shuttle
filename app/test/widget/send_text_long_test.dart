import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/widget/shareme/send_text_sheet.dart';

void main() {
  group('LongTextFormatter', () {
    TextEditingValue edit(String text) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );

    test('lets text up to the limit through', () {
      String? long;
      final f = LongTextFormatter((t) => long = t);
      final text = 'a' * longTextLimit;
      expect(f.formatEditUpdate(TextEditingValue.empty, edit(text)).text, text);
      expect(long, isNull);
    });

    test('takes a longer text away from the field, all of it', () {
      String? long;
      final f = LongTextFormatter((t) => long = t);
      final text = 'already typed ${'b' * longTextLimit}';
      expect(f.formatEditUpdate(edit('already typed '), edit(text)), TextEditingValue.empty);
      expect(long, text);
    });
  });

  testWidgets('a huge paste never reaches the text field, so it is not laid out', (tester) async {
    String? long;
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(controller: controller, maxLines: 6, inputFormatters: [LongTextFormatter((t) => long = t)]),
        ),
      ),
    );

    // One word of 1 MB: laying it out took 98 seconds
    final text = 'abcdefgh' * (128 * 1024);
    final clock = Stopwatch()..start();
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    clock.stop();

    expect(controller.text, isEmpty);
    expect(long, text);
    expect(tester.takeException(), isNull);
    expect(clock.elapsed, lessThan(const Duration(seconds: 30))); // usually well under one; a busy PC took nine
  });
}
