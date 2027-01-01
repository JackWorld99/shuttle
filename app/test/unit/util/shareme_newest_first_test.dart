import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/util/shareme_newest_first.dart';

void main() {
  late NewestFirst queue;
  late List<String> begun;
  late Map<String, Completer<String>> going;
  setUp(() {
    queue = NewestFirst(atOnce: 2);
    begun = [];
    going = {};
  });

  Future<String> ask(String name) => queue.run(() {
    begun.add(name);
    return (going[name] = Completer()).future;
  });

  Future<void> finish(String name) async {
    going[name]!.complete(name.toUpperCase());
    await pumpEventQueue();
  }

  test('Only a few at a time', () async {
    final results = Future.wait([
      for (final n in ['a', 'b', 'c', 'd']) ask(n),
    ]);
    await pumpEventQueue();
    expect(begun, ['a', 'b']);
    await finish('b');
    expect(begun, ['a', 'b', 'c']);
    await finish('a');
    await finish('c');
    await finish('d');
    expect(await results, ['A', 'B', 'C', 'D']);
  });

  test('What was asked for last comes first, and what was asked for together keeps its order', () async {
    for (final screen in [
      ['1a', '1b', '1c', '1d'],
      ['2a', '2b', '2c'],
      ['3a', '3b', '3c'],
    ]) {
      for (final n in screen) {
        unawaited(ask(n));
      }
      await pumpEventQueue();
    }
    expect(begun, ['1a', '1b']);
    for (var i = 0; i < 10; i++) {
      await finish(begun[i]);
    }
    expect(begun, ['1a', '1b', '3a', '3b', '3c', '2a', '2b', '2c', '1c', '1d']);
  });

  test('One that fails tells the one who asked, and the others go on', () async {
    final failing = expectLater(queue.run<String>(() async => throw StateError('gone')), throwsStateError);
    final failingAtOnce = expectLater(queue.run<String>(() => throw StateError('gone, too')), throwsStateError);
    final fine = ask('a');
    await failing;
    await failingAtOnce;
    await finish('a');
    expect(await fine, 'A');
  });

  test('It starts again after it has had nothing to do', () async {
    final first = ask('a');
    await finish('a');
    final second = ask('b');
    await finish('b');
    expect((await first, await second), ('A', 'B'));
  });
}
