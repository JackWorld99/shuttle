import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';

/// The light a photo sheds: tiny pictures made of a blurred copy with stronger colors, which are painted large ([SoftPicture]). Blurring
/// the photo itself would have to happen in every frame; these are made once per photo.
abstract final class PhotoLight {
  static const _haloPixels = 48.0;
  static const _haloEdge = 14.0;

  /// The glow has a transparent margin (in parts of its own size) for the blur to run out into
  static const haloMargin = _haloEdge / _haloPixels;

  /// For the page: the colors of the photo, fading out downwards, and over them the two warm lights of the backdrop, which they cover
  static Future<ui.Image> pageOf(ui.Image photo, {required ShareMeColors colors, required bool dark}) => _draw(const Size(40, 57), (canvas, whole) {
    canvas.saveLayer(whole, Paint()..color = Color.fromRGBO(0, 0, 0, dark ? 0.46 : 0.34));
    _soft(canvas, photo, whole, whole, blur: 4.8, fit: BoxFit.cover, brightness: dark ? 0.6 : 1);
    canvas.drawRect(
      whole,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          whole.topCenter,
          whole.bottomCenter,
          const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
          const [
            0,
            0.42,
            0.97,
          ],
        ),
    );
    canvas.restore();
    _lamp(canvas, const Offset(34.7, 2.6), const Size(21.4, 19.9), colors.glow1);
    _lamp(canvas, const Offset(2.3, 24.9), const Size(16, 19.6), colors.glow2);
  });

  /// For the glow under the photo. On a dark page a white screenshot would shed fog, so there white gives less light than colors do.
  static Future<ui.Image> haloOf(ui.Image photo, {required bool dark}) => _draw(const Size.square(_haloPixels + 2 * _haloEdge), (canvas, whole) {
    _soft(canvas, photo, whole, whole.deflate(_haloEdge), blur: 4, fit: BoxFit.fill, white: dark ? 0.4 : 1);
  });

  static Future<ui.Image> _draw(Size size, void Function(Canvas canvas, Rect whole) paint) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Offset.zero & size);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(size.width.round(), size.height.round());
    } finally {
      picture.dispose();
    }
  }

  /// [photo] at [at], blurred beyond its edges
  static void _soft(
    Canvas canvas,
    ui.Image photo,
    Rect whole,
    Rect at, {
    required double blur,
    required BoxFit fit,
    double brightness = 1,
    double white = 1,
  }) {
    canvas.saveLayer(
      whole,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: at == whole ? TileMode.clamp : TileMode.decal)
        ..colorFilter = ColorFilter.matrix([
          for (final (i, v) in _strongerColors.indexed)
            if (i < 15 && i % 5 < 3) (v - (1 - white) * _luminance[i % 5]) * brightness else v,
        ]),
    );
    paintImage(canvas: canvas, rect: at, image: photo, fit: fit, filterQuality: FilterQuality.medium);
    canvas.restore();
  }

  static void _lamp(Canvas canvas, Offset at, Size radius, Color color) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(radius.width, radius.height)
      ..drawCircle(Offset.zero, 1, Paint()..shader = ui.Gradient.radial(Offset.zero, 1, [color, color.withValues(alpha: 0)]))
      ..restore();
  }

  static const _luminance = [0.2126, 0.7152, 0.0722];

  /// Saturation 1.55
  static const _strongerColors = <double>[
    1.4331, -0.3934, -0.0397, 0, 0, //
    -0.1169, 1.1566, -0.0397, 0, 0,
    -0.1169, -0.3934, 1.5103, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// Makes one of the lights of [shot] and hands it to [builder]; keeps the previous one until the new one is there.
class PhotoLightBuilder extends StatefulWidget {
  final Shot? shot;

  /// The glow under the photo instead of the light on the page
  final bool halo;
  final Widget Function(BuildContext context, ui.Image? light) builder;

  const PhotoLightBuilder({required this.shot, required this.builder, this.halo = false, super.key});

  @override
  State<PhotoLightBuilder> createState() => _PhotoLightBuilderState();
}

class _PhotoLightBuilderState extends State<PhotoLightBuilder> {
  /// Those made last, so that a photo that comes back has its light at once
  static final _made = <String, ui.Image>{};
  static const _most = 120;

  ui.Image? _light;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_loaded, onError: (_, _) {});

  bool? _dark;

  String _keyOf(Shot shot) => '${widget.halo ? 'halo' : 'page'} ${_dark! ? 'dark' : 'light'} ${shot.id}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark == _dark) return;
    _dark = dark;
    _load();
  }

  @override
  void didUpdateWidget(PhotoLightBuilder old) {
    super.didUpdateWidget(old);
    if (old.shot != widget.shot || old.halo != widget.halo) _load();
  }

  /// A build follows anyway
  void _load() {
    _stream?.removeListener(_listener);
    _stream = null;
    final shot = widget.shot;
    if (shot == null) {
      _light?.dispose();
      _light = null;
      return;
    }
    final key = _keyOf(shot);
    final made = _made.remove(key);
    if (made != null) {
      // To the end: it was used last
      _made[key] = made;
      _light?.dispose();
      _light = made.clone();
      return;
    }
    _stream = shot.small.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  void _loaded(ImageInfo info, bool _) {
    final shot = widget.shot!;
    final key = _keyOf(shot);
    final dark = _dark!;
    final colors = context.sm;
    unawaited(() async {
      final ui.Image light;
      try {
        light = widget.halo ? await PhotoLight.haloOf(info.image, dark: dark) : await PhotoLight.pageOf(info.image, colors: colors, dark: dark);
      } finally {
        info.dispose();
      }
      _made.remove(key)?.dispose();
      _made[key] = light;
      if (_made.length > _most) _made.remove(_made.keys.first)?.dispose();
      if (!mounted || widget.shot != shot || dark != _dark) return;
      final old = _light;
      setState(() => _light = light.clone());
      // Whoever still paints the old one (it fades out) holds a copy of its own
      old?.dispose();
    }());
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _light?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _light);
}

/// Paints one of the small pictures of a [PhotoLight] large; a new one fades in while the old one fades out.
class SoftPicture extends StatefulWidget {
  final ui.Image? image;
  final double strength;

  const SoftPicture({required this.image, this.strength = 1, super.key});

  @override
  State<SoftPicture> createState() => _SoftPictureState();
}

class _SoftPictureState extends State<SoftPicture> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1)
    ..addStatusListener((status) {
      if (status.isCompleted) _drop();
    });
  ui.Image? _now;
  ui.Image? _before;

  @override
  void initState() {
    super.initState();
    _now = widget.image?.clone();
  }

  @override
  void didUpdateWidget(SoftPicture old) {
    super.didUpdateWidget(old);
    final image = widget.image;
    final now = _now;
    if (image == null && now == null) return;
    if (image != null && now != null && image.isCloneOf(now)) return;
    _before?.dispose();
    _before = now;
    _now = image?.clone();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fade.value = 1;
      _drop();
    } else {
      unawaited(_fade.forward(from: 0));
    }
  }

  void _drop() {
    _before?.dispose();
    _before = null;
  }

  @override
  void dispose() {
    _fade.dispose();
    _before?.dispose();
    _now?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SoftPainter(now: _now, before: _before, fade: _fade, strength: widget.strength),
      child: const SizedBox.expand(),
    );
  }
}

class _SoftPainter extends CustomPainter {
  final ui.Image? now;
  final ui.Image? before;
  final Animation<double> fade;
  final double strength;

  _SoftPainter({required this.now, required this.before, required this.fade, required this.strength}) : super(repaint: fade);

  @override
  void paint(Canvas canvas, Size size) {
    void draw(ui.Image image, double part) {
      if (part <= 0) return;
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, strength * part),
      );
    }

    final v = Curves.easeInOut.transform(fade.value);
    final before = this.before;
    final now = this.now;
    if (before != null) draw(before, 1 - v);
    if (now != null) draw(now, before == null && fade.isCompleted ? 1 : v);
  }

  @override
  bool shouldRepaint(_SoftPainter old) => old.now != now || old.before != before || old.strength != strength || old.fade != fade;
}
