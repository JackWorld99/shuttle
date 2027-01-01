// Shuttle: the first request of a send when the device can't be reached at the address it is listed at: it goes to the address
// where the device answers, instead of waiting for the connection to time out (10 s) and failing. The list can be some seconds
// behind (the device just left the Wi-Fi), and a firewall can block one of a device's addresses only.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/model/state/network_state.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/settings_state.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/shareme_reconnect_wake.dart';
import 'package:localsend_app/provider/network/shareme_send_resume.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/rust/api/cancel.dart';
import 'package:localsend_isolates/rust/api/http.dart';
import 'package:localsend_isolates/rust/api/model.dart'
    show PrepareUploadRequestDto, PrepareUploadResponseDto, ProtocolType, RegisterDto, RegisterResponseDto;
import 'package:localsend_isolates/rust/frb_generated.dart';
import 'package:localsend_isolates/util/notification_strings.dart';
import 'package:localsend_isolates/util/transfer_notification.dart';
import 'package:refena_flutter/refena_flutter.dart' hide Provider;

import '../../mocks.mocks.dart';

const _lan = '192.168.0.12';
const _tailscale = '100.88.1.2';
const _timedOut = 'error sending request: client error (Connect): tcp connect error: deadline has elapsed';

class _SyncState extends Fake implements SyncState {}

class _Settings extends Fake implements SettingsState {
  @override
  bool get createChecksums => false;

  @override
  bool get https => true;

  @override
  SendMode get sendMode => SendMode.multiple;
}

class _SettingsService extends SettingsService {
  _SettingsService(super.persistence);

  @override
  SettingsState init() => _Settings();
}

class _Favorites extends FavoritesService {
  final bool mine;

  _Favorites(super.persistence, {required this.mine});

  @override
  List<FavoriteDevice> init() => [
    if (mine) FavoriteDevice.fromValues(fingerprint: 'target', ip: _lan, port: 53317, alias: 'Office PC'),
  ];
}

class _Paired extends PairedDevicesService {
  final bool mine;

  _Paired(super.persistence, {required this.mine});

  @override
  List<PairedRecord> init() => [
    if (mine) const PairedRecord(fingerprint: 'target', secret: 'x', pairedAt: 0, addresses: [_lan, _tailscale]),
  ];
}

class _LocalIps extends LocalIpService {
  _LocalIps(super.settingsService);

  @override
  NetworkState init() => const NetworkState(localIps: [], initialized: false);

  @override
  get initialAction => null;
}

/// Ends the request it belongs to when canceled, as the real one does
class _Token extends Fake implements RsCancellationToken {
  final canceled = Completer<void>();

  @override
  void cancel() {
    if (!canceled.isCompleted) canceled.complete();
  }
}

class _RustLibApi extends Fake implements RustLibApi {
  @override
  RsCancellationToken crateApiCancelCreateCancellationToken() => _Token();
}

/// The other device: what a request to each of its addresses comes to
class _Peer extends Fake implements RsHttpClient {
  /// Where it answers
  Set<String> open;

  /// How long a connection to one of its other addresses takes to fail
  final Duration connectTimeout;

  /// How long its user takes to accept
  final Duration deciding;

  /// How long it takes until asking at one of its other addresses comes to nothing
  final Duration silence;

  /// The addresses the send request went to, and the ones it was asked at whether it is there
  final requests = <String>[];
  final asked = <String>[];

  _Peer({
    required this.open,
    this.connectTimeout = const Duration(seconds: 10),
    this.deciding = Duration.zero,
    this.silence = Duration.zero,
  });

  @override
  Future<ResultWithPublicKeyRegisterResponseDto> register({
    required ProtocolType protocol,
    required String ip,
    required int port,
    required RegisterDto payload,
  }) async {
    asked.add(ip);
    if (!open.contains(ip)) {
      await Future<void>.delayed(silence);
      throw const RsHttpClientError.reqwest(_timedOut);
    }
    return const ResultWithPublicKeyRegisterResponseDto(
      body: RegisterResponseDto(alias: 'Office PC', version: '2.1', deviceModel: null, token: 'target', hasWebInterface: false),
    );
  }

  @override
  Future<PrepareUploadResult> prepareUpload({
    required ProtocolType protocol,
    required String ip,
    required int port,
    required PrepareUploadRequestDto payload,
    String? publicKey,
    String? pin,
    required RsCancellationToken cancelToken,
  }) async {
    requests.add(ip);
    final canceled = (cancelToken as _Token).canceled;
    final answered = open.contains(ip);
    await Future.any([canceled.future, Future<void>.delayed(answered ? deciding : connectTimeout)]);
    if (canceled.isCompleted) throw const RsHttpClientError.other('canceled');
    if (!answered) throw const RsHttpClientError.reqwest(_timedOut);
    return PrepareUploadResult(
      statusCode: 200,
      response: PrepareUploadResponseDto(sessionId: 'remote', files: {for (final id in payload.files.keys) id: 'token-$id'}),
    );
  }
}

class _Clients extends Fake implements HttpClientCollection {
  final RsHttpClient client;

  _Clients(this.client);

  @override
  RsHttpClient pinnedTo(String fingerprint, {int? timeoutMs}) => client;
}

void main() {
  late RefenaHistoryObserver observer;

  setUpAll(() {
    RustLib.initMock(api: _RustLibApi());
    TransferNotification.init(
      NotificationStrings(
        titleReceiving: 'Receiving',
        titleSending: 'Sending',
        remainingTimeMinutes: ({required m, required ss}) => '$m:$ss',
        remainingTimeLong: ({required h, required m}) => '${h}h ${m}m',
      ),
    );
    // No foreground service (Android only) in this test
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });

  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  final normal = (lookElsewhereAfter, lookTimeout, noAnswerAfter);
  setUp(() {
    lookElsewhereAfter = lookTimeout = const Duration(milliseconds: 100);
    noAnswerAfter = const Duration(milliseconds: 600);
  });
  tearDown(() {
    lookElsewhereAfter = normal.$1;
    lookTimeout = normal.$2;
    noAnswerAfter = normal.$3;
  });

  RefenaContainer container(_Peer peer, {bool mine = true}) {
    final persistence = MockPersistenceService();
    observer = RefenaHistoryObserver.only(actionDispatched: true);
    return RefenaContainer(
      observers: [observer],
      overrides: [
        persistenceProvider.overrideWithValue(persistence),
        favoritesProvider.overrideWithNotifier((ref) => _Favorites(persistence, mine: mine)),
        pairedDevicesProvider.overrideWithNotifier((ref) => _Paired(persistence, mine: mine)),
        settingsProvider.overrideWithNotifier((ref) => _SettingsService(persistence)),
        httpProvider.overrideWithBuilder((_) => _Clients(peer)),
        reconnectWakeProvider.overrideWithValue(ReconnectWake(times: const [Duration.zero])),
        deviceFullInfoProvider.overrideWithBuilder((_) => _device('192.168.0.2', fingerprint: 'self')),
        localIpProvider.overrideWithNotifier((ref) => _LocalIps(ref.notifier(settingsProvider))),
        parentIsolateProvider.overrideWithReducer(
          notifier: (_) => IsolateController(initialState: ParentIsolateState.initial(_SyncState())),
          reducer: {
            IsolateHttpUploadFilesAction: (state) => (
              state,
              IsolateHttpUploadActionResult(
                taskId: 1,
                events: Stream.fromIterable([HttpUploadFileStartedEvent(fileId: 'f1'), HttpUploadFileFinishedEvent(fileId: 'f1')]),
              ),
            ),
            IsolateDiscoveryAddDeviceAction: (state) => state,
          },
        ),
      ],
    );
  }

  /// Sends a photo to the device at its LAN address (where the list has it) and returns how it ended
  Future<SendSessionState?> sendAndTell(RefenaContainer ref, {bool remote = true}) async {
    final sender = ref.notifier(sendProvider)..trackResult('s1');
    await sender.startSession(
      target: _device(_lan),
      files: [
        const CrossFile(
          name: 'a.jpg',
          fileType: FileType.image,
          size: 3,
          thumbnail: null,
          asset: null,
          path: null,
          bytes: [1, 2, 3],
          lastModified: null,
          lastAccessed: null,
        ),
      ],
      background: true,
      sessionId: 's1',
      fileIds: ['f1'],
      askPin: false,
      remote: remote,
    );
    return sender.takeResult('s1')?.state;
  }

  Future<SessionStatus?> send(RefenaContainer ref, {bool remote = true}) async => (await sendAndTell(ref, remote: remote))?.status;

  List<String?> uploadedTo() => [for (final a in observer.dispatchedActions.whereType<IsolateHttpUploadFilesAction>()) a.device.ip];
  List<String?> listedAt() => [for (final a in observer.dispatchedActions.whereType<IsolateDiscoveryAddDeviceAction>()) a.device.ip];

  test('nothing answers where it is listed, but it answers over Tailscale: sent there within seconds', () async {
    final peer = _Peer(open: {_tailscale});
    final ref = container(peer);
    final started = Stopwatch()..start();

    expect(await send(ref), SessionStatus.finished);

    expect(started.elapsed, lessThan(const Duration(seconds: 5)), reason: 'without waiting the 10 s until the connection fails');
    expect(peer.requests, [_lan, _tailscale]);
    expect(uploadedTo(), [_tailscale], reason: 'the files follow the request');
    expect(listedAt(), [_tailscale], reason: 'the next send goes there right away');
  });

  test('it turns up at the other address a little later (just switching to Tailscale): sent there then', () async {
    final peer = _Peer(open: {});
    final ref = container(peer);
    final sending = send(ref);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(peer.asked, isNotEmpty);
    peer.open = {_tailscale};

    expect(await sending, SessionStatus.finished);
    expect(peer.requests, [_lan, _tailscale]);
  });

  test('refused where it is listed: sent at once to where it answers', () async {
    final peer = _Peer(open: {_tailscale}, connectTimeout: Duration.zero);
    final ref = container(peer);

    expect(await send(ref), SessionStatus.finished);
    expect(peer.requests, [_lan, _tailscale]);
    expect(uploadedTo(), [_tailscale]);
  });

  test('its user takes a while to accept: it got the request, so it is not sent a second one', () async {
    final peer = _Peer(open: {_lan, _tailscale}, deciding: const Duration(milliseconds: 600));
    final ref = container(peer);

    expect(await send(ref), SessionStatus.finished);
    expect(peer.requests, [_lan]);
    expect(peer.asked.where((ip) => ip == _lan), hasLength(1), reason: 'it is there: no need to ask again');
    expect(uploadedTo(), [_lan]);
    expect(listedAt(), isEmpty);
  });

  test('a large batch of the queue is not sent over Tailscale instead: it waits for the LAN, and the list follows', () async {
    final peer = _Peer(open: {_tailscale});
    final ref = container(peer);

    expect(await send(ref, remote: false), SessionStatus.finishedWithErrors);
    expect(peer.requests, [_lan]);
    expect(uploadedTo(), isEmpty);
    expect(listedAt(), [_tailscale], reason: 'so the queue knows that it has to wait');
  });

  test('it answers nowhere: not sent', () async {
    final peer = _Peer(open: {}, connectTimeout: const Duration(milliseconds: 60));
    final ref = container(peer);

    expect(await send(ref), SessionStatus.finishedWithErrors);
    expect(peer.requests, [_lan]);
    expect(peer.asked, contains(_tailscale));
  });

  test('it was just switched off: over within seconds, and the list has it as offline', () async {
    final peer = _Peer(open: {});
    final ref = container(peer);
    final started = Stopwatch()..start();

    final ended = await sendAndTell(ref);

    expect(ended?.status, SessionStatus.finishedWithErrors);
    expect(ended?.unanswered, true);
    expect(ended?.errorMessage, isNot(contains('canceled')), reason: 'nobody canceled it');
    expect(started.elapsed, lessThan(const Duration(seconds: 5)), reason: 'without waiting the 10 s until the connection fails');
    expect(peer.requests, [_lan]);
    expect(peer.asked.where((ip) => ip == _lan).length, greaterThan(1), reason: 'asked more than once before giving up');
    expect([for (final a in observer.dispatchedActions.whereType<RemoveUnreachableDeviceAction>()) a.fingerprint], ['target']);
  });

  test('only while its user is asked, it says that it waits for the user', () async {
    // Nobody at the other address, which only shows after a while: no reason to wait for that
    final peer = _Peer(open: {_lan}, deciding: const Duration(milliseconds: 500), silence: const Duration(milliseconds: 400));
    final ref = container(peer);
    final sending = sendAndTell(ref);
    bool? deciding() => ref.read(sendProvider)['s1']?.deciding;

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(deciding(), false, reason: 'not known yet');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(deciding(), true);
    expect((await sending)?.status, SessionStatus.finished);
  });

  test('its user takes longer than a device that is not there gets: it goes on waiting', () async {
    final peer = _Peer(open: {_lan}, deciding: const Duration(milliseconds: 1200));
    expect(await send(container(peer)), SessionStatus.finished);
    expect(peer.requests, [_lan]);
  });

  test('canceled while it is looked for: nothing is sent', () async {
    final peer = _Peer(open: {_tailscale});
    final ref = container(peer);
    final sending = send(ref);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    ref.notifier(sendProvider).cancelSession('s1');
    await sending;
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(peer.requests, [_lan]);
    expect(uploadedTo(), isEmpty);
  });

  test("a device that isn't mine has no other address: nobody is asked, it fails as before", () async {
    final peer = _Peer(open: {_tailscale}, connectTimeout: const Duration(milliseconds: 300));
    final ref = container(peer, mine: false);

    expect(await send(ref), SessionStatus.finishedWithErrors);
    expect(peer.requests, [_lan]);
    expect(peer.asked, isEmpty);
  });
}

Device _device(String ip, {String fingerprint = 'target'}) => Device(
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
