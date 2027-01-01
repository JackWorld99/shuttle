import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/file_badge.dart';
import 'package:localsend_app/widget/shareme/wall/wall_shelf.dart';
import 'package:localsend_app/widget/shareme/wall/wall_tiles.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

// What hangs on the wall fits into its tile: the rows of a narrow window are low, and Windows can make letters more than twice as large.

/// The lowest paper that WallLayout makes, and the tallest
const _heights = [76.0, 90.0, 104.0, 130.0, 159.0, 160.0, 185.0, 239.0, 240.0, 390.0];

/// The narrowest, and a wide one
const _widths = [236.0, 420.0];
const _letters = [1.0, 1.4, 2.25];

final _nothing = WallActions(onOpen: (_) {}, onCopy: (_) async => true, onFolder: (_) {}, onMenu: (_, _) {});

WallItem _item(String name, {bool text = false}) => WallItem(
  entry: ReceiveHistoryEntry(
    id: '1',
    fileName: name,
    fileType: text ? FileType.text : FileType.other,
    path: text ? null : 'C:/$name',
    savedToGallery: false,
    isMessage: text,
    fileSize: 859400,
    senderAlias: 'Phone',
    timestamp: DateTime.utc(2026, 12, 24),
    senderFingerprint: 'fp',
    checksumVerified: true,
    batchId: null,
  ),
  kind: text ? WallKind.text : WallKind.file,
);

Future<void> _show(WidgetTester tester, Widget tile, {required double height, double width = 236, double letters = 1}) => tester.pumpWidget(
  MaterialApp(
    theme: buildShareMeTheme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(letters)),
      child: Material(
        child: Center(
          child: SizedBox(width: width, height: height, child: tile),
        ),
      ),
    ),
  ),
);

void main() {
  for (final (what, tile, lowest) in <(String, Widget, double)>[
    ('a file', WallTile(item: _item('Quarterly report and budget for next year (third version).xlsx'), actions: _nothing), 76),
    ('a file with a short name', WallTile(item: _item('a.pdf'), actions: _nothing), 76),
    ('a link', WallTile(item: _item('https://github.com/JackWorld99/shuttle/releases/latest', text: true), actions: _nothing), 76),
    ('a code', WallTile(item: _item('482913', text: true), actions: _nothing), 76),
    ('a long text', WallTile(item: _item('Meeting moved to three. ' * 30, text: true), actions: _nothing), 76),
    // Always in the first row, which is taller
    for (final left in [null, const Duration(minutes: 3)])
      (
        'something on its way (${left == null ? 'just begun' : 'time known'})',
        ComingTile(
          arrival: FileArrival(
            name: 'Quarterly report and budget for next year (third version).xlsx',
            type: FileType.other,
            count: 1,
            size: 859400,
            pace: ArrivalPace(part: 0.42, left: left),
            from: DeviceType.mobile,
          ),
          onCancel: () {},
        ),
        108,
      ),
  ]) {
    testWidgets('$what fits into every row', (tester) async {
      for (final height in _heights.where((h) => h >= lowest)) {
        for (final (letters, width) in [
          for (final l in _letters)
            for (final w in _widths) (l, w),
        ]) {
          final where = '$width × $height, letters ×$letters';
          await _show(tester, tile, height: height, width: width, letters: letters);
          expect(tester.takeException(), isNull, reason: where);
          final box = tester.getRect(find.byWidget(tile)).inflate(0.01);
          for (final text in find.descendant(of: find.byWidget(tile), matching: find.byType(Text)).evaluate()) {
            final place = tester.getRect(find.byWidget(text.widget));
            expect(box.contains(place.topLeft) && box.contains(place.bottomRight), isTrue, reason: '$where: ${(text.widget as Text).data}');
          }
        }
      }
    });
  }

  testWidgets('a few words and a link have the icon beside them, also in a row that is higher than usual', (tester) async {
    for (final words in ['482913', 'https://github.com/JackWorld99/shuttle', 'Room 5 at three']) {
      final tile = WallTile(item: _item(words, text: true), actions: _nothing);
      await _show(tester, tile, height: 185, width: 420);
      final box = tester.getRect(find.byWidget(tile));
      expect(tester.getCenter(find.byIcon(LucideIcons.copy)).dy, closeTo(box.center.dy, 1), reason: words);
    }
    final letter = WallTile(item: _item('Meeting moved to three. ' * 30, text: true), actions: _nothing);
    await _show(tester, letter, height: 185, width: 420);
    expect(tester.getCenter(find.byIcon(LucideIcons.copy)).dy, greaterThan(tester.getRect(find.byWidget(letter)).center.dy + 40));
  });

  testWidgets('a very long text ends after a whole character, not in the middle of an emoji', (tester) async {
    await _show(tester, WallTile(item: _item('${'a' * 399}😀${'b' * 80}', text: true), actions: _nothing), height: 320, width: 900);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('a😀…'), findsOneWidget);
  });

  testWidgets('a file keeps its picture, name and size where there is room', (tester) async {
    await _show(tester, WallTile(item: _item('a.pdf'), actions: _nothing), height: 76);
    expect(tester.widget<FileBadge>(find.byType(FileBadge)).size, 46);
    expect(find.text('a.pdf'), findsOneWidget);
    expect(find.textContaining('KB'), findsOneWidget);
  });
}
