import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';

class SmMenuItem<T> {
  final T value;
  final IconData icon;
  final String label;

  /// Can't be undone
  final bool grave;

  const SmMenuItem(this.value, this.icon, this.label, {this.grave = false});
}

/// A small menu below [below] (a button, aligned with its right edge), or at the mouse if that has no size. In window coordinates.
Future<T?> showSmMenu<T>(BuildContext context, {required Rect below, required List<SmMenuItem<T>> items}) {
  final c = context.sm;
  final window = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final at = below.isEmpty ? below : below.translate(0, below.height + 8);
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(
      at.left,
      at.top,
      window.size.width - at.right,
      window.size.height - at.top,
    ),
    elevation: 12,
    shadowColor: const Color(0x59482310),
    clipBehavior: Clip.antiAlias,
    menuPadding: const EdgeInsets.all(6),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: c.line),
    ),
    constraints: const BoxConstraints(minWidth: 172, maxWidth: 320),
    popUpAnimationStyle: MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null,
    items: [for (final i in items) _Entry(i)],
  );
}

/// A panel below [below] (a button, aligned with its left edge) for what a menu can't hold. In window coordinates.
Future<T?> showSmPanel<T>(BuildContext context, {required Rect below, required double width, required WidgetBuilder builder}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (context, animation, _) {
      final c = context.sm;
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ShareMeSize.radiusGroup),
        side: BorderSide(color: c.line),
      );
      final comes = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn);
      return CustomSingleChildLayout(
        delegate: _Below(below, width),
        child: FadeTransition(
          opacity: comes,
          child: ScaleTransition(
            alignment: Alignment.topLeft,
            scale: Tween(begin: 0.94, end: 1.0).animate(comes),
            child: Material(
              color: c.sheet,
              elevation: 14,
              shadowColor: const Color(0x59482310),
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: builder(context),
            ),
          ),
        ),
      );
    },
  );
}

class _Below extends SingleChildLayoutDelegate {
  final Rect button;
  final double width;

  const _Below(this.button, this.width);

  static const _edge = 16.0;
  static const _gap = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints window) => BoxConstraints(
    minWidth: math.min(width, window.maxWidth - 2 * _edge),
    maxWidth: math.min(width, window.maxWidth - 2 * _edge),
    maxHeight: math.max(120, window.maxHeight - button.bottom - _gap - _edge),
  );

  @override
  Offset getPositionForChild(Size window, Size panel) =>
      Offset(button.left.clamp(_edge, math.max(_edge, window.width - panel.width - _edge)), button.bottom + _gap);

  @override
  bool shouldRelayout(_Below old) => old.button != button || old.width != width;
}

class _Entry<T> extends PopupMenuEntry<T> {
  final SmMenuItem<T> item;

  const _Entry(this.item);

  @override
  double get height => 42;

  @override
  bool represents(T? value) => value == item.value;

  @override
  State<_Entry<T>> createState() => _EntryState<T>();
}

class _EntryState<T> extends State<_Entry<T>> {
  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final item = widget.item;
    final ink = item.grave ? c.warn : c.ink;
    return Semantics(
      role: SemanticsRole.menuItem,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        hoverColor: c.tonal,
        onTap: () => Navigator.of(context).pop(item.value),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.height),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 18, 0),
            child: Row(
              children: [
                Icon(item.icon, size: 18, color: item.grave ? ink : c.ink2),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    item.label,
                    style: ShareMeText.body.copyWith(color: ink, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
