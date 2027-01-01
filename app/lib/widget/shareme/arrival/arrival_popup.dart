import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/util/native/win_window.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival_views.dart';
import 'package:localsend_app/widget/shareme/popup_window.dart';

/// Shuttle: the popup for what my own devices send. It shows the thing itself, closes by itself after a while, and never takes the
/// keyboard. [arrival] may change while it is open: from how far something is to the thing itself.
class SmArrivalPopup extends StatefulWidget {
  final ValueListenable<Arrival> arrival;

  /// Opens the file, its folder or the link. Done as soon as the program for it has been asked. Also closes the popup, as do the others.
  final Future<void> Function() onOpen;

  /// The whole text, in the window that takes the popup's place
  final Future<void> Function() onRead;

  /// False if it didn't work, because another program holds the clipboard
  final Future<bool> Function() onCopy;
  final VoidCallback onCancel;

  /// It is closing; whatever comes now needs another popup
  final VoidCallback onLeave;

  /// Nothing newer has come, which would only push it aside
  final bool Function() wanted;

  const SmArrivalPopup({
    required this.arrival,
    required this.onOpen,
    required this.onRead,
    required this.onCopy,
    required this.onCancel,
    required this.onLeave,
    required this.wanted,
    super.key,
  });

  static const routeName = 'SmArrivalPopup';

  static const _maxTextScale = 1.5;

  Future<void> show() {
    final scale = WidgetsBinding.instance.platformDispatcher.textScaleFactor.clamp(1.0, _maxTextScale);
    return SmPopupWindow.show(
      this,
      name: routeName,
      size: arrivalSize(arrival.value, textScaler: TextScaler.linear(scale), sansFamily: systemSansFamily()),
      slides: true,
      wanted: wanted,
    );
  }

  @override
  State<SmArrivalPopup> createState() => _SmArrivalPopupState();
}

class _SmArrivalPopupState extends State<SmArrivalPopup> with SingleTickerProviderStateMixin implements SmPopupPage {
  static const _stay = Duration(seconds: 8);

  /// After the mouse has left
  static const _stayAfterMouse = Duration(milliseconds: 2500);

  late final _entrance = AnimationController(vsync: this, duration: const Duration(milliseconds: 760));
  final _focus = FocusNode();

  // For Esc: the popup takes the keyboard when the user turns to it, not by itself
  late final AppLifecycleListener _lifecycle;
  Timer? _close;
  bool _hovering = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    SmPopupWindow.attach(this);
    _lifecycle = AppLifecycleListener(onResume: _focus.requestFocus);
    widget.arrival.addListener(_changed);
    SmPopupWindow.shown.addListener(_shown);
    _shown();
    _wait(_stay);
  }

  @override
  void dispose() {
    // Something else took this page away: no other page may be left in the popup
    if (SmPopupWindow.detach(this) && !_closing) {
      widget.onLeave();
      Timer.run(() => unawaited(SmPopupWindow.exit(showMain: false)));
    }
    widget.arrival.removeListener(_changed);
    SmPopupWindow.shown.removeListener(_shown);
    _close?.cancel();
    _entrance.dispose();
    _lifecycle.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _shown() {
    if (!SmPopupWindow.shown.value || _entrance.isAnimating || _entrance.isCompleted) return;
    if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _entrance.value = 1;
    } else {
      unawaited(_entrance.forward());
    }
  }

  void _changed() {
    if (!_closing) _wait(_stay);
  }

  void _wait(Duration time) {
    _close?.cancel();
    if (widget.arrival.value.moving) return;
    _close = Timer(time, () {
      if (_hovering) return;
      if (screenUse != ScreenUse.unseen) return unawaited(_leave());
      // The computer is locked: it stays until someone is there to see it
      _close = Timer.periodic(const Duration(seconds: 2), (_) {
        if (screenUse != ScreenUse.unseen) _wait(_stay);
      });
    });
  }

  void _hover(bool on) {
    _hovering = on;
    if (!on && !_closing && !(_close?.isActive ?? false)) _wait(_stayAfterMouse);
  }

  Future<void> _leave({bool showMain = false, Future<void>? opening}) async {
    if (_closing) return;
    _closing = true;
    _close?.cancel();
    widget.onLeave();
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    await SmPopupWindow.exit(
      showMain: showMain,
      opening: opening,
      // Whatever was open in the window before is there again
      unseen: () {
        if (route != null && route.isActive) navigator.removeRoute(route);
      },
    );
  }

  @override
  Future<void> expand() => _leave(showMain: true);

  @override
  Future<void> makeWay() => _leave(showMain: true);

  @override
  Future<void> later() => _leave();

  @override
  bool get needed => false;

  @override
  void retire() {
    if (_closing) return;
    _closing = true;
    _close?.cancel();
    widget.onLeave();
  }

  Future<void> _open() async {
    if (_closing) return;
    if (widget.arrival.value case TextArrival(link: null)) {
      final read = widget.onRead;
      await _leave(showMain: true);
      return read();
    }
    // It goes at once, however long the other program takes to be there
    await _leave(opening: widget.onOpen());
  }

  Future<void> _copy() async {
    if (_closing) return;
    // Closing says that it is copied
    if (await widget.onCopy() && mounted) await _leave();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: SmArrivalPopup._maxTextScale,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => unawaited(_leave())},
          child: Focus(
            focusNode: _focus,
            child: MouseRegion(
              onEnter: (_) => _hover(true),
              onExit: (_) => _hover(false),
              child: SmPopupEnter(
                child: ValueListenableBuilder(
                  valueListenable: widget.arrival,
                  builder: (context, arrival, _) => ArrivalView(
                    arrival: arrival,
                    entrance: _entrance,
                    actions: ArrivalActions(
                      onOpen: () => unawaited(_open()),
                      onCopy: () => unawaited(_copy()),
                      onCancel: () {
                        if (_closing) return;
                        widget.onCancel();
                        unawaited(_leave());
                      },
                      onClose: () => unawaited(_leave()),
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
