import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/glass.dart';

/// Shuttle: a short message that comes up by itself and goes away by itself: what has come in, what waits in the queue, what went wrong.
/// With a [picture] of what it is about if there is one, and at most one button. With [tapAnywhere], the whole of it is that button.
///
/// All of them go through here. A [SnackBar] with a button stays until someone reacts to it, unless told otherwise (its `persist`), and
/// nobody should have to clear messages off the page below.
void showNotice(
  BuildContext context,
  String text, {
  String? note,
  Widget? picture,
  String? action,
  FutureOr<void> Function()? onAction,
  bool tapAnywhere = false,
  Duration duration = const Duration(seconds: 4),
}) {
  final messenger = context.mounted ? ScaffoldMessenger.maybeOf(context) : null;
  if (messenger == null) return;
  void act() {
    messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.action);
    unawaited(Future.sync(() => onAction?.call()));
  }

  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        // With a screen reader, nobody gets to the button in time
        persist: action != null && (MediaQuery.maybeAccessibleNavigationOf(context) ?? false),
        behavior: SnackBarBehavior.floating,
        // What there is to see is only as wide as what it says, and a SnackBar would cut its shadow off
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        clipBehavior: Clip.none,
        content: _Notice(
          text: text,
          note: note,
          picture: picture,
          action: action,
          onAction: act,
          tapAnywhere: tapAnywhere,
        ),
      ),
    );
}

/// Where the notices of the page below appear: that far from its edges (from its bottom bar, if it has one), clear of what has to stay
/// within reach.
class NoticeSpot extends StatelessWidget {
  final double left;
  final double right;
  final double bottom;
  final Widget child;

  const NoticeSpot({required this.child, this.left = 16, this.right = 16, this.bottom = 16, super.key});

  static const _maxWidth = 440.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // In the middle of a wide page. Beside it, the page can still be clicked.
    final spare = math.max(0.0, (MediaQuery.sizeOf(context).width - left - right - _maxWidth) / 2);
    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(insetPadding: EdgeInsets.fromLTRB(left + spare, 5, right + spare, bottom)),
      ),
      child: child,
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final String? note;
  final Widget? picture;
  final String? action;
  final VoidCallback onAction;
  final bool tapAnywhere;

  const _Notice({
    required this.text,
    required this.note,
    required this.picture,
    required this.action,
    required this.onAction,
    required this.tapAnywhere,
  });

  static const _ink = Color(0xFFF7F3EF);
  static const _faint = Color(0xFFBFB6AE);

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final picture = this.picture;
    final action = this.action;
    final shape = BorderRadius.circular(20);
    final plain = picture == null && action == null;
    return Center(
      heightFactor: 1,
      child: _Rising(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.35,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.sm.snack,
              borderRadius: shape,
              border: Border.all(color: Glass.edge),
              boxShadow: const [BoxShadow(color: Color(0x5C140B06), blurRadius: 28, offset: Offset(0, 12), spreadRadius: -8)],
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: tapAnywhere ? onAction : null,
              child: Padding(
                padding: plain
                    ? const EdgeInsets.symmetric(horizontal: 18, vertical: 13)
                    : EdgeInsets.fromLTRB(picture == null ? 18 : 9, 9, action == null ? 18 : 9, 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (picture != null) ...[picture, const SizedBox(width: 12)],
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text,
                            style: ShareMeText.label.copyWith(color: _ink, height: 1.35),
                            maxLines: note == null ? 3 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (note != null)
                            Text(
                              note,
                              style: ShareMeText.meta.copyWith(color: _faint, height: 1.35),
                              maxLines: picture == null ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (action != null) ...[const SizedBox(width: 14), _Action(label: action, onTap: onAction)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _Action({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(12);
    return Semantics(
      container: true,
      button: true,
      child: SmPressable(
        scale: 0.95,
        child: Material(
          color: const Color(0x24FFFFFF),
          borderRadius: shape,
          child: InkWell(
            borderRadius: shape,
            hoverColor: const Color(0x1FFFFFFF),
            splashColor: const Color(0x1FFFFFFF),
            highlightColor: Colors.transparent,
            onTap: onTap,
            child: SizedBox(
              height: 42,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: ShareMeText.label.copyWith(color: Colors.white, height: 1.3),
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

/// Comes up a little while it fades in
class _Rising extends StatelessWidget {
  final Widget child;

  const _Rising({required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 18, end: 0),
      duration: const Duration(milliseconds: 460),
      curve: const Cubic(0.16, 1, 0.3, 1),
      builder: (context, below, child) => Transform.translate(offset: Offset(0, below), child: child),
      child: child,
    );
  }
}
