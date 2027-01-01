import 'dart:async';

import 'package:flutter/material.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:localsend_app/util/native/win_window.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:window_manager/window_manager.dart';

final _logger = Logger('SmPopup');

/// The page in the popup, as the window sees it.
abstract interface class SmPopupPage {
  /// The tray icon was clicked, or the app was started a second time: the normal window, with the page that shows the same in full
  Future<void> expand();

  /// The popup was closed (Esc, Alt+F4)
  Future<void> later();

  /// Something else needs the normal window
  Future<void> makeWay();

  /// Another popup takes its place: it must not close the window any more
  void retire();

  /// Someone has to answer it, or is waiting for it: nothing else takes the window meanwhile
  bool get needed;
}

/// Shuttle: the popup in the bottom right corner of the desktop.
///
/// No extra window is opened; the **main window temporarily becomes the popup**: no title bar, always on top, above the taskbar. After it
/// the window gets back its size, position and state (hidden in the tray or minimized).
///
/// Used only while the main window is out of sight (in the tray, minimized, or below other windows); otherwise things show in the window
/// itself.
/// Windows only for now (the design only covers Windows).
class SmPopupWindow {
  SmPopupWindow._();

  static bool active = false;

  /// The popup must stay open for now
  static bool get needed => active && (_page?.needed ?? true);

  /// On screen. False while it's being set up, out of sight
  static final shown = ValueNotifier(true);

  /// The window itself comes in from the edge of the screen, so the page is complete from the start ([SmPopupEnter])
  static bool _slidIn = false;

  static WinWindow? _window;

  // The window as it was before
  static WinPlacement? _placement;
  static WinRect? _bounds;
  static bool _alwaysOnTop = false;

  /// It was open, but below others
  static bool _wasOpen = false;

  static SmPopupPage? _page;
  static String? _name;

  /// This popup slides in from the edge of the screen, and out again
  static bool _slides = false;

  static const _slideIn = Duration(milliseconds: 560);
  static const _slideInCurve = Cubic(0.16, 1, 0.3, 1);
  static const _slideOut = Duration(milliseconds: 240);
  static const _slideOutCurve = Cubic(0.5, 0, 0.9, 0.4);

  /// The window is becoming the popup, or changing from one to the next
  static Future<void>? _entering;

  /// Nothing should change in the popup until it has come in: a new picture can hold up the slide for a tenth of a second or two
  static bool get comingIn => _entering != null;

  /// As soon as no popup is coming in any more
  static Future<void> get still async {
    while (_entering != null) {
      await _entering;
    }
  }

  /// The popup is being left; a new one waits until the window is back in its previous state
  static Future<void>? _leaving;

  /// Windows lets a window that is closed or minimized fade out; only then it gets its normal shape back, unseen
  static const _fadeOut = Duration(milliseconds: 250);

  static const _minimalSize = Size(400, 500); // same as window_dimensions_provider

  /// To the edges of the screen and to the taskbar
  static const _margin = 12.0;

  static void attach(SmPopupPage page) => _page = page;

  /// False if another page has taken its place
  static bool detach(SmPopupPage page) {
    if (_page != page) return false;
    _page = null;
    return true;
  }

  /// Main window in the tray, minimized or mostly covered, or still showing the popup before → use the popup
  static Future<bool> shouldUse() async {
    if (!checkPlatform([TargetPlatform.windows])) return false;
    await _leaving;
    if (active) return true;
    try {
      final window = await WinWindow.main();
      if (window == null) return await windowManager.isMinimized() || !(await windowManager.isVisible());
      // On another virtual desktop the popup couldn't be seen either
      if (window.onOtherDesktop) return false;
      return window.minimized || !window.visible || window.inSight < 0.5;
    } catch (e) {
      _logger.warning('Could not read window state', e);
      return false;
    }
  }

  /// Shows [page] as the popup, with this [size] in logical pixels. It replaces one that is still open, whose timer would otherwise close
  /// the window under the new one. [wanted] is asked once it is its turn: several may be waiting for the one before to come in.
  static Future<void> show(Widget page, {required String name, required Size size, bool slides = false, bool Function()? wanted}) async {
    final window = await WinWindow.main();
    // One after another; whoever waited along may have been first
    while (_leaving != null || _entering != null) {
      await _leaving;
      await _entering;
    }
    if (wanted != null && !wanted()) return;
    // Routerino.context is the global navigator context (LocalSend uses it the same way elsewhere)
    // ignore: use_build_context_synchronously
    final navigator = Navigator.of(Routerino.context);
    final route = PageRouteBuilder<void>(
      settings: RouteSettings(name: name),
      requestFocus: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => page,
    );
    final entering = Completer<void>();
    _entering = entering.future;
    Future<void> change() async {
      if (active) {
        final before = _name;
        _page?.retire();
        void replace() {
          var there = false;
          navigator.popUntil((r) => (there = r.settings.name == before) || r.isFirst);
          // The page itself may be gone already; the home page must stay
          unawaited(there ? navigator.pushReplacement(route) : navigator.push(route));
        }

        await _next(window, replace, size: size, slides: slides);
      } else {
        unawaited(navigator.push(route));
        await _enter(window, size: size, slides: slides);
      }
      _name = name;
    }

    try {
      await (window == null ? change() : window.quietly(change));
    } finally {
      _entering = null;
      entering.complete();
    }
  }

  /// Flutter asks for the keyboard right after a change of pages. If that happens while a minimized window is being restored, Windows
  /// grants it, whatever the window says; before, it doesn't.
  static Future<void> _askedForFocus() => Future<void>.delayed(Duration.zero);

  /// Back to the normal window, if the popup is open
  static Future<void> makeWay() async {
    await _entering;
    await _leaving;
    if (!active) return;
    final page = _page;
    await (page != null ? page.makeWay() : exit(showMain: true));
  }

  /// Longer than this, and whoever has just tapped "send" on the phone wonders where it is
  static const _late = Duration(milliseconds: 600);

  /// If the first picture took longer than this to draw, because other programs keep the computer busy, those of a slide would be late too,
  /// and it would come in jerks. It usually takes 30 to 80 ms. On the user's screen 222 and 250 ms made 6 and 0 pictures of the slide, 102
  /// and 74 ms made 26 and 47; with the drawing slowed down on purpose, 120 to 140 ms made 5 or 6 steps instead of 25.
  static const _slowPicture = Duration(milliseconds: 110);

  static Future<void> _enter(WinWindow? window, {required Size size, required bool slides}) async {
    active = true;
    shown.value = false;
    final watch = Stopwatch()..start();
    final steps = <String>[];
    void done(String step) => steps.add('$step ${watch.elapsedMilliseconds}');
    try {
      _window = window;
      if (window == null) throw StateError('No window');
      int? way;
      final drawing = Stopwatch();
      await window.behindCloak(() async {
        final before = window.placement;
        _placement = before;
        _wasOpen = window.visible && !before.minimized;
        if (!_wasOpen && window.focused) {
          _logger.warning('The window had the keyboard, and nobody could see it');
          window.giveKeyboardBack();
        }
        _alwaysOnTop = window.alwaysOnTop;
        // Snapped to a side of the screen, it would lose its place there with the next step
        final place = _wasOpen && !before.maximized ? window.bounds : null;
        await _askedForFocus();
        done('page');
        window.showInactive();
        done('window');
        _bounds = place ?? window.bounds;
        await windowManager.setMinimumSize(const Size(160, 100));
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden, windowButtonVisibility: false);
        await windowManager.setResizable(false);
        window.setAlwaysOnTop(true);
        done('frame');
        way = _place(window, size, slides: slides);
        done('place');
        // Hidden in the tray, the app runs without animations (hideToTray); the popup is on screen
        RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => false);
        drawing.start();
      });
      done('drawn');
      _logger.fine('Popup: ms after each step: ${steps.join(', ')}');
      final cameLate = watch.elapsed > _late;
      await _comeIn(window, way, drawing: drawing.elapsed);
      if (cameLate) _logger.warning('Popup came late: ms after each step: ${steps.join(', ')}');
    } catch (e) {
      _logger.warning('Could not enter popup mode', e);
      await showFromTray(); // it must be seen
    } finally {
      shown.value = true;
    }
  }

  /// From one popup to the next. The same size and no sliding: the page changes in place.
  static Future<void> _next(WinWindow? window, VoidCallback replace, {required Size size, required bool slides}) async {
    if (window == null) return replace();
    if (!_slides && !slides) {
      replace();
      await _askedForFocus();
      window.showInactive(); // it may have been minimized
      window.moveToCorner(size, margin: _margin);
      await WinWindow.drawn();
      return;
    }
    await _goOut(window);
    shown.value = false;
    int? way;
    final drawing = Stopwatch();
    try {
      await window.behindCloak(() async {
        replace();
        await _askedForFocus();
        window.showInactive();
        way = _place(window, size, slides: slides);
        drawing.start();
      });
      await _comeIn(window, way, drawing: drawing.elapsed);
    } finally {
      shown.value = true;
    }
  }

  /// Puts the window into the corner, or beyond the edge of the screen from where it slides in. Returns how far that is.
  static int? _place(WinWindow window, Size size, {required bool slides}) {
    _slides = slides;
    window.moveToCorner(size, margin: _margin);
    final way = slides && !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations ? window.wayOut : null;
    _slidIn = way != null;
    if (way == null) return null;
    window.moveBy(way);
    shown.value = true;
    return way;
  }

  /// [drawing]: how long the first picture took
  static Future<void> _comeIn(WinWindow window, int? way, {required Duration drawing}) async {
    if (way == null) return;
    if (drawing > _slowPicture) {
      window.moveBy(-way);
      _logger.info('Popup: there at once, the first picture took ${drawing.inMilliseconds} ms');
      return;
    }
    await window.slideBy(-way, duration: _slideIn, curve: _slideInCurve);
  }

  /// False if it can't slide away
  static Future<bool> _goOut(WinWindow window) async {
    if (!_slides || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) return false;
    final way = window.wayOut;
    if (way == null) return false;
    await window.slideBy(way, duration: _slideOut, curve: _slideOutCurve);
    return true;
  }

  /// Leaves popup mode. [showMain] = switch to the normal window and show it; otherwise return to the previous state (tray, minimized, or
  /// below other windows).
  /// [unseen] changes the pages: it runs as soon as the popup is out of sight.
  /// [opening]: another program is asked to open something, and comes to the front by itself.
  static Future<void> exit({required bool showMain, VoidCallback? unseen, Future<void>? opening}) async {
    if (!active) return unseen?.call();
    final leavingAlready = _leaving;
    if (leavingAlready != null) {
      await leavingAlready;
      unseen?.call();
      if (showMain) await showFromTray();
      return;
    }
    final leaving = Completer<void>();
    _leaving = leaving.future;
    var pages = unseen;
    void change() {
      pages?.call();
      pages = null;
    }

    try {
      if (_entering != null) await _entering;
      final window = _window;
      final placement = _placement;
      final bounds = _bounds;
      if (!showMain && opening == null) window?.giveKeyboardBack();
      // Someone has minimized it, along with all the others
      final minimized = window?.minimized ?? false;
      if (window == null || placement == null || bounds == null) {
        await _normalShape();
        active = false;
        change();
        await (showMain ? showFromTray() : hideToTray());
      } else if (showMain) {
        await window.behindCloak(() async {
          change();
          if (minimized) window.showInactive();
          await _normalShape();
          window.setAlwaysOnTop(_alwaysOnTop);
          window.moveBackTo(bounds);
          if (placement.maximized) await windowManager.maximize();
          active = false;
          await showFromTray();
        });
        await windowManager.focus();
      } else if (_wasOpen) {
        await window.quietly(() async {
          if (!minimized) await _goOut(window);
          await _handedOver(opening);
          await window.behindCloak(() async {
            change();
            if (minimized) window.showInactive();
            await _normalShape();
            window.setAlwaysOnTop(_alwaysOnTop);
            window.moveBackTo(bounds);
            if (placement.maximized) window.maximizeInactive();
            window.goBelow(placement);
            if (minimized) window.minimizeInactive();
          });
        });
      } else {
        Future<void> away() async {
          if (placement.minimized) {
            window.minimizeInactive();
          } else {
            window.hide();
            await hideToTray();
          }
          change();
          await Future<void>.delayed(_fadeOut);
          await _normalShape();
          window.setAlwaysOnTop(_alwaysOnTop);
          if (placement.minimized) {
            window.setMinimizedPlacement(placement);
          } else {
            window.moveBackTo(bounds);
            if (placement.maximized) maximizeOnceShown();
          }
        }

        await window.quietly(() async {
          if (minimized) {
            return window.outOfSight(() async {
              window.showInactive();
              await away();
            });
          }
          // Beyond the edge of the screen it must not be seen fading out, or shrinking into the taskbar
          final slidOut = await _goOut(window);
          await _handedOver(opening);
          await (slidOut ? window.outOfSight(away) : away());
        });
      }
    } catch (e) {
      _logger.warning('Could not leave popup mode', e);
    } finally {
      active = false;
      _name = null;
      change();
      _leaving = null;
      leaving.complete();
    }
  }

  /// Out of sight, the popup stays until the other program has been asked: Windows lets a program come to the front if the window that was
  /// clicked asks for it. It may take a few seconds.
  static Future<void> _handedOver(Future<void>? opening) async {
    try {
      await opening?.timeout(const Duration(seconds: 6));
    } catch (e) {
      _logger.warning('Opening it takes long, or failed', e);
    }
  }

  static Future<void> _normalShape() async {
    await windowManager.setTitleBarStyle(TitleBarStyle.normal);
    await windowManager.setResizable(true);
    await windowManager.setMinimumSize(_minimalSize);
  }

  /// The popup was closed (called by WindowWatcher). Popup mode always ends, whatever page is in the window.
  static Future<bool> closeRequested() async {
    await _entering;
    if (_leaving != null) {
      await _leaving;
      return true;
    }
    if (!active) return false;
    final page = _page;
    await (page != null ? page.later() : exit(showMain: false));
    return true;
  }

  /// The tray icon was clicked (called by TrayWatcher), or the app was started a second time
  static Future<bool> expandFromTray() async {
    await _entering;
    await _leaving;
    if (!active) return false;
    final page = _page;
    await (page != null ? page.expand() : exit(showMain: true));
    return true;
  }
}

/// Where the popup doesn't slide in as a whole (another display beside this one), its content glides in from that side instead.
class SmPopupEnter extends StatelessWidget {
  final Widget child;

  const SmPopupEnter({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SmPopupWindow.shown,
      child: child,
      builder: (context, shown, child) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: shown ? 1 : 0),
        duration: SmPopupWindow._slidIn || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        child: child,
        builder: (context, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(28 * (1 - v), 0), child: child),
        ),
      ),
    );
  }
}
