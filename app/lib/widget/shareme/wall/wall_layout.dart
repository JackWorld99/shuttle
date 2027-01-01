import 'dart:math' as math;
import 'dart:ui';

/// Something that hangs on the wall. A picture keeps its shape. A text, a link or a file is a piece of paper: it has no shape of its own and
/// shares a column with others, so a few words don't take the room of a photo.
class WallThing {
  final String id;

  /// Width divided by height, null for paper
  final double? ratio;

  /// How much of a column a piece of paper needs
  final int slots;

  const WallThing.picture(this.id, double this.ratio) : slots = 0;

  const WallThing.paper(this.id, {this.slots = 1}) : ratio = null;
}

/// A day on the wall and what hangs there, newest first.
class WallDay {
  final DateTime day;
  final List<WallThing> things;

  const WallDay(this.day, this.things);
}

/// What stands beside each other in a row: a picture, or papers on top of each other.
class _Unit {
  final double? ratio;
  final List<WallThing> things;

  /// Slots without a paper
  int free;

  _Unit.picture(WallThing thing) : ratio = thing.ratio, things = [thing], free = 0;

  _Unit.column(int slots) : ratio = null, things = [], free = slots;
}

/// Things of one day in one row. A column of papers stands where its newest one would hang.
class _Group {
  final DateTime day;

  /// How many papers stand on top of each other
  final int slots;
  final units = <_Unit>[];

  /// The sum of the shapes of the pictures
  double ratios = 0;
  int columns = 0;

  _Group(this.day, this.slots, Iterable<WallThing> things) {
    things.forEach(add);
  }

  void add(WallThing thing) {
    if (thing.ratio case final ratio?) {
      units.add(_Unit.picture(thing));
      ratios += ratio;
      return;
    }
    final takes = math.min(thing.slots, slots);
    var column = units.where((u) => u.free >= takes).firstOrNull;
    if (column == null) {
      units.add(column = _Unit.column(slots));
      columns++;
    }
    column.things.add(thing);
    column.free -= takes;
  }

  double get gaps => WallLayout.gap * (units.length - 1);

  /// Slots that stay empty: below a single text of a few words
  int get holes => units.where((u) => u.things.length == 1 && u.things.single.slots < 2).fold(0, (sum, u) => sum + u.free);

  double width(_Fit fit) => ratios * fit.height + columns * fit.column + gaps;
}

/// How high a row gets and how wide its columns, and how much too large that is: 1 is just right, below that it is squeezed.
typedef _Fit = ({double height, double column, double slack});

/// Where everything hangs. Rows fill the width, so all of them end at the same edge: the idea of Flickr's justified-layout (MIT), with
/// three changes. A long day is broken where all its rows come out about equally high, days with few things share a row, each under its
/// own date, and papers stand in columns that give way, so the pictures beside them get the height they should have.
class WallLayout {
  static const gap = 12.0;

  /// Between two days in a row
  static const dayGap = 30.0;

  /// Above the next row of days
  static const between = 24.0;

  /// How high a slot for paper should be, and the least
  static const _slot = 82.0;
  static const _lowSlot = 76.0;

  final Map<String, Rect> places;
  final List<({DateTime day, Offset at})> days;
  final double height;

  /// The room for the date above its day
  final double label;

  const WallLayout._({required this.places, required this.days, required this.height, required this.label});

  /// The newest row is taller than the others if there are pictures in it
  static double tallRow(double width) => (width * 0.29).clamp(180.0, 320.0);

  static double lowRow(double width) => (width * 0.178).clamp(130.0, 200.0);

  /// [letters]: how much larger than usual the letters are
  factory WallLayout.of(List<WallDay> days, {required double width, double letters = 1}) => _Hanger(width, letters).hang(days);
}

class _Hanger {
  final double width;

  /// The room for the date, and the least room for a day because of its date
  final double label;
  final double narrowest;

  /// The widths of a column: at least, where the row can't be filled anyway, and at most
  final double slim;
  final double usual;
  final double broad;

  final places = <String, Rect>{};
  final dates = <({DateTime day, Offset at})>[];
  double y = 0;

  _Hanger(this.width, double letters)
    : label = 11 + 20 * letters,
      narrowest = 112 * letters,
      slim = math.min(236 * letters, width),
      usual = math.min(320 * letters, width),
      broad = math.min(420 * letters, width);

  WallLayout hang(List<WallDay> days) {
    var sharing = <WallDay>[];

    void hangSharing() {
      if (sharing.isEmpty) return;
      final row = _together(sharing);
      final fit = row.fit!.slack > 1.22 ? (height: row.right, column: usual, slack: 1.0) : row.fit!;
      if (dates.isNotEmpty) y += WallLayout.between;
      final starts = <double>[];
      var x = 0.0;
      for (final g in row.groups) {
        starts.add(x);
        dates.add((day: g.day, at: Offset(x, y)));
        x += math.max(g.width(fit), narrowest) + WallLayout.dayGap;
      }
      y += label;
      y = [for (final (i, g) in row.groups.indexed) _put(g, starts[i], fit, least: narrowest)].reduce(math.max);
      sharing = [];
    }

    // Few enough things for a row that it shares with other days
    bool small(WallDay d) {
      final row = _together([d]);
      return _bearable(row.fit, row.right, row.groups) && row.fit!.slack >= 0.8;
    }

    // Whether the row comes closer to the height it should have with [next] in it
    bool joins(WallDay next) {
      final row = _together([...sharing, next]);
      if (!_bearable(row.fit, row.right, row.groups)) return false;
      final slack = row.fit!.slack;
      return slack >= 1 || 1 / slack < _together(sharing).fit!.slack;
    }

    for (final d in days) {
      if (d.things.isEmpty) continue;
      if (sharing.isNotEmpty && small(d) && joins(d)) {
        sharing.add(d);
        continue;
      }
      hangSharing();
      if (small(d)) {
        sharing = [d];
        continue;
      }
      // A day with rows of its own
      final rows = _rows(d);
      if (dates.isNotEmpty) y += WallLayout.between;
      dates.add((day: d.day, at: Offset(0, y)));
      y += label;
      for (final (i, row) in rows.indexed) {
        if (i > 0) y += WallLayout.gap;
        y = _put(row.group, 0, row.fit);
      }
    }
    hangSharing();
    return WallLayout._(places: places, days: dates, height: y, label: label);
  }

  /// Hangs up [group] from [x] on, and returns where it ends at the bottom. Pictures narrower than their date get as wide as it ([least]), at
  /// most by half, so this row ends at the edge, too.
  double _put(_Group group, double x, _Fit fit, {double least = 0}) {
    final more = group.columns > 0 ? 0.0 : (least - group.width(fit)).clamp(0.0, group.ratios * fit.height / 2) / group.units.length;
    final slot = (fit.height - WallLayout.gap * (group.slots - 1)) / group.slots;
    var bottom = y;
    for (final u in group.units) {
      if (u.ratio case final ratio?) {
        final wide = ratio * fit.height + more;
        places[u.things.single.id] = Rect.fromLTWH(x, y, wide, fit.height);
        x += wide + WallLayout.gap;
        bottom = math.max(bottom, y + fit.height);
        continue;
      }
      var top = y;
      // What is left over in a column goes to its longest text. Short ones share it evenly, so the column ends where the picture beside it
      // does; only a single one stays small, or a few words would get the room of a photo.
      final longest = u.things.map((t) => t.slots).reduce(math.max);
      final count = u.things.length;
      final even = longest == 1 && count > 1 ? (fit.height - WallLayout.gap * (count - 1)) / count : null;
      var spare = longest > 1 ? u.free : 0;
      for (final t in u.things) {
        var takes = math.min(t.slots, group.slots);
        if (t.slots == longest) {
          takes += spare;
          spare = 0;
        }
        final height = even ?? slot * takes + WallLayout.gap * (takes - 1);
        places[t.id] = Rect.fromLTWH(x, top, fit.column, height);
        top += height + WallLayout.gap;
      }
      x += fit.column + WallLayout.gap;
      bottom = math.max(bottom, top - WallLayout.gap);
    }
    return bottom;
  }

  /// How high a row should be, and how many papers stand on top of each other in it: at least two
  ({double right, int slots}) _target({required bool first, required bool pictures, required bool papers}) {
    final height = first && pictures ? WallLayout.tallRow(width) : WallLayout.lowRow(width);
    final slots = math.max(2, ((height + WallLayout.gap) / (WallLayout._slot + WallLayout.gap)).floor());
    return (right: papers ? math.max(height, WallLayout._slot * slots + WallLayout.gap * (slots - 1)) : height, slots: slots);
  }

  /// Below that a row looks squeezed
  bool _bearable(_Fit? fit, double right, List<_Group> groups) {
    if (fit == null) return false;
    final slots = groups.first.slots;
    final papers = groups.any((g) => g.columns > 0);
    return fit.height >= math.max(right * 0.62, papers ? WallLayout._lowSlot * slots + WallLayout.gap * (slots - 1) : 0);
  }

  /// [days] in one row that is as wide as the wall
  ({_Fit? fit, double right, List<_Group> groups}) _together(List<WallDay> days) {
    final (:right, :slots) = _target(
      first: dates.isEmpty,
      pictures: days.any((d) => d.things.any((t) => t.ratio != null)),
      papers: days.any((d) => d.things.any((t) => t.ratio == null)),
    );
    final groups = [for (final d in days) _Group(d.day, slots, d.things)];
    // A day that is narrower than its date takes the room of the date
    var narrow = const <_Group>{};
    for (;;) {
      final others = groups.where((g) => !narrow.contains(g)).toList();
      final room = width - WallLayout.dayGap * (days.length - 1) - narrow.length * narrowest;
      final fit = others.isEmpty
          ? (room < 0 ? null : (height: right, column: usual, slack: double.infinity))
          : _fit(
              ratios: others.fold(0, (sum, g) => sum + g.ratios),
              columns: others.fold(0, (sum, g) => sum + g.columns),
              room: room - others.fold<double>(0, (sum, g) => sum + g.gaps),
              right: right,
            );
      final more = fit == null ? narrow : {...narrow, ...others.where((g) => g.width(fit) < narrowest)};
      if (more.length == narrow.length) return (fit: fit, right: right, groups: groups);
      narrow = more;
    }
  }

  /// What makes a row [room] wide, not counting the gaps. The columns give way first, so the pictures come as close to the height [right] as
  /// possible. Null if there isn't enough room.
  _Fit? _fit({required double ratios, required int columns, required double room, required double right}) {
    if (ratios == 0) {
      final column = room / columns;
      return column < slim - 0.01 ? null : (height: right, column: column, slack: math.max(1, column / broad));
    }
    final column = columns == 0 ? 0.0 : ((room - ratios * right) / columns).clamp(slim, broad);
    final height = (room - columns * column) / ratios;
    return height <= 0 ? null : (height: height, column: column, slack: height / right);
  }

  /// Breaks a day into rows, so that all of them are as close as possible to the height they should have, and the last one isn't nearly
  /// empty.
  List<({_Group group, _Fit fit})> _rows(WallDay day) {
    final things = day.things;
    final cost = List<double>.filled(things.length + 1, double.infinity)..[0] = 0;
    final start = List<int>.filled(things.length + 1, 0);
    final rows = List<({int slots, _Fit fit})?>.filled(things.length + 1, null);
    for (var from = 0; from < things.length; from++) {
      if (cost[from].isInfinite) continue;
      _Group? group;
      for (var end = from + 1; end <= things.length; end++) {
        final last = things[end - 1];
        final (:right, :slots) = _target(
          first: dates.isEmpty && from == 0,
          pictures: last.ratio != null || (group?.ratios ?? 0) > 0,
          papers: last.ratio == null || (group?.columns ?? 0) > 0,
        );
        if (group?.slots == slots) {
          group!.add(last);
        } else {
          group = _Group(day.day, slots, things.getRange(from, end));
        }
        var fit = _fit(ratios: group.ratios, columns: group.columns, room: width - group.gaps, right: right);
        if (end > from + 1 && !_bearable(fit, right, [group])) break;
        double off;
        if (end == things.length && fit!.slack > 1.15) {
          // The last row doesn't have to be full
          fit = (height: right, column: usual, slack: 1);
          final free = 1 - group.width(fit) / width;
          off = 0.01 + 0.09 * free * free;
        } else {
          final by = math.log(fit!.slack);
          off = by * by;
        }
        // Rather one more paper in a column than a hole in it, or the hole in the last row
        off += (end == things.length ? 0.005 : 0.02) * group.holes;
        if (cost[from] + off < cost[end]) {
          cost[end] = cost[from] + off;
          start[end] = from;
          rows[end] = (slots: slots, fit: fit);
        }
      }
    }
    final result = <({_Group group, _Fit fit})>[];
    for (var end = things.length; end > 0; end = start[end]) {
      result.add((group: _Group(day.day, rows[end]!.slots, things.getRange(start[end], end)), fit: rows[end]!.fit));
    }
    return result.reversed.toList();
  }
}
