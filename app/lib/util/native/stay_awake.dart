import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Shuttle: the device doesn't fall asleep while something is on its way. There is only one switch for that, so it stays on until the last
/// of those who asked for it is done: a short transfer must not send the device to sleep under a long one.
///
/// Does nothing on Android, where a foreground service keeps transfers going.
class StayAwake {
  StayAwake._();

  static int _asking = 0;

  /// To be followed by one [end]
  static void begin() {
    if (_asking++ == 0) _turn(on: true);
  }

  static void end() {
    if (_asking > 0 && --_asking == 0) _turn(on: false);
  }

  static void _turn({required bool on}) {
    if (checkPlatform([TargetPlatform.android])) return;
    unawaited((on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}));
  }
}
