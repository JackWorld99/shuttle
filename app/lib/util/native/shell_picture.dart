import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:win32/win32.dart';

final _logger = Logger('ShellPicture');

/// Shuttle: the picture Windows shows for a file in Explorer: a frame of a video, or a photo in a format Flutter can't read (HEIC). Null if
/// Windows has none either, or takes too long. [pixels] is the length of the longer side.
Future<ui.Image?> shellPicture(String path, {required int pixels}) async {
  if (!checkPlatform([TargetPlatform.windows])) return null;
  try {
    final raw = await Isolate.run(() => _read(path, pixels), debugName: 'shellPicture').timeout(const Duration(seconds: 4), onTimeout: () => null);
    if (raw == null) return null;
    final image = Completer<ui.Image>();
    ui.decodeImageFromPixels(raw.bytes.materialize().asUint8List(), raw.width, raw.height, ui.PixelFormat.bgra8888, image.complete);
    return await image.future;
  } catch (e) {
    _logger.warning('No picture from Windows', e);
    return null;
  }
}

typedef _Raw = ({int width, int height, TransferableTypedData bytes});

/// In one go: COM belongs to the thread it was started on, and an isolate may continue on another one after waiting
_Raw? _read(String path, int pixels) {
  final started = SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED));
  try {
    return using((arena) {
      final factory = arena<COMObject>();
      final name = path.replaceAll('/', '\\').toNativeUtf16(allocator: arena);
      final id = GUIDFromString(IID_IShellItemImageFactory, allocator: arena);
      if (FAILED(SHCreateItemFromParsingName(name, nullptr, id, factory.cast()))) return null;
      final item = IShellItemImageFactory(factory)..detach();
      final bitmap = arena<IntPtr>();
      final size = arena<SIZE>()
        ..ref.cx = pixels
        ..ref.cy = pixels;
      final result = item.getImage(size.ref, SIIGBF_THUMBNAILONLY, bitmap);
      item.release();
      if (FAILED(result) || bitmap.value == 0) return null;
      try {
        return _pixels(arena, bitmap.value);
      } finally {
        DeleteObject(bitmap.value);
      }
    });
  } finally {
    if (started) CoUninitialize();
  }
}

_Raw? _pixels(Arena arena, int bitmap) {
  final info = arena<BITMAP>();
  if (GetObject(bitmap, sizeOf<BITMAP>(), info) == 0) return null;
  final width = info.ref.bmWidth;
  final height = info.ref.bmHeight.abs();
  if (width <= 0 || height <= 0) return null;
  final header = arena<BITMAPINFO>();
  header.ref.bmiHeader
    ..biSize = sizeOf<BITMAPINFOHEADER>()
    ..biWidth = width
    ..biHeight =
        -height // from top to bottom
    ..biPlanes = 1
    ..biBitCount = 32
    ..biCompression = BI_RGB;
  final native = arena<Uint8>(width * height * 4);
  final screen = GetDC(NULL);
  final lines = GetDIBits(screen, bitmap, 0, height, native, header, DIB_RGB_COLORS);
  ReleaseDC(NULL, screen);
  if (lines != height) return null;
  final bytes = Uint8List.fromList(native.asTypedList(width * height * 4));
  // Pictures without transparency may come with 0 instead of 255 for it
  var clear = true;
  for (var i = 3; i < bytes.length && clear; i += 4) {
    clear = bytes[i] == 0;
  }
  if (clear) {
    for (var i = 3; i < bytes.length; i += 4) {
      bytes[i] = 255;
    }
  }
  return (width: width, height: height, bytes: TransferableTypedData.fromList([bytes]));
}
