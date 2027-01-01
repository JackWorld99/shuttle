import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_isolates/model/file_status.dart';

/// How far a running send is: the part that is sent (0 to 1), bytes per second and the time left (null until it can be told). Files
/// the receiver didn't want don't count.
({double sent, double speed, Duration? left}) sendPace(SendSessionState session, FileTransferNotifier transfers) {
  var total = 0;
  var current = 0;
  for (final f in session.files.values) {
    if (transfers.getStatus(sessionId: session.sessionId, fileId: f.file.id) == FileStatus.skipped) continue;
    total += f.file.size;
    current += (transfers.getProgress(sessionId: session.sessionId, fileId: f.file.id) * f.file.size).round();
  }
  final start = session.startTime;
  final elapsed = start == null ? 0 : DateTime.now().millisecondsSinceEpoch - start;
  final speed = elapsed > 500 ? current / (elapsed / 1000) : 0.0;
  return (
    sent: total == 0 ? 0.0 : (current / total).clamp(0.0, 1.0),
    speed: speed,
    left: speed > 0 ? Duration(seconds: ((total - current) / speed).round()) : null,
  );
}
