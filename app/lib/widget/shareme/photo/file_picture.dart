import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_size_getter/file_input.dart';
import 'package:image_size_getter/image_size_getter.dart' show ImageSizeGetter;
import 'package:localsend_app/util/native/shell_picture.dart';
import 'package:localsend_isolates/model/file_type.dart';

/// The picture of a file on this computer: the photo itself, or a frame of the video. Decoded just large enough to cover [box] (in physical
/// pixels), the way it is meant to be seen (phones save photos lying on their side and note how to turn them).
@immutable
class FilePicture extends ImageProvider<FilePicture> {
  final String path;
  final bool video;
  final Size box;

  /// Tells files apart that were saved under the same name one after the other
  final String? id;

  const FilePicture(this.path, {required this.video, required this.box, this.id});

  /// Null for files that have no picture
  static FilePicture? of(String path, FileType type, Size box, {String? id}) => switch (type) {
    FileType.image || FileType.video => FilePicture(path, video: type == FileType.video, box: box, id: id),
    _ => null,
  };

  @override
  Future<FilePicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(FilePicture key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    ui.Image? image;
    Object? failure;
    if (!video) {
      try {
        image = await _decode();
      } catch (e) {
        failure = e;
      }
    }
    image ??= await shellPicture(path, pixels: math.max(box.width, box.height).ceil());
    if (image == null) throw StateError('No picture for this file ($failure)');
    return ImageInfo(image: image, debugLabel: 'FilePicture');
  }

  Future<ui.Image> _decode() async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = math.max(box.width / width, box.height / height);
        if (scale >= 1) return const ui.TargetImageSize();
        return ui.TargetImageSize(width: math.max(1, (width * scale).round()), height: math.max(1, (height * scale).round()));
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// The decoded picture, for whoever needs its shape before showing it. The caller disposes of it. Null if there is none.
  Future<ui.Image?> read() async {
    try {
      final info = await _load();
      return info.image;
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) => other is FilePicture && other.path == path && other.id == id && other.video == video && other.box == box;

  @override
  int get hashCode => Object.hash(path, id, video, box);

  @override
  String toString() => 'FilePicture($box)';
}

/// The shape of a photo, its width by its height, from the first bytes of the file: known long before the photo itself. Null if they don't
/// say (videos, HEIC). Reads from the disk right away, so better in an isolate.
double? pictureShape(String path) {
  try {
    final size = ImageSizeGetter.getSizeResult(FileInput(File(path))).size;
    if (size.width <= 0 || size.height <= 0) return null;
    return size.needRotate ? size.height / size.width : size.width / size.height;
  } catch (_) {
    return null;
  }
}
