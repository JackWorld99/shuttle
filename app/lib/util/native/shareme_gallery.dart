import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/shareme_newest_first.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart' hide ChangeNotifier;
import 'package:wechat_assets_picker/wechat_assets_picker.dart'; // re-exports photo_manager (LocalSend uses it the same way)

final _logger = Logger('Gallery');

/// A photo or video of the phone's gallery, as the home screen shows it.
abstract class Shot {
  const Shot();

  String get id;
  bool get isVideo;

  /// Of a video
  Duration get length;

  /// Width divided by height, the right way up
  double get ratio;

  /// Much taller than any screen: a screenshot that was scrolled along. Its beginning stands for it, in the shape of a normal screenshot
  /// ([longRatio]): all of it would be a strip nobody can read.
  bool get isLong => ratio < 0.4;

  static const longRatio = 0.45;

  String? get name;

  /// When it came into the gallery
  DateTime get time;

  /// Taken with this phone's camera or a screenshot of it, as far as the folder tells
  bool get ownFolder;

  /// Another number once the photo itself has been changed (cropped, turned): it looks different then
  int get version => 0;

  /// The picture (a video's first frame), just large enough to cover [pixels]
  ImageProvider picture(Size pixels);

  /// A small one that is there at once: for the tiles, and to stand in for the large picture until that is there. It can be smaller than
  /// a tile, see `SmallShot`.
  ImageProvider get small => picture(const Size(200, 200));

  Future<CrossFile> toFile();

  @override
  bool operator ==(Object other) => other is Shot && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

enum GalleryAccess {
  /// Not allowed (yet)
  none,

  /// Only what the user picked in the system's dialog (Android 14, iOS)
  some,
  all,
}

class Album {
  final String id;
  final String name;
  final int count;

  const Album({required this.id, required this.name, required this.count});
}

/// The phone's gallery. An interface so that tests and previews can bring their own pictures.
abstract class Gallery {
  /// What Shuttle may see. Doesn't ask.
  Future<GalleryAccess> access();

  /// Asks for access, or opens the system settings where the system doesn't ask any more.
  Future<GalleryAccess> ask();

  /// With [GalleryAccess.some]: lets the user pick more photos
  Future<void> chooseMore();

  /// Newest first, [count] from [start]; of the whole gallery or of one [album]
  Future<List<Shot>> newest({required int start, required int count, Album? album});

  /// Whether [shot] is still there
  Future<bool> has(Shot shot);

  /// Albums with something in them, without the whole gallery itself
  Future<List<Album>> albums();

  /// Something was added, changed or removed
  Stream<void> get changes;
}

final galleryProvider = Provider<Gallery>((ref) => PhoneGallery());

/// How many of the newest photos the home screen reads
const homeShots = 60;

/// How the photos are asked for everywhere in the app: with the place they were taken at, which belongs to the original file
const galleryPermission = PermissionRequestOption(
  androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
);

class PhoneGallery implements Gallery {
  /// Everything. Without saying so, only what was there when this filter was made would be found (a photo taken a minute later never
  /// showed up), and nothing that has no size or length noted yet.
  static final _newestFirst = FilterOptionGroup(
    imageOption: const FilterOption(sizeConstraint: SizeConstraint(ignoreSize: true)),
    videoOption: const FilterOption(
      sizeConstraint: SizeConstraint(ignoreSize: true),
      durationConstraint: DurationConstraint(allowNullable: true),
    ),
    createTimeCond: DateTimeCond.def().copyWith(ignore: true),
    orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
  );

  final _paths = <String, AssetPathEntity>{};
  StreamController<void>? _changes;

  static ({Future<GalleryAccess> access, Future<List<Shot>> newest})? _ahead;
  static bool _aheadAsked = false;

  /// Reads what the home screen is going to ask for while the app is still starting. The newest photo then comes with the screen, and
  /// not after everything else that has to start.
  static void readAhead() {
    final access = _accessNow();
    Future<List<Shot>> read() async => await access == GalleryAccess.none ? const [] : await _newestNow(start: 0, count: homeShots);
    final newest = read();
    // Its picture, too. An error is for whoever asks for the photos.
    newest.then((shots) => shots.firstOrNull?.small.resolve(ImageConfiguration.empty)).ignore();
    _ahead = (access: access, newest: newest);
    _aheadAsked = false;
  }

  static GalleryAccess _of(PermissionState state) => switch (state) {
    PermissionState.authorized => GalleryAccess.all,
    PermissionState.limited => GalleryAccess.some,
    _ => GalleryAccess.none,
  };

  @override
  Future<GalleryAccess> access() async {
    final ahead = _ahead;
    if (ahead != null && !_aheadAsked) {
      _aheadAsked = true;
      final access = await ahead.access;
      if (access != GalleryAccess.none) return access;
      // Asked again, in case it was too early for an answer. Nothing was read either way.
      _ahead = null;
    }
    return _accessNow();
  }

  static Future<GalleryAccess> _accessNow() async {
    try {
      return _of(await PhotoManager.getPermissionState(requestOption: galleryPermission));
    } catch (e) {
      _logger.warning('Could not read the photo permission', e);
      return GalleryAccess.none;
    }
  }

  @override
  Future<GalleryAccess> ask() async {
    final asked = Stopwatch()..start();
    final access = _of(await PhotoManager.requestPermissionExtend(requestOption: galleryPermission));
    // Refused faster than anyone can read: the system no longer asks (denied twice), only its settings can change it
    if (access == GalleryAccess.none && asked.elapsedMilliseconds < 400) await PhotoManager.openSetting();
    return access;
  }

  @override
  Future<void> chooseMore() => PhotoManager.presentLimited(type: RequestType.common);

  @override
  Future<List<Shot>> newest({required int start, required int count, Album? album}) async {
    // Only for the first who asks: later it may look different
    final ahead = _ahead;
    _ahead = null;
    if (ahead != null && start == 0 && count == homeShots && album == null) {
      // A photo that came between then and the first time someone listened for changes
      Timer(const Duration(seconds: 1), () => _changes?.add(null));
      return ahead.newest;
    }
    final path = album == null ? null : _paths[album.id];
    if (album != null && path == null) return const [];
    return _newestNow(start: start, count: count, path: path);
  }

  static Future<List<Shot>> _newestNow({required int start, required int count, AssetPathEntity? path}) async {
    final assets = path != null
        ? await path.getAssetListRange(start: start, end: start + count)
        : await PhotoManager.getAssetListRange(start: start, end: start + count, filterOption: _newestFirst);
    return [for (final asset in assets) AssetShot(asset)];
  }

  @override
  Future<bool> has(Shot shot) async => shot is! AssetShot || await shot.asset.exists;

  @override
  Future<List<Album>> albums() async {
    final paths = await PhotoManager.getAssetPathList(hasAll: false, filterOption: _newestFirst);
    final found = <String, AssetPathEntity>{};
    final albums = <Album>[];
    for (final path in paths) {
      final count = await path.assetCountAsync;
      if (count == 0) continue;
      found[path.id] = path;
      albums.add(Album(id: path.id, name: path.name, count: count));
    }
    // Only now: an album that is open keeps its photos while this counts
    _paths
      ..clear()
      ..addAll(found);
    // The large ones first (camera, screenshots): the system lists them in no particular order
    return albums..sort((a, b) => b.count.compareTo(a.count));
  }

  @override
  Stream<void> get changes => (_changes ??= StreamController<void>.broadcast(
    onListen: () {
      PhotoManager.addChangeCallback(_changed);
      unawaited(PhotoManager.startChangeNotify());
    },
    onCancel: () {
      PhotoManager.removeChangeCallback(_changed);
      unawaited(PhotoManager.stopChangeNotify());
    },
  )).stream;

  void _changed(MethodCall _) => _changes?.add(null);
}

class AssetShot extends Shot {
  final AssetEntity asset;

  const AssetShot(this.asset);

  @override
  String get id => asset.id;

  @override
  bool get isVideo => asset.type == AssetType.video;

  @override
  Duration get length => asset.videoDuration;

  @override
  double get ratio {
    final width = asset.orientatedWidth;
    final height = asset.orientatedHeight;
    // Some entries come without a size
    return width <= 0 || height <= 0 ? 0.75 : width / height;
  }

  @override
  String? get name => asset.title;

  @override
  DateTime get time => asset.createDateTime;

  @override
  bool get ownFolder => asset.relativePath?.toUpperCase().startsWith('DCIM') ?? false;

  @override
  int get version => asset.modifiedDateSecond ?? 0;

  @override
  ImageProvider picture(Size pixels) =>
      _partly ? PictureTop(asset, width: pixels.width.round()) : MadePicture(asset, size: ThumbnailSize(pixels.width.round(), pixels.height.round()));

  @override
  ImageProvider get small => _partly
      ? PictureTop(asset, width: SystemThumbnail._madeSize.width)
      : checkPlatform([TargetPlatform.android])
      ? SystemThumbnail(asset)
      : super.small;

  /// Only the beginning is read. Not if it lies on its side in the file: there the beginning is somewhere else.
  bool get _partly => isLong && !isVideo && asset.orientation == 0 && checkPlatform([TargetPlatform.android]);

  @override
  Future<CrossFile> toFile() => CrossFileConverters.convertAssetEntity(asset);
}

/// A picture out of the gallery. One that couldn't be had is asked for again the next time, by when it may be there. And it is another one
/// as soon as the photo itself has been changed.
sealed class GalleryPicture extends ImageProvider<GalleryPicture> {
  final AssetEntity asset;

  const GalleryPicture(this.asset);

  /// What tells it from other pictures of the same photo
  Object? get _what;

  Future<ui.Image> _read(ImageDecoderCallback decode);

  /// Making a picture from the original can take half a second (the large HEIC photos of a camera), and several of those at once don't
  /// get done sooner. So it matters whose turn it is.
  static final _making = NewestFirst(atOnce: 4);

  Future<ui.Image> _made(ThumbnailSize size, ImageDecoderCallback decode) async {
    final bytes = await _making.run(() => asset.thumbnailDataWithSize(size, quality: 95));
    if (bytes == null) throw StateError('No picture of ${asset.id}');
    return await _decoded(bytes, decode);
  }

  static Future<ui.Image> _decoded(Uint8List bytes, ImageDecoderCallback decode) async {
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  @override
  Future<GalleryPicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(GalleryPicture key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load(decode));

  Future<ImageInfo> _load(ImageDecoderCallback decode) async {
    try {
      return ImageInfo(image: await _read(decode), debugLabel: '$runtimeType ${asset.id}');
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is GalleryPicture &&
      other.runtimeType == runtimeType &&
      other.asset.id == asset.id &&
      other.asset.modifiedDateSecond == asset.modifiedDateSecond &&
      other._what == _what;

  @override
  int get hashCode => Object.hash(runtimeType, asset.id, asset.modifiedDateSecond, _what);
}

/// Made from the original, just large enough to cover [size]
class MadePicture extends GalleryPicture {
  final ThumbnailSize size;

  const MadePicture(super.asset, {required this.size});

  @override
  Object? get _what => size;

  @override
  Future<ui.Image> _read(ImageDecoderCallback decode) => _made(size, decode);
}

/// The beginning of a very long screenshot. Reading all of it takes up to seconds, and the graphics chip takes no picture of more than
/// 16384 pixels: the longest ones came out squeezed.
class PictureTop extends GalleryPicture {
  /// At least so many pixels
  final int width;

  const PictureTop(super.asset, {required this.width});

  @override
  Object? get _what => width;

  @override
  Future<ui.Image> _read(ImageDecoderCallback decode) async {
    try {
      final bytes = await android_channel.getPictureTopAndroid(id: asset.id, width: width, ratio: Shot.longRatio);
      if (bytes != null && bytes.isNotEmpty) return await GalleryPicture._decoded(bytes, decode);
    } catch (e) {
      _logger.fine('The beginning can\'t be read by itself', e);
    }
    return await _made(ThumbnailSize(width, (width / Shot.longRatio).round()), decode);
  }
}

/// The small picture that Android keeps of every photo and video. It is there within milliseconds, however large the photo is, so a wall
/// of them is never empty. How large it is differs: of a photo from the camera it can be the tiny one inside the file.
///
/// Some show something else than the photo (what it was before it was cropped, or black bars around it), and a few can't be read. Those
/// are made from the original.
class SystemThumbnail extends GalleryPicture {
  const SystemThumbnail(super.asset);

  /// Large enough for a tile of the wall on most phones, so that it isn't made a second time for it
  static const _madeSize = ThumbnailSize(360, 360);

  @override
  Object? get _what => null;

  @override
  Future<ui.Image> _read(ImageDecoderCallback decode) async => await _kept(decode) ?? await _made(_madeSize, decode);

  Future<ui.Image?> _kept(ImageDecoderCallback decode) async {
    try {
      final bytes = await android_channel.getSystemThumbnailAndroid(id: asset.id, isVideo: asset.type == AssetType.video);
      if (bytes == null || bytes.isEmpty) return null;
      final kept = await GalleryPicture._decoded(bytes, decode);
      if (_hasShapeOf(kept.width, kept.height)) return kept;
      try {
        return _lacksEnd(kept.width, kept.height) ? await _withEnd(kept) : null;
      } finally {
        kept.dispose();
      }
    } catch (e) {
      _logger.fine('No small picture from the system', e);
    }
    return null;
  }

  /// The sides of a small picture are rounded to whole pixels
  bool _hasShapeOf(int width, int height) {
    final (w, h) = (asset.orientatedWidth, asset.orientatedHeight);
    return w <= 0 || h <= 0 || math.log(width * h / (height * w)).abs() < 0.02 + 2 / math.min(width, height);
  }

  /// The camera cuts the small picture inside a very tall or wide photo short: it is the photo from its beginning on, as far as it fits
  /// into the usual shape. The square in the middle is all there, and that is what a tile shows.
  bool _lacksEnd(int width, int height) {
    final kept = width / height;
    final photo = asset.orientatedWidth / asset.orientatedHeight;
    final (there, square) = photo < 1 ? (photo / kept, photo) : (kept / photo, 1 / photo);
    return there < 1 && there >= (1 + square) / 2;
  }

  /// [kept] in the shape of the photo. The end that is missing is filled with a reflection, until the sharp picture covers it.
  Future<ui.Image> _withEnd(ui.Image kept) async {
    final photo = asset.orientatedWidth / asset.orientatedHeight;
    final (width, height) = photo < 1 ? (kept.width, (kept.width / photo).round()) : ((kept.height * photo).round(), kept.height);
    final recorder = ui.PictureRecorder();
    final shader = ui.ImageShader(kept, TileMode.mirror, TileMode.mirror, Matrix4.identity().storage);
    ui.Canvas(recorder).drawRect(Offset.zero & Size(width.toDouble(), height.toDouble()), Paint()..shader = shader);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
      shader.dispose();
    }
  }
}

/// Which photos the send button sends. The newest one is picked by itself, so sending it takes one tap.
class PhotoPick extends ChangeNotifier {
  List<Shot> _shots = const [];
  bool _byHand = false;
  bool _collecting = false;

  /// In the order they were picked; the last one lies in front
  List<Shot> get shots => _shots;

  /// Whether the user picked them (and not [offer])
  bool get byHand => _byHand;

  bool contains(Shot shot) => _shots.contains(shot);

  /// Picks [shot] by itself (the newest photo), unless the user has picked something
  void offer(Shot? shot) {
    if (_byHand) return;
    final next = [?shot];
    if (listEquals(next, _shots)) return;
    _shots = next;
    notifyListeners();
  }

  /// The first tap on another photo swaps it in. Every further tap adds one or takes it out again, but one always stays: the send
  /// button never has nothing to send. Tapping the one that is already there keeps it: from then on taps add to it.
  void tap(Shot shot) {
    if (!_collecting && !contains(shot)) {
      _shots = [shot];
    } else if (!contains(shot)) {
      _shots = [..._shots, shot];
    } else if (_shots.length > 1) {
      _shots = [
        for (final s in _shots)
          if (s != shot) s,
      ];
    } else if (_collecting) {
      return;
    }
    _byHand = _collecting = true;
    notifyListeners();
  }

  /// Looking through the photos one by one: this one instead of the last one, and the next tap swaps again. Back at the [newest] one
  /// it is as if nothing had been touched.
  void show(Shot shot, {bool newest = false}) {
    _shots = [shot];
    _byHand = !newest;
    _collecting = false;
    notifyListeners();
  }

  /// Leafing through a pile: the photo in front goes to the back
  void turnOver() {
    if (_shots.length < 2) return;
    _shots = [_shots.last, ..._shots.take(_shots.length - 1)];
    notifyListeners();
  }

  /// Back to a pick by itself (after sending)
  void reset(Shot? shot) {
    _byHand = _collecting = false;
    _shots = [?shot];
    notifyListeners();
  }

  /// What is picked looks as it does in the gallery [now]: one of them may have been cropped meanwhile
  void refresh(Iterable<Shot> now) {
    final changed = {
      for (final s in now)
        if (_shots.any((picked) => picked == s && picked.version != s.version)) s.id: s,
    };
    if (changed.isEmpty) return;
    _shots = [for (final s in _shots) changed[s.id] ?? s];
    notifyListeners();
  }

  /// Takes out what is no longer in the gallery
  void remove(Set<String> gone) {
    final left = _shots.where((s) => !gone.contains(s.id)).toList();
    if (left.length == _shots.length) return;
    _shots = left;
    if (left.isEmpty) _byHand = _collecting = false;
    notifyListeners();
  }
}
