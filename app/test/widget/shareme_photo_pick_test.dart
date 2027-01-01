import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/pages/home_page.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';

class _Photo extends Shot {
  @override
  final String id;

  @override
  final int version;

  const _Photo(this.id, {this.version = 0});

  @override
  bool get isVideo => false;

  @override
  Duration get length => Duration.zero;

  @override
  double get ratio => 0.75;

  @override
  String get name => '$id.jpg';

  @override
  DateTime get time => DateTime(2026);

  @override
  bool get ownFolder => true;

  @override
  ImageProvider picture(Size pixels) => throw UnimplementedError();

  @override
  Future<CrossFile> toFile() => throw UnimplementedError();
}

/// Which photos the phone's red button sends (PhotoPick)
void main() {
  const a = _Photo('a');
  const b = _Photo('b');
  const c = _Photo('c');

  late PhotoPick pick;
  setUp(() => pick = PhotoPick());

  test('The newest photo is picked by itself, and a newer one takes its place', () {
    pick.offer(a);
    expect(pick.shots, [a]);
    expect(pick.byHand, isFalse);
    pick.offer(b);
    expect(pick.shots, [b]);
  });

  test('The first tap swaps, further ones add', () {
    pick.offer(a);
    pick.tap(b);
    expect(pick.shots, [b]);
    pick.tap(c);
    expect(pick.shots, [b, c]);
    pick.tap(a);
    expect(pick.shots, [b, c, a]);
  });

  test('Tapping the photo that was picked by itself keeps it, and the next tap adds to it', () {
    pick.offer(a);
    pick.tap(a);
    expect(pick.shots, [a]);
    pick.tap(b);
    expect(pick.shots, [a, b]);
  });

  test('A tap on a picked photo takes it out, but one always stays', () {
    pick.offer(a);
    pick.tap(b);
    pick.tap(c);
    pick.tap(b);
    expect(pick.shots, [c]);
    pick.tap(c);
    expect(pick.shots, [c]);
  });

  test('A new photo in the gallery does not replace what was picked by hand', () {
    pick.offer(a);
    pick.tap(b);
    pick.offer(c);
    expect(pick.shots, [b]);
  });

  test('Looking through the photos one by one picks each of them, but does not collect them', () {
    pick.offer(a);
    pick.show(b);
    expect(pick.shots, [b]);
    pick.offer(c);
    expect(pick.shots, [b], reason: 'it was looked for');
    pick.tap(a);
    expect(pick.shots, [a]);

    pick.show(b);
    pick.tap(b);
    pick.tap(c);
    expect(pick.shots, [b, c], reason: 'tapped, it stays');
  });

  test('Back at the newest one it is as if nothing had been touched', () {
    pick.offer(a);
    pick.show(b);
    pick.show(a, newest: true);
    expect(pick.byHand, isFalse);
    pick.offer(c);
    expect(pick.shots, [c]);
  });

  test('Leafing through a pile puts the one in front to the back', () {
    pick.offer(a);
    pick.turnOver();
    expect(pick.shots, [a]);
    pick.tap(a);
    pick.tap(b);
    pick.tap(c);
    pick.turnOver();
    expect(pick.shots, [c, a, b]);
  });

  test('After sending, the last one stays and the next tap swaps again', () {
    pick.offer(a);
    pick.tap(b);
    pick.tap(c);
    pick.reset(c);
    expect(pick.shots, [c]);
    pick.tap(a);
    expect(pick.shots, [a]);
  });

  test('A deleted photo leaves the pick; with nothing left the newest one is offered again', () {
    pick.offer(a);
    pick.tap(b);
    pick.remove({'b'});
    expect(pick.shots, isEmpty);
    pick.offer(c);
    expect(pick.shots, [c]);
  });

  test('A photo that was cropped meanwhile stays picked, as it looks now', () {
    pick.offer(a);
    pick.tap(b);
    pick.tap(c);
    var told = 0;
    pick.addListener(() => told++);
    pick.refresh(const [_Photo('a'), _Photo('b'), _Photo('c')]);
    expect(told, 0);
    pick.refresh(const [_Photo('b', version: 1), _Photo('d', version: 1)]);
    expect(told, 1);
    expect(pick.shots, [b, c]);
    expect(pick.shots.first.version, 1);
    expect(pick.byHand, isTrue);
  });

  test('The home page compiles with it', () => expect(HomePage, isNotNull));
}
