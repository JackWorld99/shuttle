import 'package:flutter/material.dart';

/// Shuttle: a text on at most [lines] lines that ends with an ellipsis if it goes on. [Text] leaves that out if there is a line break
/// where it is cut, and then the text looks complete.
class CutText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int lines;

  const CutText(this.text, {required this.style, required this.lines, super.key});

  String _shown(BuildContext context, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: lines,
    )..layout(maxWidth: width);
    final end = painter.didExceedMaxLines ? painter.getPositionForOffset(Offset(width, painter.height - 1)).offset : text.length;
    painter.dispose();
    return end < text.length && (text[end] == '\n' || text[end] == '\r') ? '${text.substring(0, end).trimRight()}…' : text;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(_shown(context, box.maxWidth), style: style, maxLines: lines, overflow: TextOverflow.ellipsis),
  );
}
