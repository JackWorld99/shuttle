import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:pasteboard/pasteboard.dart';

final _logger = Logger('Clipboard');

/// Copies files, so they can be pasted into a chat, a mail or a folder. A single picture can also be pasted as a picture (Paint, Word), and
/// the right way up. False if it didn't work.
Future<bool> copyFiles(List<String> paths) async {
  if (paths.isEmpty) return false;
  try {
    if (checkPlatform([TargetPlatform.windows])) return await _copyOnWindows(paths);
    return await Pasteboard.writeFiles(paths);
  } catch (e) {
    _logger.warning('Could not copy the files', e);
    return false;
  }
}

/// False if another program holds the clipboard.
Future<bool> copyText(String text) async {
  for (final wait in const [Duration.zero, Duration(milliseconds: 40), Duration(milliseconds: 150)]) {
    try {
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } catch (e) {
      _logger.warning('Could not copy the text', e);
    }
  }
  return false;
}

typedef _CopyNative = Int32 Function(Pointer<Utf16> files, Pointer<Utf16> picture);
typedef _Copy = int Function(Pointer<Utf16> files, Pointer<Utf16> picture);

/// Formats Windows can always read
const _pictures = {'jpg', 'jpeg', 'png', 'bmp', 'gif', 'webp'};

Future<bool> _copyOnWindows(List<String> paths) async {
  final files = [for (final p in paths) p.replaceAll('/', '\\')];
  final first = files.first;
  final picture = files.length == 1 && _pictures.contains(first.substring(first.lastIndexOf('.') + 1).toLowerCase()) ? first : null;
  // Another program may keep the clipboard to itself for a moment
  return Isolate.run(() => _copyNow(files, picture), debugName: 'copyFiles');
}

/// windows/runner/shareme_clipboard.cpp
bool _copyNow(List<String> files, String? picture) {
  final copy = DynamicLibrary.executable().lookupFunction<_CopyNative, _Copy>('ShuttleCopyFiles');
  return using((arena) {
    // toNativeUtf16 adds the null character that ends the list
    final list = '${files.join('\u0000')}\u0000'.toNativeUtf16(allocator: arena);
    return copy(list, picture == null ? nullptr : picture.toNativeUtf16(allocator: arena)) == 1;
  });
}
