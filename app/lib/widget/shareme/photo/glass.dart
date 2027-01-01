import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/motion.dart';

/// Warm, nearly black: behind pictures, and as the shade over them
const smShade = Color(0xFF1B1512);

/// Dark glass on a photo: whatever is on it stays readable on any photo. [strength] 0 to 1 while it appears; an [Opacity] around it would
/// leave out the blur until the last frame.
class Glass extends StatelessWidget {
  final double radius;
  final double strength;
  final Widget child;

  const Glass({required this.radius, required this.child, this.strength = 1, super.key});

  /// How far it is blurred at full [strength]
  static const blur = 18.0;

  static const _tint = Color(0x9E180F0A);
  static const edge = Color(0x29FFFFFF);

  /// Saturation 1.5: the colors behind it stay alive
  static const _saturate = ColorFilter.matrix([
    1.3935, -0.3575, -0.036, 0, 0, //
    -0.1065, 1.1425, -0.036, 0, 0,
    -0.1065, -0.3575, 1.464, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final v = strength.clamp(0.0, 1.0);
    if (v == 0) return Visibility.maintain(visible: false, child: child);
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: _saturate,
          inner: ui.ImageFilter.blur(sigmaX: blur * v, sigmaY: blur * v),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _tint.withValues(alpha: _tint.a * v),
            borderRadius: shape,
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: edge.withValues(alpha: edge.a * v)),
            ),
            child: v == 1 ? child : Opacity(opacity: v, child: child),
          ),
        ),
      ),
    );
  }
}

/// A button of dark glass, with a text or just an icon.
class GlassButton extends StatelessWidget {
  final String label;

  /// Shown instead of the label, which then only names the button for screen readers
  final IconData? icon;
  final double height;
  final double radius;
  final double iconSize;
  final double fontSize;
  final double strength;
  final VoidCallback onTap;

  const GlassButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 42,
    this.radius = 14,
    this.iconSize = 15,
    this.fontSize = 15,
    this.strength = 1,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return Semantics(
      container: true,
      button: true,
      label: icon == null ? null : label,
      child: SmPressable(
        scale: 0.95,
        child: Glass(
          radius: radius,
          strength: strength,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              hoverColor: const Color(0x24FFFFFF),
              splashColor: const Color(0x1FFFFFFF),
              highlightColor: Colors.transparent,
              onTap: onTap,
              child: SizedBox(
                height: height,
                width: icon == null ? null : height,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: icon == null ? height * 0.38 : 0),
                  child: Center(
                    widthFactor: 1,
                    child: icon != null
                        ? Icon(icon, size: iconSize, color: Colors.white)
                        : Text(
                            label,
                            maxLines: 1,
                            style: ShareMeText.label.copyWith(color: Colors.white, fontSize: fontSize, height: 1.3),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one thing to do with a photo: white, on top of it.
class PhotoButton extends StatelessWidget {
  final String label;
  final double strength;
  final VoidCallback onTap;

  const PhotoButton({required this.label, required this.onTap, this.strength = 1, super.key});

  static const _ink = Color(0xFF1A1512);

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(14);
    return Opacity(
      opacity: strength.clamp(0.0, 1.0),
      child: Semantics(
        container: true,
        button: true,
        child: SmPressable(
          scale: 0.95,
          child: Material(
            color: const Color(0xF2FFFFFF),
            borderRadius: shape,
            child: InkWell(
              borderRadius: shape,
              hoverColor: const Color(0x0F1A1512),
              splashColor: const Color(0x141A1512),
              highlightColor: Colors.transparent,
              onTap: onTap,
              child: SizedBox(
                height: 42,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: ShareMeText.label.copyWith(color: _ink, fontSize: 15, height: 1.3),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Over a video's picture, so it isn't taken for a photo.
class PlaySign extends StatelessWidget {
  final double size;

  const PlaySign({this.size = 52, super.key});

  @override
  Widget build(BuildContext context) {
    return Glass(
      radius: size / 2,
      child: SizedBox.square(
        dimension: size,
        // The triangle's middle is left of the icon's
        child: Icon(Icons.play_arrow_rounded, size: size * 0.6, color: Colors.white),
      ),
    );
  }
}
