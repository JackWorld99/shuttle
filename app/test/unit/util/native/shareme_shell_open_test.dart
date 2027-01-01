import 'dart:async';

import 'package:localsend_app/util/native/shell_open.dart';
import 'package:test/test.dart';

void main() {
  const past = Duration(milliseconds: 700);

  test('two clicks open it once', () async {
    var asked = 0;
    final slow = Completer<bool>();
    Future<bool> ask() {
      asked++;
      return slow.future;
    }

    final first = askOnce('a.jpg', ask);
    // The other program takes a while to start; the second click comes before and must not say that it failed
    expect(await askOnce('a.jpg', ask), isTrue);
    slow.complete(true);
    expect(await first, isTrue);
    // A program that starts at once is no slower than the second click either
    expect(await askOnce('a.jpg', ask), isTrue);
    expect(asked, 1);
    await Future<void>.delayed(past);
  });

  test('a moment later it opens again, and other things open at any time', () async {
    final asked = <String>[];
    Future<bool> ask(String what) => askOnce(what, () async {
      asked.add(what);
      return true;
    });

    await ask('b.jpg');
    await ask('c.jpg');
    await Future<void>.delayed(past);
    await ask('b.jpg');
    expect(asked, ['b.jpg', 'c.jpg', 'b.jpg']);
    await Future<void>.delayed(past);
  });

  test('a failure is passed on, and the next try is a real one', () async {
    expect(await askOnce('gone.jpg', () async => false), isFalse);
    await Future<void>.delayed(past);
    await expectLater(askOnce('gone.jpg', () async => throw StateError('no')), throwsStateError);
    await Future<void>.delayed(past);
    expect(await askOnce('gone.jpg', () async => true), isTrue);
  });
}
