import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_isolates/util/future_queue.dart';

void main() {
  group('done', () {
    test('is there at once while nothing runs', () async {
      final queue = FutureQueue();
      await queue.done;

      queue.add(() async {});
      await queue.done;
      await queue.done;
    });

    test('comes after every action added before, not after later ones', () async {
      final queue = FutureQueue();
      final first = Completer<void>();
      final second = Completer<void>();
      final later = Completer<void>();
      final order = <String>[];

      queue.add(() => first.future.then((_) => order.add('first')));
      queue.add(() => second.future.then((_) => order.add('second')));
      final done = queue.done.then((_) => order.add('done'));
      queue.add(() => later.future.then((_) => order.add('later')));

      first.complete();
      await pumpEventQueue();
      expect(order, ['first']);

      second.complete();
      await done;
      expect(order, ['first', 'second', 'done']);

      later.complete();
      await queue.done;
      expect(order, ['first', 'second', 'done', 'later']);
    });

    test('comes even when an action fails', () async {
      final errors = <Object>[];
      final queue = FutureQueue(onError: (e, _) => errors.add(e));
      queue.add(() async => throw StateError('no'));
      await queue.done;
      expect(errors, hasLength(1));
    });
  });
}
