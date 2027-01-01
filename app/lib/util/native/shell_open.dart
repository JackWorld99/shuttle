import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:win32/win32.dart';

// Shuttle: other programs open files and links, and the app doesn't wait for them.
//
// Windows only answers once the other program has started, which can take it seconds, or once the user has chosen one, if none is known for
// this kind of file. Asked on the thread of the window, as the plugins do, everything stands still meanwhile, and a popup that is on its way
// out stops halfway. Electron and Chromium ask on a thread of their own too (shell/common/platform_util_win.cc, ui/base/win/shell.cc).

/// Opens a file or a folder with the program that is there for it. False if it can't be opened.
Future<bool> openPath(String path) async {
  if (!checkPlatform([TargetPlatform.windows])) return (await OpenFile.open(path)).type == ResultType.done;
  final item = path.replaceAll('/', '\\');
  return askOnce(item, () => Isolate.run(() => _open(item, isPath: true), debugName: 'open'));
}

/// Opens a link in the browser.
Future<bool> openLink(Uri link) async {
  if (!checkPlatform([TargetPlatform.windows])) return launchUrl(link, mode: LaunchMode.externalApplication);
  final address = link.toString();
  return askOnce(address, () => Isolate.run(() => _open(address, isPath: false), debugName: 'open'));
}

final _asked = <String>{};
const _twice = Duration(milliseconds: 600);

/// Whoever is used to Explorer clicks twice and means it once: while [ask] is under way for the same thing, and for a moment after that, it
/// isn't asked again.
@visibleForTesting
Future<bool> askOnce(String what, Future<bool> Function() ask) async {
  if (!_asked.add(what)) return true;
  try {
    return await ask();
  } finally {
    Timer(_twice, () => _asked.remove(what));
  }
}

// shellapi.h
const _maskIdList = 0x4;
const _maskNoAsync = 0x100;
const _maskNoUi = 0x400;

bool _open(String what, {required bool isPath}) {
  // Some programs are asked by COM, on a thread that is prepared like this one
  final started = SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE));
  try {
    return using((arena) {
      final name = what.toNativeUtf16(allocator: arena);
      final info = arena<SHELLEXECUTEINFO>();
      info.ref
        ..cbSize = sizeOf<SHELLEXECUTEINFO>()
        // The thread is gone right after this: nothing can be left for later
        ..fMask = _maskNoAsync | _maskNoUi
        ..lpVerb = 'open'.toNativeUtf16(allocator: arena)
        ..nShow = SW_SHOWNORMAL;
      if (!isPath) {
        info.ref.lpFile = name;
        return ShellExecuteEx(info) != 0;
      }
      // By name, Windows would take "report" for "report.exe" if there is one next to it, and run it
      final item = arena<Pointer>();
      if (FAILED(_parseName(name, nullptr, item, 0, nullptr)) || item.value == nullptr) return false;
      try {
        info.ref
          ..fMask |= _maskIdList
          ..lpIDList = item.value;
        return ShellExecuteEx(info) != 0;
      } finally {
        CoTaskMemFree(item.value);
      }
    });
  } finally {
    if (started) CoUninitialize();
  }
}

typedef _ParseNameNative = Int32 Function(Pointer<Utf16> name, Pointer context, Pointer<Pointer> item, Uint32 asked, Pointer<Uint32> answer);
typedef _ParseName = int Function(Pointer<Utf16> name, Pointer context, Pointer<Pointer> item, int asked, Pointer<Uint32> answer);

final _parseName = DynamicLibrary.open('shell32.dll').lookupFunction<_ParseNameNative, _ParseName>('SHParseDisplayName');
