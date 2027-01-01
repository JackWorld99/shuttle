import 'dart:math';
import 'dart:ui';

import 'package:localsend_app/widget/shareme/wall/wall_layout.dart';
import 'package:test/test.dart';

// Where the things on the PC's home page hang.

const _width = 1132.0;

/// In place of the shape of a picture: a short text or a file, and a long text
const _note = 0.0;
const _letter = -1.0;

WallDay _day(int daysAgo, List<double> things) => WallDay(
  DateTime(2026, 12, 23 - daysAgo),
  [
    for (final (i, r) in things.indexed) r > 0 ? WallThing.picture('$daysAgo.$i', r) : WallThing.paper('$daysAgo.$i', slots: r == _note ? 1 : 2),
  ],
);

/// The rows from top to bottom, if there are only pictures
List<List<Rect>> _rows(WallLayout layout) {
  final rows = <double, List<Rect>>{};
  for (final place in layout.places.values) {
    rows.putIfAbsent(place.top, () => []).add(place);
  }
  return [for (final top in rows.keys.toList()..sort()) rows[top]!..sort((a, b) => a.left.compareTo(b.left))];
}

void main() {
  test('Nothing overlaps or sticks out, pictures keep their shape, and paper has room for its words', () {
    final random = Random(7);
    for (var round = 0; round < 300; round++) {
      final width = 360 + random.nextDouble() * 1400;
      final letters = const [1.0, 1.0, 1.4, 2.25][random.nextInt(4)];
      final papers = random.nextDouble();
      double thing() => random.nextDouble() < papers ? (random.nextBool() ? _note : _letter) : 0.46 + random.nextDouble() * 1.94;
      final days = [
        for (var d = 0; d < 1 + random.nextInt(9); d++) _day(d, [for (var i = 0; i < 1 + random.nextInt(d == 0 ? 24 : 7); i++) thing()]),
      ];
      final layout = WallLayout.of(days, width: width, letters: letters);
      final places = layout.places;
      expect(places, hasLength(days.fold<int>(0, (n, d) => n + d.things.length)));
      for (final d in days) {
        for (final t in d.things) {
          final place = places[t.id]!;
          if (t.ratio case final ratio?) {
            // Unless its day is narrower than the date
            final wider = place.width - ratio * place.height;
            expect(wider, greaterThanOrEqualTo(-0.01), reason: 'round $round');
            if (wider > 0.01) expect(place.width, lessThanOrEqualTo(112 * letters + 0.01), reason: 'round $round');
          } else {
            expect(place.height, greaterThanOrEqualTo(75.9), reason: 'round $round');
            expect(place.width, greaterThanOrEqualTo(min(236, width) - 0.1), reason: 'round $round');
          }
          expect(place.left, greaterThanOrEqualTo(-0.01));
          expect(place.right, lessThanOrEqualTo(width + 0.01), reason: 'round $round');
          expect(place.bottom, lessThanOrEqualTo(layout.height + 0.01));
        }
      }
      final all = places.values.toList();
      for (final (i, a) in all.indexed) {
        for (final b in all.skip(i + 1)) {
          expect(a.deflate(0.01).overlaps(b.deflate(0.01)), isFalse, reason: 'round $round: $a and $b');
        }
      }
      expect(layout.days.map((d) => d.day), days.map((d) => d.day), reason: 'each day has its date, in this order');
    }
  });

  test('A photo that is narrower than its date gets as wide as it, so its row ends at the edge, too', () {
    final layout = WallLayout.of([
      _day(0, [1.5, 1.5, 1.5]),
      _day(1, [_letter, _letter, 0.46, 0.46]),
      _day(3, [0.46, 0.46]),
      _day(5, [0.46]),
    ], width: _width);
    final last = layout.places['5.0']!;
    expect(last.top, layout.places['1.0']!.top);
    expect(last.width / last.height, inInclusiveRange(0.5, 0.69));
    expect(last.right, closeTo(_width, 0.01));
    expect(layout.days.last.at.dx, last.left);
    // The others have room enough
    final other = layout.places['3.0']!;
    expect(other.width / other.height, closeTo(0.46, 0.001));
  });

  test('The newest row is the tallest, and full rows end at the edge', () {
    final layout = WallLayout.of([
      _day(0, [1.5, 0.75, 1.0, 0.46, 1.62, 1.2, 1.62, 1.33]),
      _day(1, [1.5, 2.4, 1.33, 1.5, 1.2, 1.33, 1.62]),
    ], width: _width);
    final rows = _rows(layout);
    expect(rows.first.first.height, greaterThan(rows[1].first.height));
    expect(rows.first.last.right, closeTo(_width, 0.01));
    for (final row in rows) {
      expect(row.map((r) => r.height).toSet(), hasLength(1));
    }
  });

  test('Days with one or two things share a row, each below its own date', () {
    final layout = WallLayout.of([
      _day(0, [0.46]),
      _day(1, [0.46]),
      _day(2, [0.75]),
      _day(4, [1.33]),
    ], width: _width);
    expect(_rows(layout), hasLength(1));
    expect(layout.days.map((d) => d.at.dy).toSet(), hasLength(1));
    for (final (i, day) in layout.days.indexed) {
      final first = layout.places[const ['0.0', '1.0', '2.0', '4.0'][i]]!;
      expect(day.at.dx, first.left);
      expect(first.top - day.at.dy, layout.label);
    }
    for (final (a, b) in [(0, 1), (1, 2), (2, 3)]) {
      expect(layout.days[b].at.dx - layout.days[a].at.dx, greaterThanOrEqualTo(100), reason: 'room for the date');
    }
  });

  test('A day joins the row of the others if that brings the row closer to its height', () {
    // Without the fourth day the row would be a quarter empty
    final four = WallLayout.of([
      _day(0, [0.46]),
      _day(1, [0.75]),
      _day(2, [1.25]),
      _day(3, [1.62]),
    ], width: _width);
    expect(_rows(four), hasLength(1));
    expect(four.places.values.last.right, closeTo(_width, 0.01));

    // Three pictures fill it: the next day begins a new one
    final full = WallLayout.of([
      _day(0, [1.33]),
      _day(1, [1.33]),
      _day(2, [1.33]),
      _day(3, [1.33]),
    ], width: _width);
    expect(_rows(full).map((r) => r.length), [3, 1]);
  });

  test('The last thing of a long day does not hang alone', () {
    for (var count = 5; count < 40; count++) {
      final layout = WallLayout.of([
        _day(0, [
          for (var i = 0; i < count; i++) const [1.5, 0.75, 1.0, 1.33][i % 4],
        ]),
      ], width: _width);
      final rows = _rows(layout);
      if (rows.length < 2) continue;
      final last = rows.last;
      expect(last.last.right, greaterThan(_width * 0.3), reason: '$count things');
    }
  });

  test('One picture is as high as the first row, not as wide as the window', () {
    final layout = WallLayout.of([
      _day(0, [1.5]),
    ], width: _width);
    expect(layout.places.values.single.height, WallLayout.tallRow(_width));
  });

  test('Short texts and files stand on top of each other beside a picture, as high as it is', () {
    final places = WallLayout.of([
      _day(0, [0.75, _note, _note, _note]),
    ], width: _width).places;
    final papers = [
      for (final i in [1, 2, 3]) places['0.$i']!,
    ];
    expect(papers.map((p) => p.left).toSet(), hasLength(1));
    expect(papers.map((p) => p.height.round()).toSet(), hasLength(1));
    expect(papers.first.top, places['0.0']!.top);
    expect(papers.last.bottom, closeTo(places['0.0']!.bottom, 0.01));
  });

  test('Two of them share the height of the picture, one alone stays small', () {
    final layout = WallLayout.of([
      _day(0, [0.46, _note, _note]),
      _day(1, [0.46, _note]),
    ], width: _width);
    final places = layout.places;
    expect(layout.days.map((d) => d.at.dy).toSet(), hasLength(1));
    expect(places['0.1']!.height, closeTo(places['0.2']!.height, 0.01));
    expect(places['0.1']!.top, places['0.0']!.top);
    expect(places['0.2']!.bottom, closeTo(places['0.0']!.bottom, 0.01));
    expect(places['1.1']!.height, lessThan(places['1.0']!.height / 2));
  });

  test('A column is filled before the next row begins', () {
    // In a narrow window: three photos fill the first row, the screenshot and two of the papers the second
    final places = WallLayout.of([
      _day(0, [0.75, 1.0, 0.75, 0.46, _note, _note, _note]),
    ], width: 448).places;
    expect(places['0.5']!.left, places['0.4']!.left);
    expect(places['0.5']!.bottom, closeTo(places['0.3']!.bottom, 0.01));
  });

  test('A few words are never as large as a photo', () {
    for (final things in const [
      [_note],
      [_note, 0.46],
      [0.46, _note],
      [_note, _note],
      [_letter, _note],
      [1.5, 1.5, _note, 0.75, 1.5, 0.46, 1.5, _note, 0.75, 1.5, 1.5],
    ]) {
      for (final width in [420.0, 760.0, 980.0, _width, 1700.0]) {
        final places = WallLayout.of([_day(0, things)], width: width).places;
        for (final (i, thing) in things.indexed) {
          if (thing == _note) expect(places['0.$i']!.height, lessThan(160), reason: '$things at $width');
        }
      }
    }
  });

  test('A day with only a few words takes no more height than they need', () {
    final layout = WallLayout.of([
      _day(0, [_note]),
      _day(1, [_note, _note]),
    ], width: _width);
    expect(layout.days.map((d) => d.at.dy).toSet(), hasLength(1));
    final one = WallLayout.of([
      _day(0, [_note]),
    ], width: _width);
    expect(one.height, lessThan(140));
  });

  test('A long text gets what is left in its column', () {
    final places = WallLayout.of([
      _day(0, [0.75, _letter]),
    ], width: _width).places;
    expect(places['0.1']!.height, closeTo(places['0.0']!.height, 0.01));
  });

  test('Nothing there', () {
    expect(WallLayout.of(const [], width: _width).height, 0);
  });
}
