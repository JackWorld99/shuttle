import 'dart:async';

import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

// Shuttle: "try again now" for whatever waits until a device can be reached: the attempts to continue an interrupted send
// (send_provider.dart) and the presence checks of "my devices" (home_page.dart).
//
// Measured with real Wi-Fi loss (docs/wifi-test-2026-11-28.md): when the phone's Wi-Fi came back, it had its address after
// 7 s, but its own connections to the PC only went through about 24 s after the Wi-Fi was turned on, once even minutes later
// (while the PC could already reach the phone). Waiting for the next fixed delay (3, 6, 12, 25, 50 s) or the next presence round
// (every minute for an offline device with queued items, 5 minutes otherwise) then cost 1 to 5 minutes. So the waits end early:
// - when this device's addresses change (Wi-Fi back, another network, Tailscale up or down): right away and again at
//   [networkWakeTimes], because connections often only get through some seconds after the address is there;
// - when a device is confirmed again (it announced itself, answered, or asked us): for that device, right away, at the address
//   it was just confirmed at. A transfer that lost its connection continues there, so it also follows a device that moved
//   (left the Wi-Fi for mobile data and Tailscale, or got a new LAN address) instead of retrying the old address until
//   "Continue sending" is offered.

/// After this device's addresses changed, everything waiting is woken at these times (counted from the change)
const networkWakeTimes = [Duration.zero, Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 30)];

final reconnectWakeProvider = Provider((ref) => ReconnectWake());

class ReconnectWake {
  /// When to wake after a network change ([networkWakeTimes]; tests shorten them)
  final List<Duration> times;

  ReconnectWake({this.times = networkWakeTimes});

  final _wakes = StreamController<Device?>.broadcast();
  final _timers = <Timer>[];

  /// `null`: this device's network changed, so every device may be reachable again; otherwise a device that was just confirmed
  /// again, with the address it was confirmed at
  Stream<Device?> get wakes => _wakes.stream;

  /// This device's addresses changed: wakes now and at the other [times]; a new change starts them over
  void networkChanged() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    for (final delay in times) {
      if (delay == Duration.zero) {
        _wakes.add(null);
      } else {
        _timers.add(Timer(delay, () => _wakes.add(null)));
      }
    }
  }

  /// [device] was confirmed again at its address ([Device.ip]): whatever waits for it may try now, there
  void deviceConfirmed(Device device) => _wakes.add(device);
}
