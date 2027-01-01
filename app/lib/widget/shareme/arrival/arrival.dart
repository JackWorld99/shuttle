import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/photo/file_picture.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';

/// Shuttle: something one of my devices sent, the way the popup shows it: as itself.
@immutable
sealed class Arrival {
  /// What it came from
  final DeviceType? from;

  const Arrival({required this.from});

  /// Still coming
  bool get moving => false;
}

/// What its button does.
enum ArrivalOpens {
  file,

  /// Several files, or one that runs a program: they are shown in their folder
  folder,

  /// Nothing has arrived
  nothing,
}

/// A file that has arrived.
@immutable
class ArrivedFile {
  final String path;
  final String name;
  final FileType type;
  final int size;

  const ArrivedFile({required this.path, required this.name, required this.type, required this.size});
}

/// A photo, or a frame of a video, ready to be shown.
class ArrivedPicture {
  final ui.Image image;
  final bool video;

  const ArrivedPicture(this.image, {this.video = false});

  double get ratio => image.width / image.height;

  /// The largest the popup shows it
  static const _box = Size(_photoWidth, _photoTall);

  static Future<ArrivedPicture?> load(ArrivedFile file, {required double pixelRatio, Size box = _box}) async {
    final image = await FilePicture.of(file.path, file.type, box * pixelRatio)?.read();
    return image == null ? null : ArrivedPicture(image, video: file.type == FileType.video);
  }
}

/// How it went, next to the picture of the device.
@immutable
class ArrivalNote {
  final String text;

  /// Something is missing
  final bool warn;

  const ArrivalNote(this.text, {this.warn = false});
}

/// How far something is that takes longer.
@immutable
class ArrivalPace {
  /// 0 to 1
  final double part;
  final Duration? left;

  /// Nothing has come for a while
  final bool lost;

  const ArrivalPace({required this.part, this.left, this.lost = false});
}

/// Photos and videos: one in its own shape, several side by side. While they are on their way ([pace]) they light up as they come.
class PictureArrival extends Arrival {
  /// The first ones; null where one is still missing
  final List<ArrivedPicture?> pictures;

  /// All of them, other files among them included
  final int count;
  final ArrivalPace? pace;
  final ArrivalNote? note;

  /// Not in the shape of the picture but in that of [stageSize]: it was there before the picture was
  final bool staged;

  /// Of the only picture, known before the picture itself is there
  final double? shape;
  final ArrivalOpens opens;

  const PictureArrival({
    required this.pictures,
    required this.count,
    this.pace,
    this.note,
    this.staged = false,
    this.shape,
    this.opens = ArrivalOpens.file,
    required super.from,
  });

  @override
  bool get moving => pace != null;

  /// Side by side
  static const strips = 3;
}

/// A text or a link.
class TextArrival extends Arrival {
  final String text;
  final Uri? link;

  /// False if it waited at the sender for a while (something else may have been copied since), or if copying is switched off
  final bool copied;

  const TextArrival({required this.text, this.link, this.copied = true, required super.from});
}

/// Other files.
class FileArrival extends Arrival {
  final String name;
  final FileType type;
  final int count;
  final int size;
  final ArrivalPace? pace;
  final ArrivalNote? note;
  final ArrivalOpens opens;

  const FileArrival({
    required this.name,
    required this.type,
    required this.count,
    required this.size,
    this.pace,
    this.note,
    this.opens = ArrivalOpens.file,
    required super.from,
  });

  @override
  bool get moving => pace != null;
}

// ───── Sizes, in logical pixels ─────

const _photoWidth = 384.0;
const _photoTall = 430.0;

/// Several photos, and whatever is on its way without a shape yet
const stageSize = Size(384, 300);
const cardWidth = 374.0;

/// A photo in its own shape: as wide as the popup allows, or as tall. Very long ones are cropped.
Size photoSize(double ratio) {
  // Phone screenshots get a little more height than photos, or they would be too narrow for the buttons
  final tall = ratio <= 0.6
      ? _photoTall
      : ratio >= 0.75
      ? 400.0
      : ui.lerpDouble(_photoTall, 400, (ratio - 0.6) / 0.15)!;
  final width = math.min(_photoWidth, tall * ratio);
  if (width < 246) return Size(246, tall);
  return Size(width.roundToDouble(), math.max(216, (width / ratio).roundToDouble()));
}

/// The text of a [TextArrival]: short ones are large, long ones get more lines
({TextStyle style, int lines}) arrivalTextStyle(TextArrival arrival) {
  if (arrival.link != null) return (style: ShareMeText.body.copyWith(fontSize: 21, height: 1.4, fontWeight: FontWeight.w600), lines: 1);
  final length = arrival.text.runes.length;
  if (length <= 10 && !arrival.text.contains('\n')) {
    return (style: ShareMeText.body.copyWith(fontSize: 29, height: 1.4, fontWeight: FontWeight.w600), lines: 1);
  }
  if (length <= 48) return (style: ShareMeText.body.copyWith(fontSize: 21, height: 1.5), lines: 4);
  return (style: ShareMeText.body.copyWith(fontSize: 17, height: 1.55), lines: 7);
}

TextStyle arrivalLinkStyle() => ShareMeText.body.copyWith(fontSize: 14, height: 1.5);

/// Room around the text of a [TextArrival]
const arrivalTextPadding = EdgeInsets.fromLTRB(20, 17, 50, 0);
const arrivalRowHeight = 69.0;

/// [sansFamily]: the font of the app, for texts
Size arrivalSize(Arrival arrival, {required TextScaler textScaler, String? sansFamily}) {
  double high(String text, TextStyle style, int lines, double width) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontFamily: sansFamily),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  switch (arrival) {
    case PictureArrival():
      final shape = arrival.pictures.length == 1 ? arrival.pictures.first?.ratio ?? arrival.shape : null;
      return arrival.staged || arrival.pace != null || shape == null ? stageSize : photoSize(shape);
    case TextArrival():
      final width = cardWidth - arrivalTextPadding.horizontal;
      final (:style, :lines) = arrivalTextStyle(arrival);
      final link = arrival.link;
      final height = link == null
          ? high(arrival.text.trim(), style, lines, width)
          : high(link.host, style, 1, width) + high(arrival.text.trim(), arrivalLinkStyle(), 2, width);
      return Size(cardWidth, (arrivalTextPadding.top + height + arrivalRowHeight).ceilToDouble());
    case FileArrival():
      final more = 60 * (textScaler.scale(10) / 10 - 1);
      return Size(cardWidth, (146 + math.max(0, more)).ceilToDouble());
  }
}
