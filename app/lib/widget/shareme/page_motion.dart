import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:routerino/routerino.dart';

/// The page comes up from below and lies on top of the other one: the two never show through each other.
class SmRiseTransition extends RouterinoTransition {
  const SmRiseTransition();

  @override
  PageRoute<T> getRoute<T, W extends Widget>(SimpleWidgetBuilder<W> builder) => PageRouteBuilder<T>(
    settings: RouteSettings(name: W.toString()),
    transitionDuration: const Duration(milliseconds: 440),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, _, _) => builder(),
    transitionsBuilder: (context, animation, _, child) => _Rising(
      up: CurvedAnimation(parent: animation, curve: ShareMeMotion.enter, reverseCurve: Curves.easeInCubic),
      child: child,
    ),
  );
}

class _Rising extends StatelessWidget {
  final Animation<double> up;
  final Widget child;

  const _Rising({required this.up, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: up,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final v = up.value;
        // The same tree at rest and moving, so the page keeps its state
        return DecoratedBox(
          decoration: BoxDecoration(color: v == 1 ? null : Color.fromRGBO(20, 10, 4, 0.34 * v)),
          child: FractionalTranslation(
            translation: Offset(0, 1 - v),
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(top: Radius.circular(v == 1 ? 0 : 34)),
              clipBehavior: v == 1 ? Clip.none : Clip.antiAlias,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
