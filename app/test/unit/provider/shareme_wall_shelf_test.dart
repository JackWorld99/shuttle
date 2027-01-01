import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/widget/shareme/wall/wall_layout.dart';
import 'package:localsend_app/widget/shareme/wall/wall_shelf.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:test/test.dart';

// What hangs on the PC's home page, and in which order.

void main() {
  late Directory dir;
  var next = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('wall_shelf_'));
  tearDown(() => dir.deleteSync(recursive: true));

  ReceiveHistoryEntry entry(
    String name,
    DateTime at, {
    String? batch,
    FileType type = FileType.image,
    bool message = false,
  }) => ReceiveHistoryEntry(
    id: '${next++}',
    fileName: name,
    fileType: type,
    path: message ? null : '${dir.path}${Platform.pathSeparator}$name',
    savedToGallery: false,
    isMessage: message,
    fileSize: 1,
    senderAlias: 'Phone',
    timestamp: at.toUtc(),
    senderFingerprint: 'fp',
    checksumVerified: true,
    batchId: batch,
  );

  File picture(String name, int width, int height, {int? orientation}) {
    final image = img.Image(width: width, height: height);
    if (orientation != null) image.exif.imageIfd.orientation = orientation;
    return File('${dir.path}${Platform.pathSeparator}$name')..writeAsBytesSync(name.endsWith('.png') ? img.encodePng(image) : img.encodeJpg(image));
  }

  List<String> names(WallShelf shelf) => [for (final i in shelf.items) i.entry.fileName];

  final noon = DateTime(2026, 12, 20, 12);

  test('The newest transfer comes first, and what came together stays in its order', () async {
    for (final n in ['a.png', 'b.png', 'c.png', 'd.png']) {
      picture(n, 40, 20);
    }
    final shelf = WallShelf();
    await shelf.show([
      entry('c.png', noon.add(const Duration(minutes: 2)), batch: 'x'),
      entry('b.png', noon.add(const Duration(minutes: 1)), batch: 'x'),
      entry('a.png', noon, batch: 'x'),
      entry('d.png', noon.subtract(const Duration(hours: 1))),
      entry('A text', noon.add(const Duration(minutes: 9)), message: true),
    ]);
    expect(names(shelf), ['A text', 'a.png', 'b.png', 'c.png', 'd.png']);
    expect(shelf.days, hasLength(1));
  });

  test('Each day by itself; a transfer that runs past midnight stays together', () async {
    for (final n in ['a.png', 'b.png', 'c.png']) {
      picture(n, 40, 20);
    }
    final shelf = WallShelf();
    await shelf.show([
      entry('b.png', DateTime(2026, 12, 21, 0, 1), batch: 'x'),
      entry('a.png', DateTime(2026, 12, 20, 23, 59), batch: 'x'),
      entry('c.png', DateTime(2026, 12, 20, 22)),
    ]);
    expect(
      [for (final day in shelf.days!) day.map((i) => i.entry.fileName).toList()],
      [
        ['a.png', 'b.png'],
        ['c.png'],
      ],
    );
    expect(shelf.layoutDays().map((d) => d.day), [DateTime(2026, 12, 21), DateTime(2026, 12, 20)]);
  });

  test('Pictures hang in their own shape, also those taken with the phone turned', () async {
    picture('wide.png', 60, 30);
    picture('turned.jpg', 40, 30, orientation: 6);
    picture('strip.png', 10, 200);
    final shelf = WallShelf();
    await shelf.show([entry('wide.png', noon), entry('turned.jpg', noon), entry('strip.png', noon)]);
    final ratios = {for (final i in shelf.items) i.entry.fileName: i.ratio};
    expect(ratios['wide.png'], 2);
    expect(ratios['turned.jpg'], 0.75);
    expect(ratios['strip.png'], greaterThan(0.4), reason: 'cut off, or it could hardly be seen');
  });

  test('What is not on the disk any more does not hang there, until it is back', () async {
    picture('here.png', 40, 20);
    final shelf = WallShelf();
    await shelf.show([entry('here.png', noon), entry('gone.png', noon), entry('gone.pdf', noon, type: FileType.pdf)]);
    expect(names(shelf), ['here.png']);

    picture('gone.png', 40, 20);
    File('${dir.path}${Platform.pathSeparator}here.png').deleteSync();
    await shelf.lookAgain();
    expect(names(shelf), ['gone.png']);
  });

  test('A file saved under the name of an earlier one hangs there once', () async {
    picture('a.png', 40, 20);
    final shelf = WallShelf();
    final before = entry('a.png', noon);
    await shelf.show([before]);
    expect(shelf.items.single.ratio, 2);

    picture('a.png', 30, 30);
    final after = entry('a.png', noon.add(const Duration(hours: 1)));
    await shelf.show([after, before]);
    expect(shelf.items.single.id, after.id);
    expect(shelf.items.single.ratio, 1);
  });

  test('Something on its way comes first today', () async {
    picture('a.png', 40, 20);
    final shelf = WallShelf();
    await shelf.show([entry('a.png', DateTime.now().subtract(const Duration(days: 3)))]);
    final days = shelf.layoutDays(coming: const WallThing.paper('coming', slots: 2));
    expect(days, hasLength(2));
    expect(days.first.things.single.id, 'coming');
  });
}
