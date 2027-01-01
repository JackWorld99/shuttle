import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival_views.dart' show ArrivalTide;
import 'package:localsend_app/widget/shareme/cut_text.dart';
import 'package:localsend_app/widget/shareme/file_badge.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/file_picture.dart';
import 'package:localsend_app/widget/shareme/photo/glass.dart';
import 'package:localsend_app/widget/shareme/photo/photo_light.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart' show photoEdge;
import 'package:localsend_app/widget/shareme/send_text_sheet.dart' show looksLikeLink;
import 'package:localsend_app/widget/shareme/wall/wall_shelf.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const wallRadius = 18.0;

/// How high a line is
double _line(TextStyle style, TextScaler scaler) => scaler.scale(style.fontSize!) * style.height!;

/// What can be done with something on the wall.
class WallActions {
  final void Function(WallItem item) onOpen;

  /// Returns whether it is on the clipboard now
  final Future<bool> Function(WallItem item) onCopy;
  final void Function(WallItem item) onFolder;

  /// Right click, at this place in the window
  final void Function(WallItem item, Offset at) onMenu;

  const WallActions({required this.onOpen, required this.onCopy, required this.onFolder, required this.onMenu});
}

/// One thing on the wall: a click opens it. What else can be done shows up under the mouse, and in the menu of a right click.
class WallTile extends StatefulWidget {
  final WallItem item;
  final WallActions actions;

  /// It has just arrived and was copied
  final bool copied;

  const WallTile({required this.item, required this.actions, this.copied = false, super.key});

  @override
  State<WallTile> createState() => _WallTileState();
}

class _WallTileState extends State<WallTile> {
  bool _over = false;
  bool _focused = false;

  /// "Copied" after a click on "Copy"
  bool _done = false;
  Timer? _doneEnds;

  WallItem get _item => widget.item;

  @override
  void dispose() {
    _doneEnds?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    if (!await widget.actions.onCopy(_item) || !mounted) return;
    setState(() => _done = true);
    _doneEnds?.cancel();
    _doneEnds = Timer(const Duration(milliseconds: 1600), () => setState(() => _done = false));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final e = _item.entry;
    final tools = _Tools(
      visible: _over || _focused,
      copied: widget.copied || _done,
      onCopy: () => unawaited(_copy()),
      onFolder: () => widget.actions.onFolder(_item),
      onLink: () => widget.actions.onOpen(_item),
    );
    return Semantics(
      container: true,
      button: true,
      label: e.fileName,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (over) => setState(() => _over = over),
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.actions.onOpen(_item)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.actions.onOpen(_item),
          onSecondaryTapUp: (d) => widget.actions.onMenu(_item, d.globalPosition),
          onLongPressStart: (d) => widget.actions.onMenu(_item, d.globalPosition),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(wallRadius),
              border: _focused ? Border.all(color: c.accent, width: 2.5) : null,
            ),
            child: switch (_item.kind) {
              WallKind.picture => _Picture(item: _item, tools: tools),
              WallKind.text => _Words(text: e.fileName.trim(), long: _item.thing.slots > 1, tools: tools),
              WallKind.file => _File(name: e.fileName, size: e.fileSize, tools: tools),
            },
          ),
        ),
      ),
    );
  }
}

/// What a tile offers under the mouse.
class _Tools {
  final bool visible;
  final bool copied;
  final VoidCallback onCopy;
  final VoidCallback onFolder;
  final VoidCallback onLink;

  const _Tools({required this.visible, required this.copied, required this.onCopy, required this.onFolder, required this.onLink});
}

// ───── Photos and videos ─────

/// Decoded in steps, so resizing the window doesn't decode everything again for every pixel.
FilePicture wallPicture(WallItem item, Size tile, double pixelRatio) {
  final longer = math.max(tile.width, tile.height) * pixelRatio;
  final step = const [320.0, 480.0, 720.0, 1080.0, 1440.0].firstWhere((s) => s >= longer * 0.95, orElse: () => 1920);
  final e = item.entry;
  return FilePicture(
    e.path!,
    id: e.id,
    video: e.fileType == FileType.video,
    box: item.ratio >= 1 ? Size(step, step / item.ratio) : Size(step * item.ratio, step),
  );
}

class _Picture extends StatelessWidget {
  final WallItem item;
  final _Tools tools;

  const _Picture({required this.item, required this.tools});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(wallRadius),
        border: Border.all(color: photoEdge(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(wallRadius),
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: c.tonal),
              Image(
                image: wallPicture(item, box.biggest, MediaQuery.devicePixelRatioOf(context)),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, sync) =>
                    sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 260), child: child),
                errorBuilder: (context, _, _) => Center(
                  child: Icon(item.entry.fileType == FileType.video ? LucideIcons.film : LucideIcons.image, size: 26, color: c.ink3),
                ),
              ),
              if (item.entry.fileType == FileType.video) Center(child: PlaySign(size: math.min(52, box.maxHeight * 0.3))),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: _Chips(tools: tools, wide: box.maxWidth >= 226),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Copy" and "Folder" in dark glass; "Copied" for a moment.
class _Chips extends StatelessWidget {
  final _Tools tools;

  /// There is room for the words
  final bool wide;

  const _Chips({required this.tools, required this.wide});

  @override
  Widget build(BuildContext context) {
    final shown = tools.visible || tools.copied;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: shown ? 1 : 0),
      duration: Duration(milliseconds: shown ? 160 : 220),
      curve: Curves.easeOut,
      builder: (context, v, _) {
        if (v == 0) return const SizedBox.shrink();
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Chip(
                icon: tools.copied ? LucideIcons.check : LucideIcons.copy,
                label: tools.copied ? t.shareme.arrive.copied : t.shareme.text.copy,
                wide: wide || tools.copied,
                good: tools.copied,
                strength: v,
                onTap: tools.onCopy,
              ),
              if (tools.visible) ...[
                const SizedBox(width: 10),
                _Chip(icon: LucideIcons.folder, label: t.shareme.home.pickFolder, wide: wide, strength: v, onTap: tools.onFolder),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool wide;
  final bool good;
  final double strength;
  final VoidCallback onTap;

  const _Chip({required this.icon, required this.label, required this.wide, required this.strength, required this.onTap, this.good = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: wide ? null : label,
      child: SmPressable(
        scale: 0.95,
        child: Glass(
          radius: 13,
          strength: strength,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              hoverColor: const Color(0x24FFFFFF),
              splashColor: const Color(0x1FFFFFFF),
              highlightColor: Colors.transparent,
              canRequestFocus: false,
              onTap: onTap,
              child: SizedBox(
                height: 38,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 11),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 16, color: good ? const Color(0xFF7FE0AC) : Colors.white),
                      if (wide) ...[
                        const SizedBox(width: 7),
                        Text(
                          label,
                          maxLines: 1,
                          style: ShareMeText.label.copyWith(color: Colors.white, fontSize: 14, height: 1.3),
                        ),
                      ],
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

/// The light a picture on the wall sheds below itself.
class WallGlow extends StatefulWidget {
  final FilePicture picture;

  const WallGlow({required this.picture, super.key});

  @override
  State<WallGlow> createState() => _WallGlowState();
}

class _WallGlowState extends State<WallGlow> {
  /// Made once per picture, however often it is scrolled out and in
  static final _made = <String, ui.Image>{};
  static const _most = 240;

  ui.Image? _halo;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_loaded, onError: (_, _) {});

  bool? _dark;

  String get _key => '${_dark! ? 'dark' : 'light'} ${widget.picture.id ?? widget.picture.path}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark == _dark) return;
    _dark = dark;
    _halo?.dispose();
    _halo = null;
    _load();
  }

  @override
  void didUpdateWidget(WallGlow old) {
    super.didUpdateWidget(old);
    if (old.picture.id == widget.picture.id && old.picture.path == widget.picture.path) return;
    _halo?.dispose();
    _halo = null;
    _load();
  }

  void _load() {
    _stream?.removeListener(_listener);
    _stream = null;
    final made = _made.remove(_key);
    if (made != null) {
      _made[_key] = made;
      _halo = made.clone();
      return;
    }
    _stream = widget.picture.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  void _loaded(ImageInfo info, bool _) {
    final key = _key;
    final dark = _dark!;
    unawaited(() async {
      final ui.Image halo;
      try {
        halo = await PhotoLight.haloOf(info.image, dark: dark);
      } finally {
        info.dispose();
      }
      _made.remove(key)?.dispose();
      _made[key] = halo;
      if (_made.length > _most) _made.remove(_made.keys.first)?.dispose();
      if (!mounted || key != _key) return;
      setState(() {
        _halo?.dispose();
        _halo = halo.clone();
      });
      _stream?.removeListener(_listener);
      _stream = null;
    }());
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _halo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SoftPicture(image: _halo, strength: _dark! ? 0.42 : 0.5),
  );
}

/// Where the light of a picture at [tile] lies: a little lower and narrower, with room for the blur
Rect wallGlowRect(Rect tile) {
  const margin = PhotoLight.haloMargin;
  final light = Rect.fromCenter(center: tile.center.translate(0, 14), width: tile.width * 0.95, height: tile.height * 0.95);
  return Rect.fromCenter(center: light.center, width: light.width * (1 + 2 * margin), height: light.height * (1 + 2 * margin));
}

// ───── Texts and links ─────

class _Words extends StatelessWidget {
  final String text;

  /// More than a few words
  final bool long;
  final _Tools tools;

  const _Words({required this.text, required this.long, required this.tools});

  /// From this height on a long text has its icons below the words. All others have them beside the words, as files do.
  static const _tall = 160.0;

  /// Nobody reads more than this on a tile
  static const _most = 400;

  static const _sizes = [34.0, 28.0, 23.0, 19.0, 17.0, 15.5];

  /// A code or a few words are large, a long text gets smaller until it has some air around it
  static TextStyle _fitting(String text, Size room, double tile, TextStyle style, TextScaler scaler, {required bool low}) {
    final few = text.runes.length <= 12;
    final largest = low ? (few ? 28.0 : 19.0) : math.min(tile / 7, few ? 34.0 : 23.0);
    TextStyle of(double size) => style.copyWith(
      fontSize: size,
      height: size >= 23 ? 1.42 : (low ? 1.46 : 1.58),
      fontWeight: size >= 28 ? FontWeight.w600 : FontWeight.w400,
    );
    for (final size in _sizes) {
      if (size > largest) continue;
      final painter = TextPainter(
        text: TextSpan(text: text, style: of(size)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: room.width);
      final fits = painter.height <= room.height * (size >= 23 ? 0.8 : 1);
      painter.dispose();
      if (fits) return of(size);
    }
    // One whole line in any case
    return of(math.min(_sizes.last, room.height / (scaler.scale(1) * 1.58)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final link = looksLikeLink(text) ? Uri.tryParse(text) : null;
    // Whole characters: half an emoji can't be drawn
    final start = text.characters.take(_most).string;
    final shown = start.length < text.length ? '$start…' : text;
    final scaler = MediaQuery.textScalerOf(context);
    // Measured in the font it is shown in
    final ink = DefaultTextStyle.of(context).style.merge(ShareMeText.body.copyWith(color: c.ink));
    return DecoratedBox(
      decoration: smCardDecoration(c, radius: wallRadius),
      child: LayoutBuilder(
        builder: (context, box) {
          final low = !long || box.maxHeight < _tall;
          final room = low ? Size(box.maxWidth - 18 - 52, box.maxHeight - 20) : Size(box.maxWidth - 44, box.maxHeight - 62);
          int lines(TextStyle style, double height) => (height / _line(style, scaler) + 0.02).floor();
          final Widget words;
          if (link == null) {
            final style = _fitting(shown, room, box.maxHeight, ink, scaler, low: low);
            words = CutText(shown, style: style, lines: math.max(1, lines(style, room.height)));
          } else {
            final large = box.maxHeight >= 240;
            final host = ink.copyWith(
              fontSize: math.min(large ? 26 : (low ? 17 : 20), room.height / (scaler.scale(1) * 1.4)),
              height: 1.4,
              fontWeight: FontWeight.w600,
            );
            final rest = ink.copyWith(color: c.ink2, fontSize: large ? 16 : 14, height: 1.45);
            final more = math.min(lines(rest, room.height - _line(host, scaler) - 2), low ? 2 : 99);
            words = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(link.host, style: host, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (more > 0) ...[
                  const SizedBox(height: 2),
                  Flexible(
                    child: Text(shown, style: rest, maxLines: more, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ],
            );
          }
          if (low) {
            return Row(
              children: [
                const SizedBox(width: 18),
                SizedBox(
                  width: room.width,
                  height: room.height,
                  child: Align(alignment: Alignment.centerLeft, child: words),
                ),
                const SizedBox(width: 8),
                _CopyIcon(tools: tools),
              ],
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(left: 22, top: 18, width: room.width, height: room.height, child: words),
              Positioned(
                right: 9,
                bottom: 8,
                child: Row(
                  children: [
                    if (link != null) _Quiet(icon: LucideIcons.externalLink, label: t.shareme.text.openLink, onTap: tools.onLink),
                    _CopyIcon(tools: tools),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CopyIcon extends StatelessWidget {
  final _Tools tools;

  const _CopyIcon({required this.tools});

  @override
  Widget build(BuildContext context) {
    final done = tools.copied;
    return _Quiet(
      icon: done ? LucideIcons.check : LucideIcons.copy,
      label: done ? t.shareme.arrive.copied : t.shareme.text.copy,
      color: done ? context.sm.okInk : null,
      onTap: tools.onCopy,
    );
  }
}

/// A small icon button on a card.
class _Quiet extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _Quiet({required this.icon, required this.label, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Tooltip(
      message: label,
      child: Semantics(
        container: true,
        button: true,
        label: label,
        child: SmPressable(
          scale: 0.9,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              hoverColor: c.tonal,
              canRequestFocus: false,
              onTap: onTap,
              child: SizedBox.square(
                dimension: 36,
                child: SmSwap(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.center,
                  child: Icon(icon, key: ValueKey(icon), size: 18, color: color ?? c.ink2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───── Other files ─────

class _File extends StatelessWidget {
  final String name;
  final int size;
  final _Tools tools;

  const _File({required this.name, required this.size, required this.tools});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final scaler = MediaQuery.textScalerOf(context);
    final nameStyle = ShareMeText.deviceNameSm.copyWith(color: c.ink, height: 1.35);
    final noteStyle = ShareMeText.meta.copyWith(color: c.ink2);
    return DecoratedBox(
      decoration: smCardDecoration(c, radius: wallRadius),
      child: LayoutBuilder(
        builder: (context, box) {
          // With large letters the second line of the name goes first, then the size
          final room = box.maxHeight - 20;
          final noted = _line(nameStyle, scaler) + 2 + _line(noteStyle, scaler) <= room;
          final lines = ((room - (noted ? 2 + _line(noteStyle, scaler) : 0)) / _line(nameStyle, scaler) + 0.02).floor().clamp(1, 2);
          return Row(
            children: [
              const SizedBox(width: 16),
              FileBadge(name: name, size: box.maxHeight >= 104 ? 52 : 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: nameStyle, maxLines: lines, overflow: TextOverflow.ellipsis),
                    if (noted) ...[
                      const SizedBox(height: 2),
                      Text(formatSize(size), style: noteStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AnimatedOpacity(
                opacity: tools.visible || tools.copied ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: IgnorePointer(
                  ignoring: !tools.visible,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CopyIcon(tools: tools),
                      _Quiet(icon: LucideIcons.folder, label: t.shareme.safety.showInFolder, onTap: tools.onFolder),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 9),
            ],
          );
        },
      ),
    );
  }
}

// ───── On its way ─────

/// Something that takes longer to arrive: the first tile of today fills up from the left.
class ComingTile extends StatelessWidget {
  final Arrival arrival;
  final VoidCallback onCancel;

  const ComingTile({required this.arrival, required this.onCancel, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final (pace, note) = switch (arrival) {
      PictureArrival(:final pace, :final note) => (pace, note),
      FileArrival(:final pace, :final note) => (pace, note),
      TextArrival() => (null, null),
    };
    final left = pace?.left;
    final still = MediaQuery.disableAnimationsOf(context);
    final noteStyle = ShareMeText.meta.copyWith(color: c.ink2, fontSize: 14, height: 1.4);
    return DecoratedBox(
      decoration: smCardDecoration(c, radius: wallRadius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(wallRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ArrivalTide(part: pace?.part),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (pace != null && !pace.lost)
                      Flexible(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: pace.part.clamp(0.0, 1.0)),
                          duration: still ? Duration.zero : const Duration(milliseconds: 600),
                          builder: (context, v, _) => FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${(v * 100).floor()}%',
                              maxLines: 1,
                              style: ShareMeText.dataLg.copyWith(color: c.ink, fontSize: 34, height: 1.2),
                            ),
                          ),
                        ),
                      ),
                    Text(
                      note?.text ??
                          (pace?.lost ?? false
                              ? t.shareme.arrive.lost
                              : left != null && left.inSeconds > 0
                              ? t.shareme.home.remaining(time: formatLeft(left))
                              : _what),
                      // Leaves some room for the percentage
                      maxLines: (box.maxHeight - 24) >= 2 * _line(noteStyle, MediaQuery.textScalerOf(context)) ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: noteStyle,
                    ),
                  ],
                ),
              ),
            ),
            if (pace != null)
              Positioned(
                top: 9,
                right: 9,
                child: _Quiet(icon: LucideIcons.x, label: t.shareme.send.cancel, onTap: onCancel),
              ),
          ],
        ),
      ),
    );
  }

  String get _what => switch (arrival) {
    PictureArrival() => t.shareme.receive.popupReceiving,
    FileArrival(:final count, :final name) => count > 1 ? t.shareme.history.fileCount(n: count) : name,
    TextArrival() => '',
  };
}
