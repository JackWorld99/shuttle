import 'dart:async';

import 'package:localsend_app/provider/network/shareme_stalled_receive.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:test/test.dart';

/// Measured 2026-12-04: after the phone's Wi-Fi came back, it could only continue sending to the PC once the PC asked it something
void main() {
  late DateTime now;
  late Duration? idle;
  late Device sender;
  late Set<String> mine;
  late List<Device> asked;
  late Completer<void>? pendingAsk;
  late bool receiving;

  /// The asks fail (the sender can't be reached)
  late bool failing;

  StalledReceiveWatch watch() => StalledReceiveWatch(
    current: () => receiving ? (sender: sender, idle: idle) : null,
    isMine: mine.contains,
    ask: (device) {
      asked.add(device);
      if (failing) return Future.error(StateError('no route to host'));
      return pendingAsk?.future ?? Future.value();
    },
    clock: () => now,
  );

  /// One look, after the last ask has had its answer
  Future<bool> look(StalledReceiveWatch w) async {
    await Future<void>.delayed(Duration.zero);
    return w.check();
  }

  void pass(Duration time) {
    now = now.add(time);
    idle = (idle ?? Duration.zero) + time;
  }

  setUp(() {
    now = DateTime(2026, 12, 4, 22);
    idle = Duration.zero;
    sender = _device(fingerprint: 'phone');
    mine = {'phone'};
    asked = [];
    pendingAsk = null;
    receiving = true;
    failing = false;
  });

  test('once nothing arrived for a while, the sender is asked every few seconds', () async {
    final w = watch();
    pass(receiveAskAfter - const Duration(milliseconds: 1));
    expect(await look(w), isFalse, reason: 'data arrived a moment ago');
    pass(const Duration(milliseconds: 1));
    expect(await look(w), isTrue);
    pass(const Duration(seconds: 1));
    expect(await look(w), isFalse, reason: 'asked a second ago');
    pass(receiveAskEvery);
    expect(await look(w), isTrue);
    expect(asked, hasLength(2));
    expect(asked.first.ip, '192.168.0.12');
  });

  test('not again while the last ask is still waiting for an answer', () async {
    final w = watch();
    pendingAsk = Completer<void>();
    pass(receiveAskAfter);
    expect(await look(w), isTrue);
    pass(receiveAskEvery * 2);
    expect(await look(w), isFalse);
    pendingAsk!.complete();
    expect(await look(w), isTrue);
  });

  test('a failed ask is not a problem: it asks again later', () async {
    final w = watch();
    failing = true;
    pass(receiveAskAfter);
    expect(await look(w), isTrue);
    pass(receiveAskEvery);
    expect(await look(w), isTrue);
  });

  test('data arriving again stops the asks; the next stall starts them over', () async {
    final w = watch();
    pass(receiveAskAfter);
    expect(await look(w), isTrue);
    idle = Duration.zero; // data
    pass(receiveAskEvery);
    expect(await look(w), isFalse);
    pass(receiveAskAfter);
    expect(await look(w), isTrue);
  });

  test('it stops asking after a while (the sender has given up by then)', () async {
    final w = watch();
    pass(receiveAskAfter);
    expect(await look(w), isTrue);
    for (var i = 0; i < receiveAskFor.inSeconds ~/ receiveAskEvery.inSeconds; i++) {
      pass(receiveAskEvery);
      expect(await look(w), isTrue);
    }
    pass(receiveAskEvery);
    expect(await look(w), isFalse);
    expect(asked, hasLength(receiveAskFor.inSeconds ~/ receiveAskEvery.inSeconds + 1));
  });

  test('only "my devices" are asked, and only over an encrypted connection', () async {
    mine = {};
    final w = watch();
    pass(receiveAskAfter);
    expect(await look(w), isFalse);

    mine = {'phone'};
    sender = _device(fingerprint: 'phone', https: false);
    expect(await look(watch()), isFalse);
    expect(asked, isEmpty);
  });

  test('nothing is asked before any data arrived (the sender may not have started yet)', () async {
    idle = null;
    expect(await look(watch()), isFalse);
    expect(asked, isEmpty);
  });

  test('watched while receiving, and after the connection was lost with the part kept (shown as finished with errors)', () {
    expect(watchesReceive(SessionStatus.sending, interrupted: false), isTrue);
    expect(watchesReceive(SessionStatus.finishedWithErrors, interrupted: true), isTrue);
    expect(watchesReceive(SessionStatus.finishedWithErrors, interrupted: false), isFalse, reason: 'a file failed for another reason');
    expect(watchesReceive(SessionStatus.finished, interrupted: true), isFalse);
    expect(watchesReceive(SessionStatus.waiting, interrupted: false), isFalse, reason: 'not accepted yet');
  });

  test('it stops by itself once nothing is being received', () async {
    final defaults = receiveStallTick;
    receiveStallTick = const Duration(milliseconds: 5);
    addTearDown(() => receiveStallTick = defaults);
    final w = watch()..start();
    expect(w.watching, isTrue);
    receiving = false;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(w.watching, isFalse);
  });
}

Device _device({required String fingerprint, bool https = true}) => Device(
  signalingId: null,
  ip: '192.168.0.12',
  version: '2.1',
  port: 53317,
  https: https,
  fingerprint: fingerprint,
  alias: 'Phone',
  deviceModel: 'Xiaomi',
  deviceType: DeviceType.mobile,
  download: false,
  channels: [HttpChannel(host: '192.168.0.12', port: 53317, https: https)],
);
