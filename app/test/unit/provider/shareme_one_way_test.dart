// Shuttle: a device can reach this one from an address where this one can't reach it. Seen 2026-12-23: a PC's firewall let the
// Tailscale network in but not the LAN. It asked us from its LAN address every 20 seconds, so the list kept that address: every
// send to it timed out ("can't reach"), and what waited for it never went out, although it answered over Tailscale all the time.

import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/model/persistence/queued_send.dart';
import 'package:localsend_app/model/state/settings_state.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/shareme_presence.dart';
import 'package:localsend_app/provider/network/shareme_reconnect_wake.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/rust/api/http.dart';
import 'package:localsend_isolates/rust/api/model.dart' show ProtocolType, RegisterDto, RegisterResponseDto;
import 'package:localsend_isolates/src/isolate/child/discovery_isolate.dart';
import 'package:localsend_isolates/src/isolate/dto/send_to_isolate_data.dart';
import 'package:refena_flutter/refena_flutter.dart' hide Provider;
// Part of this repository, but only localsend_isolates depends on it
// ignore: depend_on_referenced_packages
import 'package:typed_isolates/typed_isolates.dart';

import '../../mocks.mocks.dart';

/// The other PC; a new one for every test (what is known about its addresses is kept for as long as the app runs)
var _pcFp = '';
var _tests = 0;
final _strangerFp = 'EF' * 32;

const _lan = '192.168.0.12';
const _oldLan = '192.168.0.13';
const _tailscale = '100.88.1.2';

Device _device(String fingerprint, String ip) => Device(
  signalingId: null,
  ip: ip,
  version: '2.1',
  port: 53317,
  https: true,
  fingerprint: fingerprint,
  alias: 'Office PC',
  deviceModel: null,
  deviceType: DeviceType.desktop,
  download: false,
  channels: [HttpChannel(host: ip, port: 53317, https: true)],
);

/// The other PC as seen from here: it answers only at [open], and every request to it is noted
class _Peer extends Fake implements RsHttpClient {
  Set<String> open;
  final asked = <String>[];

  /// What happens while a request to one of its other addresses waits for an answer
  void Function()? meanwhile;

  _Peer(this.open);

  @override
  Future<ResultWithPublicKeyRegisterResponseDto> register({
    required ProtocolType protocol,
    required String ip,
    required int port,
    required RegisterDto payload,
  }) async {
    asked.add(ip);
    if (!open.contains(ip)) {
      meanwhile?.call();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      throw const RsHttpClientError.reqwest('error sending request: client error (Connect): tcp connect error: deadline has elapsed');
    }
    return ResultWithPublicKeyRegisterResponseDto(
      body: RegisterResponseDto(alias: 'Office PC', version: '2.1', deviceModel: null, token: _pcFp, hasWebInterface: false),
    );
  }
}

class _Clients extends Fake implements HttpClientCollection {
  final RsHttpClient client;

  _Clients(this.client);

  @override
  RsHttpClient pinnedTo(String fingerprint, {int? timeoutMs}) => client;
}

class _Settings extends Fake implements SettingsState {
  @override
  bool get https => true;
}

class _SettingsService extends SettingsService {
  _SettingsService(super.persistence);

  @override
  SettingsState init() => _Settings();
}

class _Favorites extends FavoritesService {
  _Favorites(super.persistence);

  @override
  List<FavoriteDevice> init() => [FavoriteDevice.fromValues(fingerprint: _pcFp, ip: _tailscale, port: 53317, alias: 'Office PC')];
}

class _Paired extends PairedDevicesService {
  _Paired(super.persistence);

  @override
  List<PairedRecord> init() => [
    PairedRecord(fingerprint: _pcFp, secret: 'x', pairedAt: 0, addresses: const [_lan, _oldLan]),
  ];
}

class _Queue extends SendQueueService {
  _Queue(super.persistence);

  @override
  List<QueuedSend> init() => [];
}

class _SyncState extends Fake implements SyncState {}

/// The discovery isolate: hands every device added to it back to the list, at the address it was added with (its store puts
/// the address confirmed last first)
class _Discovery extends Fake implements IsolateConnector<IsolateTaskStreamResult<DiscoveryResult>, SendToIsolateData<IsolateTask<DiscoveryTask>>> {
  late final RefenaContainer ref;
  final _adding = <Future<void>>[];

  @override
  void sendToIsolate(SendToIsolateData<IsolateTask<DiscoveryTask>> message) {
    final task = message.data!.data as DiscoveryAddDeviceTask;
    _adding.add(ref.redux(nearbyDevicesProvider).dispatchAsync(RegisterDeviceAction(task.device)));
  }

  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await Future.wait(_adding);
    // Whoever listens hears of it a little later than the list changes
    await pumpEventQueue();
  }
}

void main() {
  late _Discovery discovery;

  setUp(() => _pcFp = (++_tests).toRadixString(16).padLeft(64, 'A'));

  RefenaContainer container(_Peer peer) {
    final persistence = MockPersistenceService();
    discovery = _Discovery();
    final ref = RefenaContainer(
      overrides: [
        persistenceProvider.overrideWithValue(persistence),
        favoritesProvider.overrideWithNotifier((ref) => _Favorites(persistence)),
        pairedDevicesProvider.overrideWithNotifier((ref) => _Paired(persistence)),
        sendQueueProvider.overrideWithNotifier((ref) => _Queue(persistence)),
        settingsProvider.overrideWithNotifier((ref) => _SettingsService(persistence)),
        httpProvider.overrideWithBuilder((_) => _Clients(peer)),
        reconnectWakeProvider.overrideWithValue(ReconnectWake(times: const [Duration.zero])),
        deviceFullInfoProvider.overrideWithBuilder((_) => _device('self', '192.168.0.2')),
        parentIsolateProvider.overrideWithReducer(
          notifier: (_) => IsolateController(
            initialState: ParentIsolateState(syncState: _SyncState(), discovery: discovery, httpUpload: null, httpServer: null),
          ),
          reducer: {},
        ),
      ],
    );
    discovery.ref = ref;
    return ref;
  }

  /// The device sends a request to this one from [ip] (as [ReceiveController.onRegister] handles it)
  Future<void> asksUs(RefenaContainer ref, String ip, {String? fingerprint}) async {
    heardFrom(ref, _device(fingerprint ?? _pcFp, ip));
    await discovery.settle();
  }

  /// One round of the periodic check
  Future<void> weAsk(RefenaContainer ref) async {
    await ref.global.dispatchAsync(CheckPresenceAction(force: true));
    await discovery.settle();
  }

  String? listedAt(RefenaContainer ref, [String? fingerprint]) => ref.read(nearbyDevicesProvider).devices[fingerprint ?? _pcFp]?.ip;

  test('its firewall blocks the LAN but not Tailscale, and it keeps asking us from the LAN: it is listed where it answers', () async {
    final peer = _Peer({_tailscale});
    final ref = container(peer);

    await asksUs(ref, _lan);
    await weAsk(ref);
    expect(listedAt(ref), _tailscale, reason: 'the only address where it answers');

    // It asks us again every 20 s, and we ask it
    for (var i = 0; i < 3; i++) {
      await asksUs(ref, _lan);
      expect(listedAt(ref), _tailscale);
      await weAsk(ref);
      expect(listedAt(ref), _tailscale);
    }
  });

  test('it was just switched on and asks us from the blocked address: listed over Tailscale at once, not only at the next check', () async {
    final ref = container(_Peer({_tailscale}));
    final woken = <String?>[];
    final wakes = ref.read(reconnectWakeProvider).wakes.listen((device) => woken.add(device?.ip));

    await asksUs(ref, _lan);

    expect(listedAt(ref), _tailscale);
    expect(woken, [_tailscale], reason: 'what waits for it goes out, to where it answers');
    await wakes.cancel();
  });

  test('its firewall lets the LAN in: back on the LAN with its next request', () async {
    final peer = _Peer({_tailscale});
    final ref = container(peer);
    await asksUs(ref, _lan);
    expect(listedAt(ref), _tailscale);

    peer.open = {_tailscale, _lan};
    await asksUs(ref, _lan);
    expect(listedAt(ref), _lan);
  });

  test('the LAN stops answering although it still asks us from there: over to Tailscale with the next check, and not back', () async {
    final peer = _Peer({_tailscale, _lan});
    final ref = container(peer);
    await asksUs(ref, _lan);
    expect(listedAt(ref), _lan);

    peer.open = {_tailscale};
    await asksUs(ref, _lan);
    expect(listedAt(ref), _lan, reason: 'nothing has failed there yet');
    peer.meanwhile = () => heardFrom(ref, _device(_pcFp, _lan)); // its own requests go on during the check
    await weAsk(ref);
    expect(listedAt(ref), _tailscale);
    await asksUs(ref, _lan);
    expect(listedAt(ref), _tailscale);
  });

  test('a device that answers is asked back once; its later requests just count', () async {
    final peer = _Peer({_tailscale, _lan});
    final ref = container(peer);
    for (var i = 0; i < 3; i++) {
      await asksUs(ref, _lan);
      expect(listedAt(ref), _lan);
    }
    expect(peer.asked, [_lan]);
  });

  test('it gets a new address: listed there with its first request', () async {
    final peer = _Peer({_lan});
    final ref = container(peer);
    await asksUs(ref, _lan);

    peer.open = {'192.168.0.99'};
    await asksUs(ref, '192.168.0.99');
    expect(listedAt(ref), '192.168.0.99');
  });

  test('it asks from two addresses at once, and answers only at the one not known yet: listed there', () async {
    const newTailscale = '100.99.1.2';
    final ref = container(_Peer({newTailscale}));
    heardFrom(ref, _device(_pcFp, _lan));
    await asksUs(ref, newTailscale);
    expect(listedAt(ref), newTailscale);
  });

  test('it answers nowhere: not listed as there, since every send to it would only fail', () async {
    final ref = container(_Peer({}));
    await asksUs(ref, _lan);
    expect(listedAt(ref), isNull);
  });

  test("a device that isn't mine is listed where it asks from, and never asked", () async {
    final peer = _Peer({});
    final ref = container(peer);
    await asksUs(ref, _lan, fingerprint: _strangerFp);
    expect(listedAt(ref, _strangerFp), _lan);
    expect(peer.asked, isEmpty);
  });
}
