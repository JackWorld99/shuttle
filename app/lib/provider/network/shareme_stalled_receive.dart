// Shuttle: asking the sender of an incoming transfer that gets no data whether it is there (used by receive_controller.dart).
//
// Measured 2026-12-04 (docs/disconnect-speedup-2026-12-04.md): after the phone's Wi-Fi came back from a 20 s cut, its attempts to
// continue sending to the PC failed with "No route to host" for 14 s, until the PC happened to ask it something (a presence
// round): the phone could not find the PC's hardware address until the PC sent it something. The receiver's request is meant to
// do that sooner, and it also tells a sender waiting to continue to try now (ReconnectWake). So once nothing arrived for a few
// seconds, the receiver asks.

import 'dart:async';

import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';

// Variables so tests can shorten them
/// How often the incoming transfer is looked at
Duration receiveStallTick = const Duration(seconds: 1);

/// After this long without data, its sender is asked whether it is there...
Duration receiveAskAfter = const Duration(seconds: 4);

/// ...this often, each ask waiting at most [receiveAskTimeout]...
Duration receiveAskEvery = const Duration(seconds: 3);
Duration receiveAskTimeout = const Duration(seconds: 2);

/// ...for at most this long (the sender tries to continue for about 1.5 minutes, then offers "Continue sending")
Duration receiveAskFor = const Duration(minutes: 2);

/// The incoming transfer being received: its sender, and how long it got no data (null: nothing arrived yet)
typedef ReceivingNow = ({Device sender, Duration? idle});

/// Whether an incoming transfer in [status] is watched: while it is being received, and after its connection was lost with the part
/// that arrived kept ([interrupted]): it then shows as finished with errors, but the sender continues it once it can reach this
/// device again.
bool watchesReceive(SessionStatus status, {required bool interrupted}) =>
    status == SessionStatus.sending || (interrupted && status == SessionStatus.finishedWithErrors);

class StalledReceiveWatch {
  /// The incoming transfer being received now, or null when there is none
  final ReceivingNow? Function() current;

  /// Whether [fingerprint] belongs to one of "my devices": only they are asked
  final bool Function(String fingerprint) isMine;

  /// Asks [sender] whether it is there
  final Future<void> Function(Device sender) ask;

  final DateTime Function() _clock;

  StalledReceiveWatch({required this.current, required this.isMine, required this.ask, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  Timer? _timer;

  /// Since when the transfer gets no data (from then on its sender is asked); null while data arrives
  DateTime? _since;
  DateTime? _lastAsk;
  bool _asking = false;

  bool get watching => _timer != null;

  /// Starts watching (an upload started); it stops by itself once nothing is being received
  void start() => _timer ??= Timer.periodic(receiveStallTick, (_) => check());

  void stop() {
    _timer?.cancel();
    _timer = null;
    _since = null;
    _lastAsk = null;
  }

  /// One look: asks the sender if the transfer got no data for [receiveAskAfter] and the last ask was [receiveAskEvery] ago, for
  /// at most [receiveAskFor]. True if it asked now.
  bool check() {
    final receiving = current();
    if (receiving == null) {
      stop();
      return false;
    }
    final idle = receiving.idle;
    if (idle == null || idle < receiveAskAfter) {
      _since = null;
      return false;
    }
    final now = _clock();
    final since = _since ??= now;
    if (_asking || now.difference(since) > receiveAskFor) return false;
    final last = _lastAsk;
    if (last != null && now.difference(last) < receiveAskEvery) return false;
    final sender = receiving.sender;
    // Encrypted only: the request is pinned to the sender's certificate, so nobody else at its address is asked
    if (!sender.https || !isMine(sender.fingerprint)) return false;
    _lastAsk = now;
    _asking = true;
    unawaited(ask(sender).onError((_, _) {}).whenComplete(() => _asking = false));
    return true;
  }
}
