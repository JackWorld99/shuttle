import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/provider/network/shareme_pair_requests.dart';
import 'package:localsend_app/util/shareme_pairing/pair_protocol.dart';

// The test-only certificate of shareme_pairing_test.dart (unrelated to any real device)
const _hostFp = '2EF791611AAD09370EBBE1D39C01B2FE4CFA8A1BD2BBA33809419277D68896B0';

const _me = PairPeerInfo(
  fingerprint: _hostFp,
  alias: '公司电脑',
  model: 'Windows',
  type: 'desktop',
  port: 53317,
  https: true,
  addresses: ['192.168.42.115'],
);

PairPeerInfo _other([String alias = '笔电']) => PairPeerInfo(
  fingerprint: 'CE' * 32,
  alias: alias,
  model: 'Windows',
  type: 'desktop',
  port: 53317,
  https: true,
  addresses: const ['192.168.0.11'],
);

/// Waits until the condition holds (at most 3 seconds)
Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 300 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

class _Harness {
  final listener = PairRequestListener();
  final saved = <(PairPeerInfo, String, Uint8List)>[];
  final asked = <PairPeerInfo>[];
  final pages = <PairHost>[];
  var opened = 0;

  /// What the pop-up answers; by default it waits for [answer]
  Future<bool?> Function(PairPeerInfo peer, ValueListenable<bool> gone)? onRequest;
  final answer = Completer<bool?>();

  /// The pairing page stays open until this completes
  final pageClosed = Completer<void>();

  void start({Duration nearbyRequestIdle = const Duration(seconds: 15), Duration codeLifetime = pairRequestHostLifetime}) {
    listener.start(
      openHost: () async {
        opened++;
        final host = PairHost(
          self: _me,
          certificatePem: File('test/fixtures/shareme_pairing/host-test-only.crt').readAsStringSync(),
          privateKeyPem: File('test/fixtures/shareme_pairing/host-test-only.key').readAsStringSync(),
          ips: const [],
          loopbackOnly: true,
          preferredPort: 0, // not the real pairing port, so a Shuttle running on this machine doesn't conflict
          codeLifetime: codeLifetime,
          nearbyRequestIdle: nearbyRequestIdle,
          onPaired: (peer, ip, secret) async => saved.add((peer, ip, secret)),
        );
        await host.start();
        return host;
      },
      onRequest: (peer, gone) {
        asked.add(peer);
        return onRequest?.call(peer, gone) ?? answer.future;
      },
      openPairing: (host) async {
        pages.add(host);
        await pageClosed.future;
        await host.close();
      },
    );
  }

  Future<PairGuestSession> connect({bool Function()? cancelled}) async {
    await _until(() => listener.host != null);
    return PairGuest(self: _other(), pollInterval: const Duration(milliseconds: 20)).connectNearby(
      host: '127.0.0.1',
      port: listener.host!.port!,
      fingerprint: _hostFp,
      cancelled: cancelled,
    );
  }
}

void main() {
  test('another computer clicks "Pair": it pops up here, and after "Accept" both type the codes and save', () async {
    final h = _Harness()..start();
    addTearDown(h.listener.stop);
    final guest = PairGuest(self: _other(), pollInterval: const Duration(milliseconds: 20));
    await _until(() => h.listener.host != null);
    final connecting = guest.connectNearby(host: '127.0.0.1', port: h.listener.host!.port!, fingerprint: _hostFp);

    await _until(() => h.asked.isNotEmpty);
    expect(h.asked.single.alias, '笔电');
    h.answer.complete(true);

    final session = await connecting;
    await _until(() => h.pages.isNotEmpty);
    final host = h.pages.single;
    expect(host.state.value.stage, PairHostStage.verifying);
    expect(host.state.value.sas!.digits, session.sas.digits);
    expect(h.listener.host, isNull, reason: 'the endpoint now belongs to the pairing page');

    expect(await guest.checkCode(session, host.state.value.sas!.hostCode), PairCodeResult.match);
    final confirming = guest.confirm(session);
    expect(host.checkCode(session.sas.guestCode), PairCodeResult.match);
    await confirming;
    expect(host.state.value.stage, PairHostStage.paired);
    expect(h.saved.single.$1.fingerprint, 'CE' * 32);
    expect(h.saved.single.$3, session.secret);

    // Once the page is closed, requests are taken again on a fresh endpoint
    h.pageClosed.complete();
    await _until(() => h.listener.host != null && h.opened == 2);
  });

  test('"Ignore": that computer is turned away, and its address is not asked about again', () async {
    final h = _Harness()..start();
    addTearDown(h.listener.stop);
    h.answer.complete(false);
    await expectLater(h.connect(), throwsA(isA<PairException>().having((e) => e.failure, 'failure', PairFailure.declined)));
    await expectLater(h.connect(), throwsA(isA<PairException>().having((e) => e.failure, 'failure', PairFailure.declined)));
    expect(h.asked, hasLength(1));
    expect(h.pages, isEmpty);
  });

  test('the pop-up goes away when the other computer gives up', () async {
    final h = _Harness();
    final gone = Completer<void>();
    h.onRequest = (peer, g) {
      g.addListener(() {
        if (g.value && !gone.isCompleted) gone.complete();
      });
      return Completer<bool?>().future; // nobody answers
    };
    h.start(nearbyRequestIdle: const Duration(milliseconds: 150));
    addTearDown(h.listener.stop);
    var closed = false;
    final giving = expectLater(h.connect(cancelled: () => closed), throwsA(isA<PairException>()));
    await _until(() => h.asked.isNotEmpty);
    closed = true; // that computer closed its pairing page
    await giving;
    await gone.future.timeout(const Duration(seconds: 3));
  });

  test('when the endpoint runs out while the pop-up is open, the pop-up goes away and a fresh endpoint opens', () async {
    final h = _Harness();
    final gone = Completer<void>();
    h.onRequest = (peer, g) {
      final answer = Completer<bool?>();
      g.addListener(() {
        if (!g.value) return;
        if (!gone.isCompleted) gone.complete();
        if (!answer.isCompleted) answer.complete(null); // the dialog closes itself
      });
      return answer.future;
    };
    h.start(codeLifetime: const Duration(milliseconds: 600));
    addTearDown(h.listener.stop);
    unawaited(h.connect().then<void>((_) {}, onError: (_) {}));
    await _until(() => h.asked.isNotEmpty);
    await gone.future.timeout(const Duration(seconds: 3));
    await _until(() => h.opened >= 2 && h.listener.host != null);
  });

  test('a request that arrives right after another one gave up still pops up', () async {
    final h = _Harness();
    var calls = 0;
    final second = Completer<void>();
    h.onRequest = (peer, g) {
      calls++;
      if (calls == 2) {
        second.complete();
        return Future.value(false);
      }
      final answer = Completer<bool?>();
      g.addListener(() {
        if (g.value && !answer.isCompleted) answer.complete(null);
      });
      return answer.future;
    };
    h.start(nearbyRequestIdle: const Duration(milliseconds: 150));
    addTearDown(h.listener.stop);
    var closed = false;
    unawaited(h.connect(cancelled: () => closed).then<void>((_) {}, onError: (_) {}));
    await _until(() => calls == 1);
    closed = true; // the first computer gives up
    await _until(() => h.listener.host?.state.value.request == null);
    unawaited(h.connect().then<void>((_) {}, onError: (_) {})); // and asks again right away
    await second.future.timeout(const Duration(seconds: 3));
  });

  test('a pairing page that needs the port closes it until it is released', () async {
    final h = _Harness()..start();
    addTearDown(h.listener.stop);
    await _until(() => h.listener.host != null);
    final port = h.listener.host!.port!;
    await h.listener.hold();
    expect(h.listener.host, isNull);
    await expectLater(
      PairGuest(self: _other()).connectNearby(host: '127.0.0.1', port: port, fingerprint: _hostFp),
      throwsA(isA<PairException>().having((e) => e.failure, 'failure', PairFailure.unreachable)),
    );
    h.listener.release();
    await _until(() => h.listener.host != null);
    expect(h.opened, 2);
  });

  test('the background endpoint keeps its own lifetime and tells where a request came from', () async {
    final h = _Harness()..start();
    addTearDown(h.listener.stop);
    await _until(() => h.listener.host != null);
    final host = h.listener.host!;
    expect(host.state.value.expiresAt!.difference(DateTime.now()), greaterThan(const Duration(minutes: 25)));
    unawaited(h.connect().then<void>((_) {}, onError: (_) {}));
    await _until(() => host.state.value.request != null);
    expect(host.state.value.requestIp, '127.0.0.1');
  });
}
