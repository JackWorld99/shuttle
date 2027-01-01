import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/pages/shareme_photo_wall_page.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart';

// The small pictures of the phone's photos: first what the phone keeps ready, then a sharp one where that is too small. And what a long
// send says on the large one.

/// A picture that counts how often it is loaded; null: it can't be read
class _Given extends ImageProvider<_Given> {
  final ui.Image? image;
  final Completer<void>? wait;
  var loaded = 0;

  _Given(this.image, {this.wait});

  @override
  Future<_Given> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Given key, ImageDecoderCallback decode) {
    loaded++;
    return OneFrameImageStreamCompleter(() async {
      await wait?.future;
      return ImageInfo(image: image!.clone());
    }());
  }
}

class _Photo extends Shot {
  @override
  final String id;

  /// What the phone keeps, and what is made from the original
  final _Given kept;
  final _Given made;

  @override
  final double ratio;

  const _Photo(this.id, {required this.kept, required this.made, this.ratio = 0.75});

  @override
  bool get isVideo => false;

  @override
  Duration get length => Duration.zero;

  @override
  String get name => '$id.jpg';

  @override
  DateTime get time => DateTime(2026);

  @override
  bool get ownFolder => true;

  @override
  ImageProvider picture(Size pixels) => made;

  @override
  ImageProvider get small => kept;

  @override
  Future<CrossFile> toFile() => throw UnimplementedError();
}

class _Gallery implements Gallery {
  final List<Shot> shots;

  _Gallery(this.shots);

  @override
  Future<GalleryAccess> access() async => GalleryAccess.all;

  @override
  Future<GalleryAccess> ask() => access();

  @override
  Future<List<Shot>> newest({required int start, required int count, Album? album}) async => shots.skip(start).take(count).toList();

  @override
  Future<bool> has(Shot shot) async => true;

  @override
  Future<List<Album>> albums() async => const [];

  @override
  Future<void> chooseMore() async {}

  @override
  Stream<void> get changes => const Stream.empty();
}

/// What a tile of 100 (300 pixels) shows, from the back to the front; null: not loaded yet
List<int?> _layers(WidgetTester tester) => [for (final p in tester.widgetList<RawImage>(find.byType(RawImage))) p.image?.width];

/// Tiles in sight that show nothing at all
int _blank(WidgetTester tester) {
  final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  RawImage? picture(Element e) {
    if (e.widget case final RawImage raw) return raw;
    RawImage? found;
    e.visitChildren((child) => found ??= picture(child));
    return found;
  }

  bool inSight(Element e) {
    final box = e.renderObject! as RenderBox;
    return screen.overlaps(box.localToGlobal(Offset.zero) & box.size);
  }

  return find.byType(SmallShot).evaluate().where((e) => inSight(e) && picture(e)?.image == null).length;
}

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: buildShareMeTheme(Brightness.light),
    home: Material(child: Center(child: child)),
  ),
);

void main() {
  late ui.Image large;
  late ui.Image tiny;
  late ui.Image sharp;
  setUpAll(() async {
    large = await createTestImage(width: 270, height: 600);
    tiny = await createTestImage(width: 144, height: 192);
    sharp = await createTestImage(width: 300, height: 400);
  });

  Widget tile(Shot shot) => SizedBox.square(dimension: 100, child: SmallShot(shot: shot, side: 100));

  testWidgets('What the phone keeps is enough if it is about as large as the tile', (tester) async {
    final shot = _Photo('1', kept: _Given(large), made: _Given(sharp));
    await _show(tester, tile(shot));
    await tester.pumpAndSettle();
    expect(_layers(tester), [270]);
    expect(shot.made.loaded, 0, reason: 'the original can be 20 megabytes');
  });

  testWidgets('A tiny one is there at once, and a sharp one covers it when that has been made', (tester) async {
    final making = Completer<void>();
    final shot = _Photo(
      '1',
      kept: _Given(tiny),
      made: _Given(sharp, wait: making),
    );
    await _show(tester, tile(shot));
    await tester.pump();
    expect(_layers(tester), [144, null]);
    making.complete();
    await tester.pumpAndSettle();
    expect(_layers(tester), [144, 300]);
    expect(shot.made.loaded, 1);
  });

  testWidgets('What was got ready before is there from the first frame, sharp', (tester) async {
    final shot = _Photo('1', kept: _Given(tiny), made: _Given(sharp));
    await _show(tester, const SizedBox());
    final ready = SmallShot.prepare(tester.element(find.byType(Center)), shot, 100);
    await tester.pumpAndSettle();
    await ready;
    await _show(tester, tile(shot));
    expect(_layers(tester), [144, 300]);
    expect(find.byType(AnimatedOpacity), findsNothing, reason: 'nothing fades in that was there already');
    expect((shot.kept.loaded, shot.made.loaded), (1, 1));
  });

  testWidgets('A photo that was cropped meanwhile shows its new picture, without a gap', (tester) async {
    await _show(tester, tile(_Photo('1', kept: _Given(large), made: _Given(sharp))));
    await tester.pumpAndSettle();
    final reading = Completer<void>();
    await _show(
      tester,
      tile(
        _Photo(
          '1',
          kept: _Given(sharp, wait: reading),
          made: _Given(sharp),
        ),
      ),
    );
    expect(_layers(tester), [270]);
    reading.complete();
    await tester.pumpAndSettle();
    expect(_layers(tester), [300]);
  });

  testWidgets('A photo that can\'t be read has a sign instead', (tester) async {
    await _show(tester, tile(_Photo('1', kept: _Given(null), made: _Given(null))));
    await tester.pumpAndSettle();
    expect(find.byType(Icon), findsOneWidget);
  });

  testWidgets('A wall that flies by is never empty, and what flies by isn\'t made sharp', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final shots = [for (var i = 0; i < 600; i++) _Photo('$i', kept: _Given(tiny), made: _Given(sharp))];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShareMeTheme(Brightness.light),
        home: SmPhotoWallPage(gallery: _Gallery(shots), pick: PhotoPick(), sendLabel: () => 'Send', sendIcon: Icons.send),
      ),
    );
    await tester.pumpAndSettle();
    int made() => shots.where((s) => s.made.loaded > 0).length;
    int kept() => shots.where((s) => s.kept.loaded > 0).length;
    expect(made(), greaterThan(15), reason: 'what is seen is sharp');

    await tester.fling(find.byType(CustomScrollView), const Offset(0, -500), 6000);
    final before = made();
    var seen = kept();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_blank(tester), 0);
    }
    seen = kept() - seen;
    expect(seen, greaterThan(40));
    expect(made() - before, 0, reason: 'only once it is slow');

    await tester.pumpAndSettle();
    final sizes = find.descendant(of: find.byType(SmallShot).hitTestable(), matching: find.byType(RawImage));
    expect(tester.widgetList<RawImage>(sizes).map((p) => p.image?.width).toSet(), {144, 300}, reason: 'where it stops it gets sharp');
  });

  testWidgets('Of a very long screenshot the beginning is seen, as large as any other', (tester) async {
    const box = Size(350, 520);
    Size card(double ratio) => stageCardSize(
      StageShot(_Photo('1', kept: _Given(tiny), made: _Given(sharp), ratio: ratio)),
      box: box,
      pile: false,
    );
    expect(card(0.13), card(0.45));
    expect(card(0.45), const Size(520 * 0.45, 520));
    expect(card(0.13).width, greaterThan(230));

    for (final (ratio, says) in [(0.13, true), (0.45, false)]) {
      await _show(
        tester,
        SizedBox(
          width: 350,
          height: 520,
          child: PhotoStage(
            items: [StageShot(_Photo('$ratio', kept: _Given(tiny), made: _Given(sharp), ratio: ratio))],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(t.shareme.photos.long), says ? findsOneWidget : findsNothing);
    }
  });

  group('A long send', () {
    late _Photo photo;
    setUp(() => photo = _Photo('1', kept: _Given(tiny), made: _Given(sharp)));

    Future<void> say(WidgetTester tester, {required double sent, String? left}) => _show(
      tester,
      SizedBox(
        width: 340,
        height: 460,
        child: PhotoStage(
          items: [StageShot(photo)],
          progress: StageProgress(sent: sent, left: left),
        ),
      ),
    );

    double top(WidgetTester tester) => tester.getTopLeft(find.textContaining(' %', findRichText: true)).dy;

    testWidgets('The number stays where it is when there is no time left to name', (tester) async {
      await say(tester, sent: 0.6, left: '5 s left');
      await tester.pumpAndSettle();
      final at = top(tester);
      await say(tester, sent: 0.7);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(top(tester), at);
      }
      expect(tester.widget<AnimatedOpacity>(find.ancestor(of: find.text('5 s left'), matching: find.byType(AnimatedOpacity)).first).opacity, 0);
    });

    testWidgets('It moves up softly once the time left is known', (tester) async {
      await say(tester, sent: 0.1);
      await tester.pumpAndSettle();
      final at = top(tester);
      await say(tester, sent: 0.2, left: '12 s left');
      await tester.pump(const Duration(milliseconds: 16));
      expect(at - top(tester), lessThan(6), reason: 'no jump');
      await tester.pumpAndSettle();
      expect(at - top(tester), closeTo(21, 1.5));
    });
  });
}
