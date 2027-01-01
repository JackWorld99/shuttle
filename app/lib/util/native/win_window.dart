import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

final _logger = Logger('WinWindow');

/// In physical pixels
typedef WinRect = ({int left, int top, int right, int bottom});

/// Where a window is, and whether it is normal, minimized or maximized, the way Windows remembers it
class WinPlacement {
  final int _state;
  final int _flags;
  final Uint8List _bytes;

  /// The windows that lie over it, the nearest first
  final List<int> _above;

  WinPlacement._(this._state, this._flags, this._bytes, this._above);

  bool get minimized => _state == SW_SHOWMINIMIZED;

  /// Also if it is minimized, but was maximized before
  bool get maximized => _state == SW_SHOWMAXIMIZED || (minimized && _flags & WPF_RESTORETOMAXIMIZED != 0);
}

/// Shuttle: the app's window on Windows, for what window_manager doesn't offer. Its `show(inactive: true)` takes the focus all the same
/// on Windows, its restore() and maximize() are only requests, and a window that comes into view is black until Flutter has drawn it.
///
/// Not to be called while building: a change of size draws a frame right away.
class WinWindow {
  final int _handle;

  WinWindow._(this._handle);

  static WinWindow? _main;

  /// Null where there is no such window (other platforms, tests)
  static Future<WinWindow?> main() async {
    if (!checkPlatform([TargetPlatform.windows])) return null;
    try {
      return _main ??= WinWindow._(await windowManager.getId());
    } catch (e) {
      _logger.warning('No window handle', e);
      return null;
    }
  }

  // ───── Out of sight until drawn ─────

  static int _cloaks = 0;

  /// Runs [change] while the window is out of sight, and shows the window once it has been drawn. Windows draws a cloaked window like any
  /// other, only not on the screen (Chromium and Firefox open their windows this way). It is out of sight as soon as this is called.
  Future<void> behindCloak(Future<void> Function() change) async {
    if (_cloaks++ == 0) _cloak(true);
    final limit = Timer(const Duration(seconds: 4), () => _cloak(false)); // it comes back, whatever happens
    try {
      await change();
      await drawn();
    } finally {
      limit.cancel();
      if (--_cloaks == 0) _cloak(false);
    }
  }

  /// Runs [change] while the window is out of sight, for changes that end with a window nobody sees: hidden or minimized. Without the cloak
  /// Windows would let it fade or shrink away.
  Future<void> outOfSight(Future<void> Function() change) async {
    if (_cloaks++ == 0) _cloak(true);
    try {
      await change();
    } finally {
      if (--_cloaks == 0) _cloak(false);
    }
  }

  void _cloak(bool on) => using((arena) {
    final value = arena<Int32>()..value = on ? 1 : 0;
    final result = DwmSetWindowAttribute(_handle, DWMWA_CLOAK, value, sizeOf<Int32>());
    if (result != 0) _logger.warning('Cloak $on: $result');
  });

  /// Until the window has a picture of what it shows now. Two frames at most are under way at once, so when a third one has been built,
  /// the first one is on the window. The time limits are for the case that no frames come; the window must not stay out of sight.
  static Future<void> drawn() async {
    final binding = WidgetsBinding.instance;
    Future<void> frames() async {
      for (var i = 0; i < 3; i++) {
        await binding.endOfFrame.timeout(const Duration(milliseconds: 200), onTimeout: () {});
      }
    }

    if (binding.firstFrameRasterized) return frames();
    // The app is starting: the first page, and the pictures on it (the logo, what was received last)
    await binding.waitUntilFirstFrameRasterized.timeout(const Duration(seconds: 2), onTimeout: () {});
    await frames();
    for (var i = 0; i < 20 && PaintingBinding.instance.imageCache.pendingImageCount > 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await frames();
  }

  // ───── Not taking the keyboard ─────

  static int _quiet = 0;

  /// Runs [change] without making this the active window, so someone who is typing (or watching a film) elsewhere isn't interrupted.
  /// Flutter asks for the keyboard with every new page, and window_manager activates the window when it changes the frame. Windows lets
  /// them have it after a click in this window or when nobody has touched the keyboard for a while, even if the window is hidden, which
  /// leaves the user typing into nothing.
  Future<void> quietly(Future<void> Function() change) async {
    _quiet++;
    _setActivatable(false, taskbarButton: visible);
    try {
      await change();
    } finally {
      if (--_quiet == 0) _setActivatable(visible);
    }
  }

  /// In the tray: from here on nothing but [leavesTray] (and [quietly] with a window that has come into view) makes it activatable again
  void goesToTray() => _setActivatable(false);

  void leavesTray() => _setActivatable(true);

  static int _standIn = 0;

  /// Windows brings a minimized window to the front when it is restored, whatever way and whatever style, if it is still the active window
  /// of its thread. It often is: being minimized doesn't change that, nor does another program in front. So a window nobody ever sees
  /// becomes the active one of the thread.
  void _standDown() {
    if (focused || GetActiveWindow() != _handle) return;
    if (_standIn == 0) {
      _standIn = using(
        (arena) => CreateWindowEx(
          WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
          'STATIC'.toNativeUtf16(allocator: arena),
          nullptr,
          WS_POPUP,
          0,
          0,
          1,
          1,
          0,
          0,
          0,
          nullptr,
        ),
      );
    }
    SetActiveWindow(_standIn);
  }

  /// Back to the window someone was in before clicking in this one, which is the next below it. By itself Windows only does that when the
  /// active window is closed or hidden, not when it goes below others: what is typed then ends up in a window nobody sees.
  void giveKeyboardBack() {
    if (!focused) return;
    // Lie over everything, or let everything through: nobody types in those
    const passive = WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT;
    var other = GetWindow(_handle, GW_HWNDNEXT);
    for (var i = 0; other != 0 && i < 2000; i++) {
      if (_shown(other) && IsIconic(other) == 0 && _cloakedBy(other) == 0 && GetWindowLongPtr(other, GWL_EXSTYLE) & passive == 0) {
        // If its program has a dialog open, the dialog
        final last = _lastActivePopup(GetAncestor(other, GA_ROOTOWNER));
        SetForegroundWindow(last != 0 && _shown(last) ? last : other);
        return;
      }
      other = GetWindow(other, GW_HWNDNEXT);
    }
  }

  static final _lastActivePopup = DynamicLibrary.open('user32.dll').lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
    'GetLastActivePopup',
  );

  /// Windows leaves a window that can't be activated out of the taskbar, unless it has [taskbarButton]
  void _setActivatable(bool on, {bool taskbarButton = false}) {
    final style = GetWindowLongPtr(_handle, GWL_EXSTYLE) & ~(WS_EX_NOACTIVATE | WS_EX_APPWINDOW);
    SetWindowLongPtr(_handle, GWL_EXSTYLE, on ? style : style | WS_EX_NOACTIVATE | (taskbarButton ? WS_EX_APPWINDOW : 0));
  }

  // ───── State ─────

  /// Minimized counts as visible
  bool get visible => _shown(_handle);

  bool get minimized => IsIconic(_handle) != 0;

  /// The same as IsWindowVisible, which only works on a desktop that is on a screen (the tests run the app on another one)
  static bool _shown(int window) => GetWindowLongPtr(window, GWL_STYLE) & WS_VISIBLE != 0;

  bool get focused => GetForegroundWindow() == _handle;

  WinPlacement get placement => using((arena) {
    final size = sizeOf<WINDOWPLACEMENT>();
    final native = arena<WINDOWPLACEMENT>()..ref.length = size;
    GetWindowPlacement(_handle, native);
    return WinPlacement._(native.ref.showCmd, native.ref.flags, Uint8List.fromList(native.cast<Uint8>().asTypedList(size)), _above.toList());
  });

  /// Other windows over this one that can be seen, the nearest first
  Iterable<int> get _above sync* {
    var other = GetWindow(_handle, GW_HWNDPREV);
    // The limit is for the case that windows change places meanwhile
    for (var i = 0; other != 0 && i < 2000; i++) {
      if (_shown(other) && IsIconic(other) == 0 && _cloakedBy(other) == 0) yield other;
      other = GetWindow(other, GW_HWNDPREV);
    }
  }

  static int _cloakedBy(int window) => using((arena) {
    final value = arena<Uint32>();
    return DwmGetWindowAttribute(window, DWMWA_CLOAKED, value, sizeOf<Uint32>()) == 0 ? value.value : 0;
  });

  /// It is open on another virtual desktop
  bool get onOtherDesktop => visible && _cloakedBy(_handle) & 2 != 0; // DWM_CLOAKED_SHELL

  /// How much of the window can be seen: 0 (hidden, minimized, or below other windows) to 1
  double get inSight {
    if (!visible || minimized || onOtherDesktop) return 0;
    final own = _outline(_handle);
    var rest = [own];
    for (final other in _above) {
      if (!_seeThrough(other)) rest = cutOut(rest, _outline(other));
      if (rest.isEmpty) return 0;
    }
    int area(WinRect r) => (r.right - r.left) * (r.bottom - r.top);
    final whole = area(own);
    return whole <= 0 ? 0 : rest.fold(0, (sum, r) => sum + area(r)) / whole;
  }

  /// Without the invisible borders Windows keeps around a window
  static WinRect _outline(int window) => using((arena) {
    final native = arena<RECT>();
    if (DwmGetWindowAttribute(window, DWMWA_EXTENDED_FRAME_BOUNDS, native, sizeOf<RECT>()) != 0) GetWindowRect(window, native);
    return (left: native.ref.left, top: native.ref.top, right: native.ref.right, bottom: native.ref.bottom);
  });

  /// Something drawn over the screen that clicks go through, or that can hardly be seen
  static bool _seeThrough(int window) {
    final style = GetWindowLongPtr(window, GWL_EXSTYLE);
    if (style & WS_EX_TRANSPARENT != 0) return true;
    if (style & WS_EX_LAYERED == 0) return false;
    return using((arena) {
      final alpha = arena<Uint8>();
      final flags = arena<Uint32>();
      return GetLayeredWindowAttributes(window, nullptr, alpha, flags) != 0 && flags.value & LWA_ALPHA != 0 && alpha.value < 128;
    });
  }

  WinRect get bounds => _boundsOf(_handle);

  static WinRect _boundsOf(int window) => using((arena) {
    final native = arena<RECT>();
    GetWindowRect(window, native);
    return (left: native.ref.left, top: native.ref.top, right: native.ref.right, bottom: native.ref.bottom);
  });

  /// Another program takes up the whole main display, with the taskbar, and most of it can be seen
  static bool get fillsScreen {
    final display = using((arena) {
      final origin = arena<POINT>(); // where the main display begins
      final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
      if (GetMonitorInfo(MonitorFromPoint(origin.ref, MONITOR_DEFAULTTOPRIMARY), info) == 0) return null;
      final whole = info.ref.rcMonitor;
      return (left: whole.left, top: whole.top, right: whole.right, bottom: whole.bottom);
    });
    if (display == null) return true;
    int area(List<WinRect> parts) => parts.fold(0, (sum, r) => sum + (r.right - r.left) * (r.bottom - r.top));
    var rest = [display];
    var window = GetTopWindow(0);
    for (var i = 0; window != 0 && i < 2000; i++) {
      if (_shown(window) && IsIconic(window) == 0 && _cloakedBy(window) == 0 && !_seeThrough(window)) {
        final r = _boundsOf(window);
        final fills = r.left <= display.left && r.top <= display.top && r.right >= display.right && r.bottom >= display.bottom;
        // Maximized with a title bar, it only reaches this far where the taskbar hides itself
        final ordinary = IsZoomed(window) != 0 && GetWindowLongPtr(window, GWL_STYLE) & WS_CAPTION == WS_CAPTION;
        if (fills && !ordinary) return !_isDesktop(window) && area(rest) * 2 >= area([display]);
        rest = cutOut(rest, _outline(window));
        if (rest.isEmpty) return false;
      }
      window = GetWindow(window, GW_HWNDNEXT);
    }
    return false;
  }

  /// The wallpaper with the icons
  static bool _isDesktop(int window) => using((arena) {
    final name = arena<Uint16>(64).cast<Utf16>();
    return GetClassName(window, name, 64) != 0 && const {'Progman', 'WorkerW'}.contains(name.toDartString());
  });

  bool get alwaysOnTop => GetWindowLongPtr(_handle, GWL_EXSTYLE) & WS_EX_TOPMOST != 0;

  // ───── Changes, none of which takes the focus ─────

  /// Visible and neither minimized nor maximized
  void showInactive() {
    if (minimized) _standDown();
    // More than once: the first call of a process may do what the process was started with instead (hidden, minimized), and a window that
    // was maximized before it was minimized is maximized again first
    for (var i = 0; i < 3; i++) {
      ShowWindow(_handle, SW_SHOWNOACTIVATE);
      if (visible && !minimized && IsZoomed(_handle) == 0) return;
    }
  }

  void minimizeInactive() => ShowWindow(_handle, SW_SHOWMINNOACTIVE);

  /// Only while it can't be activated ([quietly]): Windows has no way to maximize a window in the background
  void maximizeInactive() => ShowWindow(_handle, SW_SHOWMAXIMIZED);

  /// Below the windows it was below when [before] was read
  void goBelow(WinPlacement before) {
    // Those that are always on top are above it anyway. Next to one of them it would be always on top as well.
    bool usable(int other) => IsWindow(other) != 0 && _shown(other) && GetWindowLongPtr(other, GWL_EXSTYLE) & WS_EX_TOPMOST == 0;
    for (final other in before._above) {
      if (!usable(other)) continue;
      SetWindowPos(_handle, other, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
      return;
    }
  }

  void hide() => ShowWindow(_handle, SW_HIDE);

  void setAlwaysOnTop(bool on) => SetWindowPos(_handle, on ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);

  void moveTo(WinRect to) {
    // Again if it isn't there: the first move may lead to a display with another scale, which resizes the window
    for (var i = 0; i < 2; i++) {
      SetWindowPos(_handle, 0, to.left, to.top, to.right - to.left, to.bottom - to.top, SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
      if (bounds == to) return;
    }
  }

  /// Like [moveTo]; onto the nearest display if there is none any more where it was, because it has been unplugged
  void moveBackTo(WinRect to) => moveTo(
    using((arena) {
      final native = arena<RECT>();
      native.ref
        ..left = to.left
        ..top = to.top
        ..right = to.right
        ..bottom = to.bottom;
      if (MonitorFromRect(native, MONITOR_DEFAULTTONULL) != 0) return to;
      final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
      if (GetMonitorInfo(MonitorFromRect(native, MONITOR_DEFAULTTONEAREST), info) == 0) return to;
      final area = info.ref.rcWork;
      return movedInto(to, (left: area.left, top: area.top, right: area.right, bottom: area.bottom));
    }),
  );

  /// Into the bottom right corner of the main display, above the taskbar. [content] is the size of the content; that and [margin] are in
  /// logical pixels.
  void moveToCorner(Size content, {required double margin}) {
    final area = using((arena) {
      final native = arena<RECT>();
      SystemParametersInfo(SPI_GETWORKAREA, 0, native, 0);
      return (right: native.ref.right, bottom: native.ref.bottom);
    });
    // Until it fits: the first move may lead to a display with another scale, and the new frame only takes effect with a move
    for (var i = 0; i < 3; i++) {
      final scale = GetDpiForWindow(_handle) / 96;
      int px(double logical) => (logical * scale).round();
      final frame = _frame;
      final right = area.right - px(margin) + frame.right;
      final bottom = area.bottom - px(margin) + frame.bottom;
      moveTo((
        left: right - px(content.width) - frame.left - frame.right,
        top: bottom - px(content.height) - frame.top - frame.bottom,
        right: right,
        bottom: bottom,
      ));
      if (GetDpiForWindow(_handle) / 96 == scale && _frame == frame) return;
    }
  }

  /// How far the window has to go to the right until it has left the display, with its shadow. Null if there is another display, where it
  /// would only show up again.
  int? get wayOut => using((arena) {
    final here = bounds;
    final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    if (GetMonitorInfo(MonitorFromWindow(_handle, MONITOR_DEFAULTTONEAREST), info) == 0) return null;
    final edge = info.ref.rcMonitor.right;
    final beyond = arena<POINT>()
      ..ref.x = edge + 8
      ..ref.y = (here.top + here.bottom) ~/ 2;
    if (MonitorFromPoint(beyond.ref, MONITOR_DEFAULTTONULL) != 0) return null;
    return edge - here.left + (32 * GetDpiForWindow(_handle) / 96).round();
  });

  void moveBy(int dx) {
    final here = bounds;
    SetWindowPos(_handle, 0, here.left + dx, here.top, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  }

  /// Slides the window sideways by [dx]. Costs next to nothing: Windows moves the finished picture, nothing in it is drawn again.
  /// On a thread of its own, in step with the screen, it moved no smoother (measured 2026-12-25 with a busy graphics card).
  Future<void> slideBy(int dx, {required Duration duration, required Curve curve}) async {
    final from = bounds;
    void at(double t) =>
        SetWindowPos(_handle, 0, from.left + (dx * curve.transform(t)).round(), from.top, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    final there = Completer<void>();
    final ticker = Ticker((elapsed) {
      final t = (elapsed.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
      at(t);
      if (t == 1 && !there.isCompleted) there.complete();
    });
    unawaited(ticker.start().orCancel.catchError((_) {}));
    // Should no frames come, it arrives all the same
    await there.future.timeout(duration + const Duration(milliseconds: 400), onTimeout: () => at(1));
    ticker.dispose();
  }

  /// How far the window reaches beyond its content: the borders Windows keeps at the sides, most of which can't be seen
  WinRect get _frame => using((arena) {
    final content = arena<RECT>();
    final origin = arena<POINT>();
    GetClientRect(_handle, content);
    ClientToScreen(_handle, origin);
    final outer = bounds;
    return (
      left: origin.ref.x - outer.left,
      top: origin.ref.y - outer.top,
      right: outer.right - origin.ref.x - content.ref.right,
      bottom: outer.bottom - origin.ref.y - content.ref.bottom,
    );
  });

  /// The title bar in the theme of the app; by itself it has the theme of the system. [color] only has an effect on Windows 11. With it the
  /// bar is the upper edge of the page, and the page says what it is: the title and the icon only show in the taskbar.
  void setTitleBar({required bool dark, required Color? color}) => using((arena) {
    const bare = 0x1 | 0x2; // WTNCA_NODRAWCAPTION | WTNCA_NODRAWICON (uxtheme.h)
    SetWindowThemeNonClientAttributes(_handle, bare, color == null ? 0 : bare);
    final value = arena<Uint32>()..value = dark ? 1 : 0;
    DwmSetWindowAttribute(_handle, DWMWA_USE_IMMERSIVE_DARK_MODE, value, sizeOf<Uint32>());
    int channel(double v) => (v * 255).round();
    value.value = color == null
        ? 0xFFFFFFFF // DWMWA_COLOR_DEFAULT
        : channel(color.r) | channel(color.g) << 8 | channel(color.b) << 16; // COLORREF: 0x00BBGGRR
    DwmSetWindowAttribute(_handle, DWMWA_CAPTION_COLOR, value, sizeOf<Uint32>());
  });

  /// For a minimized window: it stays minimized, and will be restored to what [to] says
  void setMinimizedPlacement(WinPlacement to) => using((arena) {
    final native = arena<WINDOWPLACEMENT>();
    native.cast<Uint8>().asTypedList(to._bytes.length).setAll(0, to._bytes);
    native.ref.showCmd = SW_SHOWMINNOACTIVE;
    SetWindowPlacement(_handle, native);
  });
}

/// [r] moved into [area], and no larger than that
WinRect movedInto(WinRect r, WinRect area) {
  final width = math.min(r.right - r.left, area.right - area.left);
  final height = math.min(r.bottom - r.top, area.bottom - area.top);
  final left = r.left.clamp(area.left, area.right - width);
  final top = r.top.clamp(area.top, area.bottom - height);
  return (left: left, top: top, right: left + width, bottom: top + height);
}

/// What is left of [parts] when [cover] lies over them
List<WinRect> cutOut(List<WinRect> parts, WinRect cover) => [
  for (final p in parts)
    if (cover.left >= p.right || cover.right <= p.left || cover.top >= p.bottom || cover.bottom <= p.top)
      p
    else ...[
      // Above and below it in full width, beside it only as high as it is
      if (cover.top > p.top) (left: p.left, top: p.top, right: p.right, bottom: cover.top),
      if (cover.bottom < p.bottom) (left: p.left, top: cover.bottom, right: p.right, bottom: p.bottom),
      if (cover.left > p.left) (left: p.left, top: math.max(p.top, cover.top), right: cover.left, bottom: math.min(p.bottom, cover.bottom)),
      if (cover.right < p.right) (left: cover.right, top: math.max(p.top, cover.top), right: p.right, bottom: math.min(p.bottom, cover.bottom)),
    ],
];

/// Whether something that comes up on the screen now would be seen
enum ScreenUse {
  free,

  /// Someone is watching a film, playing or presenting: a program fills the whole screen. Windows holds its own notifications back then.
  whole,

  /// The computer is locked, or someone else is logged on
  unseen,
}

@visibleForTesting
ScreenUse? debugScreenUse;

ScreenUse get screenUse {
  if (debugScreenUse case final use?) return use;
  if (!checkPlatform([TargetPlatform.windows])) return ScreenUse.free;
  try {
    return using((arena) {
      final state = arena<Int32>();
      final query = DynamicLibrary.open('shell32.dll').lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>(
        'SHQueryUserNotificationState',
      );
      if (query(state) != 0) return ScreenUse.free;
      return switch (state.value) {
        1 => ScreenUse.unseen, // QUNS_NOT_PRESENT
        // QUNS_BUSY is true of the film, but also of programs that lay something transparent over the screen (remote control, recording),
        // and then nothing would ever come up. Chromium doesn't rely on it either (ui/base/fullscreen_win.cc).
        2 => WinWindow.fillsScreen ? ScreenUse.whole : ScreenUse.free,
        3 || 4 => ScreenUse.whole, // QUNS_RUNNING_D3D_FULL_SCREEN, QUNS_PRESENTATION_MODE
        _ => ScreenUse.free,
      };
    });
  } catch (e) {
    _logger.warning('Could not ask what the screen is used for', e);
    return ScreenUse.free;
  }
}

/// Runs [show], which brings a hidden window into view, and shows the window once it has been drawn. A window in view is left alone, and
/// so is a minimized one, which Windows unfolds with an animation of its own.
Future<void> showOnceDrawn(Future<void> Function() show) async {
  final window = await WinWindow.main();
  window?.leavesTray();
  if (window == null || window.visible) return show();
  await window.behindCloak(show);
}

/// Opens a page because of another device. If the user is busy with another window, this one isn't pulled in front of it.
void openQuietly(void Function() open) {
  final window = WinWindow._main; // known since the app started; null on other platforms
  if (window == null || window.focused) return open();
  unawaited(
    window.quietly(() async {
      open();
      await WinWindow.drawn();
    }),
  );
}
