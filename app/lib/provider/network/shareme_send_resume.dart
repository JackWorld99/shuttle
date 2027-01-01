// Shuttle: continuing interrupted transfers (resume), sending side: what the send page needs to know about it.
// The logic is in send_provider.dart. See docs/resume-transfer-design.md in the project folder.

import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:refena_flutter/refena_flutter.dart';

/// Delays between the automatic attempts to continue after a lost connection: about 2 minutes in all, which covers a
/// Wi-Fi hiccup, a router restart or Tailscale reconnecting. After that, "Continue sending" is offered.
const defaultContinueDelays = [
  Duration(seconds: 3),
  Duration(seconds: 6),
  Duration(seconds: 12),
  Duration(seconds: 25),
  Duration(seconds: 50),
];

/// The delays in use ([defaultContinueDelays]; tests shorten them).
List<Duration> continueDelays = defaultContinueDelays;

// Shuttle: an upload that stopped moving in the middle of a file is given up as soon as there is evidence that its connection
// is dead, instead of only after the upload's own stall timeout (30 s, uploadStallTimeout). Measured 2026-11-28: after a Wi-Fi
// drop most of the time to continue went into those 30 s (no reset arrives when the network just disappears). Evidence:
// - this device lost the address it reached the receiver from (its Wi-Fi went away): [stuckPathGoneAfter]
// - the receiver got in touch from another address (left the Wi-Fi for Tailscale, got a new address): [stuckMovedAfter]
// - the receiver answers when asked over a new connection while the upload still doesn't move (the old connection died
//   without a reset): asked after [stuckAskAfter], again every [stuckAskAfter] while it stays stuck
// Only once the upload has moved since it started: a continued upload first waits while the receiver reads back the part it
// already has (seconds for a large file), which is not a dead connection. Giving up a live connection would cost the same
// read-back again, so the evidence has to be real; without any, the 30 s stall timeout still applies. Variables so tests can
// shorten them.
Duration stuckWatchTick = const Duration(seconds: 1);
Duration stuckPathGoneAfter = const Duration(seconds: 2);
Duration stuckMovedAfter = const Duration(seconds: 3);
Duration stuckAskAfter = const Duration(seconds: 6);

/// While waiting to continue, the receiver is asked this often whether it is there, each ask waiting at most
/// [continueAskTimeout]; its answer starts the next attempt at once (variables so tests can shorten them)
Duration continueAskEvery = const Duration(seconds: 2);
Duration continueAskTimeout = const Duration(seconds: 2);

/// The first request of a send to one of "my devices": unanswered for this long, the receiver is asked at every address it is known
/// by, and again every so often until it answers somewhere (its user may just be deciding, or it can't be reached at this address).
/// Each time it has [lookTimeout] to answer. Variables so tests can shorten them.
Duration lookElsewhereAfter = const Duration(seconds: 1);
Duration lookTimeout = const Duration(seconds: 2);

/// Without any answer from anywhere for this long (which is after it has been asked twice), it isn't there. A connection to a device
/// that is switched off takes 10 s to fail, and for that long the send would only have said that it is connecting.
Duration noAnswerAfter = const Duration(milliseconds: 4500);

/// Whether this device no longer has the address it most likely reached [receiverIp] from when the upload started: for a LAN
/// address, the local addresses in the same /24 subnet ([before]) are all gone ([now]); for a Tailscale address, this device
/// had a Tailscale address and has none now. Otherwise unknown (false): e.g. a larger company subnet, or loopback.
bool connectionPathGone(String receiverIp, {required Iterable<String> before, required Iterable<String> now}) {
  if (isTailscaleIp(receiverIp)) return before.any(isTailscaleIp) && !now.any(isTailscaleIp);
  final parts = receiverIp.split('.');
  if (parts.length != 4) return false;
  final subnet = '${parts.take(3).join('.')}.';
  final used = before.where((ip) => ip.startsWith(subnet)).toList();
  return used.isNotEmpty && !used.any(now.contains);
}

/// The resume state of one send session.
class SendResume {
  /// The receiver can continue interrupted uploads (it answered Shuttle's resume extension).
  bool supported = false;

  /// The offset each file starts at, as the receiver named it in its latest answer.
  Map<String, int> offsets = {};

  /// The files whose upload was interrupted by a lost connection, to be continued.
  final Set<String> interrupted = {};

  /// The PIN the receiver asked for, so a continuation does not ask again.
  String? pin;

  /// The number of the automatic attempt to continue that is running, or `null`.
  int? reconnectAttempt;

  /// The automatic attempts are over: "Continue sending" continues the interrupted files.
  bool canContinue = false;

  /// The bytes the receiver already had when the latest answer came (for "Continuing from 63%").
  int continuedBytes = 0;
}

final sendResumeProvider = ChangeNotifierProvider((ref) => SendResumeNotifier());

/// The resume state of the send sessions, by session ID.
class SendResumeNotifier extends ChangeNotifier {
  final _sessions = <String, SendResume>{};

  SendResume? get(String sessionId) => _sessions[sessionId];

  SendResume ensure(String sessionId) => _sessions.putIfAbsent(sessionId, SendResume.new);

  /// Applies [change] and lets the pages rebuild.
  void update(String sessionId, void Function(SendResume resume) change) {
    change(ensure(sessionId));
    notifyListeners();
  }

  void remove(String sessionId) {
    if (_sessions.remove(sessionId) != null) notifyListeners();
  }
}
