import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/model/state/nearby_devices_state.dart';
import 'package:localsend_app/model/state/network_state.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/send/sending_file.dart';
import 'package:localsend_app/model/state/server/server_state.dart';
import 'package:localsend_app/pages/shareme_photo_home.dart';
import 'package:localsend_app/pages/shareme_photo_wall_page.dart';
import 'package:localsend_app/pages/shareme_receive_progress_page.dart';
import 'package:localsend_app/pages/shareme_send_page.dart';
import 'package:localsend_app/pages/shareme_settings_page.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/pages/tabs/transfer_tab.dart' show chooseTargetAndSend;
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/logging/discovery_logs_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/controller/receive_controller.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/network/server/server_utils.dart';
import 'package:localsend_app/provider/network/shareme_reconnect_wake.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/tv_provider.dart';
import 'package:localsend_app/util/native/cache_helper.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/util/ui/dynamic_colors.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart';
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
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
import 'package:localsend_isolates/rust/api/model.dart' as rust show FileDto, ProtocolType;
import 'package:localsend_isolates/rust/api/server.dart' show RegisterDtoV2;
import 'package:localsend_isolates/util/notification_strings.dart';
import 'package:localsend_isolates/util/transfer_notification.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/addons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The phone's home screen: what the red button does in each situation, and what happens to the picked photos.

const _pcFp = 'A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90';
const _guestFp = 'D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3';

Device _device(String fingerprint, String name, DeviceType type, {String? ip = '192.168.1.20'}) => Device(
  signalingId: null,
  ip: ip,
  version: '2.1',
  port: 53317,
  https: true,
  fingerprint: fingerprint,
  alias: name,
  deviceModel: null,
  deviceType: type,
  download: false,
  channels: const [],
);

final _pc = _device(_pcFp, '书房电脑', DeviceType.desktop);
final _guest = _device(_guestFp, 'Lena 的平板', DeviceType.mobile);

/// One transparent pixel
final _pixel = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class _Photo extends Shot {
  @override
  final String id;

  @override
  final bool ownFolder;

  const _Photo(this.id, {this.ownFolder = true});

  @override
  bool get isVideo => false;

  @override
  Duration get length => Duration.zero;

  @override
  double get ratio => 0.75;

  @override
  String get name => '$id.jpg';

  @override
  DateTime get time => DateTime(2026);

  @override
  ImageProvider picture(Size pixels) => MemoryImage(_pixel);

  @override
  Future<CrossFile> toFile() async => CrossFile(
    name: name,
    fileType: FileType.image,
    size: 1000,
    thumbnail: null,
    asset: null,
    path: '/photos/$name',
    bytes: null,
    lastModified: null,
    lastAccessed: null,
  );
}

class _Gallery implements Gallery {
  GalleryAccess state;

  /// The newest ones
  List<Shot> shots;

  /// Also there, but further back
  Set<Shot> older = {};
  final changed = StreamController<void>.broadcast();

  /// Until this completes, reading takes forever
  Completer<void>? reading;

  _Gallery(this.shots, {this.state = GalleryAccess.all});

  @override
  Future<GalleryAccess> access() async => state;

  @override
  Future<GalleryAccess> ask() async => state = GalleryAccess.all;

  @override
  Future<List<Shot>> newest({required int start, required int count, Album? album}) async {
    await reading?.future;
    return shots.skip(start).take(count).toList();
  }

  @override
  Future<bool> has(Shot shot) async => shots.contains(shot) || older.contains(shot);

  @override
  Future<List<Album>> albums() async => const [];

  @override
  Future<void> chooseMore() async {}

  @override
  Stream<void> get changes => changed.stream;
}

/// Keeps what is sent and lets the test decide when it arrives
class _Sends extends SendNotifier {
  final started = <({String to, List<String> files, bool background})>[];
  final canceled = <String>[];
  var arrival = Completer<void>();
  SessionStatus end = SessionStatus.finished;

  /// The other side never answered
  var unanswered = false;
  final closed = <String>[];
  final _ended = <String, QueueSendResult>{};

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
    started.add((to: target.fingerprint, files: [for (final f in files) f.name], background: background));
    final id = sessionId ?? 'session';
    final session = SendSessionState(
      sessionId: id,
      remoteSessionId: 'remote',
      background: background,
      status: SessionStatus.sending,
      target: target,
      files: {
        for (final (i, f) in files.indexed)
          '$i': SendingFile(
            file: FileDto(
              id: '$i',
              fileName: f.name,
              size: f.size,
              fileType: f.fileType,
              hash: null,
              preview: f.fileType == FileType.text ? 'text' : null,
              metadata: null,
            ),
            token: 'token',
            thumbnail: null,
            asset: null,
            path: f.path,
            bytes: null,
            errorMessage: null,
          ),
      },
      hashedFileCount: files.length,
      startTime: 0,
      endTime: null,
      sendingTasks: null,
      errorMessage: null,
    );
    state = {...state, id: session};
    await arrival.future;
    if (!state.containsKey(id)) return id;
    final status = end == SessionStatus.finished ? FileStatus.finished : FileStatus.skipped;
    final ended = session.copyWith(status: end, unanswered: unanswered);
    _ended[id] = QueueSendResult(state: ended, statuses: {for (final file in session.files.keys) file: status});
    // One that has failed stays, so it can be tried again
    state = unanswered || end == SessionStatus.recipientBusy ? {...state, id: ended} : ({...state}..remove(id));
    return id;
  }

  @override
  QueueSendResult? takeResult(String sessionId) => _ended[sessionId];

  @override
  void closeSession(String sessionId, {bool recordHistory = true}) {
    closed.add('$sessionId${recordHistory ? '' : ' without a record'}');
    state = {...state}..remove(sessionId);
  }

  @override
  void cancelSession(String sessionId) {
    canceled.add(sessionId);
    state = {...state}..remove(sessionId);
  }
}

/// Nobody answers when asked whether a device is there
class _Http extends Fake implements HttpClientCollection {
  @override
  RsHttpClient pinnedTo(String fingerprint, {int? timeoutMs}) => throw StateError('no network');
}

/// Has a device already, so the home screen doesn't start a search by itself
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
      NearbyDevicesState(runningFavoriteScan: false, runningIps: const {}, devices: {_pcFp: _pc}, signalingDevices: const {});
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
  /// What the server reports goes in here
  late final receive = ReceiveController(
    ServerUtils(refFunc: () => ref, getState: () => state!, getStateOrNull: () => state, setState: (change) => state = change(state)),
  );

  @override
  ServerState? init() => const ServerState(alias: '我的手机', port: 53317, https: true, session: null, web: null);
}

/// The devices that are there now
final _there = StateProvider<List<Device>>((ref) => const []);

/// Whom the send tab was told to send to. Nothing comes of it, as when it is turned down.
final _tapped = <Device>[];

SendTabVm _vm(List<Device> nearby, {required bool paired}) => SendTabVm(
  sendMode: SendMode.single,
  selectedFiles: const [],
  localIps: const [],
  nearbyDevices: nearby,
  favoriteDevices: [if (paired) FavoriteDevice.fromValues(fingerprint: _pcFp, ip: '192.168.1.20', port: 53317, alias: '书房电脑')],
  onTapAddress: (_) async {},
  onTapFavorite: (_) async {},
  onTapSendMode: (_, _) async {},
  onTapDevice: (_, device) async => _tapped.add(device),
  onTapDeviceMultiSend: (_, _) async {},
);

class _Phone {
  final RefenaContainer container;
  final _Gallery gallery;

  _Phone(this.container, this.gallery);

  _Sends get sends => container.notifier(sendProvider) as _Sends;
}

Future<_Phone> _open(
  WidgetTester tester, {
  List<Shot> photos = const [_Photo('a'), _Photo('b'), _Photo('c'), _Photo('d'), _Photo('e'), _Photo('f')],
  GalleryAccess access = GalleryAccess.all,
  bool paired = true,
  List<Device>? there,
  List<ReceiveHistoryEntry> received = const [],
  bool receives = false,
  String? clipboard,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 873);
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData' && clipboard != null ? {'text': clipboard} : null,
  );
  SharedPreferences.setMockInitialValues({
    'ls_version': 4,
    'ls_show_token': 'x',
    'ls_alias': '我的手机',
    'shareme_alias_from_device_name_v2': true,
    'ls_security_context': jsonEncode(
      const StoredSecurityContext(privateKey: 'x', publicKey: 'x', certificate: 'x', certificateHash: 'self').toJson(),
    ),
    'ls_color': 'localsend',
    'ls_locale': 'zh-CN',
    'ls_receive_history': [for (final e in received) jsonEncode(e.toJson())],
    if (receives) ...{
      'ls_destination': '/storage/emulated/0/Download',
      'ls_favorites': [jsonEncode(FavoriteDevice.fromValues(fingerprint: _pcFp, ip: '192.168.1.20', port: 53317, alias: '书房电脑').toJson())],
      'shareme_paired_devices': [jsonEncode(const PairedRecord(fingerprint: _pcFp, secret: 'x', pairedAt: 0).toJson())],
    },
  });
  final info = DeviceInfoResult(deviceType: DeviceType.mobile, deviceModel: 'Phone', androidSdkInt: 34);
  final persistence = (await tester.runAsync(() => PersistenceService.initialize(supportsDynamicColors: false)))!;
  final gallery = _Gallery(photos, state: access);
  final container = RefenaContainer(
    overrides: [
      persistenceProvider.overrideWithValue(persistence),
      globalReduxProvider.overrideWithGlobalReducer(reducer: {ClearCacheAction: null}),
      deviceRawInfoProvider.overrideWithValue(info),
      tvProvider.overrideWithValue(false),
      dynamicColorsProvider.overrideWithValue(null),
      galleryProvider.overrideWithValue(gallery),
      httpProvider.overrideWithBuilder((_) => _Http()),
      parentIsolateProvider.overrideWithReducer(
        reducer: {
          // The search of the device sheet finds nothing new
          IsolateDiscoveryStagedScanAction: (state) => (state, const Stream<Device>.empty()),
          IsolateHttpServerPrepareUploadDecisionAction: (state) => state,
          IsolateHttpServerCancelSessionAction: (state) => state,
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
      sendTabVmProvider.overrideWithBuilder((ref) => _vm(ref.watch(_there), paired: paired)),
      _there.overrideWithInitialState((ref) => there ?? [_pc]),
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
          home: const SmAmbient(child: SmPhotoHome()),
        ),
      ),
    ),
  );
  await _wait(tester, 600);
  return _Phone(container, gallery);
}

Future<void> _wait(WidgetTester tester, int milliseconds) async {
  for (var t = 0; t < milliseconds; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// For what reads or writes files, however long the disk takes. For the page hardly any time passes.
Future<void> _waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue);
}

/// What the app keeps next to its settings goes into a folder of its own
Directory _ownFolder() {
  final folder = Directory.systemTemp.createTempSync('shuttle-photo-home');
  PersistenceService.settingsDirectory = folder.path;
  addTearDown(() {
    PersistenceService.settingsDirectory = null;
    folder.deleteSync(recursive: true);
  });
  return folder;
}

/// Where the gallery keeps the picture that the PC sends
const _inGallery = 'content://media/external/images/media/41';

/// The PC sends a picture, which is in the gallery after [takes]
Future<void> _receive(WidgetTester tester, _Phone phone, {required Duration takes}) async {
  final folder = _ownFolder();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => folder.path);
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
  TransferNotification.init(
    NotificationStrings(
      titleReceiving: 'Receiving',
      titleSending: 'Sending',
      remainingTimeMinutes: ({required m, required ss}) => '$m:$ss',
      remainingTimeLong: ({required h, required m}) => '$h:$m',
    ),
  );

  final server = (phone.container.notifier(serverProvider) as _Server).receive;
  final file = rust.FileDto(id: 'f', fileName: 'chart.png', size: BigInt.from(1000), fileType: 'image/png');
  unawaited(
    server.onPrepareUpload(
      HttpServerPrepareUploadEvent(
        sessionId: 'in',
        ip: '192.168.1.20',
        info: const RegisterDtoV2(
          alias: '书房电脑',
          version: '2.1',
          fingerprint: _pcFp,
          port: 53317,
          protocol: rust.ProtocolType.https,
          download: false,
        ),
        certFingerprint: _pcFp,
        files: {'f': file},
      ),
    ),
  );
  // Accepted without asking
  await _waitFor(tester, () => phone.container.read(serverProvider)!.session?.status == SessionStatus.sending);
  server.onFileUpload(HttpServerFileUploadEvent(sessionId: 'in', fileId: 'f', file: file));
  await _wait(tester, takes.inMilliseconds);
  unawaited(
    server.onFileUploadResult(
      HttpServerFileUploadResultEvent(sessionId: 'in', fileId: 'f', path: null, savedToGallery: true, galleryUri: _inGallery, error: null),
    ),
  );
}

/// Leaves the page and lets what it started run out
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await _wait(tester, 3000);
}

/// The small picture of a photo: in the strip, or on the wall
Finder _small(String id) => find.byWidgetPredicate((w) => w is SmallShot && w.shot.id == id);

final _stage = find.byType(PhotoStage);

/// What lies on the stage, the one in front last
List<Object> _onStage(WidgetTester tester) => [for (final item in tester.widget<PhotoStage>(_stage).items) item.id];

/// A new photo comes into the gallery
Future<void> _take(WidgetTester tester, _Phone phone, String id) async {
  phone.gallery.shots = [_Photo(id), ...phone.gallery.shots];
  phone.gallery.changed.add(null);
  await _wait(tester, 900);
}

void main() {
  setUpAll(() async => LocaleSettings.setLocale(AppLocale.zhCn));

  testWidgets('One tap sends the newest photo, and "Delivered" takes the place of the name', (tester) async {
    final phone = await _open(tester);
    expect(find.text('书房电脑'), findsOneWidget);

    await tester.tap(find.text('发送'));
    await _wait(tester, 300);
    expect(phone.sends.started.single, (to: _pcFp, files: phone.sends.started.single.files, background: true));
    expect(phone.sends.started.single.files, ['a.jpg']);
    expect(find.text('已送达'), findsNothing, reason: 'it has not arrived yet');

    phone.sends.arrival.complete();
    await _wait(tester, 900);
    expect(find.text('已送达'), findsOneWidget);
    expect(find.text('取消'), findsNothing, reason: 'a short send shows no progress');

    await _wait(tester, 2300);
    expect(find.text('已送达'), findsNothing);
    expect(find.text('书房电脑'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Several photos go together, in the order they were picked; afterwards only the last one is left', (tester) async {
    final phone = await _open(tester);
    await tester.tap(_small('a'));
    await tester.tap(_small('c'));
    await tester.tap(_small('b'));
    await _wait(tester, 500);

    phone.sends.arrival.complete();
    await tester.tap(find.text('发送 3 张'));
    await _wait(tester, 2500);
    expect(phone.sends.started.single.files, ['a.jpg', 'c.jpg', 'b.jpg']);

    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.last.files, ['b.jpg']);

    // The next tap on another one replaces it
    await tester.tap(_small('d'));
    await _wait(tester, 500);
    expect(find.text('发送'), findsOneWidget);
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.last.files, ['d.jpg']);
    await _close(tester);
  });

  testWidgets('A long send can be stopped, and the photos stay picked', (tester) async {
    final phone = await _open(tester);
    await tester.tap(_small('a'));
    await tester.tap(_small('b'));
    await _wait(tester, 500);
    await tester.tap(find.text('发送 2 张'));
    for (var i = 0; i < 40 && find.text('取消').evaluate().isEmpty; i++) {
      await _wait(tester, 50);
    }
    expect(find.text('取消'), findsOneWidget);

    // Meant for "Send", which was there a moment ago
    await tester.tap(find.text('取消'));
    await _wait(tester, 100);
    expect(phone.sends.canceled, isEmpty);

    await _wait(tester, 500);
    await tester.tap(find.text('取消'));
    await _wait(tester, 600);
    expect(phone.sends.canceled, hasLength(1));
    expect(find.text('发送 2 张'), findsOneWidget);

    phone.sends.arrival.complete();
    await _wait(tester, 600);
    expect(find.text('已送达'), findsNothing);
    await _close(tester);
  });

  testWidgets('What the other side turns down stays picked, and it says so', (tester) async {
    final phone = await _open(tester);
    phone.sends.end = SessionStatus.declined;
    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 1200);
    expect(find.text(t.shareme.send.declined(name: '书房电脑')), findsOneWidget);
    expect(find.text('已送达'), findsNothing);
    expect(find.text('发送'), findsOneWidget);
    await _wait(tester, 5000);
    await _close(tester);
  });

  testWidgets('While my device is away, the button says that it will be sent later and puts it into the queue', (tester) async {
    _ownFolder();
    final phone = await _open(tester, there: const []);
    expect(find.text('发送'), findsOneWidget, reason: 'it may still show up');

    await _wait(tester, 4000);
    await tester.tap(find.text('上线后发'));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 300);
    expect(phone.sends.started, isEmpty);
    final queued = phone.container.read(sendQueueProvider).single;
    expect(queued.targetFingerprint, _pcFp);
    expect(queued.files.single.fileName, 'a.jpg');
    expect(find.text(t.shareme.queue.added), findsOneWidget);
    expect(find.text(t.shareme.queue.whenBack(name: '书房电脑')), findsOneWidget);
    expect(find.text(t.shareme.home.queued(n: 1)), findsOneWidget, reason: 'the header keeps saying what is waiting');

    // Taken back
    await tester.tap(find.text(t.shareme.queue.undo));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isEmpty);
    await _wait(tester, 900);
    expect(find.text(t.shareme.queue.added), findsNothing);

    // It is back
    phone.container.notifier(_there).setState((_) => [_pc]);
    await _wait(tester, 600);
    expect(find.text('发送'), findsOneWidget);
    await _wait(tester, 5000);
    await _close(tester);
  });

  // The list can be half a minute behind: the PC was just switched off
  testWidgets('When my device turns out not to be there, the photos wait for it, without leaving the page', (tester) async {
    _ownFolder();
    final phone = await _open(tester);
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await _wait(tester, 400);
    phone.sends
      ..end = SessionStatus.finishedWithErrors
      ..unanswered = true
      ..arrival.complete();
    await tester.tap(find.text('发送 2 张'));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 900);

    expect(find.byType(SmSendPage), findsNothing);
    expect([for (final f in phone.container.read(sendQueueProvider).single.files) f.fileName], ['b.jpg', 'c.jpg']);
    expect(phone.sends.closed.single, endsWith(' without a record'), reason: 'for the history, it has not been sent yet');
    expect(find.text(t.shareme.queue.whenBack(name: '书房电脑')), findsOneWidget);
    expect(find.text('发送'), findsOneWidget, reason: 'they are taken care of');
    await _wait(tester, 7000);
    expect(find.text(t.shareme.queue.whenBack(name: '书房电脑')), findsNothing);
    await _close(tester);
  });

  testWidgets('While someone else sends to my device, the photo waits until it is free', (tester) async {
    _ownFolder();
    final phone = await _open(tester);
    phone.sends
      ..end = SessionStatus.recipientBusy
      ..arrival.complete();
    await tester.tap(find.text('发送'));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 900);
    expect(find.byType(SmSendPage), findsNothing);
    expect(find.text(t.shareme.queue.whenFree(name: '书房电脑')), findsOneWidget);
    await _wait(tester, 7000);
    await _close(tester);
  });

  testWidgets('A send that starts before the device is found waits for it', (tester) async {
    final phone = await _open(tester, there: const []);
    await tester.tap(find.text('发送'));
    await _wait(tester, 1000);
    expect(phone.sends.started, isEmpty);

    phone.sends.arrival.complete();
    phone.container.notifier(_there).setState((_) => [_pc]);
    await _wait(tester, 2000);
    expect(phone.sends.started.single.files, ['a.jpg']);
    expect(find.text('已送达'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Without a device of my own, the button is for pairing', (tester) async {
    await _open(tester, paired: false, there: const []);
    expect(find.text('扫码配对'), findsOneWidget);
    expect(find.text('添加设备'), findsOneWidget);
    expect(find.byType(PhotoStrip), findsNothing);
    await _close(tester);
  });

  testWidgets("Someone else's device is never the target by itself; once picked, it has to accept", (tester) async {
    final phone = await _open(tester, paired: false, there: [_guest]);
    expect(find.text('扫码配对'), findsOneWidget);
    expect(find.text('Lena 的平板'), findsNothing);

    await tester.tap(find.text('添加设备'));
    await _wait(tester, 2500);
    await tester.tap(find.text('Lena 的平板'));
    await _wait(tester, 900);
    expect(find.text('Lena 的平板'), findsOneWidget);
    await tester.drag(_stage, const Offset(0, -200));
    await _wait(tester, 600);
    expect(phone.sends.started, isEmpty, reason: 'only the button sends to someone else');
    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 600);
    expect(phone.sends.started.single.to, _guestFp);
    expect(phone.sends.started.single.background, false);
    await _close(tester);
  });

  testWidgets('Without access to the photos, the button asks for it; then the newest one is ready to go', (tester) async {
    final phone = await _open(tester, access: GalleryAccess.none);
    expect(find.byType(PhotoStrip), findsNothing);
    await tester.tap(find.text('允许访问照片'));
    await _wait(tester, 800);
    expect(find.byType(PhotoStrip), findsOneWidget);

    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 1500);
    expect(phone.sends.started.single.files, ['a.jpg']);
    await _close(tester);
  });

  testWidgets('A picture that Shuttle received is not the newest photo', (tester) async {
    ReceiveHistoryEntry received(String fileName, {String? galleryUri}) => ReceiveHistoryEntry(
      id: fileName,
      fileName: fileName,
      fileType: FileType.image,
      path: null,
      savedToGallery: true,
      isMessage: false,
      fileSize: 1000,
      senderAlias: '书房电脑',
      timestamp: DateTime.utc(2026),
      galleryUri: galleryUri,
    );
    final phone = await _open(
      tester,
      photos: const [
        _Photo('41', ownFolder: false),
        _Photo('from-pc', ownFolder: false),
        _Photo('a'),
        _Photo('chart', ownFolder: false),
        _Photo('b'),
      ],
      received: [
        // The gallery had a chart.jpg already, so the one from the PC has another name there
        received('chart.jpg', galleryUri: _inGallery),
        // From before its place in the gallery was noted
        received('from-pc.jpg'),
      ],
    );
    expect(_small('41'), findsNothing);
    expect(_small('from-pc'), findsNothing);
    expect(_small('chart'), findsOneWidget, reason: 'it only has the same name');
    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 1500);
    expect(phone.sends.started.single.files, ['a.jpg']);
    await _close(tester);
  });

  testWidgets('A photo taken meanwhile takes the place of the newest one, but not of a picked one', (tester) async {
    final phone = await _open(tester);
    phone.sends.arrival.complete();
    Future<void> take(String id) async {
      phone.gallery.shots = [_Photo(id), ...phone.gallery.shots];
      phone.gallery.changed.add(null);
      await _wait(tester, 900);
    }

    await take('new');
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.last.files, ['new.jpg']);

    await tester.tap(_small('b'));
    await _wait(tester, 400);
    await take('newer');
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.last.files, ['b.jpg']);
    await _close(tester);
  });

  testWidgets('A text goes out on its own and leaves the picked photos alone', (tester) async {
    final phone = await _open(tester);
    await tester.tap(_small('a'));
    await tester.tap(_small('b'));
    await _wait(tester, 400);

    await tester.tap(find.text('文字'));
    await _wait(tester, 800);
    await tester.enterText(find.byType(TextField), 'https://example.org');
    await _wait(tester, 300);
    phone.sends.arrival.complete();
    // The one of the sheet: the button below it says "发送 2 张"
    await tester.tap(find.text('发送'));
    await _wait(tester, 1500);
    expect(phone.sends.started, hasLength(1));
    expect(phone.sends.started.single.files.single, endsWith('.txt'));
    expect(find.text('已送达'), findsOneWidget);
    await _wait(tester, 2500);
    expect(find.text('发送 2 张'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Swiping the large photo leads to the next one', (tester) async {
    final phone = await _open(tester);
    await tester.drag(_stage, const Offset(250, 0));
    await _wait(tester, 600);
    expect(_onStage(tester), ['a'], reason: 'there is nothing newer');
    await tester.drag(_stage, const Offset(-60, 0));
    await _wait(tester, 600);
    expect(_onStage(tester), ['a'], reason: 'it was let go too early');

    await tester.drag(_stage, const Offset(-250, 0));
    await _wait(tester, 600);
    expect(_onStage(tester), ['b']);
    await tester.fling(_stage, const Offset(-70, 0), 1500);
    await _wait(tester, 600);
    expect(_onStage(tester), ['c']);
    await tester.fling(_stage, const Offset(70, 0), 1500);
    await _wait(tester, 600);
    expect(_onStage(tester), ['b']);

    await _take(tester, phone, 'new');
    expect(_onStage(tester), ['b'], reason: 'it was looked for');
    await tester.tap(_small('c'));
    await _wait(tester, 600);
    expect(_onStage(tester), ['c'], reason: 'nothing was picked yet that it could be added to');

    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.single.files, ['c.jpg']);
    await _close(tester);
  });

  testWidgets('The name makes way for a photo that is pushed up, and comes back with it', (tester) async {
    await _open(tester);
    double seen() => tester.widget<Opacity>(find.ancestor(of: find.text('书房电脑'), matching: find.byType(Opacity)).first).opacity;
    expect(seen(), 1);
    final finger = await tester.startGesture(tester.getCenter(_stage));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -110));
    await _wait(tester, 50);
    expect(seen(), 0);
    await finger.moveBy(const Offset(0, 120));
    await _wait(tester, 200);
    await finger.up();
    await _wait(tester, 600);
    expect(seen(), 1);
    await _close(tester);
  });

  testWidgets('Fast swipes, one after the other, count one by one', (tester) async {
    await _open(tester);
    for (var i = 0; i < 3; i++) {
      await tester.fling(_stage, const Offset(-70, 0), 2000);
      await _wait(tester, 100);
    }
    await _wait(tester, 600);
    expect(_onStage(tester), ['d']);
    await _close(tester);
  });

  testWidgets('Swiped back to the newest photo, a newer one takes its place', (tester) async {
    final phone = await _open(tester);
    await tester.fling(_stage, const Offset(-70, 0), 1500);
    await _wait(tester, 600);
    await tester.fling(_stage, const Offset(70, 0), 1500);
    await _wait(tester, 600);
    expect(_onStage(tester), ['a']);
    await _take(tester, phone, 'new');
    expect(_onStage(tester), ['new']);
    await _close(tester);
  });

  testWidgets('Pushing the photo up sends it, a little is not enough', (tester) async {
    final phone = await _open(tester);
    await tester.drag(_stage, const Offset(0, -70));
    await _wait(tester, 600);
    await tester.drag(_stage, const Offset(0, 200));
    await _wait(tester, 600);
    expect(phone.sends.started, isEmpty);

    await tester.drag(_stage, const Offset(0, -160));
    await _wait(tester, 300);
    expect(phone.sends.started.single.files, ['a.jpg']);
    phone.sends.arrival.complete();
    var seen = 0.0;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 15));
      final delivered = find.text('已送达');
      if (delivered.evaluate().isEmpty) continue;
      final now = tester.widget<Opacity>(find.ancestor(of: delivered, matching: find.byType(Opacity)).first).opacity;
      expect(now, greaterThanOrEqualTo(seen), reason: 'it comes once and stays');
      seen = now;
    }
    expect(seen, 1);
    expect(_onStage(tester), ['a']);
    await _wait(tester, 2500);
    await _close(tester);
  });

  testWidgets('A short flick upwards sends nothing, a longer one does', (tester) async {
    final phone = await _open(tester);
    await tester.fling(_stage, const Offset(0, -60), 2500);
    await _wait(tester, 600);
    expect(phone.sends.started, isEmpty);
    await tester.fling(_stage, const Offset(0, -90), 2500);
    await _wait(tester, 300);
    expect(phone.sends.started.single.files, ['a.jpg']);
    phone.sends.arrival.complete();
    await _wait(tester, 4000);
    await _close(tester);
  });

  testWidgets('Two fingers, as for zooming, neither send the photo nor swipe it away', (tester) async {
    final phone = await _open(tester);
    final middle = tester.getCenter(_stage);
    final one = await tester.startGesture(middle + const Offset(-20, -30), pointer: 11);
    final two = await tester.startGesture(middle + const Offset(20, 30), pointer: 12);
    for (var i = 0; i < 10; i++) {
      await one.moveBy(const Offset(-8, -16));
      await two.moveBy(const Offset(10, 14));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await one.up();
    await two.moveBy(const Offset(120, -160));
    await two.up();
    await _wait(tester, 600);

    // The second finger comes while the first one pushes already
    final first = await tester.startGesture(middle, pointer: 13);
    await first.moveBy(const Offset(0, -30));
    await first.moveBy(const Offset(0, -110));
    await tester.pump(const Duration(milliseconds: 16));
    final second = await tester.startGesture(middle + const Offset(40, 60), pointer: 14);
    await second.moveBy(const Offset(0, 60));
    await first.up();
    await second.up();
    await _wait(tester, 600);
    expect(phone.sends.started, isEmpty);
    expect(_onStage(tester), ['a']);
    expect(tester.widget<PhotoStage>(_stage).push!.value, 0);

    // One finger works again
    await tester.drag(_stage, const Offset(-250, 0));
    await _wait(tester, 600);
    expect(_onStage(tester), ['b']);
    await _close(tester);
  });

  testWidgets('A tap lets the large photo hop a little: the name stays, and nothing is sent', (tester) async {
    final phone = await _open(tester);
    final push = tester.widget<PhotoStage>(_stage).push!;
    double name() => tester.widget<Opacity>(find.ancestor(of: find.text('书房电脑'), matching: find.byType(Opacity)).first).opacity;
    await tester.tap(_stage);
    final way = <double>[];
    for (var i = 0; i < 40; i++) {
      await _wait(tester, 16);
      way.add(push.value);
      expect(name(), 1);
    }
    expect(way.reduce((a, b) => a > b ? a : b), inExclusiveRange(0.1, 0.25));
    expect(push.value, 0);
    expect(phone.sends.started, isEmpty);
    expect(_onStage(tester), ['a']);
    await _close(tester);
  });

  testWidgets('A pushed photo that takes longer comes back down and shows how far it is', (tester) async {
    final phone = await _open(tester);
    await tester.drag(_stage, const Offset(0, -160));
    await _waitFor(tester, () => find.text('取消').evaluate().isNotEmpty);
    await _wait(tester, 700);
    expect(tester.widget<PhotoStage>(_stage).push!.value, 0);
    // It can't be pushed or swiped now
    await tester.drag(_stage, const Offset(0, -160));
    await tester.drag(_stage, const Offset(-250, 0));
    await _wait(tester, 600);
    expect(phone.sends.started, hasLength(1));
    expect(_onStage(tester), ['a']);
    phone.sends.arrival.complete();
    await _wait(tester, 4000);
    await _close(tester);
  });

  testWidgets('A pile can be leafed through', (tester) async {
    final phone = await _open(tester);
    for (final id in ['a', 'b', 'c']) {
      await tester.tap(_small(id));
      await _wait(tester, 500);
    }
    expect(_onStage(tester), ['a', 'b', 'c']);
    await tester.fling(_stage, const Offset(-90, 0), 1500);
    await _wait(tester, 900);
    expect(_onStage(tester), ['c', 'a', 'b']);
    await tester.drag(_stage, const Offset(200, 0));
    await _wait(tester, 900);
    expect(_onStage(tester), ['b', 'c', 'a']);

    // The one in front is taken out
    await tester.tap(_small('a'));
    await _wait(tester, 600);
    expect(_onStage(tester), ['b', 'c']);
    phone.sends.arrival.complete();
    await tester.drag(_stage, const Offset(0, -160));
    await _wait(tester, 2500);
    expect(phone.sends.started.single.files, ['b.jpg', 'c.jpg']);
    expect(_onStage(tester), ['c']);
    await _close(tester);
  });

  testWidgets('While my device is away, a pushed photo goes into the queue and lies down again', (tester) async {
    _ownFolder();
    final phone = await _open(tester, there: const []);
    await _wait(tester, 4000);
    await tester.drag(_stage, const Offset(0, -160));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 900);
    expect(phone.sends.started, isEmpty);
    expect(tester.widget<PhotoStage>(_stage).push!.value, 0);
    await _wait(tester, 7000);
    await _close(tester);
  });

  testWidgets('The small photos can be pushed along, and follow the large one', (tester) async {
    await _open(tester, photos: [for (var i = 10; i < 40; i++) _Photo('$i')]);
    expect(_small('17'), findsNothing);
    for (var i = 0; i < 7; i++) {
      await tester.fling(_stage, const Offset(-70, 0), 1500);
      await _wait(tester, 500);
    }
    expect(_onStage(tester), ['17']);
    expect(tester.getRect(_small('17')).right, lessThan(tester.getRect(find.text('全部')).left));

    await tester.drag(_small('16'), const Offset(-300, 0));
    await _wait(tester, 1500);
    expect(_small('16'), findsNothing);
    expect(_onStage(tester), ['17'], reason: 'only looking');
    await tester.tap(_small('20'));
    await _wait(tester, 600);
    expect(_onStage(tester), ['20']);
    await _close(tester);
  });

  testWidgets('Photos picked among all of them are sent from the home screen', (tester) async {
    final phone = await _open(tester);
    expect(_small('f'), findsNothing, reason: 'the strip only shows the newest ones');
    await tester.tap(find.text('全部'));
    await _wait(tester, 900);
    await tester.tap(_small('f'));
    await tester.tap(_small('d'));
    await _wait(tester, 400);

    phone.sends.arrival.complete();
    await tester.tap(find.text('发送 2 张'));
    await _wait(tester, 1400);
    expect(phone.sends.started.single.files, ['f.jpg', 'd.jpg']);
    expect(find.byType(PhotoStrip), findsOneWidget);
    await _wait(tester, 2500);
    await _close(tester);
  });

  testWidgets('The page with all photos comes up full: with those the home screen knows, before the gallery has answered', (tester) async {
    final phone = await _open(tester);
    phone.gallery.reading = Completer();
    await tester.tap(find.text('全部'));
    await _wait(tester, 100);
    expect(_small('f'), findsOneWidget);
    await _wait(tester, 800);
    expect(_small('z'), findsNothing);

    phone.gallery
      ..shots = [...phone.gallery.shots, const _Photo('z')]
      ..reading!.complete();
    await _wait(tester, 100);
    expect(_small('f'), findsOneWidget);
    expect(_small('z'), findsOneWidget, reason: 'the others join in');
    await _close(tester);
  });

  testWidgets('An older photo stays picked when the gallery changes, a deleted one does not', (tester) async {
    final phone = await _open(tester);
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await _wait(tester, 400);

    // So many new ones that these two are no longer among the newest
    phone.gallery
      ..older = {const _Photo('b'), const _Photo('c')}
      ..shots = [for (var i = 0; i < 5; i++) _Photo('new$i')]
      ..changed.add(null);
    await _wait(tester, 900);
    expect(find.text('发送 2 张'), findsOneWidget);

    phone.gallery
      ..older = {const _Photo('c')}
      ..changed.add(null);
    await _wait(tester, 900);
    phone.sends.arrival.complete();
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect(phone.sends.started.single.files, ['c.jpg']);
    await _close(tester);
  });

  testWidgets('Pulling down the notifications leaves the picked photos alone; the next visit begins with the newest', (tester) async {
    final (kept, keptWithNewer) = (photoPickKept, photoPickKeptWithNewer);
    photoPickKept = photoPickKeptWithNewer = Duration.zero;
    addTearDown(() {
      photoPickKept = kept;
      photoPickKeptWithNewer = keptWithNewer;
    });
    await _open(tester);
    Future<void> go(List<AppLifecycleState> states) async {
      states.forEach(tester.binding.handleAppLifecycleStateChanged);
      await _wait(tester, 700);
    }

    Future<void> visit() async {
      await go(const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      await go(const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    }

    await visit();
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await _wait(tester, 400);
    expect(find.text('发送 2 张'), findsOneWidget);
    await go(const [AppLifecycleState.inactive]);
    await go(const [AppLifecycleState.resumed]);
    expect(find.text('发送 2 张'), findsOneWidget);

    await visit();
    expect(find.text('发送'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('A photo taken during a send is ready to go once that has arrived', (tester) async {
    final phone = await _open(tester);
    await tester.tap(find.text('发送'));
    await _wait(tester, 200);
    phone.gallery
      ..shots = [const _Photo('new'), ...phone.gallery.shots]
      ..changed.add(null);
    await _wait(tester, 1500);
    phone.sends.arrival.complete();
    await _wait(tester, 3000);
    await tester.tap(find.text('发送'));
    await _wait(tester, 2500);
    expect([for (final s in phone.sends.started) s.files.single], ['a.jpg', 'new.jpg']);
    await _close(tester);
  });

  testWidgets('A text written while something is on its way goes out after it', (tester) async {
    _ownFolder();
    final phone = await _open(tester);
    await tester.tap(find.text('发送'));
    await _wait(tester, 100);
    await tester.tap(find.text('文字'));
    await _wait(tester, 900);
    await tester.enterText(find.byType(TextField), 'Room 5');
    await _wait(tester, 300);
    await tester.tap(find.text('发送'));
    await _waitFor(tester, () => phone.container.read(sendQueueProvider).isNotEmpty);
    await _wait(tester, 600);
    expect(phone.sends.started.single.files, ['a.jpg']);
    expect(phone.container.read(sendQueueProvider).single.files.single.preview, 'Room 5');
    expect(find.text('取消'), findsOneWidget, reason: 'the photo is still on its way');
    phone.sends.arrival.complete();
    await _wait(tester, 6000);
    await _close(tester);
  });

  testWidgets("Photos that someone else's device turns down stay picked", (tester) async {
    final phone = await _open(tester, paired: false, there: [_guest]);
    await tester.tap(find.text('添加设备'));
    await _wait(tester, 2500);
    await tester.tap(find.text('Lena 的平板'));
    await _wait(tester, 900);
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await _wait(tester, 500);

    phone.sends
      ..end = SessionStatus.declined
      ..arrival.complete();
    await tester.tap(find.text('发送 2 张'));
    await _wait(tester, 1500);
    expect(find.text('发送 2 张'), findsOneWidget);

    phone.sends.end = SessionStatus.finished;
    await tester.tap(find.text('发送 2 张'));
    await _wait(tester, 1500);
    expect(phone.sends.started, hasLength(2));
    expect(find.text('发送'), findsOneWidget);
    await _close(tester);
  });

  CrossFile file(String name) => CrossFile(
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

  Future<void> select(_Phone phone, String name) =>
      phone.container.redux(selectedSendingFilesProvider).dispatchAsync(AddFilesAction(files: [file(name)], converter: (CrossFile f) async => f));

  testWidgets('What is picked goes out on its own and leaves nothing behind', (tester) async {
    final phone = await _open(tester, clipboard: 'Room 5');
    await select(phone, 'left-over.pdf');
    await tester.longPress(find.text('文件'));
    await _wait(tester, 900);
    phone.sends.arrival.complete();
    await tester.tap(find.text(FilePickerOption.clipboard.label));
    await _wait(tester, 2000);
    expect(phone.sends.started.single.files.single, endsWith('.txt'));
    expect(phone.container.read(selectedSendingFilesProvider), isEmpty);
    await _wait(tester, 2500);
    await _close(tester);
  });

  testWidgets('What another app shares goes to the device that is picked, and nothing of it waits for the next time', (tester) async {
    final phone = await _open(tester);
    Future<void> share(String name) async {
      await select(phone, name);
      unawaited(chooseTargetAndSend(tester.element(find.byType(SmPhotoHome)), confirm: true));
      await _wait(tester, 900);
      expect(find.text('书房电脑'), findsNWidgets(2), reason: 'in the header, and in the sheet');
    }

    await share('a.pdf');
    await tester.tapAt(const Offset(200, 10)); // next to the sheet
    await _wait(tester, 900);
    expect(phone.container.read(selectedSendingFilesProvider), isEmpty);

    await share('b.pdf');
    _tapped.clear();
    await tester.tap(find.byType(SendToButton));
    await _wait(tester, 900);
    expect(_tapped.single.fingerprint, _pcFp);
    expect(phone.container.read(selectedSendingFilesProvider), isEmpty);
    await _close(tester);
  });

  testWidgets('A picture from the PC that is there in a moment leaves the screen as it is, and it says so', (tester) async {
    final phone = await _open(tester, receives: true);
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await _wait(tester, 400);
    await _receive(tester, phone, takes: const Duration(milliseconds: 200));
    for (var i = 0; i < 20; i++) {
      await _wait(tester, 50);
      expect(find.byType(SmReceiveProgressPage), findsNothing);
    }
    expect(phone.container.read(serverProvider)!.session, isNull);
    expect(find.text(t.shareme.history.photoCount(n: 1)), findsOneWidget);
    expect(find.text(t.shareme.home.fromName(name: '书房电脑')), findsOneWidget);
    expect(find.text(t.shareme.receive.viewInGallery), findsOneWidget);
    expect(find.text('发送 2 张'), findsOneWidget);

    // Meanwhile everything stays within reach
    await tester.tap(_small('d'));
    await _wait(tester, 400);
    expect(find.text('发送 3 张'), findsOneWidget);
    await tester.tap(find.text('全部'));
    await _wait(tester, 900);
    expect(find.byType(SmPhotoWallPage), findsOneWidget);
    await _wait(tester, 8000);
    expect(find.text(t.shareme.receive.viewInGallery), findsNothing, reason: 'it goes away by itself');
    await _close(tester);
  });

  testWidgets('The notice opens the very picture that came', (tester) async {
    const channel = MethodChannel('org.localsend.localsend_app/localsend');
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openGallery') opened.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final phone = await _open(tester, receives: true);
    await _receive(tester, phone, takes: const Duration(milliseconds: 200));
    await _wait(tester, 900);
    await tester.tap(find.text(t.shareme.receive.viewInGallery));
    await _wait(tester, 400);
    expect(opened, [
      {'uri': _inGallery},
    ]);
    expect(phone.container.read(receiveHistoryProvider).single.galleryUri, _inGallery);
    expect(find.text(t.shareme.receive.viewInGallery), findsNothing);
    await _close(tester);
  });

  testWidgets('A longer one shows how far it is, and leads back to where one was', (tester) async {
    final phone = await _open(tester, receives: true);
    await tester.tap(_small('b'));
    await tester.tap(_small('c'));
    await tester.tap(find.byIcon(LucideIcons.settings));
    await _wait(tester, 900);
    expect(find.byType(SmSettingsPage), findsOneWidget);

    await _receive(tester, phone, takes: const Duration(milliseconds: 2500));
    expect(find.byType(SmReceiveProgressPage), findsOneWidget);
    await _wait(tester, 1500);
    expect(find.byType(SmReceiveProgressPage), findsNothing);
    expect(find.byType(SmSettingsPage), findsOneWidget);
    expect(find.text(t.shareme.receive.viewInGallery), findsWidgets);

    Navigator.of(tester.element(find.byType(SmSettingsPage))).pop();
    await _wait(tester, 900);
    expect(find.text('发送 2 张'), findsOneWidget);
    await _wait(tester, 9000);
    await _close(tester);
  });
}
