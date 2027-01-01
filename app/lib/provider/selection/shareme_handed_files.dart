import 'dart:io';

import 'package:file_selector/file_selector.dart' show XFile;
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Shuttle: files dropped onto the window. They go out right away, so they are kept apart from what was pasted and still waits for "Send".
final droppedFilesProvider = ReduxProvider<SelectedSendingFilesNotifier, List<CrossFile>>((ref) {
  return SelectedSendingFilesNotifier();
});

/// Shuttle: takes everything out of the selection and returns it. From then on it belongs to the send. Unlike [ClearSelectionAction] it
/// leaves the cache alone: what was shared from another app is a copy in there.
class TakeSelectionAction extends ReduxActionWithResult<SelectedSendingFilesNotifier, List<CrossFile>, List<CrossFile>> {
  @override
  (List<CrossFile>, List<CrossFile>) reduce() => (const [], state);
}

/// Shuttle: adds [items] the way they are on the disk, a folder with everything in it. What isn't there any more is left out.
Future<void> addFilesAndFolders(Dispatcher<SelectedSendingFilesNotifier, List<CrossFile>> selection, Iterable<XFile> items) async {
  final files = <XFile>[];
  for (final item in items) {
    switch (await FileSystemEntity.type(item.path)) {
      case FileSystemEntityType.directory:
        await selection.dispatchAsync(AddDirectoryAction(item.path));
      case FileSystemEntityType.notFound:
        break;
      default:
        files.add(item);
    }
  }
  if (files.isNotEmpty) await selection.dispatchAsync(AddFilesAction(files: files, converter: CrossFileConverters.convertXFile));
}
