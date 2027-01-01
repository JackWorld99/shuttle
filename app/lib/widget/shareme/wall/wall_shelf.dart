import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' hide mergeSort;
import 'package:flutter/material.dart' show DateUtils;
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/util/native/shell_picture.dart';
import 'package:localsend_app/widget/shareme/photo/file_picture.dart';
import 'package:localsend_app/widget/shareme/wall/wall_layout.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:logging/logging.dart';

final _logger = Logger('WallShelf');

enum WallKind { picture, text, file }

/// Something that was received, as it hangs on the wall.
class WallItem {
  final ReceiveHistoryEntry entry;
  final WallKind kind;

  /// Width divided by height, for a picture
  final double ratio;

  const WallItem({required this.entry, required this.kind, this.ratio = 1});

  String get id => entry.id;

  WallThing get thing => switch (kind) {
    WallKind.picture => WallThing.picture(id, ratio),
    WallKind.text => WallThing.paper(id, slots: _long(entry.fileName.trim()) ? 2 : 1),
    WallKind.file => WallThing.paper(id),
  };

  /// More than two lines on a piece of paper
  static bool _long(String text) {
    var lines = 0;
    for (final line in text.split('\n')) {
      // Chinese characters are twice as wide as Latin ones
      final width = line.runes.fold(0, (sum, rune) => sum + (rune >= 0x2E80 ? 2 : 1));
      lines += math.max(1, (width / 34).ceil());
      if (lines > 2) return true;
    }
    return false;
  }

  static WallKind kindOf(ReceiveHistoryEntry entry) => entry.isMessage
      ? WallKind.text
      : switch (entry.fileType) {
          FileType.image || FileType.video => WallKind.picture,
          _ => WallKind.file,
        };
}

/// What hangs on the wall: everything received that is still where it was saved. The shapes of the pictures are read before they are hung
/// up, so nothing jumps while they load.
class WallShelf extends ChangeNotifier {
  /// A picture whose shape can't be read
  static const _photoRatio = 4 / 3;
  static const _videoRatio = 16 / 9;

  /// Narrower or wider pictures are cut off at the edges
  static const _thinnest = 0.46;
  static const _widest = 2.4;

  /// Null until the first look at the files is over
  List<List<WallItem>>? get days => _days;
  List<List<WallItem>>? _days;

  /// Everything on it, newest first
  Iterable<WallItem> get items => (_days ?? const []).flattened;

  /// The entries whose files exist, and the shapes of the pictures among them
  final _shapes = <String, double?>{};
  final _gone = <String>{};
  List<ReceiveHistoryEntry> _entries = const [];
  int _serial = 0;
  bool _disposed = false;

  /// Hangs up what [entries] are about. New ones appear as soon as their files have been looked at.
  Future<void> show(List<ReceiveHistoryEntry> entries) async {
    _entries = entries;
    final serial = ++_serial;
    final unknown = [
      for (final e in entries)
        if (!e.isMessage && e.path != null && !_shapes.containsKey(e.id) && !_gone.contains(e.id)) e,
    ];
    if (unknown.isNotEmpty) {
      await _look(unknown);
      // Later entries have been handed in meanwhile: their call hangs up everything
      if (_disposed || serial != _serial) return;
    }
    _hang();
  }

  /// Files are moved and deleted in other programs too
  Future<void> lookAgain() async {
    final files = [
      for (final e in _entries)
        if (e.path case final path? when !e.isMessage) (id: e.id, path: path),
    ];
    if (files.isEmpty) return;
    final paths = {for (final f in files) f.path}.toList();
    final there = await Isolate.run(() => _exist(paths));
    if (_disposed) return;
    final back = [
      for (final f in files)
        if (there.contains(f.path) && _gone.contains(f.id)) f.id,
    ];
    final left = [
      for (final f in files)
        if (!there.contains(f.path) && !_gone.contains(f.id)) f.id,
    ];
    _gone
      ..removeAll(back)
      ..addAll(left);
    if (back.isNotEmpty || left.isNotEmpty) await show(_entries);
  }

  Future<void> _look(List<ReceiveHistoryEntry> entries) async {
    // One that comes back, or was saved under the name of one that is gone, is measured again
    final pictures = {for (final e in entries) e.path!: e.fileType == FileType.image};
    Map<String, double?> found;
    try {
      found = await Isolate.run(() => _measure(pictures));
    } catch (e) {
      _logger.warning('Could not look at the files', e);
      found = {for (final path in pictures.keys) path: null};
    }
    // Videos, and photos in a format of which only Windows knows the shape
    final unclear = {
      for (final e in entries)
        if (WallItem.kindOf(e) == WallKind.picture && found.containsKey(e.path) && found[e.path] == null) e.path!,
    };
    await Future.wait([
      for (final path in unclear) _askWindows(path).then((ratio) => found[path] = ratio),
    ]);
    for (final e in entries) {
      if (found.containsKey(e.path)) {
        _shapes[e.id] = found[e.path];
      } else {
        _gone.add(e.id);
      }
    }
  }

  static Future<double?> _askWindows(String path) async {
    final image = await shellPicture(path, pixels: 96).timeout(const Duration(milliseconds: 1200), onTimeout: () => null);
    if (image == null) return null;
    final ratio = image.width / image.height;
    image.dispose();
    return ratio;
  }

  void _hang() {
    // The place of a file that was moved away may have been taken by a newer one: it hangs there once
    final newest = <String, String>{};
    for (final e in _entries.sortedBy((e) => e.timestamp)) {
      if (!e.isMessage && e.path != null) newest[e.path!] = e.id;
    }
    final items = <WallItem>[
      for (final e in _inOrder(_entries))
        if (e.isMessage || _shapes.containsKey(e.id) && !_gone.contains(e.id) && newest[e.path] == e.id)
          WallItem(entry: e, kind: WallItem.kindOf(e), ratio: _ratio(e)),
    ];
    _days = items.splitBetween((a, b) => !DateUtils.isSameDay(_dayOf(a.entry), _dayOf(b.entry))).toList();
    notifyListeners();
  }

  double _ratio(ReceiveHistoryEntry e) => (_shapes[e.id] ?? (e.fileType == FileType.video ? _videoRatio : _photoRatio)).clamp(_thinnest, _widest);

  /// When the transfer of an entry ended: one that runs past midnight stays together
  final _ends = <String, DateTime>{};

  DateTime _dayOf(ReceiveHistoryEntry e) => (_ends[e.batchId] ?? e.timestamp).toLocal();

  /// The newest transfer first, and what came together in the order it was sent
  List<ReceiveHistoryEntry> _inOrder(List<ReceiveHistoryEntry> entries) {
    // Stable, unlike List.sort: what came at the same moment must not change places later
    final sorted = [...entries];
    mergeSort(sorted, compare: (a, b) => b.timestamp.compareTo(a.timestamp));
    _ends.clear();
    final batches = <String, List<ReceiveHistoryEntry>>{};
    for (final e in sorted) {
      final batch = e.batchId;
      if (batch != null) _ends.putIfAbsent(batch, () => e.timestamp);
      batches.putIfAbsent(batch ?? 'single ${e.id}', () => []).add(e);
    }
    return [for (final batch in batches.values) ...batch.reversed];
  }

  /// The same as the layout sees it
  List<WallDay> layoutDays({WallThing? coming}) {
    final days = [
      for (final day in _days ?? const <List<WallItem>>[]) WallDay(DateUtils.dateOnly(_dayOf(day.first.entry)), [for (final i in day) i.thing]),
    ];
    if (coming == null) return days;
    final today = DateUtils.dateOnly(DateTime.now());
    final first = days.firstOrNull;
    return first != null && DateUtils.isSameDay(first.day, today)
        ? [
            WallDay(today, [coming, ...first.things]),
            ...days.skip(1),
          ]
        : [
            WallDay(today, [coming]),
            ...days,
          ];
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// In an isolate: the files among [pictures] that exist. Those marked true with their shape, as far as it can be read.
  static Future<Map<String, double?>> _measure(Map<String, bool> pictures) async {
    final there = await _exist(pictures.keys.toList());
    return {
      for (final path in there) path: pictures[path]! ? pictureShape(path) : null,
    };
  }

  /// A path on a drive that isn't there right now may take long to answer
  static Future<Set<String>> _exist(List<String> paths) async {
    final there = await Future.wait([
      for (final path in paths) File(path).exists().timeout(const Duration(seconds: 2), onTimeout: () => false).catchError((_) => false),
    ]);
    return {
      for (final (i, path) in paths.indexed)
        if (there[i]) path,
    };
  }
}
