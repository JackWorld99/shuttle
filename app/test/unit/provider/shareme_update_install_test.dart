import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/util/shareme_update/quiet_installs.dart';
import 'package:localsend_app/util/shareme_update/update_download.dart';
import 'package:localsend_app/util/shareme_update/update_installer.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:refena_flutter/refena_flutter.dart';

import '../../mocks.mocks.dart';

// PC: when a downloaded update is installed, and what Shuttle answers once the new version lies ready and it only has to quit. The
// manifest is the signed one from the fixtures, served on this PC.

const _fixtures = 'test/fixtures/shareme_update';

/// Unpacks nothing. Asks whether Shuttle may quit, keeps the answer, and then says the update didn't work, as the app would quit.
class _Installer extends UpdateInstaller {
  final Directory folder;
  final answers = <UpdateQuit>[];
  final quiet = <bool>[];

  /// What happens while the new version is being unpacked
  void Function()? meanwhile;

  _Installer(this.folder);

  @override
  Future<Directory> downloadDirectory() async => folder;

  @override
  Future<UpdateInstallResult> install(
    File file, {
    required bool quiet,
    required Future<UpdateQuit> Function() whenReady,
    void Function(double progress)? onProgress,
  }) async {
    this.quiet.add(quiet);
    onProgress?.call(0.5);
    meanwhile?.call();
    answers.add(await whenReady());
    return answers.last == UpdateQuit.notNow ? UpdateInstallResult.postponed : UpdateInstallResult.failed;
  }
}

class _Update extends SmUpdateNotifier {
  bool busy = false;

  _Update(UpdateInstaller installer, {required super.manifestUrl, required super.trustedKeys}) : super(platform: 'windows-x64', installer: installer);

  @override
  bool get transferActive => busy;
}

class _Persistence extends MockPersistenceService {
  @override
  bool getAutoUpdate() => true;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const window = MethodChannel('window_manager');
  late HttpServer server;
  late Directory folder;
  late _Installer installer;
  late _Update update;
  late RefenaContainer container;
  late bool visible;

  setUp(() async {
    HttpOverrides.global = null; // the test binding's answers every request with an error
    updateAllowHttpForTests = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    PackageInfo.setMockInitialValues(appName: 'Shuttle', packageName: 'shuttle', version: '2026.11.19', buildNumber: '2274', buildSignature: '');
    visible = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(window, (call) async => call.method == 'isVisible' ? visible : null);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.write(File('$_fixtures/envelope_ok.json').readAsStringSync());
      await request.response.close();
    });
    folder = await Directory.systemTemp.createTemp('shuttle_install');
    // Downloaded before: nothing is fetched from GitHub here
    File('${folder.path}/Shuttle-2275.exe').writeAsStringSync('shuttle-test-windows\n');
    installer = _Installer(folder);
    update = _Update(
      installer,
      manifestUrl: 'http://127.0.0.1:${server.port}/shuttle-update.json',
      trustedKeys: [File('$_fixtures/test_public_key.txt').readAsStringSync().trim()],
    );
    container = RefenaContainer(
      overrides: [
        persistenceProvider.overrideWithValue(_Persistence()),
        smUpdateProvider.overrideWithNotifier((ref) => update),
      ],
    );
  });

  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(window, null);
    updateAllowHttpForTests = false;
    debugDefaultTargetPlatformOverride = null;
  });

  SmUpdateState state() => container.read(smUpdateProvider);

  /// Gets the update as far as "downloaded". With the window hidden, that alone installs it.
  Future<void> downloaded() async {
    container.read(smUpdateProvider);
    await update.check();
    await pumpEventQueue();
    for (var i = 0; i < 100 && state().phase == SmUpdatePhase.installing; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('with the window open, it waits for a tap on "Update", and comes back with its window', () async {
    await downloaded();
    expect(state().phase, SmUpdatePhase.ready);
    expect(installer.quiet, isEmpty);

    installer.meanwhile = () {
      expect(state().phase, SmUpdatePhase.installing);
      expect(state().quiet, isFalse);
      expect(state().progress, 0.5);
    };
    expect(await update.update(), SmUpdateProblem.installFailed);
    expect(installer.answers, [UpdateQuit.thenShow]);
    expect(state().phase, SmUpdatePhase.ready, reason: 'can be tried again');
  });

  test('tapped, then the window was closed: the new version opens in the tray', () async {
    await downloaded();
    installer.meanwhile = () => visible = false;
    await update.update();
    expect(installer.answers, [UpdateQuit.thenHide]);
  });

  test('something began to arrive while the update was being prepared: waits for the end of it', () async {
    await downloaded();
    installer.meanwhile = () {
      update.busy = true;
      Future<void>.delayed(const Duration(milliseconds: 1500), () => update.busy = false);
    };
    final watch = Stopwatch()..start();
    await update.update();
    expect(installer.answers, [UpdateQuit.thenShow]);
    expect(watch.elapsedMilliseconds, greaterThan(1400));
  });

  test('Shuttle was closed for an update and is still the old version: says so, once', () async {
    container.read(smUpdateProvider);
    expect(await update.askedUpdateFailed(), isFalse);
    final asked = File('${folder.path}/asked')..writeAsStringSync('2275');
    expect(await update.askedUpdateFailed(), isTrue);
    expect(await update.askedUpdateFailed(), isFalse);
    asked.writeAsStringSync('1'); // `flutter test` gives the code the build in pubspec.yaml, which is older than the mocked 2274
    expect(await update.askedUpdateFailed(), isFalse, reason: 'it worked');
    expect(asked.existsSync(), isFalse);
  });

  test('in the tray it installs by itself, and stays there', () async {
    visible = false;
    installer.meanwhile = () => expect(state().quiet, isTrue);
    await downloaded();
    expect(installer.quiet, [true]);
    expect(installer.answers, [UpdateQuit.thenHide]);
  });

  test('by itself, but the window was opened meanwhile, or something began to arrive: not now', () async {
    visible = false;
    installer.meanwhile = () => visible = true;
    await downloaded();
    expect(installer.answers, [UpdateQuit.notNow]);
    expect(state().phase, SmUpdatePhase.ready);
    expect(QuietInstalls.read(folder), isNull, reason: 'that was no failure');

    visible = false;
    installer.meanwhile = () => update.busy = true;
    await update.maybeInstallQuietly();
    expect(installer.answers, [UpdateQuit.notNow, UpdateQuit.notNow]);
    expect(QuietInstalls.read(folder), isNull);

    update.busy = true;
    await update.maybeInstallQuietly();
    expect(installer.answers, hasLength(2), reason: 'not even begun during a transfer');
  });

  test('by itself and it never works: after two attempts it leaves it at that for today', () async {
    visible = false;
    await downloaded();
    for (var i = 0; i < 3; i++) {
      await update.maybeInstallQuietly(); // every 5 minutes
    }
    expect(installer.answers, [UpdateQuit.thenHide, UpdateQuit.thenHide]);
    expect(QuietInstalls.read(folder)?.count, 2);
    expect(await update.update(), SmUpdateProblem.installFailed, reason: 'a tap on "Update" always tries');
    expect(installer.answers, hasLength(3));
  });
}
