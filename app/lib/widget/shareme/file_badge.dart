import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart' show fileExtension;

/// The type of a file as a colored tile, in the color people know it by: a PDF is red, a table green.
class FileBadge extends StatelessWidget {
  final String name;
  final double size;

  const FileBadge({required this.name, this.size = 52, super.key});

  @override
  Widget build(BuildContext context) {
    final type = fileExtension(name);
    final (top, bottom) = _colors(type.toLowerCase());
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
        borderRadius: BorderRadius.circular(size * 0.29),
        boxShadow: [BoxShadow(color: bottom.withValues(alpha: 0.28), blurRadius: 10, offset: const Offset(0, 4), spreadRadius: -2)],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.29),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.11),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                type,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: ShareMeText.data.copyWith(color: Colors.white, fontSize: size * 0.3, height: 1.2, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static (Color, Color) _colors(String type) => switch (type) {
    'pdf' => (const Color(0xFFEB7058), const Color(0xFFC23A22)),
    'doc' || 'docx' || 'rtf' || 'odt' || 'pages' => (const Color(0xFF6395EE), const Color(0xFF3263C4)),
    'xls' || 'xlsx' || 'csv' || 'ods' || 'numbers' => (const Color(0xFF4DB681), const Color(0xFF22834F)),
    'ppt' || 'pptx' || 'odp' || 'key' => (const Color(0xFFF2A153), const Color(0xFFD26A1E)),
    'mp3' || 'm4a' || 'wav' || 'flac' || 'ogg' || 'aac' || 'opus' => (const Color(0xFFAC86E2), const Color(0xFF7B4FBC)),
    _ => (const Color(0xFF9C8F82), const Color(0xFF6B6055)),
  };
}
