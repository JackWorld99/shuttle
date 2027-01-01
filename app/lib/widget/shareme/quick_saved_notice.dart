import 'dart:async';
import 'dart:io';

import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/open_folder.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:routerino/routerino.dart';

/// Shuttle: notice shown after an automatic receive (files from "My devices" are accepted directly).
///
/// Replaces LocalSend's "Open file? Open / Show in folder / Close (5)" dialog, whose style didn't match the rest of the app: the last thing
/// of what came, what it is and who sent it, with a single button. It goes away after 8 seconds and blocks nothing.
/// - Desktop: open the folder (with the file selected)
/// - Phone: saved to the gallery → view in the gallery; otherwise → open
///
/// What is in the gallery comes without a path.
void showQuickSavedNotice({required String senderAlias, required List<FilmFrame> files}) {
  final context = Routerino.context;
  final last = files.last;
  final desktop = checkPlatformIsDesktop();
  final String label;
  final Future<void> Function() action;
  if (last.inGallery) {
    label = t.shareme.receive.viewInGallery;
    action = () => android_channel.openGallery(uri: last.galleryUri);
  } else if (desktop) {
    final file = File(last.path!);
    label = t.shareme.receive.openFolder;
    action = () => openFolder(folderPath: file.parent.path, fileName: file.uri.pathSegments.last);
  } else {
    label = t.shareme.receive.open;
    action = () => openFile(context, last.fileType, last.path!);
  }

  showNotice(
    context,
    framesTitle(files),
    note: t.shareme.home.fromName(name: senderAlias),
    picture: FileThumb(frame: last, size: 42, radius: 12),
    action: label,
    onAction: action,
    // On the desktop, a click on the picture could just as well mean the picture
    tapAnywhere: !desktop,
    duration: const Duration(seconds: 8),
  );
}
