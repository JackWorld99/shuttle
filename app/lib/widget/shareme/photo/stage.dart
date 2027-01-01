import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/util/message_preview.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart';
import 'package:localsend_app/widget/shareme/photo/photo_light.dart';
import 'package:localsend_app/widget/shareme/progress_bar.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Something on the stage: a photo of the gallery, or a file or text that is being sent.
sealed class StageItem {
  const StageItem();

  Object get id;
}

class StageShot extends StageItem {
  final Shot shot;

  const StageShot(this.shot);

  @override
  Object get id => shot.id;
}

class StageFile extends StageItem {
  final CrossFile file;

  const StageFile(this.file);

  @override
  Object get id => file;
}

/// What a long send says on the picture.
class StageProgress {
  /// 0 to 1; null while there is no number yet (looking for the device, waiting for it to accept)
  final double? sent;

  /// Instead of the number
  final String? text;

  /// The time left, for sends that take a while
  final String? left;

  const StageProgress({this.sent, this.text, this.left});
}

const stageRadius = 30.0;

/// Everything written on a photo sits on this, readable on any picture
const onPhotoFill = Color(0x9E180F0A);

/// A fine line along the edge of a photo, so a white one doesn't run into the page
Color photoEdge(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? const Color(0x30FFFFFF) : const Color(0x1C462814);

/// The corners of a small square photo of [size]
double tileRadius(double size) => size * 0.31;

/// The number of cards of a pile that can be seen
const _pileMax = 3;

/// How the cards of a pile lie, the front one first
const _lies = [
  (at: Offset(0, 14), turn: 0.0, scale: 1.0),
  (at: Offset(20, -14), turn: 6.5, scale: 0.95),
  (at: Offset(-22, -20), turn: -7.0, scale: 0.92),
];

/// The size of a card inside [box]. A photo that is about as tall as the box fills it (a little of its edges is cut off); others keep
/// their own shape.
Size stageCardSize(StageItem item, {required Size box, required bool pile}) {
  switch (item) {
    case StageFile(:final file):
      final width = math.min(box.width * 0.85, 330.0);
      return Size(width, math.min(width * (file.fileType == FileType.text && file.bytes != null ? 0.58 : 0.64), box.height * 0.8));
    case StageShot(:final shot):
      if (pile) return Size(box.width * 0.85, box.height * 0.81);
      final own = box.width / box.height;
      final ratio = shot.isLong ? Shot.longRatio : shot.ratio;
      if (ratio > own * 0.86 && ratio < own * 1.2) return box;
      return ratio > own
          ? Size(box.width, math.max(box.width / ratio, math.min(140, box.height)))
          : Size(math.max(box.height * ratio, math.min(150, box.width)), box.height);
  }
}

/// How far the flight of the pictures goes for taking them off the stage; from there to 1 they are on their way.
const stageLifted = 0.2;

const _liftCurve = Cubic(0.3, 0, 0.3, 1);
const _flyCurve = Cubic(0.6, 0, 0.3, 1);
const _settle = Cubic(0.16, 1, 0.3, 1);

/// The picked photos, large: one alone, or up to three on a pile. They can be touched: sideways leads to the next photo (or leafs
/// through the pile), pushing up sends. Lights up from below while a long send runs ([progress]).
class PhotoStage extends StatefulWidget {
  /// In the order they were picked: the last one lies in front
  final List<StageItem> items;

  /// The photos that lie beside each other, newest first
  final List<Shot> row;

  /// Another number once the pictures have flown off: what is on the stage then comes in anew
  final int round;

  /// 0: they lie on the stage, [stageLifted]: taken off it, 1: arrived at [way] (counted from the middle of the stage)
  final Animation<double> flight;
  final Offset way;

  /// They are being sent: they stay up where the finger let go of them
  final bool held;
  final StageProgress? progress;

  /// This photo instead of the one in front; null: stays where it is
  final ValueChanged<Shot>? onShow;

  /// The photo in front of a pile goes to the back
  final VoidCallback? onTurn;

  /// Pushed up; whether they are being sent now
  final bool Function()? onPush;

  /// Follows how far they are pushed up; from 1 on, letting go sends them
  final ValueNotifier<double>? push;

  /// Where a photo lies among the small ones (on the screen)
  final Rect? Function(Shot shot)? tileOf;

  const PhotoStage({
    required this.items,
    this.row = const [],
    this.round = 0,
    this.flight = kAlwaysDismissedAnimation,
    this.way = Offset.zero,
    this.held = false,
    this.progress,
    this.onShow,
    this.onTurn,
    this.onPush,
    this.push,
    this.tileOf,
    super.key,
  });

  @override
  State<PhotoStage> createState() => _PhotoStageState();
}

typedef _PoseOf = _Pose Function(Size box);

/// Where a card is, and how it looks there.
class _Pose {
  /// Its middle, from the middle of the stage
  final Offset at;
  final Size size;
  final double scale;
  final double turn;
  final double radius;

  /// How strong the light under it is
  final double light;
  final double opacity;

  const _Pose({
    required this.at,
    required this.size,
    this.scale = 1,
    this.turn = 0,
    this.radius = stageRadius,
    this.light = 1,
    this.opacity = 1,
  });

  _Pose copyWith({Offset? at, double? scale, double? turn, double? light, double? opacity}) => _Pose(
    at: at ?? this.at,
    size: size,
    scale: scale ?? this.scale,
    turn: turn ?? this.turn,
    radius: radius,
    light: light ?? this.light,
    opacity: opacity ?? this.opacity,
  );

  static _Pose lerp(_Pose a, _Pose b, double t) => _Pose(
    at: Offset.lerp(a.at, b.at, t)!,
    size: Size.lerp(a.size, b.size, t)!,
    scale: ui.lerpDouble(a.scale, b.scale, t)!,
    turn: ui.lerpDouble(a.turn, b.turn, t)!,
    radius: ui.lerpDouble(a.radius, b.radius, t)!,
    light: ui.lerpDouble(a.light, b.light, t)!.clamp(0.0, 1.0),
    opacity: ui.lerpDouble(a.opacity, b.opacity, t)!.clamp(0.0, 1.0),
  );
}

/// A card on the stage, and the way it is taking.
class _Place {
  StageItem item;
  final AnimationController move;

  /// 0 lies in front
  int depth;

  /// In pages from the middle, while the row moves along: newer photos lie to the left, older ones to the right
  int side = 0;

  /// Where the way began
  _PoseOf? from;

  /// A point on it, at [_viaAt]
  _PoseOf? via;

  /// Where it ends, if not at its place on the stage: there it is gone
  _PoseOf? exit;

  /// Picked, but the pile has no room for it: goes under the others
  bool under = false;

  _Place(this.item, {required this.move, this.depth = 0});
}

class _PhotoStageState extends State<PhotoStage> with TickerProviderStateMixin {
  static const _viaAt = 0.4;

  /// Settles in about a third of a second, almost without swinging over
  static const _spring = SpringDescription(mass: 1, stiffness: 420, damping: 38);

  /// From here on, a thrown card goes on by itself (per second)
  static const _throw = 350.0;

  /// Pushed up this far, letting go sends
  static const _enough = 90.0;

  /// Thrown up, that much of it is enough; less may have been meant for something else
  static const _enoughThrown = 0.6;

  final _places = <_Place>[];
  Size? _box;

  // What was arranged last
  bool _begun = false;
  bool _pile = false;
  List<Object> _seen = const [];
  Set<Object> _picked = const {};

  /// The finger moves the row, or the front card of a pile
  late final _slide = AnimationController.unbounded(vsync: this);

  /// The finger pushes the cards up (or pulls them down a little)
  late final _pull = AnimationController.unbounded(vsync: this)..addListener(_tell);

  /// Where the finger would have the card; at the end of the row it lags behind
  double _reach = 0;

  /// Where the card was when the finger caught it: maybe still on its way in
  double _caught = 0;
  bool _dragging = false;

  /// More than one finger is neither a swipe nor a push (somebody wants to see it larger): nothing is moved or sent until all are gone
  int _fingers = 0;
  bool _several = false;

  /// The speed the finger let go with, for the arrangement that follows
  double _speed = 0;
  bool _turning = false;

  bool get _free => widget.progress == null && !widget.held;

  /// Nobody would see a movement
  bool get _still => MediaQuery.disableAnimationsOf(context) || !(ModalRoute.of(context)?.isCurrent ?? true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    _arrange(anew: true);
  }

  @override
  void didUpdateWidget(PhotoStage old) {
    super.didUpdateWidget(old);
    final anew = old.round != widget.round;
    if (anew) {
      _pull.value = 0;
    } else if (old.held && !widget.held) {
      _backTo0(_pull);
    }
    if (_dragging && !_free) {
      // Something else happens to them now
      _dragging = false;
      if (!widget.held) _backTo0(_pull);
      if (!anew) _backTo0(_slide);
    }
    _arrange(anew: anew);
  }

  @override
  void dispose() {
    for (final place in _places) {
      place.move.dispose();
    }
    _slide.dispose();
    _pull.dispose();
    super.dispose();
  }

  void _tell() {
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      widget.push?.value = _pushed;
      return;
    }
    // Whoever listens is being built right now
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.push?.value = _pushed;
    });
  }

  // ───── Who lies where ─────

  void _arrange({bool anew = false}) {
    final pile = widget.items.length > 1;
    final seen = widget.items.reversed.take(_pileMax).toList();
    final ids = [for (final item in seen) item.id];
    final wasPicked = _picked;
    _picked = {for (final item in widget.items) item.id};
    // The same photo, but it may have been cropped meanwhile
    for (final p in _places) {
      p.item = seen.firstWhereOrNull((item) => item.id == p.item.id) ?? p.item;
    }
    if (!anew && pile == _pile && const ListEquality<Object>().equals(ids, _seen)) return;
    final box = _box;
    // While it still holds what they lay like until now
    final now = {
      if (box != null)
        for (final p in _places) p: _poseOf(p, box),
    };
    final wasPile = _pile;
    final turned = _turning;
    _pile = pile;
    _seen = ids;
    _turning = false;
    if (_dragging) {
      // Something else lies under the finger now
      _dragging = false;
      _backTo0(_pull);
    }

    final still = _still;
    if (anew || still || box == null || _places.isEmpty) {
      for (final place in _places) {
        place.move.dispose();
      }
      _places.clear();
      _slide.value = 0;
      for (final (depth, item) in seen.indexed) {
        final place = _add(item, depth: depth);
        if (!still) _move(place, from: (box) => _faint(_rest(place, box)));
      }
      return;
    }

    if (!pile && !wasPile && seen.isNotEmpty) {
      final front = _places.firstWhereOrNull((p) => p.side == 0 && p.exit == null);
      if (front != null) {
        _slideTo(seen.single, front, box);
        return;
      }
    }

    // Everything sets out from where it is now
    _slide.value = 0;
    for (final p in [..._places]) {
      final start = now[p]!;
      final depth = ids.indexOf(p.item.id);
      final wasFront = p.depth == 0;
      p
        ..exit = null
        ..under = false;
      if (depth >= 0) {
        p
          ..side = 0
          ..depth = depth;
        _move(p, from: (_) => start, via: turned && wasFront && depth > 0 ? (box) => _beside(start, box) : null);
      } else if (_picked.contains(p.item.id)) {
        p
          ..under = true
          ..exit = (box) => _hidden(p.item, box);
        _move(p, from: (_) => start, via: turned && wasFront ? (box) => _beside(start, box) : null);
      } else if (p.side != 0) {
        // It was only passing by
        _remove(p);
      } else {
        // Back to the small ones
        final tile = _tileOf(p.item);
        p.exit = tile == null ? (_) => _faint(start) : (_) => tile;
        _move(p, from: (_) => start, ms: 340);
      }
    }
    for (final (depth, item) in seen.indexed) {
      if (_places.any((p) => p.item.id == item.id)) continue;
      final place = _add(item, depth: depth);
      final tile = _tileOf(item);
      _move(
        place,
        from: wasPicked.contains(item.id)
            ? (box) => _hidden(item, box)
            : tile == null
            ? (box) => _faint(_rest(place, box))
            : (_) => tile,
      );
    }
  }

  /// One photo instead of another: the whole row moves along, as if the finger had pushed it
  void _slideTo(StageItem item, _Place front, Size box) {
    var place = _places.firstWhereOrNull((p) => p.item.id == item.id && p.exit == null);
    if (place == null) {
      final sides = _places.map((p) => p.side);
      place = _add(item)..side = _isOlder(item, than: front.item) ? sides.max + 1 : sides.min - 1;
    }
    final by = place.side;
    for (final p in _places) {
      p.side -= by;
    }
    // Nothing jumps: what was one page away still is
    _slide.value += by * _pageOf(box);
    final speed = _speed;
    _speed = 0;
    _backTo0(_slide, speed);
  }

  _Place _add(StageItem item, {int depth = 0}) {
    final place = _Place(
      item,
      depth: depth,
      move: AnimationController(vsync: this, value: 1),
    );
    _places.add(place);
    return place;
  }

  void _remove(_Place place) {
    _places.remove(place);
    place.move.dispose();
  }

  void _move(_Place place, {required _PoseOf from, _PoseOf? via, int ms = 420}) {
    place
      ..from = from
      ..via = via;
    place.move.duration = Duration(milliseconds: via == null ? ms : 620);
    if (via != null) {
      // Past that point it lies under the others
      void passed() {
        if (place.move.value < _viaAt) return;
        place.move.removeListener(passed);
        if (mounted) setState(() {});
      }

      place.move.addListener(passed);
    }
    unawaited(
      place.move.forward(from: 0).then((_) {
        if (!mounted || !_places.contains(place)) return;
        place
          ..from = null
          ..via = null;
        if (place.exit != null) setState(() => _remove(place));
        _prepare();
      }),
    );
  }

  void _backTo0(AnimationController controller, [double speed = 0]) {
    const near = Tolerance(distance: 0.4, velocity: 8);
    final moving = controller.animateWith(SpringSimulation(_spring, controller.value, 0, speed, snapToEnd: true, tolerance: near));
    if (controller == _slide) unawaited(moving.then((_) => _rested()));
  }

  void _rested() {
    if (!mounted || _dragging) return;
    // The neighbors are out of sight now
    final beside = _places.where((p) => p.side != 0).toList();
    if (beside.isNotEmpty) setState(() => beside.forEach(_remove));
    _prepare();
  }

  /// Older photos lie to the right; what is written or picked comes from there too
  bool _isOlder(StageItem item, {required StageItem than}) {
    if (item is! StageShot) return true;
    if (than is! StageShot) return false;
    final a = widget.row.indexOf(item.shot);
    final b = widget.row.indexOf(than.shot);
    return a < 0 || b < 0 ? item.shot.time.isBefore(than.shot.time) : a > b;
  }

  /// The photo beside the only one on the stage: the newer one (-1) or the older one (1)
  Shot? _beyond(int by) {
    final front = widget.items.singleOrNull;
    if (front is! StageShot) return null;
    final at = widget.row.indexOf(front.shot);
    final to = at + by;
    return at < 0 || to < 0 || to >= widget.row.length ? null : widget.row[to];
  }

  /// Loads the photos to both sides, so they are sharp as soon as they come into view
  void _prepare() {
    final box = _box;
    if (!mounted || box == null || widget.onShow == null) return;
    for (final by in const [1, -1]) {
      final shot = _beyond(by);
      if (shot == null) continue;
      final size = stageCardSize(StageShot(shot), box: box, pile: false);
      unawaited(precacheImage(ShotPicture.sharp(context, shot, size), context, onError: (_, _) {}));
    }
  }

  // ───── Where that is ─────

  double _pageOf(Size box) => box.width + 40;

  /// Its place on the stage
  _Pose _rest(_Place p, Size box) {
    final size = stageCardSize(p.item, box: box, pile: _pile);
    if (!_pile) return _Pose(at: Offset.zero, size: size);
    final lies = _lies[p.depth.clamp(0, _lies.length - 1)];
    return _Pose(at: lies.at, size: size, scale: lies.scale, turn: lies.turn * math.pi / 180, light: p.depth == 0 ? 1 : 0);
  }

  _Pose _faint(_Pose pose) => pose.copyWith(scale: pose.scale * 0.95, light: 0, opacity: 0);

  /// Behind the last card of the pile
  _Pose _hidden(StageItem item, Size box) {
    final size = stageCardSize(item, box: box, pile: true);
    final lies = _lies.last;
    return _Pose(at: lies.at, size: size, scale: lies.scale * 0.96, turn: lies.turn * math.pi / 180, light: 0);
  }

  /// So far to the side that it doesn't cover the pile any more
  _Pose _beside(_Pose pose, Size box) {
    final to = (pose.at.dx < 0 ? -1.0 : 1.0) * math.max(pose.at.dx.abs(), box.width * 0.94);
    return pose.copyWith(at: Offset(to, pose.at.dy + 4), scale: 0.95, turn: to.sign * 0.14, light: 0);
  }

  /// Among the small ones
  _Pose? _tileOf(StageItem item) {
    if (item is! StageShot) return null;
    final rect = widget.tileOf?.call(item.shot);
    final box = context.findRenderObject();
    if (rect == null || box is! RenderBox || !box.hasSize) return null;
    return _Pose(
      at: box.globalToLocal(rect.center) - box.size.center(Offset.zero),
      size: rect.size,
      radius: tileRadius(rect.width),
      light: 0,
    );
  }

  _Pose _poseOf(_Place p, Size box) {
    final to = p.exit?.call(box) ?? _rest(p, box);
    final from = p.from?.call(box);
    final via = p.via?.call(box);
    final v = p.move.value;
    final pose = from == null
        ? to
        : via == null
        ? _Pose.lerp(from, to, _settle.transform(v))
        : v < _viaAt
        ? _Pose.lerp(from, via, Curves.easeOutCubic.transform(v / _viaAt))
        : _Pose.lerp(via, to, _settle.transform((v - _viaAt) / (1 - _viaAt)));
    if (p.exit != null) return pose;
    final slide = _slide.value;
    if (_pile) {
      if (p.depth != 0 || slide == 0) return pose;
      // It turns a little in the hand
      return pose.copyWith(at: pose.at + Offset(slide, slide.abs() * 0.05), turn: pose.turn + slide / box.width * 0.16);
    }
    final page = _pageOf(box);
    final x = p.side * page + slide;
    if (x == 0) return pose;
    final off = math.min(1.0, x.abs() / page);
    return pose.copyWith(at: pose.at + Offset(x, 0), scale: pose.scale * (1 - 0.06 * off), light: pose.light * (1 - 0.6 * off));
  }

  /// The smaller, the further in front
  double _layerOf(_Place p) {
    if (p.via != null && p.move.value < _viaAt) return -1;
    if (p.under) return _pileMax.toDouble();
    return p.exit == null ? p.depth.toDouble() : p.depth - 0.5;
  }

  // ───── The finger ─────

  void _fingerDown(PointerDownEvent _) {
    _fingers++;
    if (_fingers < 2) return;
    _several = true;
    if (!_dragging) return;
    _dragging = false;
    _backTo0(_pull);
    _backTo0(_slide);
  }

  void _fingerUp(PointerEvent _) {
    _fingers = math.max(0, _fingers - 1);
    if (_fingers == 0) _several = false;
  }

  void _slideStart(DragStartDetails _) {
    if (_several) return;
    _dragging = true;
    _slide.stop();
    _speed = 0;
    _reach = _caught = _slide.value;
    if (_pile) return;
    // The neighbors, beyond what may still be on its way out
    for (final by in const [-1, 1]) {
      final shot = _beyond(by);
      if (shot == null || _places.any((p) => p.item.id == shot.id && p.exit == null)) continue;
      final sides = _places.map((p) => p.side);
      _add(StageShot(shot)).side = by < 0 ? sides.min - 1 : sides.max + 1;
    }
    setState(() {});
  }

  void _slideBy(DragUpdateDetails details) {
    final box = _box;
    if (!_dragging || box == null) return;
    _reach += details.primaryDelta ?? 0;
    final end = !_pile && _beyond(_reach > 0 ? -1 : 1) == null;
    _slide.value = end ? _stretched(_reach, _pageOf(box)) : _reach;
  }

  void _slideEnd(DragEndDetails details) {
    final box = _box;
    if (!_dragging || box == null) return;
    _dragging = false;
    final speed = details.primaryVelocity ?? 0;
    final at = _slide.value;
    // What counts is where the finger went: with one swipe after the other, the card is still on its way in
    final thrown = speed.abs() > _throw;
    final to = thrown ? speed.sign : at.sign;
    final on = (_reach - _caught).sign == to && (thrown || at.abs() > box.width * 0.3);
    if (on && _pile) {
      unawaited(HapticFeedback.selectionClick());
      _turning = true;
      // Unless it is turned over: goes back
      _backTo0(_slide, speed);
      widget.onTurn?.call();
      return;
    }
    final beyond = _pile || to == 0 ? null : _beyond(to > 0 ? -1 : 1);
    // At the end of the row the card has moved less than the finger
    _backTo0(_slide, _pile || beyond != null ? speed : speed * 0.3);
    final next = on ? beyond : null;
    if (next == null) return;
    unawaited(HapticFeedback.selectionClick());
    _speed = speed;
    widget.onShow?.call(next);
  }

  void _pullStart(DragStartDetails _) {
    if (_several) return;
    _dragging = true;
    _pull.stop();
    _reach = _pull.value;
  }

  void _pullBy(DragUpdateDetails details) {
    if (!_dragging) return;
    final before = _pushed;
    _reach += details.primaryDelta ?? 0;
    _pull.value = _reach > 0
        ? _stretched(_reach, 160)
        : _reach > -1.4 * _enough
        ? _reach
        : -1.4 * _enough + (_reach + 1.4 * _enough) * 0.45;
    // Felt, not only seen: from here on it would go
    if (before < 1 && _pushed >= 1) unawaited(HapticFeedback.lightImpact());
  }

  void _pullEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final speed = details.primaryVelocity ?? 0;
    final go = speed < _throw && (_pushed >= 1 || (speed < -900 && _pushed >= _enoughThrown));
    if (go && (widget.onPush?.call() ?? false)) {
      // It stays up there and flies on from there
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.held && !_dragging && !_pull.isAnimating) _backTo0(_pull);
      });
      return;
    }
    _backTo0(_pull, go ? 0 : speed);
  }

  double get _pushed => (-_pull.value / _enough).clamp(0.0, 1.0);

  /// A tap: it moves a little, the way it can be pushed
  void _hop() {
    if (!_still) _backTo0(_pull, -900);
  }

  /// Gives way less and less
  static double _stretched(double by, double size) => by.sign * (1 - 1 / (by.abs() * 0.55 / size + 1)) * size;

  // ───── What it looks like ─────

  /// All of it: pushed up, taken off the stage, on its way
  Widget _onItsWay(Widget child) {
    final v = widget.flight.value;
    final lift = _liftCurve.transform((v / stageLifted).clamp(0.0, 1.0));
    final fly = _flyCurve.transform(((v - stageLifted) / (1 - stageLifted)).clamp(0.0, 1.0));
    final way = Offset.lerp(Offset(0, _pull.value + 10 * lift * (1 - _pushed)), widget.way, fly)!;
    final scale = (1 - 0.07 * math.max(lift, _pushed)) * (1 - fly) + 0.07 * fly;
    // Its end is small enough to be hidden behind what it flies to
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(way.dx, way.dy, 0, 1)
        ..rotateZ(-7 * math.pi / 180 * fly)
        ..scaleByDouble(scale, scale, 1, 1),
      child: child,
    );
  }

  /// The colors of the photo, shining out from under it
  Widget _glow(_Place p, Size box, {required bool dark}) {
    final item = p.item;
    return PhotoLightBuilder(
      key: ValueKey((item.id, 'glow')),
      shot: item is StageShot ? item.shot : null,
      halo: true,
      builder: (context, light) => AnimatedBuilder(
        animation: Listenable.merge([p.move, _slide, widget.flight]),
        builder: (context, _) {
          final pose = _poseOf(p, box);
          final size = pose.size * 0.93 * (1 + 2 * PhotoLight.haloMargin);
          // The light stays behind when the photo leaves
          final part = pose.light * pose.opacity * (1 - const Interval(stageLifted, 0.6).transform(widget.flight.value));
          return Positioned.fromRect(
            rect: Rect.fromCenter(center: box.center(Offset.zero), width: size.width, height: size.height),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(pose.at.dx, pose.at.dy + 24, 0, 1)
                ..scaleByDouble(pose.scale, pose.scale, 1, 1),
              child: SoftPicture(image: light, strength: (dark ? 0.55 : 0.62) * part),
            ),
          );
        },
      ),
    );
  }

  Widget _card(_Place p, Size box) {
    final item = p.item;
    return AnimatedBuilder(
      key: ValueKey(item.id),
      animation: Listenable.merge([p.move, _slide]),
      // The picture is loaded for the card's largest size, so it doesn't load again when a pile forms
      child: switch (item) {
        StageShot(:final shot) => _ShotFace(
          shot: shot,
          pictureSize: stageCardSize(item, box: box, pile: false),
          progress: widget.progress,
          front: p.depth == 0 && p.exit == null,
        ),
        StageFile(:final file) => _FileFace(file: file, progress: widget.progress),
      },
      builder: (context, child) {
        final pose = _poseOf(p, box);
        return Positioned.fromRect(
          rect: Rect.fromCenter(center: box.center(Offset.zero), width: pose.size.width, height: pose.size.height),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(pose.at.dx, pose.at.dy, 0, 1)
              ..rotateZ(pose.turn)
              ..scaleByDouble(pose.scale, pose.scale, 1, 1),
            child: Opacity(
              opacity: pose.opacity,
              child: RepaintBoundary(
                child: _Frame(radius: pose.radius, child: child!),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final front = widget.items.lastOrNull;
    final slides = _free && (_pile ? widget.onTurn != null : widget.onShow != null) && front is StageShot;
    final pushes = _free && widget.onPush != null && front != null;
    final older = slides ? _beyond(1) : null;
    final newer = slides ? _beyond(-1) : null;
    // From the back to the front
    final order = [..._places]..sort((a, b) => _layerOf(b).compareTo(_layerOf(a)));
    // The button says how many there are
    return Semantics(
      container: true,
      image: front is StageShot,
      label: front is StageShot ? front.shot.name : null,
      onScrollLeft: older == null ? null : () => widget.onShow!(older),
      onScrollRight: newer == null ? null : () => widget.onShow!(newer),
      child: Listener(
        onPointerDown: _fingerDown,
        onPointerUp: _fingerUp,
        onPointerCancel: _fingerUp,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragStart: slides ? _slideStart : null,
          onHorizontalDragUpdate: slides ? _slideBy : null,
          onHorizontalDragEnd: slides ? _slideEnd : null,
          onTap: pushes ? _hop : null,
          onVerticalDragStart: pushes ? _pullStart : null,
          onVerticalDragUpdate: pushes ? _pullBy : null,
          onVerticalDragEnd: pushes ? _pullEnd : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final box = _box = constraints.biggest;
              return AnimatedBuilder(
                animation: Listenable.merge([widget.flight, _pull]),
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    for (final place in order) _glow(place, box, dark: dark),
                    for (final place in order) _card(place, box),
                  ],
                ),
                builder: (context, child) => _onItsWay(child!),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The card itself: round corners, a shadow, and a fine line along the edge.
class _Frame extends StatelessWidget {
  final double radius;
  final Widget child;

  const _Frame({required this.radius, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(color: dark ? const Color(0x8C000000) : const Color(0x4D7A3A14), blurRadius: 44, spreadRadius: -26, offset: const Offset(0, 26)),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: corners,
          border: Border.all(color: photoEdge(context)),
        ),
        child: ClipRRect(borderRadius: corners, child: child),
      ),
    );
  }
}

/// A photo: the small picture at once (the strip has it already), the sharp one over it as soon as it is decoded.
class ShotPicture extends StatelessWidget {
  final Shot shot;
  final Size size;

  const ShotPicture({required this.shot, required this.size, super.key});

  /// The sharp one for a card of [size]
  static ImageProvider sharp(BuildContext context, Shot shot, Size size) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return shot.picture(Size((size.width * ratio).ceilToDouble(), (size.height * ratio).ceilToDouble()));
  }

  @override
  Widget build(BuildContext context) {
    // Of a screenshot the beginning says more than the middle, where a line of text would be cut in two at the edge
    final alignment = shot.ratio < 0.55 ? Alignment.topCenter : Alignment.center;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: context.sm.tonal),
        Image(
          image: shot.small,
          fit: BoxFit.cover,
          alignment: alignment,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _NoPicture(video: shot.isVideo),
        ),
        Image(
          image: sharp(context, shot, size),
          fit: BoxFit.cover,
          alignment: alignment,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, sync) =>
              sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 220), child: child),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// A picture the system can't show
class _NoPicture extends StatelessWidget {
  final bool video;

  const _NoPicture({required this.video});

  @override
  Widget build(BuildContext context) {
    final colors = smKindColors(dark: Theme.of(context).brightness == Brightness.dark, kind: video ? 'video' : 'image');
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [colors.top, colors.bottom]),
      ),
      child: Center(
        child: Icon(video ? LucideIcons.play : LucideIcons.image, color: colors.icon, size: 26),
      ),
    );
  }
}

class _ShotFace extends StatelessWidget {
  final Shot shot;
  final Size pictureSize;
  final StageProgress? progress;
  final bool front;

  const _ShotFace({required this.shot, required this.pictureSize, required this.progress, required this.front});

  /// Three quarters of the color gone and much darker: what hasn't been sent yet
  static const _unsent = ColorFilter.matrix([
    0.1719, 0.2253, 0.0227, 0, 0, //
    0.0670, 0.3303, 0.0227, 0, 0,
    0.0670, 0.2253, 0.1277, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    final picture = ShotPicture(shot: shot, size: pictureSize);
    return Stack(
      fit: StackFit.expand,
      children: [
        picture,
        _Fading(
          shown: progress != null,
          builder: (context) => _Unlit(
            sent: progress?.sent ?? 0,
            child: ColorFiltered(colorFilter: _unsent, child: picture),
          ),
        ),
        if (front)
          _Fading(
            shown: progress != null,
            builder: (context) => _ProgressText(progress: progress!),
          ),
        if (ShotPill.of(shot) case final pill?)
          Align(
            alignment: Alignment.bottomLeft,
            // Where the number is, too: gone before that is there, and back when it is gone
            child: AnimatedOpacity(
              opacity: progress == null ? 1 : 0,
              duration: Duration(milliseconds: progress == null ? 420 : 90),
              curve: progress == null ? const Interval(0.65, 1) : Curves.linear,
              child: Padding(padding: const EdgeInsets.all(16), child: pill),
            ),
          ),
      ],
    );
  }
}

/// Shows [builder] while [shown], fading in and out; builds nothing once it is out. Keeps what it showed last while fading out.
class _Fading extends StatefulWidget {
  final bool shown;
  final WidgetBuilder builder;

  const _Fading({required this.shown, required this.builder});

  @override
  State<_Fading> createState() => _FadingState();
}

class _FadingState extends State<_Fading> {
  late var _there = widget.shown;
  Widget? _last;

  @override
  void didUpdateWidget(_Fading old) {
    super.didUpdateWidget(old);
    if (widget.shown) _there = true;
  }

  @override
  Widget build(BuildContext context) {
    if (!_there) return const SizedBox.shrink();
    if (widget.shown) _last = widget.builder(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.shown ? 1 : 0),
      duration: Duration(milliseconds: widget.shown ? 260 : 320),
      onEnd: () {
        if (mounted && !widget.shown) setState(() => _there = false);
      },
      child: _last,
      builder: (context, v, child) => Opacity(opacity: v, child: child),
    );
  }
}

/// Covers the part from the top down to where the light has risen to.
class _Unlit extends StatelessWidget {
  final double sent;
  final Widget child;

  const _Unlit({required this.sent, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: sent.clamp(0.0, 1.0)),
      // The numbers arrive about twice a second: gliding between them keeps the light rising all the time
      duration: Duration(milliseconds: sent >= 1 ? 200 : 600),
      child: child,
      builder: (context, v, child) => ClipRect(clipper: _Above(1 - v), child: child),
    );
  }
}

class _Above extends CustomClipper<Rect> {
  final double part;

  const _Above(this.part);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, size.height * part);

  @override
  bool shouldReclip(_Above old) => old.part != part;
}

class _ProgressText extends StatelessWidget {
  final StageProgress progress;

  const _ProgressText({required this.progress});

  @override
  Widget build(BuildContext context) {
    final sent = progress.sent;
    final left = progress.left;
    return DecoratedBox(
      // Under the number, or a white photo that is lit already would swallow it
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xB80E0906), Color(0x800E0906), Color(0x000E0906)],
          stops: [0, 0.22, 0.52],
        ),
      ),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: sent == null
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      progress.text ?? '',
                      style: ShareMeText.title.copyWith(color: Colors.white, fontSize: 21, height: 1.4),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: sent.clamp(0.0, 1.0)),
                        duration: Duration(milliseconds: sent >= 1 ? 200 : 600),
                        builder: (context, v, _) => Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '${(v * 100).floor()}'),
                              const TextSpan(
                                text: ' %',
                                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: 0),
                              ),
                            ],
                          ),
                          style: ShareMeText.dataLg.copyWith(
                            color: Colors.white,
                            fontSize: 66,
                            height: 1.08,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.5,
                          ),
                        ),
                      ),
                      _TimeLeft(left: left),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The time left under the number. When it comes, the number moves up for it once. When there is no more to say (the last seconds), only
/// the words fade: the number doesn't fall down for that.
class _TimeLeft extends StatefulWidget {
  final String? left;

  const _TimeLeft({required this.left});

  @override
  State<_TimeLeft> createState() => _TimeLeftState();
}

class _TimeLeftState extends State<_TimeLeft> {
  late String? _said = widget.left;

  @override
  void didUpdateWidget(_TimeLeft old) {
    super.didUpdateWidget(old);
    _said = widget.left ?? _said;
  }

  @override
  Widget build(BuildContext context) {
    final said = _said;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: said == null ? 0 : 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: widget.left == null ? 0 : 1,
        duration: const Duration(milliseconds: 220),
        child: Text(
          said ?? '',
          style: ShareMeText.data.copyWith(color: const Color(0xDBFFFFFF), fontSize: 15, height: 1.4),
        ),
      ),
      builder: (context, v, child) => Align(alignment: Alignment.topLeft, widthFactor: 1, heightFactor: v, child: child),
    );
  }
}

/// What the picture itself doesn't say: "▶ 0:42" on a video, and that a very long screenshot goes on below
class ShotPill extends StatelessWidget {
  final bool video;
  final String text;

  const ShotPill._({required this.video, required this.text});

  /// Null for most photos
  static ShotPill? of(Shot shot) => shot.isVideo
      ? ShotPill._(video: true, text: _format(shot.length))
      : shot.isLong
      ? ShotPill._(video: false, text: t.shareme.photos.long)
      : null;

  static String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}' : '${d.inMinutes}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(video ? 10 : 13, 5, 13, 5),
      decoration: BoxDecoration(
        // On a screenshot it covers words, which must not shine through
        color: video ? onPhotoFill : onPhotoFill.withAlpha(0xD0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x2EFFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (video) const Icon(Icons.play_arrow_rounded, size: 18, color: Colors.white),
          if (video) const SizedBox(width: 4),
          Text(
            text,
            style: ShareMeText.data.copyWith(color: Colors.white, fontSize: 15, height: 1.3),
          ),
        ],
      ),
    );
  }
}

/// A file or a text on its way, as a sheet of paper.
class _FileFace extends StatelessWidget {
  final CrossFile file;
  final StageProgress? progress;

  const _FileFace({required this.file, required this.progress});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final file = this.file;
    final bytes = file.bytes;
    final progress = this.progress;
    final sent = progress?.sent;
    if (file.fileType == FileType.text && bytes != null) {
      return ColoredBox(
        color: c.sheet,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Text(
            messageLabelOf(bytes),
            style: ShareMeText.body.copyWith(color: c.ink, fontSize: 20, height: 1.45),
            maxLines: 5,
            overflow: TextOverflow.fade,
          ),
        ),
      );
    }
    final path = file.path;
    return ColoredBox(
      color: c.sheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FileThumb(
              frame: FilmFrame(fileName: file.name, fileType: file.fileType, path: path, assetId: file.asset?.id, bytes: null),
              size: 60,
              radius: 17,
            ),
            const Spacer(),
            Text(
              file.name,
              style: ShareMeText.title.copyWith(color: c.ink, fontSize: 17.5, height: 1.35),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 5),
            if (progress == null)
              Text(formatSize(file.size), style: ShareMeText.data.copyWith(color: c.ink2, fontSize: 14, height: 1.4))
            else if (sent == null)
              Text(progress.text ?? '', style: ShareMeText.data.copyWith(color: c.ink2, fontSize: 14, height: 1.4), maxLines: 1)
            else
              Row(
                children: [
                  Expanded(child: SmProgressBar(value: sent, height: 7)),
                  const SizedBox(width: 12),
                  // The bar gives way softly when the time left comes and goes
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      progress.left == null ? '${(sent * 100).floor()}%' : '${(sent * 100).floor()}% · ${progress.left}',
                      style: ShareMeText.data.copyWith(color: c.ink, fontSize: 14, height: 1.4),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
