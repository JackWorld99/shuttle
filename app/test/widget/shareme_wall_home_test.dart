import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/model/state/nearby_devices_state.dart';
import 'package:localsend_app/model/state/network_state.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/send/sending_file.dart';
import 'package:localsend_app/model/state/server/receive_session_state.dart';
import 'package:localsend_app/model/state/server/receiving_file.dart';
import 'package:localsend_app/model/state/server/server_state.dart';
import 'package:localsend_app/pages/home_page.dart' show HomeTab;
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/shareme_settings_page.dart';
import 'package:localsend_app/pages/shareme_wall_home.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/logging/discovery_logs_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/network/shareme_reconnect_wake.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/tv_provider.dart';
import 'package:localsend_app/util/native/cache_helper.dart';
import 'package:localsend_app/util/shareme_resume.dart';
import 'package:localsend_app/util/ui/dynamic_colors.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrivals.dart';
import 'package:localsend_app/widget/shareme/wall/wall_tiles.dart';
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/device_info_result.dart';
import 'package:localsend_isolates/model/dto/file_dto.dart';
import 'package:localsend_isolates/model/dto/multicast_dto.dart';
import 'package:localsend_isolates/model/file_status.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/model/stored_security_context.dart';
import 'package:localsend_isolates/rust/api/http.dart' show RsHttpClient;
import 'package:localsend_isolates/rust/api/model.dart' as rust show FileMetadata;
import 'package:localsend_isolates/rust/frb_generated.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/addons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The PC's home page: what happens to files that are dropped, pasted or handed over, and what hangs on the wall.

const _phoneFp = 'A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90';

const _phone = Device(
  signalingId: null,
  ip: '192.168.1.31',
  version: '2.1',
  port: 53317,
  https: true,
  fingerprint: _phoneFp,
  alias: '我的手机',
  deviceModel: null,
  deviceType: DeviceType.mobile,
  download: false,
  channels: [],
);

const _otherPc = Device(
  signalingId: null,
  ip: '192.168.1.40',
  version: '2.1',
  port: 53317,
  https: true,
  fingerprint: '0F1E2D3C4B5A69788796A5B4C3D2E1F00F1E2D3C4B5A69788796A5B4C3D2E1F0',
  alias: '会议室电脑',
  deviceModel: null,
  deviceType: DeviceType.desktop,
  download: false,
  channels: [],
);

/// Keeps what is sent. The test decides when that is over, and how it ends.
class _Sends extends SendNotifier {
  final started = <({String to, List<String> files})>[];

  /// Null: at once
  Completer<void>? over;
  FileStatus end = FileStatus.finished;

  /// The other side never answered
  var unanswered = false;
  final _results = <String, QueueSendResult>{};

  @override
  Map<String, SendSessionState> init() => const {};

  @override
  Future<String> startSession({
    required Device target,
    required List<CrossFile> files,
    required bool background,
    String? sessionId,
    List<String>? fileIds,
    bool askPin = true,
    bool remote = true,
  }) async {
    started.add((to: target.fingerprint, files: [for (final f in files) f.name]));
    final id = sessionId ?? 'session';
    state = {
      ...state,
      id: SendSessionState(
        sessionId: id,
        remoteSessionId: 'remote',
        background: background,
        status: SessionStatus.sending,
        target: target,
        files: {
          for (final (i, f) in files.indexed)
            '$i': SendingFile(
              file: FileDto(id: '$i', fileName: f.name, size: 1000, fileType: f.fileType, hash: null, preview: null, metadata: null),
              token: 'token',
              thumbnail: null,
              asset: null,
              path: f.path,
              bytes: null,
              errorMessage: null,
            ),
        },
        hashedFileCount: files.length,
        startTime: DateTime.now().millisecondsSinceEpoch,
        endTime: null,
        sendingTasks: null,
        errorMessage: null,
      ),
    };
    await over?.future;
    if (state.containsKey(id)) _close(id, SessionStatus.finished);
    return id;
  }

  /// In the background a session closes itself
  void _close(String id, SessionStatus status) {
    final session = state[id]!;
    final ended = session.copyWith(status: unanswered ? SessionStatus.finishedWithErrors : status, unanswered: unanswered);
    _results[id] = QueueSendResult(state: ended, statuses: {for (final file in session.files.keys) file: end});
    // One that has failed stays, so it can be tried again
    state = unanswered ? {...state, id: ended} : ({...state}..remove(id));
  }

  @override
  void closeSession(String sessionId, {bool recordHistory = true}) => state = {...state}..remove(sessionId);

  @override
  QueueSendResult? takeResult(String sessionId) => _results[sessionId];

  @override
  void cancelSession(String sessionId) {
    _close(sessionId, SessionStatus.sending);
    over?.complete();
  }
}

class _RustLibApi extends Fake implements RustLibApi {
  @override
  Future<rust.FileMetadata?> crateApiMetadataReadFileMetadata({required String path}) async => null;
}

class _Http extends Fake implements HttpClientCollection {
  @override
  RsHttpClient pinnedTo(String fingerprint, {int? timeoutMs}) => throw StateError('no network');
}

class _Nearby extends NearbyDevicesService {
  _Nearby({
    required super.isolateController,
    required super.favoriteService,
    required super.discoveryLogs,
    required super.settingsService,
    required super.pairedDevices,
    required super.reconnectWake,
  });

  @override
  NearbyDevicesState init() =>
      const NearbyDevicesState(runningFavoriteScan: false, runningIps: {}, devices: {_phoneFp: _phone}, signalingDevices: {});
}

class _Ip extends LocalIpService {
  _Ip(super.settings);

  @override
  NetworkState init() => const NetworkState(localIps: ['192.168.1.23'], initialized: true);

  @override
  // ignore: type_annotate_public_apis
  get initialAction => null;
}

class _Server extends ServerService {
  /// Its sender was given up, so that others can send
  bool gaveUp = false;

  @override
  ServerState? init() => const ServerState(alias: '书房电脑', port: 53317, https: true, session: null, web: null);

  void receive(ReceiveSessionState? session) => state = state!.copyWith(session: session);

  @override
  void giveUpSession() {
    gaveUp = true;
    receive(null);
  }
}

/// The phone sends a file
ReceiveSessionState _incoming(SessionStatus status) => ReceiveSessionState(
  sessionId: 'in',
  status: status,
  sender: _phone,
  senderAlias: '我的手机',
  files: {
    'f': ReceivingFile(
      file: const FileDto(id: 'f', fileName: 'film.zip', size: 1000, fileType: FileType.other, hash: null, preview: null, metadata: null),
      token: null,
      desiredName: 'film.zip',
      path: null,
      savedToGallery: false,
      errorMessage: status == SessionStatus.finishedWithErrors ? 'broken' : null,
    ),
  },
  startTime: 0,
  endTime: null,
  destinationDirectory: '/downloads',
  cacheDirectory: '/cache',
  saveToGallery: false,
  createdDirectories: const {},
);

ReceiveHistoryEntry _text(String text, {Duration ago = Duration.zero, String? batch}) => ReceiveHistoryEntry(
  id: text,
  fileName: text,
  fileType: FileType.text,
  path: null,
  savedToGallery: false,
  isMessage: true,
  fileSize: text.length,
  senderAlias: '我的手机',
  timestamp: DateTime.now().toUtc().subtract(ago),
  senderFingerprint: _phoneFp,
  checksumVerified: null,
  batchId: batch,
);

Future<RefenaContainer> _open(
  WidgetTester tester, {
  bool paired = true,
  bool there = true,
  bool anotherPc = false,
  List<ReceiveHistoryEntry> received = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1180, 760);
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  SharedPreferences.setMockInitialValues({
    'ls_version': 4,
    'ls_show_token': 'x',
    'ls_alias': '书房电脑',
    'shareme_alias_from_device_name_v2': true,
    'ls_security_context': jsonEncode(
      const StoredSecurityContext(privateKey: 'x', publicKey: 'x', certificate: 'x', certificateHash: 'self').toJson(),
    ),
    'ls_color': 'localsend',
    'ls_locale': 'zh-CN',
    'ls_receive_history': [for (final e in received) jsonEncode(e.toJson())],
  });
  final info = DeviceInfoResult(deviceType: DeviceType.desktop, deviceModel: 'Windows', androidSdkInt: null);
  final persistence = (await tester.runAsync(() => PersistenceService.initialize(supportsDynamicColors: false)))!;
  debugDefaultTargetPlatformOverride = TargetPlatform.windows; // not before: the settings would be read from the file of the installed app
  final container = RefenaContainer(
    overrides: [
      persistenceProvider.overrideWithValue(persistence),
      globalReduxProvider.overrideWithGlobalReducer(reducer: {ClearCacheAction: null}),
      deviceRawInfoProvider.overrideWithValue(info),
      tvProvider.overrideWithValue(false),
      dynamicColorsProvider.overrideWithValue(null),
      httpProvider.overrideWithBuilder((_) => _Http()),
      parentIsolateProvider.overrideWithReducer(
        reducer: {
          IsolateDiscoveryStagedScanAction: (state) => (state, const Stream<Device>.empty()),
        },
        notifier: (ref) => IsolateController(
          initialState: ParentIsolateState.initial(
            SyncState(
              rootIsolateToken: Object(),
              securityContext: persistence.getSecurityContext(),
              deviceInfo: info,
              alias: 'x',
              port: 53317,
              networkWhitelist: null,
              networkBlacklist: null,
              protocol: ProtocolType.https,
              multicastGroup: '224.0.0.167',
              discoveryTimeout: 500,
              serverRunning: true,
              download: false,
            ),
          ),
        ),
      ),
      nearbyDevicesProvider.overrideWithNotifier(
        (ref) => _Nearby(
          isolateController: ref.notifier(parentIsolateProvider),
          favoriteService: ref.notifier(favoritesProvider),
          discoveryLogs: ref.notifier(discoveryLoggerProvider),
          settingsService: ref.notifier(settingsProvider),
          pairedDevices: ref.notifier(pairedDevicesProvider),
          reconnectWake: ref.read(reconnectWakeProvider),
        ),
      ),
      sendTabVmProvider.overrideWithBuilder(
        (ref) => SendTabVm(
          sendMode: SendMode.single,
          selectedFiles: const [],
          localIps: const [],
          nearbyDevices: [if (there) _phone, if (anotherPc) _otherPc],
          favoriteDevices: [if (paired) FavoriteDevice.fromValues(fingerprint: _phoneFp, ip: '192.168.1.31', port: 53317, alias: '我的手机')],
          onTapAddress: (_) async {},
          onTapFavorite: (_) async {},
          onTapSendMode: (_, _) async {},
          onTapDevice: (_, _) async {},
          onTapDeviceMultiSend: (_, _) async {},
        ),
      ),
      localIpProvider.overrideWithNotifier((ref) => _Ip(ref.notifier(settingsProvider))),
      serverProvider.overrideWithNotifier((ref) => _Server()),
      sendProvider.overrideWithNotifier((ref) => _Sends()),
    ],
  );
  Routerino.navigatorKey = container.read(navigationProvider).key;
  await tester.pumpWidget(
    RefenaScope.withContainer(
      container: container,
      child: TranslationProvider(
        child: MaterialApp(
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocaleUtils.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildShareMeTheme(Brightness.light),
          navigatorKey: Routerino.navigatorKey,
          home: const SmAmbient(child: SmWallHome()),
        ),
      ),
    ),
  );
  await _wait(tester, 600);
  return container;
}

Future<void> _wait(WidgetTester tester, int milliseconds) async {
  for (var t = 0; t < milliseconds; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _close(WidgetTester tester) async {
  SmArrivals.live.value = null;
  SmArrivals.copied.value = null;
  await tester.pumpWidget(const SizedBox());
  await _wait(tester, 5000);
  debugDefaultTargetPlatformOverride = null;
}

_Sends _sends(RefenaContainer container) => container.notifier(sendProvider) as _Sends;

Future<void> _drop(WidgetTester tester, RefenaContainer container, List<File> files) async {
  final target = tester.widget<DropTarget>(find.byType(DropTarget));
  const at = Offset(300, 300);
  target.onDragEntered!(DropEventDetails(localPosition: at, globalPosition: at));
  await _wait(tester, 400);
  expect(find.textContaining('松手'), findsOneWidget);
  target.onDragDone!(
    DropDoneDetails(files: [for (final f in files) DropItemFile(f.path)], localPosition: at, globalPosition: at),
  );
  // Until they are on their way, in little time for the page
  int taken() => _sends(container).started.length + container.read(sendQueueProvider).length;
  final before = taken();
  for (var i = 0; i < 500 && taken() == before; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 1));
  }
}

/// Without waiting for what comes of it
void _dropNow(WidgetTester tester, List<File> files) {
  const at = Offset(300, 300);
  final target = tester.widget<DropTarget>(find.byType(DropTarget, skipOffstage: false));
  target.onDragDone!(DropDoneDetails(files: [for (final f in files) DropItemFile(f.path)], localPosition: at, globalPosition: at));
}

/// For what reads or writes files or asks the system something, however long that takes. For the page hardly any time passes.
Future<void> _waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue);
}

Future<void> _waitForText(WidgetTester tester, String text) => _waitFor(tester, () => find.text(text).evaluate().isNotEmpty);

CrossFile _file(String name) => CrossFile(
  name: name,
  fileType: FileType.other,
  size: 1000,
  thumbnail: null,
  asset: null,
  path: '/files/$name',
  bytes: null,
  lastModified: null,
  lastAccessed: null,
);

/// The way the context menu of Windows hands files over
Future<void> _handOver(WidgetTester tester, RefenaContainer container, List<String> names) async {
  await container
      .redux(selectedSendingFilesProvider)
      .dispatchAsync(AddFilesAction(files: [for (final n in names) _file(n)], converter: (CrossFile f) async => f));
  await _wait(tester, 500);
}

void main() {
  setUpAll(() async {
    RustLib.initMock(api: _RustLibApi());
    await LocaleSettings.setLocale(AppLocale.zhCn);
  });

  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('wall_home_');
    PersistenceService.settingsDirectory = dir.path;
    // Left behind if a test has failed
    debugDefaultTargetPlatformOverride = null;
  });
  tearDown(() {
    PersistenceService.settingsDirectory = null;
    dir.deleteSync(recursive: true);
  });

  File onDisk(String name) => File('${dir.path}${Platform.pathSeparator}$name')..writeAsStringSync('content');

  testWidgets('Files that are dropped go right out, and "Delivered" takes the place of the name', (tester) async {
    final container = await _open(tester);
    await _drop(tester, container, [onDisk('a.txt'), onDisk('b.zip')]);
    expect(_sends(container).started.single.to, _phoneFp);
    expect(_sends(container).started.single.files, ['a.txt', 'b.zip']);
    expect(container.read(selectedSendingFilesProvider), isEmpty);

    await _wait(tester, 400);
    expect(find.text('已送达'), findsOneWidget);
    expect(find.text('我的手机'), findsNothing);
    expect(find.textContaining('正在发送'), findsNothing, reason: 'it was over in a moment');
    expect(find.text('发到手机'), findsOneWidget, reason: 'no other page has opened');

    await _wait(tester, 2300);
    expect(find.text('已送达'), findsNothing);
    expect(find.text('我的手机'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('A longer send shows how far it is, and the next one waits for its turn', (tester) async {
    final container = await _open(tester);
    final sends = _sends(container)..over = Completer();
    await _drop(tester, container, [onDisk('a.zip')]);
    await _wait(tester, 400);
    expect(find.textContaining('正在发送'), findsNothing, reason: 'most are over in a moment');
    await _wait(tester, 600);
    container.notifier(fileTransferProvider).setProgress(sessionId: sends.state.keys.single, fileId: '0', progress: 0.4);
    await _wait(tester, 400);
    expect(find.text('正在发送 40%'), findsOneWidget);

    await _drop(tester, container, [onDisk('b.zip')]);
    await _wait(tester, 400);
    expect(sends.started, hasLength(1));
    expect(container.read(sendQueueProvider).single.targetFingerprint, _phoneFp);
    expect(find.text('正在发送 40% · 1 项待发'), findsOneWidget);
    expect(find.text(t.shareme.queue.next), findsOneWidget);

    sends.over!.complete();
    await _wait(tester, 900);
    expect(find.text('已送达'), findsOneWidget);
    expect(find.textContaining('正在发送'), findsNothing);
    await _close(tester);
  });

  testWidgets('A send can be stopped, and nobody is said to have refused it', (tester) async {
    final container = await _open(tester);
    final sends = _sends(container)..over = Completer();
    await _drop(tester, container, [onDisk('a.zip')]);
    await _wait(tester, 1200);
    await tester.tap(find.byTooltip('取消发送'));
    await _wait(tester, 600);
    expect(sends.state, isEmpty);
    expect(find.textContaining('正在发送'), findsNothing);
    expect(find.text('已送达'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('我的手机'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('It says so if the phone turns something down', (tester) async {
    final container = await _open(tester);
    _sends(container).end = FileStatus.skipped;
    await _drop(tester, container, [onDisk('a.zip')]);
    await _wait(tester, 600);
    expect(find.text(t.shareme.send.declined(name: '我的手机')), findsOneWidget);
    expect(find.text('已送达'), findsNothing);
    await _close(tester);
  });

  testWidgets('If the phone turns out not to be there, they wait for it, and no other page opens', (tester) async {
    final container = await _open(tester);
    _sends(container)
      ..end = FileStatus.failed
      ..unanswered = true;
    await _drop(tester, container, [onDisk('a.zip')]);
    await _waitFor(tester, () => container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 600);
    expect(container.read(sendQueueProvider).single.files.single.fileName, 'a.zip');
    expect(find.text(t.shareme.queue.whenBack(name: '我的手机')), findsOneWidget);
    expect(find.text('发到手机'), findsOneWidget, reason: 'no other page has opened');
    await _wait(tester, 7000);
    expect(find.text(t.shareme.queue.whenBack(name: '我的手机')), findsNothing);
    await _close(tester);
  });

  testWidgets('While the phone is away they wait for it', (tester) async {
    final container = await _open(tester, there: false);
    await _wait(tester, 4000); // it isn't looked for any longer
    await _drop(tester, container, [onDisk('a.txt')]);
    await _wait(tester, 400);
    expect(_sends(container).started, isEmpty);
    expect(container.read(sendQueueProvider).single.targetFingerprint, _phoneFp);
    expect(find.text('不在线'), findsNothing, reason: 'what waits is more important');
    expect(find.textContaining('待发'), findsWidgets);
    await _close(tester);
  });

  testWidgets('Two drops right after each other both go out, one after the other', (tester) async {
    final container = await _open(tester);
    final sends = _sends(container)..over = Completer();
    _dropNow(tester, [onDisk('a.txt')]);
    _dropNow(tester, [onDisk('b.txt')]);
    await _waitFor(tester, () => container.read(sendQueueProvider).isNotEmpty);
    expect(sends.started.single.files, ['a.txt']);
    expect([for (final f in container.read(sendQueueProvider).single.files) f.fileName], ['b.txt']);
    sends.over!.complete();
    await _wait(tester, 900);
    await _close(tester);
  });

  testWidgets('What was pasted still waits after something else was dropped', (tester) async {
    final container = await _open(tester);
    await _handOver(tester, container, ['pasted.pdf']);
    _dropNow(tester, [onDisk('a.txt')]);
    await _waitFor(tester, () => _sends(container).started.isNotEmpty);
    expect(_sends(container).started.single.files, ['a.txt']);
    expect(container.read(selectedSendingFilesProvider).single.name, 'pasted.pdf');
    expect(find.text('pasted.pdf'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Dropped while the settings are open: they close, so it can be seen going out', (tester) async {
    final container = await _open(tester);
    container.redux(homePageControllerProvider).dispatch(ChangeTabAction(HomeTab.settings));
    await _wait(tester, 900);
    expect(find.byType(SmSettingsPage), findsOneWidget);
    _dropNow(tester, [onDisk('a.txt')]);
    await _waitFor(tester, () => _sends(container).started.isNotEmpty);
    await _wait(tester, 600);
    expect(find.byType(SmSettingsPage), findsNothing);
    expect(_sends(container).started.single.files, ['a.txt']);
    await _close(tester);
  });

  testWidgets('Dropped without a device to send it to: if none is picked, it waits at the bottom', (tester) async {
    final container = await _open(tester, paired: false, there: false, anotherPc: true);
    _dropNow(tester, [onDisk('a.txt')]);
    await _waitForText(tester, '会议室电脑');
    await _wait(tester, 600);
    await tester.tapAt(const Offset(900, 600)); // next to the menu
    await _wait(tester, 600);
    expect(_sends(container).started, isEmpty);
    expect(find.text('a.txt'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('What another program hands over is shown first; Enter sends it', (tester) async {
    final container = await _open(tester);
    await _handOver(tester, container, ['a.pdf', 'b.pdf']);
    expect(_sends(container).started, isEmpty);
    expect(find.text('2 个文件'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(tester, 500);
    expect(_sends(container).started.single.files, ['a.pdf', 'b.pdf']);
    expect(find.text('2 个文件'), findsNothing);
    await _close(tester);
  });

  testWidgets('The cross puts it away', (tester) async {
    final container = await _open(tester);
    await _handOver(tester, container, ['a.pdf']);
    expect(find.text('a.pdf'), findsOneWidget);
    await tester.tap(find.byTooltip('清空'));
    await _wait(tester, 500);
    expect(find.text('a.pdf'), findsNothing);
    expect(container.read(selectedSendingFilesProvider), isEmpty);
    expect(_sends(container).started, isEmpty);
    await _close(tester);
  });

  testWidgets('The shortcut for the settings opens them, and files handed over then lead back', (tester) async {
    final container = await _open(tester);
    container.redux(homePageControllerProvider).dispatch(ChangeTabAction(HomeTab.settings));
    await _wait(tester, 900);
    expect(find.byType(SmSettingsPage), findsOneWidget);
    expect(container.read(homePageControllerProvider).currentTab, HomeTab.transfer, reason: 'so that the shortcut works again');

    await _handOver(tester, container, ['a.pdf']);
    await _wait(tester, 900);
    expect(find.byType(SmSettingsPage), findsNothing);
    expect(find.text('a.pdf'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Something new hangs in front of the rest', (tester) async {
    final container = await _open(tester, received: [_text('Yesterday', ago: const Duration(days: 1))]);
    expect(find.text('Yesterday'), findsOneWidget);
    container
        .redux(receiveHistoryProvider)
        .dispatch(
          AddHistoryEntryAction(
            entryId: 'new',
            fileName: 'Just now',
            fileType: FileType.text,
            path: null,
            savedToGallery: false,
            isMessage: true,
            fileSize: 8,
            senderAlias: '我的手机',
            timestamp: DateTime.now().toUtc(),
            senderFingerprint: _phoneFp,
            batchId: 'batch',
          ),
        );
    SmArrivals.copied.value = 'batch';
    await _wait(tester, 900);
    expect(tester.getTopLeft(find.byType(WallTile).first).dx, 24);
    expect(tester.widget<WallTile>(find.byType(WallTile).first).item.id, 'new');
    expect(tester.widget<WallTile>(find.byType(WallTile).first).copied, isTrue);
    expect(tester.widget<WallTile>(find.byType(WallTile).last).copied, isFalse);
    await _close(tester);
  });

  testWidgets('A large file on its way takes the first place', (tester) async {
    await _open(tester);
    expect(SmArrivals.inView!(), isTrue);
    var canceled = false;
    SmArrivals.live.value = LiveArrival(
      arrival: const FileArrival(
        name: 'film.mp4',
        type: FileType.video,
        count: 1,
        size: 1000,
        pace: ArrivalPace(part: 0.42, left: Duration(seconds: 38)),
        from: DeviceType.mobile,
      ),
      onCancel: () => canceled = true,
    );
    await _wait(tester, 1200);
    expect(find.text('42%'), findsOneWidget);
    await tester.tap(find.byTooltip('取消'));
    expect(canceled, isTrue);
    SmArrivals.live.value = null;
    await _wait(tester, 600);
    expect(find.text('42%'), findsNothing);
    await _close(tester);
  });

  group('A transfer that does not end well', () {
    final before = (arrivalGivenUp, arrivalClosed, arrivalRetried);
    tearDown(() {
      arrivalGivenUp = before.$1;
      arrivalClosed = before.$2;
      arrivalRetried = before.$3;
    });

    testWidgets('It breaks off, goes on later, and is given up in the end', (tester) async {
      final container = await _open(tester);
      final server = container.notifier(serverProvider) as _Server;
      server.receive(_incoming(SessionStatus.sending));
      ReceiveContinuation.touch('in');
      SmArrivals.begin(container, 'in');
      await _wait(tester, 900);
      expect(SmArrivals.handles('in'), isTrue);

      arrivalGivenUp = Duration.zero;
      await _wait(tester, 900);
      await _waitForText(tester, t.shareme.arrive.kept);
      expect(SmArrivals.handles('in'), isFalse);
      expect(server.gaveUp, isFalse, reason: 'its sender may be back in a moment');

      // There it is
      arrivalGivenUp = before.$1;
      ReceiveContinuation.touch('in');
      SmArrivals.goesOn(container, 'in');
      arrivalClosed = Duration.zero;
      await _wait(tester, 900);
      expect(SmArrivals.handles('in'), isTrue);
      expect(server.gaveUp, isFalse, reason: 'it is being received');

      arrivalGivenUp = Duration.zero;
      await _wait(tester, 900);
      expect(server.gaveUp, isTrue);
      expect(SmArrivals.handles('in'), isFalse);
      await _close(tester);
    });

    testWidgets('Files that failed are said, and the way is free for others after a while', (tester) async {
      final container = await _open(tester);
      final server = container.notifier(serverProvider) as _Server;
      server.receive(_incoming(SessionStatus.finishedWithErrors));
      ReceiveContinuation.touch('in');
      SmArrivals.begin(container, 'in');
      await _wait(tester, 2000);
      expect(find.text(t.shareme.receive.failedTitle(n: 1)), findsNothing, reason: 'the phone tries once more by itself');
      await _wait(tester, 1600);
      await _waitForText(tester, t.shareme.receive.failedTitle(n: 1));
      expect(server.gaveUp, isFalse);

      arrivalRetried = Duration.zero;
      await _wait(tester, 400);
      expect(server.gaveUp, isTrue);
      await _close(tester);
    });
  });

  testWidgets('A right click offers what can be done with it', (tester) async {
    await _open(tester, received: [_text('Room 5')]);
    await tester.tapAt(tester.getCenter(find.byType(WallTile)), buttons: kSecondaryButton);
    await _wait(tester, 600);
    expect(find.text('打开'), findsOneWidget);
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('在文件夹中显示'), findsNothing, reason: 'a text has no file');
    expect(find.text('删除'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Without a device the red button adds one', (tester) async {
    await _open(tester, paired: false, there: false);
    expect(find.text('添加设备'), findsOneWidget);
    expect(find.text('发到手机'), findsNothing);
    expect(find.byIcon(LucideIcons.chevronDown), findsNothing, reason: 'there is nothing to choose from');
    await _close(tester);
  });

  testWidgets('A click on the name shows the others below it, and the one picked gets what is dropped', (tester) async {
    final container = await _open(tester, anotherPc: true);
    expect(find.text('发到手机'), findsOneWidget);
    final name = find.text('我的手机');
    final below = tester.getBottomLeft(name);
    await tester.tap(name);
    await _wait(tester, 400);
    final other = find.text('会议室电脑');
    expect(other, findsOneWidget);
    expect(tester.getTopLeft(other).dy, greaterThan(below.dy));
    expect(tester.getTopLeft(other).dx, lessThan(300), reason: 'not in the middle of the window');

    await tester.tap(other);
    await _wait(tester, 600);
    expect(find.text('发到电脑'), findsOneWidget);
    await _drop(tester, container, [onDisk('a.txt')]);
    expect(_sends(container).started.single.to, _otherPc.fingerprint);
    await _close(tester);
  });
}
