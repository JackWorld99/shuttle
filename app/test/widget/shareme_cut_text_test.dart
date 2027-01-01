import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/widget/shareme/cut_text.dart';

// In the test font every letter is as wide as it is high: 20 letters fit into a line.

Future<String> _shown(WidgetTester tester, String text, {int lines = 3}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 200,
          child: CutText(
            text,
            style: const TextStyle(fontSize: 10, height: 1.5),
            lines: lines,
          ),
        ),
      ),
    ),
  );
  final paragraph = tester.renderObject<RenderParagraph>(find.byType(RichText));
  expect(paragraph.size.height, lessThanOrEqualTo(lines * 15));
  return paragraph.text.toPlainText();
}

void main() {
  testWidgets('A text that is cut at a line break says that it goes on', (tester) async {
    expect(await _shown(tester, 'one\ntwo\nthree\nfour'), 'one\ntwo\nthree…');
    expect(await _shown(tester, 'one\r\ntwo\r\nthree\r\nfour'), 'one\r\ntwo\r\nthree…');
    expect(await _shown(tester, 'one\n\n\nfour'), 'one…', reason: 'no ellipsis on a line of its own');
  });

  testWidgets('Also if the last line is full', (tester) async {
    await _shown(tester, 'one\ntwo\n${'x' * 20}\nfour');
    expect(tester.renderObject<RenderParagraph>(find.byType(RichText)).didExceedMaxLines, isTrue);
  });

  testWidgets('What fits, or is cut within a line, stays as it is', (tester) async {
    for (final text in ['one', 'one\ntwo\nthree', 'one\ntwo\nthree\n', 'one two three four ' * 10]) {
      expect(await _shown(tester, text), text);
    }
  });
}
