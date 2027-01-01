import 'dart:async';
import 'dart:collection';

/// Work done a few at a time, what was asked for last first. While a wall of photos is scrolled that is what is in sight now; the rest has
/// gone by and can wait. What is asked for in one moment (the tiles of a screen) keeps its order.
class NewestFirst {
  final int atOnce;

  NewestFirst({required this.atOnce});

  /// By the moment they were asked for, the newest at the end. None of them is empty.
  final _waiting = <Queue<Future<void> Function()>>[];
  Queue<Future<void> Function()>? _now;
  var _busy = 0;

  Future<T> run<T>(Future<T> Function() work) {
    final result = Completer<T>();
    (_now ?? _open()).add(() async {
      try {
        result.complete(await work());
      } catch (e, s) {
        result.completeError(e, s);
      }
    });
    _fill();
    return result.future;
  }

  Queue<Future<void> Function()> _open() {
    final now = _now = Queue();
    _waiting.add(now);
    scheduleMicrotask(() {
      if (identical(_now, now)) _now = null;
    });
    return now;
  }

  void _fill() {
    while (_busy < atOnce && _waiting.isNotEmpty) {
      final newest = _waiting.last;
      final work = newest.removeFirst();
      if (newest.isEmpty) {
        _waiting.removeLast();
        if (identical(_now, newest)) _now = null;
      }
      _busy++;
      unawaited(
        work().whenComplete(() {
          _busy--;
          _fill();
        }),
      );
    }
  }
}
