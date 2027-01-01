import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:wechat_assets_picker/wechat_assets_picker.dart' show AssetEntity, PermissionState;

// What the phone is asked for when the home screen reads its gallery, and which small pictures it takes from it.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A photo counts whenever it was taken, also one without a size or a length noted yet', () async {
    final asked = <Map<Object?, Object?>>[];
    const channel = MethodChannel('com.fluttercandies/photo_manager');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAssetsByRange') asked.add(call.arguments as Map<Object?, Object?>);
      return {'data': <Object?>[]};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(await PhoneGallery().newest(start: 0, count: 60), isEmpty);
    final filter = (asked.single['option']! as Map)['child'] as Map;
    // The plugin's own filter ends at the moment it was made, so photos taken while the app was open never showed up (2026-12-24)
    expect(filter['createDate'], containsPair('ignore', true));
    expect((filter['image'] as Map)['size'], containsPair('ignoreSize', true));
    expect((filter['video'] as Map)['size'], containsPair('ignoreSize', true));
    expect((filter['video'] as Map)['duration'], containsPair('allowNullable', true));
  });

  group('Reading ahead while the app starts', () {
    const plugin = MethodChannel('com.fluttercandies/photo_manager');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late int access;
    late List<String> asked;
    late List<int> photos;

    setUp(() {
      asked = [];
      photos = [7];
      messenger.setMockMethodCallHandler(plugin, (call) async {
        asked.add(call.method);
        return switch (call.method) {
          'getPermissionState' => access,
          'getAssetsByRange' => {
            'data': [
              for (final id in photos) {'id': '$id', 'type': 1, 'width': 1080, 'height': 2400, 'duration': 0},
            ],
          },
          _ => null,
        };
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(plugin, null));

    Future<List<String>> newest(Gallery gallery) async => [for (final s in await gallery.newest(start: 0, count: homeShots)) s.id];

    test('answers the home screen, once', () async {
      access = PermissionState.authorized.index;
      PhoneGallery.readAhead();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      asked.removeWhere((method) => method == 'getThumb');
      expect(asked, ['getPermissionState', 'getAssetsByRange']);

      final gallery = PhoneGallery();
      expect(await gallery.access(), GalleryAccess.all);
      expect(await newest(gallery), ['7']);
      expect(asked, hasLength(2), reason: 'it was read already');

      photos = [8, 7];
      await gallery.changes.first.timeout(const Duration(seconds: 3)); // one that came while the app was starting
      expect(await gallery.access(), GalleryAccess.all);
      expect(await newest(gallery), ['8', '7']);
    });

    test('doesn\'t get in the way when the photos are allowed only afterwards', () async {
      access = PermissionState.denied.index;
      PhoneGallery.readAhead();
      final gallery = PhoneGallery();
      expect(await gallery.access(), GalleryAccess.none);
      expect(asked, everyElement('getPermissionState'));

      access = PermissionState.authorized.index;
      expect(await gallery.access(), GalleryAccess.all);
      expect(await newest(gallery), ['7']);
    });

    test('may have been too early for an answer: the home screen asks again', () async {
      access = PermissionState.denied.index;
      PhoneGallery.readAhead();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      access = PermissionState.authorized.index;
      final gallery = PhoneGallery();
      expect(await gallery.access(), GalleryAccess.all);
      expect(await newest(gallery), ['7']);
    });

    test('is not for the page with all photos, which asks for more', () async {
      access = PermissionState.authorized.index;
      PhoneGallery.readAhead();
      final gallery = PhoneGallery();
      await gallery.access();
      photos = [9, 8, 7];
      expect(await gallery.newest(start: 0, count: 120), hasLength(3));
      expect(await newest(gallery), ['9', '8', '7']);
    });
  });

  group('The small picture', () {
    const system = MethodChannel('org.localsend.localsend_app/localsend');
    const plugin = MethodChannel('com.fluttercandies/photo_manager');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    /// What was asked for: the system's own ("kept"), or one made from the original
    late List<String> asked;
    setUp(() => asked = []);
    tearDown(() {
      messenger
        ..setMockMethodCallHandler(system, null)
        ..setMockMethodCallHandler(plugin, null);
      PaintingBinding.instance.imageCache.clear();
    });

    Future<Uint8List> png(int width, int height) async {
      final image = await createTestImage(width: width, height: height);
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    }

    void answer({Uint8List? kept, Uint8List? made, Uint8List? top}) {
      messenger
        ..setMockMethodCallHandler(system, (call) async {
          final args = call.arguments as Map?;
          switch (call.method) {
            case 'getSystemThumbnail':
              asked.add('kept ${args!['id']} ${args['isVideo']}');
              return kept;
            case 'getPictureTop':
              asked.add('top ${args!['id']} ${args['width']} ${args['ratio']}');
              return top;
          }
          return null;
        })
        ..setMockMethodCallHandler(plugin, (call) async {
          if (call.method == 'getThumb') asked.add('made');
          return made;
        });
    }

    Future<(int, int)> load(AssetEntity asset, {Size? large}) {
      final size = Completer<(int, int)>();
      final shot = AssetShot(asset);
      final stream = (large == null ? shot.small : shot.picture(large)).resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, _) {
        size.complete((info.image.width, info.image.height));
        info.dispose();
      }, onError: (e, _) => size.completeError(e));
      stream.addListener(listener);
      return size.future.whenComplete(() => stream.removeListener(listener));
    }

    AssetEntity asset({int width = 1080, int height = 2400, int type = 1, int orientation = 0, int changed = 1}) =>
        AssetEntity(id: '7', typeInt: type, width: width, height: height, orientation: orientation, modifiedDateSecond: changed);

    test('is the one the phone keeps', () async {
      answer(kept: await png(270, 600));
      expect(await load(asset()), (270, 600));
      expect(asked, ['kept 7 false']);
    });

    test('of a video, too', () async {
      answer(kept: await png(360, 640));
      expect(await load(asset(type: 2, width: 720, height: 1280)), (360, 640));
      expect(asked, ['kept 7 true']);
    });

    test('may have sides that are rounded, and a photo may be stored lying down', () async {
      answer(kept: await png(541, 49));
      expect(await load(asset(width: 12000, height: 1080)), (541, 49));
      PaintingBinding.instance.imageCache.clear();
      answer(kept: await png(144, 192));
      expect(await load(asset(width: 4000, height: 3000, orientation: 90)), (144, 192));
      expect(asked, ['kept 7 false', 'kept 7 false']);
    });

    test('is made from the original where the phone keeps what the photo was before it was cropped', () async {
      answer(kept: await png(192, 144), made: await png(360, 380));
      expect(await load(asset(width: 1500, height: 1580)), (360, 380));
      expect(asked, ['kept 7 false', 'made']);
    });

    group('that lacks the end of a very tall or wide photo', () {
      /// Red from its beginning on, then blue, and the last tenth green
      Future<Uint8List> striped(int width, int height) async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        final tall = height > width;
        for (final (from, color) in const [(0.0, Color(0xFFFF0000)), (0.6, Color(0xFF0000FF)), (0.9, Color(0xFF00FF00))]) {
          canvas.drawRect(
            Rect.fromLTRB(tall ? 0 : width * from, tall ? height * from : 0, width.toDouble(), height.toDouble()),
            Paint()..color = color,
          );
        }
        final image = await recorder.endRecording().toImage(width, height);
        return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      }

      /// The colors along the longer side of what is shown, one for every stretch of the same color
      Future<List<(String, int)>> stripes(AssetEntity asset) async {
        final shown = Completer<ui.Image>();
        final stream = AssetShot(asset).small.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener((info, _) => shown.complete(info.image), onError: (e, _) => shown.completeError(e));
        stream.addListener(listener);
        final image = await shown.future;
        final data = (await image.toByteData())!;
        final tall = image.height > image.width;
        final found = <(String, int)>[];
        for (var i = 0; i < math.max(image.width, image.height); i++) {
          final at = 4 * (tall ? i * image.width + image.width ~/ 2 : image.height ~/ 2 * image.width + i);
          final color = ['red', 'green', 'blue'][[for (var c = 0; c < 3; c++) data.getUint8(at + c)].indexWhere((v) => v > 127)];
          found.lastOrNull?.$1 == color ? found.last = (color, found.last.$2 + 1) : found.add((color, 1));
        }
        stream.removeListener(listener);
        return found;
      }

      test('has its reflection there', () async {
        answer(kept: await striped(144, 256));
        // 154 + 76 + 26 = 256 is what there is, and 64 are missing
        const mirrored = [('red', 154), ('blue', 76), ('green', 26 + 26), ('blue', 64 - 26)];
        expect(await stripes(asset(width: 2592, height: 5760)), mirrored);
        PaintingBinding.instance.imageCache.clear();
        expect(await stripes(asset(width: 5760, height: 2592, orientation: 90)), mirrored, reason: 'stored lying down');
        PaintingBinding.instance.imageCache.clear();
        answer(kept: await striped(256, 144));
        expect(await stripes(asset(width: 5760, height: 2592)), mirrored);
        expect(asked, ['kept 7 false', 'kept 7 false', 'kept 7 false']);
      });

      test('is made from the original if a tile would show that', () async {
        answer(kept: await striped(240, 320), made: await png(360, 640));
        expect(await load(asset(width: 3840, height: 2160, orientation: 90)), (360, 640));
        expect(asked, ['kept 7 false', 'made']);
      });
    });

    test('is asked for before those that were asked for earlier, if it has to be made', () async {
      final waiting = <Completer<Uint8List?>>[];
      final order = <String>[];
      answer();
      messenger.setMockMethodCallHandler(plugin, (call) {
        order.add((call.arguments as Map)['id'] as String);
        waiting.add(Completer());
        return waiting.last.future;
      });
      final streams = <ImageStream>[];
      final listener = ImageStreamListener((info, _) => info.dispose(), onError: (_, _) {});
      for (final ids in [
        ['1', '2', '3', '4', '5', '6'],
        ['7', '8'],
      ]) {
        for (final id in ids) {
          final photo = AssetShot(AssetEntity(id: id, typeInt: 1, width: 1080, height: 2400));
          streams.add(photo.picture(const Size(355, 355)).resolve(ImageConfiguration.empty)..addListener(listener));
        }
        await pumpEventQueue();
      }
      expect(order, ['1', '2', '3', '4']);
      for (var i = 0; i < 8; i++) {
        waiting[i].complete(null);
        await pumpEventQueue();
      }
      expect(order, ['1', '2', '3', '4', '7', '8', '5', '6']);
      for (final stream in streams) {
        stream.removeListener(listener);
      }
    });

    for (final (what, kept) in [('nothing', null), ('an empty file', Uint8List(0)), ('something damaged', Uint8List.fromList(List.filled(90, 7)))]) {
      test('is made from the original where the phone keeps $what', () async {
        answer(kept: kept, made: await png(360, 800));
        expect(await load(asset()), (360, 800));
        expect(asked, ['kept 7 false', 'made']);
      });
    }

    test('that can\'t be had at all is asked for again the next time', () async {
      answer(kept: null);
      await expectLater(load(asset()), throwsStateError);
      await Future<void>.delayed(Duration.zero);
      answer(kept: await png(270, 600));
      expect(await load(asset()), (270, 600));
    });

    test('is another one after the photo has been changed, and so is the large one', () {
      const size = Size(355, 355);
      expect(AssetShot(asset()).small, AssetShot(asset()).small);
      expect(AssetShot(asset()).picture(size), AssetShot(asset()).picture(size));
      expect(AssetShot(asset()).small, isNot(AssetShot(asset(changed: 2)).small));
      expect(AssetShot(asset()).picture(size), isNot(AssetShot(asset(changed: 2)).picture(size)));
    });

    group('of a very long screenshot', () {
      const stage = Size(594, 1320);

      test('is its beginning, and so is the large one', () async {
        final long = asset(height: 30000);
        answer(top: await png(540, 1200));
        expect(await load(long), (540, 1200));
        expect(await load(long, large: stage), (540, 1200));
        expect(asked, ['top 7 360 0.45', 'top 7 594 0.45']);
      });

      test('is made from all of it where no part of it can be read', () async {
        final long = asset(height: 30000);
        answer(made: await png(360, 10000));
        expect(await load(long), (360, 10000));
        expect(asked, ['top 7 360 0.45', 'made']);
      });

      test('is made from all of it where it lies on its side in the file', () async {
        answer(kept: await png(54, 512), made: await png(594, 5600));
        final lying = asset(width: 10240, height: 1080, orientation: 90);
        expect(await load(lying), (54, 512));
        expect(await load(lying, large: stage), (594, 5600));
        expect(asked, ['kept 7 false', 'made']);
      });

      test('is asked for again the next time if there was none', () async {
        final long = asset(height: 30000);
        answer();
        await expectLater(load(long), throwsStateError);
        await Future<void>.delayed(Duration.zero);
        answer(top: await png(540, 1200));
        expect(await load(long), (540, 1200));
      });

      test('is another one after it has been changed', () {
        expect(AssetShot(asset(height: 9000)).small, AssetShot(asset(height: 9000)).small);
        expect(AssetShot(asset(height: 9000)).small, isNot(AssetShot(asset(height: 9000, changed: 2)).small));
        expect(AssetShot(asset(height: 9000)).small, isNot(AssetShot(asset(height: 9000)).picture(stage)));
      });
    });
  });
}
