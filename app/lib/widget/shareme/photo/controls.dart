import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// A device's avatar with a green dot while it is online. Offline it turns gray.
class DotAvatar extends StatelessWidget {
  final DeviceType? deviceType;
  final double size;
  final bool mine;
  final bool online;

  /// Known to be away (not just not found yet)
  final bool offline;
  final IconData? icon;

  const DotAvatar({required this.deviceType, required this.size, required this.online, this.mine = true, this.offline = false, this.icon, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final dot = (size * 0.3).clamp(11.0, 16.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: online ? 1 : 0),
      duration: const Duration(milliseconds: 420),
      curve: online ? Curves.easeOutBack : Curves.easeIn,
      child: DeviceAvatar(deviceType: deviceType, size: size, mine: mine, offline: offline, icon: icon),
      builder: (context, v, child) => v <= 0
          ? SizedBox.square(dimension: size, child: child)
          : SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipPath(
                    clipper: BadgeHole(size: size, badge: dot * v, gap: 2.8 * v),
                    child: child,
                  ),
                  BadgeHole.positioned(
                    size: size,
                    badge: dot,
                    child: Transform.scale(
                      scale: v,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: c.ok, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The newest photos in a row that can be pushed along, and "All" beside it. Follows the photo in front of the stage.
class PhotoStrip extends StatefulWidget {
  static const _tile = 58.0;
  static const _step = _tile + 9;

  /// From the edge of the screen: the row runs on beyond it
  static const _edge = 20.0;

  /// How far the check mark and the ring stand out over the tiles
  static const _out = 7.0;
  static const height = _tile + 2 * _out;

  /// Over this distance the row fades out before "All"
  static const _fade = 30.0;

  final List<Shot> shots;
  final PhotoPick pick;
  final ValueChanged<Shot> onTap;
  final VoidCallback onAll;

  const PhotoStrip({required this.shots, required this.pick, required this.onTap, required this.onAll, super.key});

  @override
  State<PhotoStrip> createState() => PhotoStripState();
}

class PhotoStripState extends State<PhotoStrip> {
  final _scroll = ScrollController();
  Shot? _front;

  @override
  void initState() {
    super.initState();
    _front = widget.pick.shots.lastOrNull;
  }

  @override
  void didUpdateWidget(PhotoStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final front = widget.pick.shots.lastOrNull;
    if (front == _front && listEquals(oldWidget.shots, widget.shots)) return;
    _front = front;
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the photo in front into view, with a neighbor to each side
  void _follow() {
    final front = _front;
    if (!mounted || front == null || !_scroll.hasClients) return;
    final at = widget.shots.indexOf(front) * PhotoStrip._step;
    final view = _scroll.position;
    if (at < 0 || !view.hasContentDimensions) return;
    final room = view.viewportDimension - PhotoStrip._edge - PhotoStrip._fade - PhotoStrip._tile;
    final least = at + PhotoStrip._step - room;
    final most = math.max(least, at - PhotoStrip._step);
    final offset = view.pixels.clamp(least, most).clamp(0.0, view.maxScrollExtent);
    if ((offset - view.pixels).abs() < 1) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(offset);
    } else {
      unawaited(_scroll.animateTo(offset, duration: const Duration(milliseconds: 380), curve: ShareMeMotion.enter));
    }
  }

  /// Where the tile of [shot] lies on the screen. What is further along the row comes from behind "All", which leads there.
  Rect? rectOf(Shot shot) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final i = widget.shots.indexOf(shot);
    final all = box.size.width - PhotoStrip._edge - PhotoStrip._tile;
    final x = i < 0 || !_scroll.hasClients ? all : PhotoStrip._edge + i * PhotoStrip._step - _scroll.offset;
    final inView = x < all - PhotoStrip._tile / 2;
    return box.localToGlobal(Offset(inView ? math.max(x, -PhotoStrip._tile) : all, PhotoStrip._out)) & const Size.square(PhotoStrip._tile);
  }

  @override
  Widget build(BuildContext context) {
    final shots = widget.shots;
    return SizedBox(
      height: PhotoStrip.height,
      child: Row(
        children: [
          Expanded(
            // Once it has been pushed along, the row also fades out at its beginning
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, child) {
                final pushed = _scroll.hasClients && _scroll.position.hasPixels ? (_scroll.offset / PhotoStrip._edge).clamp(0.0, 1.0) : 0.0;
                return ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) {
                    final width = math.max(bounds.width, PhotoStrip._edge + PhotoStrip._fade);
                    return LinearGradient(
                      colors: [Color.fromRGBO(0, 0, 0, 1 - pushed), const Color(0xFF000000), const Color(0xFF000000), const Color(0x00000000)],
                      stops: [0, PhotoStrip._edge / width, 1 - PhotoStrip._fade / width, 1],
                    ).createShader(bounds);
                  },
                  child: child,
                );
              },
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemExtent: PhotoStrip._step,
                padding: const EdgeInsets.fromLTRB(PhotoStrip._edge, PhotoStrip._out, PhotoStrip._fade - 9, PhotoStrip._out),
                itemCount: shots.length,
                itemBuilder: (context, i) => Align(
                  alignment: Alignment.centerLeft,
                  child: _StripTile(
                    key: ValueKey(shots[i].id),
                    shot: shots[i],
                    size: PhotoStrip._tile,
                    picked: widget.pick.contains(shots[i]),
                    onTap: () => widget.onTap(shots[i]),
                  ),
                ),
              ),
            ),
          ),
          _AllTile(size: PhotoStrip._tile, onTap: widget.onAll),
          const SizedBox(width: PhotoStrip._edge),
        ],
      ),
    );
  }
}

class _StripTile extends StatelessWidget {
  final Shot shot;
  final double size;
  final bool picked;
  final VoidCallback onTap;

  const _StripTile({required this.shot, required this.size, required this.picked, required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final radius = tileRadius(size);
    final picture = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.tonal, borderRadius: BorderRadius.circular(radius)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: photoEdge(context)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          SmallShot(shot: shot, side: size),
          if (shot.isVideo)
            const Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: onPhotoFill, shape: BoxShape.circle),
                  child: Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.play_arrow_rounded, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: picked,
      image: true,
      label: shot.name,
      child: SmPressable(
        scale: 0.94,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: PickMark(picked: picked, radius: radius, badge: 22, at: const Offset(6, -6), child: picture),
          ),
        ),
      ),
    );
  }
}

/// The small picture of [shot] in a square tile, fading in when it wasn't loaded yet.
///
/// What the phone keeps ready comes first, however fast a list flies by. Only where that is too small for the tile, a sharp one is made
/// from the original and covers it, as soon as the list is slow enough for the difference to be seen.
class SmallShot extends StatefulWidget {
  final Shot shot;

  /// The sides of the tile
  final double side;

  const SmallShot({required this.shot, required this.side, super.key});

  /// Loads what a tile of that size will show
  static Future<void> prepare(BuildContext context, Shot shot, double side) async {
    final pixels = _pixels(context, side);
    final soft = Completer<bool>();
    final stream = shot.small.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      if (!soft.isCompleted) soft.complete(_isSoft(info.image, pixels));
      info.dispose();
    }, onError: (_, _) => soft.isCompleted ? null : soft.complete(false));
    stream.addListener(listener);
    final more = await soft.future;
    stream.removeListener(listener);
    if (more && context.mounted) await precacheImage(shot.picture(pixels), context, onError: (_, _) {});
  }

  static Size _pixels(BuildContext context, double side) => Size.square((side * MediaQuery.devicePixelRatioOf(context)).ceilToDouble());

  /// Stretched so far that it can be seen
  static bool _isSoft(ui.Image small, Size pixels) => math.max(pixels.width / small.width, pixels.height / small.height) > 1.25;

  @override
  State<SmallShot> createState() => _SmallShotState();
}

class _SmallShotState extends State<SmallShot> {
  late final _listener = ImageStreamListener(_came, onError: _failed);
  ImageStream? _stream;
  ImageInfo? _small;

  /// It was there from the start: nothing fades in
  bool _atOnce = false;
  bool _none = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(SmallShot old) {
    super.didUpdateWidget(old);
    _load();
  }

  /// A build follows anyway
  void _load() {
    final stream = widget.shot.small.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _none = false;
    _stream = stream..addListener(_listener);
  }

  void _came(ImageInfo info, bool sync) {
    final old = _small;
    _small = info;
    if (sync) {
      _atOnce = old == null;
    } else {
      setState(() {});
    }
    old?.dispose();
  }

  void _failed(Object _, StackTrace? _) {
    if (mounted) setState(() => _none = true);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _small?.dispose();
    super.dispose();
  }

  static Widget _fading(Widget picture, {required bool there}) =>
      AnimatedOpacity(opacity: there ? 1 : 0, duration: const Duration(milliseconds: 180), child: picture);

  @override
  Widget build(BuildContext context) {
    final shot = widget.shot;
    final small = _small;
    if (_none && small == null) return Icon(shot.isVideo ? LucideIcons.play : LucideIcons.image, color: context.sm.ink3, size: 22);
    final pixels = SmallShot._pixels(context, widget.side);
    final picture = RawImage(image: small?.image, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    return Stack(
      fit: StackFit.expand,
      children: [
        _atOnce ? picture : _fading(picture, there: small != null),
        if (small != null && SmallShot._isSoft(small.image, pixels))
          Image(
            image: shot.picture(pixels),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, sync) => sync ? child : _fading(child, there: frame != null),
            // The small one stays
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// Marks a picked photo: a ring around it and a check mark at its corner, with a gap that shows whatever is behind.
class PickMark extends StatelessWidget {
  final bool picked;
  final double radius;
  final double badge;

  /// How far the check mark sticks out of the top right corner
  final Offset at;
  final Widget child;

  const PickMark({required this.picked, required this.radius, required this.badge, required this.at, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: picked ? 1 : 0),
      duration: Duration(milliseconds: picked ? 300 : 180),
      curve: picked ? Curves.easeOutBack : Curves.easeOut,
      child: child,
      builder: (context, v, child) {
        // The same tree at rest and moving: rebuilding the picture would load it again
        return Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            ClipPath(
              clipper: _CornerHole(badge: badge * v.clamp(0.0, 2.0), gap: 2.5, at: at, whole: badge),
              child: CustomPaint(
                foregroundPainter: _Ring(color: ShareMeGradients.go, radius: radius, v: v.clamp(0.0, 1.0)),
                child: child,
              ),
            ),
            if (v > 0)
              Positioned(
                right: -at.dx,
                top: at.dy,
                width: badge,
                height: badge,
                child: Transform.scale(
                  scale: v,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: ShareMeGradients.go, shape: BoxShape.circle),
                    child: Icon(LucideIcons.check, size: badge * 0.62, color: Colors.white, weight: 700),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Ring extends CustomPainter {
  final Color color;
  final double radius;
  final double v;

  const _Ring({required this.color, required this.radius, required this.v});

  @override
  void paint(Canvas canvas, Size size) {
    if (v <= 0) return;
    // 2 px free, then a line of 2.5
    final out = 3.25 * v;
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(out), Radius.circular(radius + out)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color.withValues(alpha: color.a * v),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.v != v || old.color != color || old.radius != radius;
}

/// Cuts room for the check mark out of the photo and its ring.
class _CornerHole extends CustomClipper<Path> {
  final double badge;
  final double gap;
  final Offset at;

  /// The full size of the check mark, which decides where its middle is
  final double whole;

  const _CornerHole({required this.badge, required this.gap, required this.at, required this.whole});

  @override
  Path getClip(Size size) {
    final all = Path()..addRect((Offset.zero & size).inflate(12));
    if (badge <= 0) return all;
    final middle = Offset(size.width + at.dx - whole / 2, at.dy + whole / 2);
    return Path.combine(PathOperation.difference, all, Path()..addOval(Rect.fromCircle(center: middle, radius: badge / 2 + gap)));
  }

  @override
  bool shouldReclip(_CornerHole old) => old.badge != badge || old.gap != gap || old.at != at || old.whole != whole;
}

class _AllTile extends StatelessWidget {
  final double size;
  final VoidCallback onTap;

  const _AllTile({required this.size, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final radius = BorderRadius.circular(tileRadius(size));
    return SmPressable(
      scale: 0.94,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: smCardDecoration(c, radius: tileRadius(size)),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              splashColor: _touch(c.ink),
              highlightColor: Colors.transparent,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.images, size: 23, color: c.ink),
                      const SizedBox(height: 3),
                      Text(
                        t.shareme.photos.all,
                        style: ShareMeText.label.copyWith(color: c.ink, fontSize: 13.5, height: 1.3, fontWeight: FontWeight.w500),
                      ),
                    ],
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

/// "Text" and "Files" beside the send button: light, round and smaller than that.
class SideButton extends StatelessWidget {
  static const size = 56.0;

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const SideButton({required this.icon, required this.label, required this.onTap, this.onLongPress, super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: onTap == null ? 0.4 : 1,
      duration: const Duration(milliseconds: 220),
      child: _Press(
        onTap: onTap,
        onLongPress: onLongPress,
        builder: (down) => _Named(
          label: label,
          button: _Give(
            down: down,
            scale: 0.92,
            child: SizedBox.square(
              dimension: size,
              child: DecoratedBox(
                decoration: _lightRound(context, size),
                child: Icon(icon, size: 24, color: context.sm.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The home screen and the page with all photos have the send button at the same place: between them it does not move.
const goButtonTag = 'go';

/// How far above the lower edge its name ends: clear of the gesture bar; the three navigation buttons ([inset]) are a bar of their own.
double goButtonBelow(double inset) => inset > 30 ? 4 : 12;

/// The send button, like the shutter of a camera: a ring, and in it the button, which gives way inside the ring. Its name is below it.
/// It is always the next step, whatever that is. [quiet]: without the color (stops a running send).
class ShutterButton extends StatelessWidget {
  static const size = 80.0;
  static const height = size + _Named.gap + _Named.line;

  /// Room for the longest name
  static const width = 150.0;

  static const _ring = 3.0;
  static const _gap = 5.0;
  static const _button = size - 2 * (_ring + _gap);

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool quiet;

  /// It lies on photos: beside the ring a touch belongs to the photo there
  final bool raised;

  const ShutterButton({required this.icon, required this.label, required this.onTap, this.quiet = false, this.raised = false, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final off = onTap == null;
    final red = !off && !quiet;
    const change = Duration(milliseconds: 260);
    return _Reach(
      round: raised,
      child: _Press(
        onTap: onTap,
        builder: (down) => _Named(
          label: label,
          weight: FontWeight.w600,
          button: AnimatedContainer(
            duration: change,
            width: size,
            height: size,
            padding: const EdgeInsets.all(_gap),
            decoration: BoxDecoration(
              // Between ring and button there is the page, also where photos lie behind
              color: c.bgBottom,
              borderRadius: BorderRadius.circular(size / 2),
              border: Border.all(color: red ? ShareMeGradients.go : c.tonalStrong, width: _ring),
              boxShadow: raised ? const [BoxShadow(color: Color(0x47000000), blurRadius: 22, spreadRadius: -4, offset: Offset(0, 7))] : null,
            ),
            child: _Give(
              down: down,
              scale: 0.87,
              child: AnimatedContainer(
                duration: change,
                decoration: quiet && !off
                    ? _lightRound(context, _button)
                    : BoxDecoration(
                        borderRadius: BorderRadius.circular(_button / 2),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: off ? [c.tonalStrong, c.tonalStrong] : ShareMeGradients.shutter,
                        ),
                      ),
                child: Center(
                  child: SmSwap(
                    duration: change,
                    alignment: Alignment.center,
                    child: _BoldIcon(
                      icon,
                      key: ValueKey(icon),
                      size: 31,
                      color: off
                          ? c.ink3
                          : quiet
                          ? c.ink
                          : Colors.white,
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

/// The send button of a sheet: as wide as that, otherwise like the round one.
class GoButton extends StatelessWidget {
  static const height = 60.0;

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const GoButton({required this.icon, required this.label, required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final off = onTap == null;
    final ink = off ? c.ink3 : Colors.white;
    return Semantics(
      container: true,
      button: true,
      enabled: !off,
      child: SmPressable(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeInOut,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: off ? [c.tonal, c.tonal] : c.buttonGradient,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(height / 2),
              splashColor: _touch(Colors.white, 0.12),
              highlightColor: Colors.transparent,
              onTap: onTap,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _BoldIcon(icon, size: 23, color: ink),
                        const SizedBox(width: 8),
                        Text(
                          label,
                          maxLines: 1,
                          style: ShareMeText.labelPrimary.copyWith(color: ink, fontSize: 20, height: 1.3, letterSpacing: 0.4),
                        ),
                      ],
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

/// How far the send button takes touches: all of its width, or ([round]) only the ring and the name below it.
class _Reach extends SingleChildRenderObjectWidget {
  final bool round;

  const _Reach({required this.round, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReach(round);

  @override
  void updateRenderObject(BuildContext context, _RenderReach renderObject) => renderObject.round = round;
}

class _RenderReach extends RenderConstrainedBox {
  bool round;

  _RenderReach(this.round) : super(additionalConstraints: const BoxConstraints.tightFor(width: ShutterButton.width));

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    const r = ShutterButton.size / 2;
    if (round && position.dy < ShutterButton.size && (position - Offset(size.width / 2, r)).distance > r + 4) return false;
    return super.hitTest(result, position: position);
  }
}

/// Tells [builder] at once that a finger is on it. The tap itself comes when the finger lifts.
class _Press extends StatefulWidget {
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget Function(bool down) builder;

  const _Press({required this.onTap, required this.builder, this.onLongPress});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;
  Offset _at = Offset.zero;

  void _set(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final off = widget.onTap == null;
    return Semantics(
      container: true,
      button: true,
      enabled: !off,
      child: Listener(
        onPointerDown: (e) {
          _at = e.position;
          _set(!off);
        },
        // Whoever moves away does not mean it
        onPointerMove: (e) => (e.position - _at).distance > kTouchSlop ? _set(false) : null,
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            onTap: widget.onTap,
            onLongPress: off ? null : widget.onLongPress,
            child: widget.builder(_down),
          ),
        ),
      ),
    );
  }
}

/// Gives way under the finger and springs back.
class _Give extends StatelessWidget {
  final bool down;
  final double scale;
  final Widget child;

  const _Give({required this.down, required this.scale, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: down ? scale : 1,
      duration: down ? const Duration(milliseconds: 90) : const Duration(milliseconds: 320),
      curve: down ? Curves.easeOut : Curves.easeOutBack,
      child: child,
    );
  }
}

/// A round button and its name below. The names are on one line, however large the buttons are.
class _Named extends StatelessWidget {
  static const gap = 8.0;
  static const line = 18.0;
  static const _size = 14.0;

  final Widget button;
  final String label;
  final FontWeight weight;

  const _Named({required this.button, required this.label, this.weight = FontWeight.w500});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        const SizedBox(height: gap),
        SmSwap(
          duration: const Duration(milliseconds: 240),
          alignment: Alignment.center,
          child: FittedBox(
            key: ValueKey(label),
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: ShareMeText.label.copyWith(color: context.sm.ink, fontSize: _size, height: line / _size, fontWeight: weight),
              // A number comes in another font than the words around it. It must not make the line higher: the button would jump.
              strutStyle: const StrutStyle(fontSize: _size, height: line / _size, forceStrutHeight: true),
            ),
          ),
        ),
      ],
    );
  }
}

/// White and a little above the page; glass where it is dark.
BoxDecoration _lightRound(BuildContext context, double size) {
  final c = context.sm;
  return smCardDecoration(c, radius: size / 2).copyWith(
    boxShadow: Theme.of(context).brightness == Brightness.dark
        ? c.cardShadow
        : const [
            BoxShadow(color: Color(0x0F3A2415), blurRadius: 3, offset: Offset(0, 1)),
            BoxShadow(color: Color(0x1F3A2415), blurRadius: 22, spreadRadius: -6, offset: Offset(0, 10)),
          ],
  );
}

/// An icon as strong as the words beside it. The lines of the icon font are too thin for that.
class _BoldIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;

  const _BoldIcon(this.icon, {required this.size, required this.color, super.key});

  @override
  Widget build(BuildContext context) {
    if (icon == LucideIcons.arrowUp) return CustomPaint(size: Size.square(size), painter: _Arrow(color));
    return Icon(
      icon,
      size: size * 0.94,
      color: color,
      // The same once more, a third of a pixel to each side
      shadows: [
        for (final by in const [Offset(0.35, 0), Offset(-0.35, 0), Offset(0, 0.35), Offset(0, -0.35)]) Shadow(color: color, offset: by),
      ],
    );
  }
}

class _Arrow extends CustomPainter {
  final Color color;

  const _Arrow(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.5, s * 0.83)
        ..lineTo(s * 0.5, s * 0.19)
        ..moveTo(s * 0.215, s * 0.465)
        ..lineTo(s * 0.5, s * 0.18)
        ..lineTo(s * 0.785, s * 0.465),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.118
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Arrow old) => old.color != color;
}

/// How a touch shows. The theme's own grey makes the red button look switched off for as long as it lasts.
Color _touch(Color color, [double strength = 0.08]) => color.withValues(alpha: strength);
