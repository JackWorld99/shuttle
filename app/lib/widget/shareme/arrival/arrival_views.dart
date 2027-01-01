import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/cut_text.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/file_badge.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/glass.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// What can be done in the popup.
class ArrivalActions {
  /// A click on the content, and the button
  final VoidCallback onOpen;
  final VoidCallback onCopy;
  final VoidCallback onCancel;

  /// The cross
  final VoidCallback onClose;

  const ArrivalActions({required this.onOpen, required this.onCopy, required this.onCancel, required this.onClose});
}

/// The content of the popup: the photo, the text or the file itself, and what happened to it.
class ArrivalView extends StatelessWidget {
  final Arrival arrival;
  final ArrivalActions actions;

  /// What lies on the photo comes after the photo: runs from 0 to 1 while the popup comes in
  final Animation<double> entrance;

  const ArrivalView({required this.arrival, required this.actions, this.entrance = const AlwaysStoppedAnimation(1), super.key});

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: switch (arrival) {
      final PictureArrival a => _Pictures(a, actions, entrance),
      final TextArrival a => _Paper(child: _Words(a, actions)),
      final FileArrival a => _Paper(
        progress: a.pace?.part,
        child: _Files(a, actions),
      ),
    },
  );
}

// ───── Photos and videos ─────

class _Pictures extends StatelessWidget {
  final PictureArrival arrival;
  final ArrivalActions actions;
  final Animation<double> entrance;

  const _Pictures(this.arrival, this.actions, this.entrance);

  @override
  Widget build(BuildContext context) {
    final a = arrival;
    final pace = a.pace;
    final single = a.pictures.length == 1;
    final more = a.count - a.pictures.length;
    final opens = pace == null && a.opens != ArrivalOpens.nothing;
    return ColoredBox(
      color: smShade,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MouseRegion(
            cursor: opens ? SystemMouseCursors.click : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: opens ? actions.onOpen : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, picture) in a.pictures.indexed) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      child: _Strip(
                        picture: picture,
                        single: single,
                        more: i == a.pictures.length - 1 && more > 0 && !single ? more : 0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          IgnorePointer(child: _Dusk(part: pace?.part ?? 1)),
          AnimatedBuilder(
            animation: entrance,
            builder: (context, _) {
              // The photo first, then what lies on it
              final v = Curves.easeOutCubic.transform(((entrance.value - 0.45) / 0.55).clamp(0.0, 1.0));
              return Transform.translate(
                offset: Offset(0, 10 * (1 - v)),
                child: _onTop(v),
              );
            },
          ),
          Positioned(
            top: 12,
            right: 12,
            child: AnimatedBuilder(
              animation: entrance,
              builder: (context, _) => GlassButton(
                label: t.shareme.receive.close,
                icon: LucideIcons.x,
                height: 38,
                radius: 13,
                iconSize: 17,
                strength: Curves.easeOut.transform(((entrance.value - 0.45) / 0.55).clamp(0.0, 1.0)),
                onTap: actions.onClose,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _onTop(double strength) {
    final a = arrival;
    final pace = a.pace;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Glass(
                radius: 14,
                strength: strength,
                child: _Note(from: a.from, note: a.note, pace: pace, onDark: true),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SmSwap(
            alignment: Alignment.bottomRight,
            child: switch (a.opens) {
              _ when pace != null => GlassButton(
                key: const ValueKey('cancel'),
                label: t.shareme.send.cancel,
                strength: strength,
                onTap: actions.onCancel,
              ),
              ArrivalOpens.nothing => const SizedBox.shrink(),
              ArrivalOpens.file || ArrivalOpens.folder => PhotoButton(
                key: const ValueKey('open'),
                label: t.shareme.receive.open,
                strength: strength,
                onTap: actions.onOpen,
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// One photo, or the first frame of a video. Dark until it is there.
class _Strip extends StatelessWidget {
  final ArrivedPicture? picture;
  final bool single;
  final int more;

  const _Strip({required this.picture, required this.single, required this.more});

  @override
  Widget build(BuildContext context) {
    final picture = this.picture;
    return Stack(
      fit: StackFit.expand,
      children: [
        const _Empty(),
        AnimatedOpacity(
          opacity: picture == null ? 0 : 1,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOut,
          child: picture == null
              ? const SizedBox.expand()
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    _Photo(picture),
                    if (picture.video && more == 0) Center(child: PlaySign(size: single ? 56 : 44)),
                  ],
                ),
        ),
        if (more > 0) ...[
          const ColoredBox(color: Color(0x75120A06)),
          Center(
            child: Text(
              '+$more',
              style: ShareMeText.headline.copyWith(color: Colors.white, fontSize: 27, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: 0),
            ),
          ),
        ],
      ],
    );
  }
}

class _Photo extends StatelessWidget {
  final ArrivedPicture picture;

  const _Photo(this.picture);

  @override
  Widget build(BuildContext context) {
    final image = picture.image;
    return LayoutBuilder(
      builder: (context, box) {
        final small = image.width < box.maxWidth * 0.9 && image.height < box.maxHeight * 0.9;
        if (small) return _small(context);
        // The top of a long page says what it is, the middle doesn't
        final long = picture.ratio < 0.45;
        return ColoredBox(
          color: context.sm.sheet,
          child: RawImage(
            image: image,
            fit: BoxFit.cover,
            alignment: long ? Alignment.topCenter : Alignment.center,
            filterQuality: FilterQuality.medium,
          ),
        );
      },
    );
  }

  /// A sticker or a small picture isn't blown up; it lies on its own blurred colors
  Widget _small(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: context.sm.sheet),
        ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Transform.scale(
              scale: 1.3,
              child: Opacity(
                opacity: 0.7,
                child: RawImage(image: picture.image, fit: BoxFit.cover),
              ),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 30),
            child: RawImage(
              image: picture.image,
              width: picture.image.width.toDouble(),
              height: picture.image.height.toDouble(),
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ],
    );
  }
}

/// Where a photo is going to be.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF8A4526), Color(0xFF3E241A), Color(0xFF2A1B15)],
        ),
      ),
    );
  }
}

/// The photos light up from the left, as far as they have come.
class _Dusk extends StatelessWidget {
  final double part;

  const _Dusk({required this.part});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: part.clamp(0.0, 1.0)),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 600),
      builder: (context, v, _) => v >= 1 ? const SizedBox.expand() : CustomPaint(painter: _DuskPainter(v), child: const SizedBox.expand()),
    );
  }
}

class _DuskPainter extends CustomPainter {
  final double part;

  const _DuskPainter(this.part);

  static const _soft = 46.0;

  @override
  void paint(Canvas canvas, Size size) {
    // The soft edge starts beyond the left side and ends beyond the right one
    final at = (size.width + _soft) * part - _soft;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.linear(Offset(at, 0), Offset(at + _soft, 0), const [Color(0x00140C08), Color(0xAD140C08)]),
    );
  }

  @override
  bool shouldRepaint(_DuskPainter old) => old.part != part;
}

// ───── What happened to it ─────

/// The device it came from, checked off, and one or two words. While it is on its way: how far it is.
class _Note extends StatelessWidget {
  final DeviceType? from;
  final ArrivalNote? note;
  final ArrivalPace? pace;

  /// On glass; otherwise on paper, without a frame of its own
  final bool onDark;

  const _Note({required this.from, required this.note, required this.pace, required this.onDark});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final pace = this.pace;
    final note = this.note;
    final ink = onDark ? Colors.white : c.ink;
    final soft = onDark ? const Color(0xC7FFFFFF) : c.ink2;
    final style = ShareMeText.label.copyWith(color: ink, fontSize: 15, height: 1.3);
    final Widget text;
    if (pace == null) {
      text = Text(note?.text ?? '', key: ValueKey(note?.text), maxLines: 1, style: style);
    } else if (pace.lost) {
      text = Text(
        t.shareme.arrive.lost,
        key: const ValueKey('lost'),
        maxLines: 1,
        style: style.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
      );
    } else {
      final left = pace.left;
      text = Row(
        key: const ValueKey('pace'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: pace.part.clamp(0.0, 1.0)),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 600),
            builder: (context, v, _) => Text('${(v * 100).floor()}%', style: style),
          ),
          if (left != null && left.inSeconds > 0) ...[
            const SizedBox(width: 9),
            Text(
              t.shareme.home.remaining(time: formatLeft(left)),
              style: style.copyWith(color: soft, fontSize: 13.5, fontWeight: FontWeight.w400),
            ),
          ],
        ],
      );
    }
    return Padding(
      padding: onDark ? const EdgeInsets.fromLTRB(8, 0, 16, 0) : EdgeInsets.zero,
      child: SizedBox(
        height: 42,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _From(type: from, done: pace == null, warn: note?.warn ?? false),
            const SizedBox(width: 13),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SmSwap(alignment: Alignment.centerLeft, child: text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _From extends StatelessWidget {
  final DeviceType? type;
  final bool done;
  final bool warn;

  const _From({required this.type, required this.done, required this.warn});

  static const _size = 26.0;
  static const _badge = 16.0;
  static const _out = 5.0;

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
      curve: done ? Curves.easeOutBack : Curves.easeIn,
      child: DeviceAvatar(deviceType: type, size: _size, mine: true),
      builder: (context, v, child) => SizedBox.square(
        dimension: _size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipPath(
              clipper: BadgeHole(size: _size, badge: _badge * v, whole: _badge, out: _out, gap: 2 * v),
              child: child,
            ),
            if (v > 0)
              Positioned(
                right: -_out,
                bottom: -_out,
                child: Transform.scale(
                  scale: v,
                  child: warn
                      ? DecoratedBox(
                          decoration: BoxDecoration(color: c.warn, shape: BoxShape.circle),
                          child: const SizedBox.square(
                            dimension: _badge,
                            child: Icon(Icons.priority_high_rounded, size: 12, color: Colors.white),
                          ),
                        )
                      : const CheckBadge(size: _badge, color: Color(0xFF2FAE70)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ───── Paper ─────

/// Texts and files lie on warm paper. [progress] tints it from the left, as far as the file has come.
class _Paper extends StatelessWidget {
  final double? progress;
  final Widget child;

  const _Paper({required this.child, this.progress});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return SmAmbient(
      strength: 0.6,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border.all(color: c.line)),
        position: DecorationPosition.foreground,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ArrivalTide(part: progress),
            child,
          ],
        ),
      ),
    );
  }
}

/// Tints a card from the left, as far as something has come.
class ArrivalTide extends StatelessWidget {
  final double? part;

  const ArrivalTide({required this.part, super.key});

  @override
  Widget build(BuildContext context) {
    final part = this.part;
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedOpacity(
      opacity: part == null ? 0 : 1,
      duration: still ? Duration.zero : const Duration(milliseconds: 500),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: (part ?? 1).clamp(0.0, 1.0)),
        duration: still ? Duration.zero : const Duration(milliseconds: 600),
        builder: (context, v, _) => CustomPaint(painter: _TidePainter(v, context.sm.accent), child: const SizedBox.expand()),
      ),
    );
  }
}

class _TidePainter extends CustomPainter {
  final double part;
  final Color color;

  const _TidePainter(this.part, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (part <= 0) return;
    final at = size.width * part;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, at, size.height),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(at, 0), [color.withValues(alpha: 0.05), color.withValues(alpha: 0.17)]),
    );
    if (part < 1) {
      canvas.drawRect(Rect.fromLTWH(at - 1.5, 0, 1.5, size.height), Paint()..color = color.withValues(alpha: 0.55));
    }
  }

  @override
  bool shouldRepaint(_TidePainter old) => old.part != part || old.color != color;
}

class _PlainClose extends StatelessWidget {
  final VoidCallback onTap;

  const _PlainClose({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 9,
      right: 9,
      child: IconButton(
        tooltip: null,
        style: IconButton.styleFrom(minimumSize: const Size.square(36), padding: EdgeInsets.zero),
        icon: Icon(LucideIcons.x, size: 17, color: context.sm.ink3, semanticLabel: t.shareme.receive.close),
        onPressed: onTap,
      ),
    );
  }
}

/// What happened to it on the left, at most one button on the right.
class _LowerRow extends StatelessWidget {
  final Widget note;
  final Widget? button;

  const _LowerRow({required this.note, this.button});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 12, 14, 15),
      child: Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: note),
          ),
          if (button != null) ...[const SizedBox(width: 10), button!],
        ],
      ),
    );
  }
}

class _RedButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _RedButton({required this.label, required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return SmPressable(
      scale: 0.95,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onTap,
        child: Text(label, maxLines: 1, style: ShareMeText.label.copyWith(height: 1.3)),
      ),
    );
  }
}

class _QuietButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuietButton({required this.label, required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return SmPressable(
      scale: 0.95,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onTap,
        child: Text(label, maxLines: 1, style: ShareMeText.label.copyWith(height: 1.3)),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  final TextArrival arrival;
  final ArrivalActions actions;

  const _Words(this.arrival, this.actions);

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final link = arrival.link;
    final (:style, :lines) = arrivalTextStyle(arrival);
    return Stack(
      fit: StackFit.expand,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: actions.onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: arrivalTextPadding,
                    child: link == null
                        ? CutText(
                            arrival.text.trim(),
                            style: style.copyWith(color: c.ink),
                            lines: lines,
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                link.host,
                                style: style.copyWith(color: c.ink),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                arrival.text.trim(),
                                style: arrivalLinkStyle().copyWith(color: c.ink2),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                  ),
                ),
                _LowerRow(
                  note: _Note(from: arrival.from, note: ArrivalNote(_said), pace: null, onDark: false),
                  button: _button,
                ),
              ],
            ),
          ),
        ),
        _PlainClose(onTap: actions.onClose),
      ],
    );
  }

  String get _said => arrival.copied ? t.shareme.arrive.copied : t.shareme.arrive.received;

  Widget? get _button {
    if (arrival.link != null) return _RedButton(label: t.shareme.text.openLink, onTap: actions.onOpen);
    if (!arrival.copied) return _RedButton(label: t.shareme.text.copy, onTap: actions.onCopy);
    return null;
  }
}

class _Files extends StatelessWidget {
  final FileArrival arrival;
  final ArrivalActions actions;

  const _Files(this.arrival, this.actions);

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final a = arrival;
    final pace = a.pace;
    final opens = pace == null && a.opens != ArrivalOpens.nothing;
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: MouseRegion(
                cursor: opens ? SystemMouseCursors.click : MouseCursor.defer,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: opens ? actions.onOpen : null,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 50, 0),
                    child: Row(
                      children: [
                        _Kind(name: a.name, count: a.count),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Text(
                                  a.count > 1 ? t.shareme.history.fileCount(n: a.count) : a.name,
                                  style: ShareMeText.deviceNameSm.copyWith(color: c.ink, height: 1.32),
                                  maxLines: a.count > 1 ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatSize(a.size),
                                style: ShareMeText.meta.copyWith(color: c.ink2),
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _LowerRow(
              note: _Note(from: a.from, note: a.note, pace: pace, onDark: false),
              button: SmSwap(
                alignment: Alignment.centerRight,
                child: switch (a.opens) {
                  _ when pace != null => _QuietButton(
                    key: const ValueKey('cancel'),
                    label: t.shareme.send.cancel,
                    onTap: actions.onCancel,
                  ),
                  ArrivalOpens.nothing => const SizedBox.shrink(),
                  ArrivalOpens.folder => _RedButton(
                    key: const ValueKey('folder'),
                    label: t.shareme.receive.openFolder,
                    onTap: actions.onOpen,
                  ),
                  ArrivalOpens.file => _RedButton(
                    key: const ValueKey('open'),
                    label: t.shareme.receive.open,
                    onTap: actions.onOpen,
                  ),
                },
              ),
            ),
          ],
        ),
        _PlainClose(onTap: actions.onClose),
      ],
    );
  }
}

/// The type of a file; several files are a small pile.
class _Kind extends StatelessWidget {
  final String name;
  final int count;

  const _Kind({required this.name, required this.count});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final tile = FileBadge(name: name, size: 56);
    if (count < 2) return tile;
    return SizedBox.square(
      dimension: 56,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.rotate(
            angle: 0.12,
            child: DecoratedBox(
              decoration: smTileDecoration(c, radius: 16),
              child: const SizedBox.square(dimension: 56),
            ),
          ),
          tile,
        ],
      ),
    );
  }
}
