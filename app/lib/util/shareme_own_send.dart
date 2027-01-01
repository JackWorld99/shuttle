import 'package:collection/collection.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/pages/shareme_send_page.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart' show QueueWait;
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_status.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

// Shuttle: sends to one of my own devices, which the home screen shows by itself, without the send page. What the phone and the PC have
// in common there.

/// Sends that are over by then don't show any progress, only that everything has arrived. Up to a second doesn't feel like waiting, and
/// most single photos need less, also over a slow Wi-Fi: their progress would only flash up.
const ownSendMoment = Duration(seconds: 1);

/// "Delivered" stays for so long
const ownSendDelivered = Duration(milliseconds: 1900);

bool isSendRunning(SendSessionState s) => s.status == SessionStatus.waiting || s.status == SessionStatus.sending;

/// Something is on its way to this device already. It takes one send at a time.
bool isSendingTo(Ref ref, String fingerprint) => ref.read(sendProvider).values.any((s) => s.target.fingerprint == fingerprint && isSendRunning(s));

/// The device, once it is found. Null if it is away after all: it isn't there, and nobody is [looking] for it (any more).
Future<Device?> findOwnDevice(Ref ref, String fingerprint, {required bool Function() looking}) async {
  for (;;) {
    final device = ref.read(sendTabVmProvider).nearbyDevices.firstWhereOrNull((d) => d.fingerprint == fingerprint && d.ip != null);
    if (device != null || !looking()) return device;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

bool hasArrived(QueueSendResult? result) {
  if (result == null || result.state.status != SessionStatus.finished) return false;
  final files = result.state.files.values;
  // A text travels inside the request itself, so there is no file to finish
  final text = files.length == 1 && files.first.file.fileType == FileType.text && files.first.file.preview != null;
  return text || result.statuses.values.any((s) => s == FileStatus.finished);
}

/// For a send that has ended without arriving. [queue] puts what was to be sent into the queue.
Future<void> tellNotArrived(
  Ref ref,
  QueueSendResult? result, {
  required String sessionId,
  required String name,
  required void Function(String text) say,
  required Future<void> Function(QueueWait until) queue,
}) async {
  final notifier = ref.notifier(sendProvider);
  if (SmSendPage.isOpen(sessionId)) return; // it says so itself
  if (ref.read(sendProvider)[sessionId] == null) {
    // Closed already. If it was still running then, I have stopped it myself; otherwise the receiver took none of it.
    if (result == null || !isSendRunning(result.state)) say(t.shareme.send.declined(name: name));
    return;
  }
  if (result?.state.status == SessionStatus.canceledBySender) {
    notifier.closeSession(sessionId);
    return;
  }
  final busy = result?.state.status == SessionStatus.recipientBusy;
  if (busy || (result?.state.unanswered ?? false)) {
    // The list was behind, or someone else is sending to it: the same as if that had been known before
    notifier.closeSession(sessionId, recordHistory: false);
    await queue(busy ? QueueWait.free : QueueWait.back);
    return;
  }
  // Says why, tries again by itself and puts it into the queue if that doesn't help
  notifier.setBackground(sessionId, false);
  await Routerino.context.push(() => SmSendPage(sessionId: sessionId));
}
