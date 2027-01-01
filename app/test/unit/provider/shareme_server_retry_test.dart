import 'dart:async';

import 'package:localsend_app/model/state/settings_state.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/dto/multicast_dto.dart' show ProtocolType;
import 'package:mockito/mockito.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:test/test.dart';

import '../../mocks.mocks.dart';

class _SyncState extends Fake implements SyncState {
  @override
  String get alias => 'PC';
  @override
  int get port => 53317;
  @override
  ProtocolType get protocol => ProtocolType.https;
  @override
  bool get serverRunning => false;
  @override
  bool get download => false;
}

class _Settings extends Fake implements SettingsState {
  @override
  String get alias => 'PC';
  @override
  int get port => 53317;
  @override
  bool get https => true;
  @override
  String? get receivePin => null;
  @override
  bool get verifyChecksums => true;
  @override
  String get showToken => 'x';
}

class _SettingsService extends SettingsService {
  _SettingsService(super.persistence);

  @override
  SettingsState init() => _Settings();
}

void main() {
  late RefenaContainer ref;
  late bool taken;
  late int starts;

  setUp(() {
    taken = true;
    starts = 0;
    ServerService.retryDelay = const Duration(milliseconds: 40);
    addTearDown(() => ServerService.retryDelay = const Duration(seconds: 10));
    ref = RefenaContainer(
      overrides: [
        settingsProvider.overrideWithNotifier((ref) => _SettingsService(MockPersistenceService())),
        parentIsolateProvider.overrideWithReducer(
          notifier: (_) => IsolateController(initialState: ParentIsolateState.initial(_SyncState())),
          reducer: {
            IsolateSyncServerStateAction: (state) => state,
            IsolateHttpServerStopAction: null,
            IsolateHttpServerStartAction: (state) {
              starts++;
              final events = StreamController<HttpServerEvent>();
              taken ? events.addError('os error 10048') : events.add(HttpServerStartedEvent());
              return (state, events.stream);
            },
          },
        ),
      ],
    );
  });

  ServerService server() => ref.notifier(serverProvider);
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  test('a start that failed is tried again until the port is free, then no more', () async {
    await expectLater(server().startServerFromSettings(), throwsA('os error 10048'));
    expect(ref.read(serverProvider), isNull);
    await wait(300);
    expect(starts, greaterThan(2));
    expect(ref.read(serverProvider), isNull);
    taken = false;
    await wait(300);
    expect(ref.read(serverProvider)?.port, 53317);
    final needed = starts;
    await wait(200);
    expect(starts, needed);
  });

  test('turning it on by hand while that is being tried is one start, not two', () async {
    taken = false;
    final both = await Future.wait([server().startServerFromSettings(), server().startServerFromSettings()]);
    expect(both.map((s) => s?.port), [53317, 53317]);
    expect(starts, 1);
  });

  test('turned off, it stays off', () async {
    await expectLater(server().startServerFromSettings(), throwsA('os error 10048'));
    await server().stopServer();
    taken = false;
    await wait(200);
    expect(starts, 1);
    expect(ref.read(serverProvider), isNull);
  });
}
