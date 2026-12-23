import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/provider/network/shareme_presence.dart';
import 'package:localsend_isolates/model/device.dart';

// Shuttle: unreachable devices are shown as offline. Checked every 20 seconds: whom to ask, at which addresses,
// and how many unanswered checks make a device offline.

final _pcFp = 'AB' * 32;
final _phoneFp = 'CD' * 32;
final _strangerFp = 'EF' * 32;

Device _device(String fingerprint, String ip, {bool https = true, DeviceType type = DeviceType.desktop}) => Device(
  signalingId: null,
  ip: ip,
  version: '2.1',
  port: 53317,
  https: https,
  fingerprint: fingerprint,
  alias: '设备',
  deviceModel: null,
  deviceType: type,
  download: false,
  channels: const [],
);

FavoriteDevice _favorite(String fingerprint, String ip) => FavoriteDevice.fromValues(fingerprint: fingerprint, ip: ip, port: 53317, alias: '我的');

PairedRecord _paired(String fingerprint, List<String> addresses) =>
    PairedRecord(fingerprint: fingerprint, secret: 'x', pairedAt: 0, addresses: addresses);

void main() {
  group('whom to ask, at which addresses', () {
    test('online "My devices": the address currently listed first, then the other stored addresses (no duplicates)', () {
      final targets = presenceTargets(
        nearby: [_device(_pcFp, '192.168.9.20')],
        favorites: [_favorite(_pcFp, '192.168.9.20')],
        paired: [
          _paired(_pcFp, ['192.168.9.20', '100.88.1.2']),
        ],
        https: true,
      );
      expect(targets.single.addresses.map((a) => a.ip), ['192.168.9.20', '100.88.1.2']);
      expect(targets.single.listed, isNotNull);
    });

    test('offline "My devices" are asked too (back online once they answer), at all stored addresses', () {
      final targets = presenceTargets(
        nearby: const [],
        favorites: [_favorite(_phoneFp, '192.168.9.128')],
        paired: [
          _paired(_phoneFp, ['192.168.9.128', '100.101.102.103']),
        ],
        https: true,
      );
      expect(targets.single.fingerprint, _phoneFp);
      expect(targets.single.listed, isNull);
      expect(targets.single.https, isTrue);
      expect(targets.single.addresses.map((a) => a.ip), ['192.168.9.128', '100.101.102.103']);
    });

    test('nearby unknown devices are not asked (that used to send them our name and fingerprint every 20 s, revealing when we are online)', () {
      final targets = presenceTargets(nearby: [_device(_strangerFp, '192.168.9.50')], favorites: const [], paired: const [], https: true);
      expect(targets, isEmpty);
    });

    test('devices in an active transfer are asked too, marked busy (a dropped transfer only got going again once the PC asked)', () {
      final targets = presenceTargets(
        nearby: [_device(_pcFp, '192.168.9.20'), _device(_phoneFp, '192.168.9.128')],
        favorites: [_favorite(_pcFp, '192.168.9.20'), _favorite(_phoneFp, '192.168.9.128')],
        paired: const [],
        https: true,
        busy: {_pcFp},
      );
      expect(targets.map((t) => t.fingerprint), [_pcFp, _phoneFp]);
      expect(targets.map((t) => t.busy), [true, false]);
    });
  });

  group('how often to ask', () {
    final now = DateTime(2026, 11, 20, 18);
    PresenceTarget target({Device? listed}) =>
        PresenceTarget(fingerprint: _pcFp, https: true, addresses: const [(ip: '192.168.9.20', port: 53317)], listed: listed);

    test('online computers every 20 s, online phones every 60 s (each check wakes up the phone network), offline devices every 5 min', () {
      expect(presenceIntervalFor(target(listed: _device(_pcFp, '192.168.9.20'))), const Duration(seconds: 20));
      expect(presenceIntervalFor(target(listed: _device(_phoneFp, '192.168.9.128', type: DeviceType.mobile))), const Duration(seconds: 60));
      expect(presenceIntervalFor(target()), const Duration(minutes: 5));
    });

    test('never asked: ask; interval not reached: skip; phone back in the foreground (force): ask all', () {
      final phone = target(listed: _device(_phoneFp, '192.168.9.128', type: DeviceType.mobile));
      expect(presenceDue(phone, null, now), isTrue);
      expect(presenceDue(phone, now.subtract(const Duration(seconds: 20)), now), isFalse);
      expect(presenceDue(phone, now.subtract(const Duration(seconds: 60)), now), isTrue, reason: 'the 20 s timer asks on its third tick');
      final offline = target();
      expect(presenceDue(offline, now.subtract(const Duration(minutes: 1)), now), isFalse);
      expect(presenceDue(offline, now.subtract(const Duration(minutes: 1)), now, force: true), isTrue);
    });

    test('an offline device with something waiting in the send queue is asked every minute; online ones as before', () {
      expect(presenceIntervalFor(target(), waiting: true), const Duration(minutes: 1));
      expect(presenceIntervalFor(target(listed: _device(_pcFp, '192.168.9.20')), waiting: true), const Duration(seconds: 20));
      final offline = target();
      expect(presenceDue(offline, now.subtract(const Duration(seconds: 40)), now, waiting: true), isFalse);
      expect(presenceDue(offline, now.subtract(const Duration(minutes: 1)), now, waiting: true), isTrue);
    });

    group('the LAN addresses of an offline device in between', () {
      // Real Wi-Fi loss: a phone back on the Wi-Fi often couldn't reach the PC until the PC asked it, and the PC asked only
      // every 5 minutes. LAN asks cost nothing; Tailscale ones can wake a phone's mobile radio, so those keep the long interval.
      final offline = PresenceTarget(
        fingerprint: _phoneFp,
        https: true,
        addresses: const [(ip: '192.168.9.128', port: 53317), (ip: '100.101.102.103', port: 53317)],
        listed: null,
      );
      DateTime ago(int seconds) => now.subtract(Duration(seconds: seconds));

      test('every 20 s only its LAN addresses; all of them once the 5 minutes are over', () {
        final lan = presenceAsk(offline, lastAsked: ago(60), lastAskedLan: ago(20), now: now);
        expect(lan?.all, isFalse);
        expect(lan?.target.addresses.map((a) => a.ip), ['192.168.9.128']);
        expect(lan?.target.listed, isNull);

        expect(
          presenceAsk(offline, lastAsked: ago(60), lastAskedLan: ago(10), now: now),
          isNull,
          reason: 'asked 10 s ago',
        );

        final all = presenceAsk(offline, lastAsked: ago(300), lastAskedLan: ago(20), now: now);
        expect(all?.all, isTrue);
        expect(all?.target.addresses.map((a) => a.ip), ['192.168.9.128', '100.101.102.103']);
      });

      test('a device known only by its Tailscale address waits for the long interval', () {
        final remote = PresenceTarget(fingerprint: _phoneFp, https: true, addresses: const [(ip: '100.101.102.103', port: 53317)], listed: null);
        expect(presenceAsk(remote, lastAsked: ago(60), lastAskedLan: ago(60), now: now), isNull);
        expect(presenceAsk(remote, lastAsked: ago(300), lastAskedLan: ago(60), now: now)?.all, isTrue);
      });

      test('online devices are asked as before, never with only some addresses', () {
        final online = PresenceTarget(
          fingerprint: _phoneFp,
          https: true,
          addresses: offline.addresses,
          listed: _device(_phoneFp, '192.168.9.128', type: DeviceType.mobile),
        );
        expect(presenceAsk(online, lastAsked: ago(30), lastAskedLan: ago(30), now: now), isNull);
        expect(presenceAsk(online, lastAsked: ago(60), lastAskedLan: ago(60), now: now)?.all, isTrue);
      });

      test('force and the shorter interval for a queued device still ask every address', () {
        expect(presenceAsk(offline, lastAsked: ago(30), lastAskedLan: ago(5), now: now, force: true)?.all, isTrue);
        expect(presenceAsk(offline, lastAsked: ago(60), lastAskedLan: ago(5), now: now, waiting: true)?.all, isTrue);
      });
    });
  });

  group('how many misses mean offline', () {
    final listed = PresenceTarget(
      fingerprint: _pcFp,
      https: true,
      addresses: const [(ip: '192.168.9.20', port: 53317), (ip: '100.88.1.2', port: 53317)],
      listed: _device(_pcFp, '192.168.9.20'),
    );

    test('both LAN and Tailscale answer: use the LAN (faster)', () async {
      final found = await probeAllAddresses(listed, (t, a) async => _device(t.fingerprint, a.ip));
      expect(found!.ip, '192.168.9.20');
    });

    test('only Tailscale answers (e.g. left that Wi-Fi): still online, use the Tailscale address', () async {
      final found = await probeAllAddresses(listed, (t, a) async => a.ip.startsWith('100.') ? _device(t.fingerprint, a.ip) : null);
      expect(found!.ip, '100.88.1.2');
    });

    test('the LAN address misses once while Tailscale answers, then answers again: stay on the LAN (a brief drop)', () async {
      final asked = <String>[];
      final found = await probeAllAddresses(listed, (t, a) async {
        asked.add(a.ip);
        return asked.length > 1 ? _device(t.fingerprint, a.ip) : null;
      });
      expect(found!.ip, '192.168.9.20');
      expect(asked, ['192.168.9.20', '100.88.1.2', '192.168.9.20']);
    });

    test('the LAN address in use answers: Tailscale is not asked (no need to wake up that path)', () async {
      final asked = <String>[];
      final found = await probeAllAddresses(listed, (t, a) async {
        asked.add(a.ip);
        return _device(t.fingerprint, a.ip);
      });
      expect(found!.ip, '192.168.9.20');
      expect(asked, ['192.168.9.20']);
    });

    test('on Tailscale: all addresses are asked together; if the LAN answers too, switch back to it (back on the same Wi-Fi)', () async {
      final viaTailscale = PresenceTarget(
        fingerprint: _pcFp,
        https: true,
        addresses: const [(ip: '100.88.1.2', port: 53317), (ip: '192.168.9.20', port: 53317)],
        listed: _device(_pcFp, '100.88.1.2'),
      );
      final asked = <String>[];
      final found = await probeAllAddresses(viaTailscale, (t, a) async {
        asked.add(a.ip);
        return _device(t.fingerprint, a.ip);
      });
      expect(found!.ip, '192.168.9.20');
      expect(asked.toSet(), {'100.88.1.2', '192.168.9.20'});
    });

    test('errors (refused, timeout, wrong certificate) count as no answer', () async {
      final found = await probeAllAddresses(listed, (t, a) async => throw Exception('connection refused'));
      expect(found, isNull);
    });

    test('an online device misses once, then answers shortly after: still online (a brief drop does not count)', () async {
      var calls = 0;
      final found = await checkPresence(listed, (t, a) async {
        calls++;
        return calls > listed.addresses.length ? _device(t.fingerprint, a.ip) : null;
      }, retryDelay: Duration.zero);
      expect(found, isNotNull);
    });

    test('an online device misses twice: offline', () async {
      var calls = 0;
      final found = await checkPresence(listed, (t, a) async {
        calls++;
        return null;
      }, retryDelay: Duration.zero);
      expect(found, isNull);
      expect(calls, listed.addresses.length * 2, reason: 'each address is asked twice');
    });

    test('a device that is already offline is asked only once (a later round asks again)', () async {
      final offline = PresenceTarget(fingerprint: _phoneFp, https: true, addresses: const [(ip: '192.168.9.128', port: 53317)], listed: null);
      var calls = 0;
      final found = await checkPresence(offline, (t, a) async {
        calls++;
        return null;
      }, retryDelay: Duration.zero);
      expect(found, isNull);
      expect(calls, 1);
    });

    test('a device in a transfer is asked every 20 s, once per round (a missed answer does not make it offline)', () async {
      final busy = PresenceTarget(
        fingerprint: _phoneFp,
        https: true,
        addresses: const [(ip: '192.168.9.128', port: 53317)],
        listed: _device(_phoneFp, '192.168.9.128', type: DeviceType.mobile),
        busy: true,
      );
      expect(presenceIntervalFor(busy), const Duration(seconds: 20), reason: 'an online phone is otherwise asked every 60 s');
      var calls = 0;
      final found = await checkPresence(busy, (t, a) async {
        calls++;
        return null;
      }, retryDelay: Duration.zero);
      expect(found, isNull);
      expect(calls, 1);
    });
  });

  group('looking for a device that moved to a new address', () {
    // Seen on 2026-11-29: the home PC got a new address from the router, and a PC on a phone's USB tethering (which can reach
    // the home Wi-Fi but not discover it) kept showing it offline at the old one
    PresenceTarget offline(List<String> ips) => PresenceTarget(
      fingerprint: _pcFp,
      https: true,
      addresses: [for (final ip in ips) (ip: ip, port: 53317)],
      listed: null,
    );

    test('only the private LAN subnets it was seen in: not Tailscale, loopback, link-local or public addresses', () {
      final t = offline(['192.168.0.12', '100.88.1.2', '192.168.0.40', '127.0.0.1', '169.254.3.4', '8.8.8.8', '10.1.2.3', '172.20.1.1']);
      expect(movedSearchSubnets(t), ['192.168.0', '10.1.2', '172.20.1']);
      expect(movedSearchSubnets(offline(['172.15.0.1', '172.32.0.1', '100.101.102.103'])), isEmpty);
    });

    test('at most three subnets, every address but the known ones, at its port', () {
      final t = offline(['192.168.0.12', '192.168.1.5', '192.168.2.5', '192.168.3.5']);
      expect(movedSearchSubnets(t), ['192.168.0', '192.168.1', '192.168.2']);
      final addresses = movedSearchAddresses(t);
      expect(addresses, hasLength(3 * 254 - 3));
      expect(addresses.map((a) => a.ip), isNot(contains('192.168.0.12')));
      expect(addresses.map((a) => a.ip), contains('192.168.0.11'));
      expect(addresses.map((a) => a.port).toSet(), {53317});
      expect(movedSearchAddresses(offline(['100.88.1.2'])), isEmpty, reason: 'Tailscale only: nothing to search');
    });

    test('knocks a batch at a time and stops at the first that answers as the device', () async {
      final t = offline(['192.168.0.12']);
      final asked = <String>[];
      final found = await searchMoved(t, movedSearchAddresses(t), (t, a) async {
        asked.add(a.ip);
        if (a.ip == '192.168.0.200') throw Exception('another device: certificate does not match');
        return a.ip == '192.168.0.11' ? _device(t.fingerprint, a.ip) : null;
      }, parallel: 8);
      expect(found?.ip, '192.168.0.11');
      expect(asked, hasLength(16), reason: 'two batches of 8: .1 to .8, then .9 to .17 without .12 (known, skipped)');
    });

    test('nobody answers: nothing found, every address was knocked once', () async {
      final t = offline(['192.168.0.12']);
      var knocks = 0;
      final found = await searchMoved(t, movedSearchAddresses(t), (t, a) async {
        knocks++;
        return null;
      });
      expect(found, isNull);
      expect(knocks, 253);
    });
  });
}
