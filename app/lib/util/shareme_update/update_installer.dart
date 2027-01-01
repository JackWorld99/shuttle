// Shuttle auto-update: how each platform hands the verified new version to the system for installation.
//
// - Windows: run the same Inno Setup installer (support/scripts/shuttle_windows-inno.iss) in "update mode", without dialogs. It
//   first unpacks the new version next to the one that is running, which takes 10 to 20 seconds. Shuttle stays open meanwhile and
//   only quits once everything lies ready (see [superviseStagedInstall]); the installer then swaps the files in a moment and
//   reopens it. Used by both installed and portable builds; portable adds /PORTABLE=1 (no uninstall entry or Start menu entry).
//   Builds up to 2335 quit before the installer replaced file after file. Shuttle was gone for 20 seconds with nothing on the
//   screen, and being opened again in the middle of it left half of the new version and half of the old one (2027-01-01).
// - Android: hand over to the system installer (via open_file, just like opening a received APK); the system asks once whether to
//   update the app.
// - macOS: not supported yet. To add it: return the manifest's platform name from [currentUpdatePlatform] (e.g. 'macos-universal')
//   and an [UpdateInstaller] from [updateInstallerForCurrentPlatform] (e.g. using Sparkle, or opening the downloaded dmg).
import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:localsend_app/util/shared_preferences/shared_preferences_portable.dart';
import 'package:logging/logging.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:win32_registry/win32_registry.dart';

final _logger = Logger('Update');

/// This device's platform name in the manifest's files; null on platforms without auto-update.
String? currentUpdatePlatform() {
  if (kIsWeb) return null;
  final abi = Abi.current();
  if (abi == Abi.windowsX64) return 'windows-x64';
  if (abi == Abi.androidArm64) return 'android-arm64';
  return null;
}

enum UpdateInstallResult {
  /// The system installer is open (Android) and the user confirms in the system UI. Shuttle keeps running.
  handedOver,

  /// The new version lies ready and the installer waits for Shuttle to quit, which it must do now (Windows).
  quitNow,

  /// The new version was ready, but this wasn't a good moment to quit ([UpdateQuit.notNow]). Nothing has changed.
  postponed,

  /// The installation could not be started.
  failed,
}

/// Windows: the answer to "the new version lies ready, may Shuttle quit now?"
enum UpdateQuit {
  /// Yes, and it reopens with its window
  thenShow,

  /// Yes, and it reopens in the tray
  thenHide,

  /// No, not now
  notNow,
}

abstract class UpdateInstaller {
  /// Where downloaded updates are stored.
  Future<Directory> downloadDirectory();

  /// Windows: [whenReady] is asked when all that is left is for Shuttle to quit. [onProgress]: how far the installer is, 0–1.
  /// [quiet]: nobody asked for the update just now.
  Future<UpdateInstallResult> install(
    File file, {
    required bool quiet,
    required Future<UpdateQuit> Function() whenReady,
    void Function(double progress)? onProgress,
  });

  /// Deletes what an update that was cut off left behind in the program's folder.
  Future<void> removeLeftovers() async {}
}

UpdateInstaller? updateInstallerForCurrentPlatform() {
  switch (currentUpdatePlatform()) {
    case 'windows-x64':
      return WindowsUpdateInstaller();
    case 'android-arm64':
      return AndroidUpdateInstaller();
    default:
      return null;
  }
}

/// Download file name: `Shuttle-<build>.<extension>`, with the extension taken from the download URL.
String updateFileName(int build, String url) {
  final ext = p.extension(Uri.parse(url).path).toLowerCase();
  return 'Shuttle-$build${ext.isEmpty ? '' : ext}';
}

/// Uninstall key for the AppId hard-coded in the Inno Setup installer (support/scripts/shuttle_windows-inno.iss). Shuttle is
/// installed for the current user only, so the uninstall entry is under HKCU.
const shuttleInnoUninstallKey = r'Software\Microsoft\Windows\CurrentVersion\Uninstall\{7840FBA4-023A-4668-BCE2-D17981C43955}_is1';

/// Command line for update mode. [appDir] must not end with a backslash: Inno (Delphi's ParamStr) doesn't understand the `\"` escape.
/// /STAGE=1: Shuttle stays open while the new version is unpacked. /HIDDEN=1 ([quiet]): if it is closed before it was asked, the
/// new version opens in the tray.
List<String> windowsInstallerArgs({required String appDir, required bool portable, required bool quiet, required String logPath}) {
  final dir = appDir.replaceAll(RegExp(r'[\\/]+$'), '');
  return [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/SHUTTLEUPDATE=1',
    '/STAGE=1',
    if (portable) '/PORTABLE=1',
    if (quiet) '/HIDDEN=1',
    '/DIR=$dir',
    '/LOG=$logPath',
  ];
}

/// For comparing paths: strips trailing slashes and normalizes to lowercase with backslashes.
String normalizeWindowsDir(String path) => path.replaceAll('/', r'\').replaceAll(RegExp(r'\\+$'), '').toLowerCase();

/// A folder installed by Inno contains the uninstaller unins000.exe; portable builds (including /PORTABLE=1 updates) don't create it.
const shuttleInnoUninstaller = 'unins000.exe';

/// Whether this is the installed build: the folder contains the uninstaller, or the uninstall entry's location is this folder.
/// Either one is enough.
///
/// Why not only the registry: a process started via WMI can't see this uninstall entry in the user's usual HKCU (the same key is
/// visible from a normally opened PowerShell), so an installed Shuttle was updated as a portable one (the version shown in
/// "Installed apps" stayed old).
bool isInstalledShuttle({required String appDir, required bool hasUninstaller, required String? registeredLocation}) {
  if (hasUninstaller) return true;
  return registeredLocation != null && normalizeWindowsDir(registeredLocation) == normalizeWindowsDir(appDir);
}

/// The folder in the program's folder where the installer unpacks the new version (UpdateFolder in shuttle_windows-inno.iss)
const updateStagingFolder = '_update';

/// Stays with the installer while it unpacks the new version into [staging]. Once that is done it creates the file "ready" there
/// and waits. Then [whenReady] is asked, and its answer passed on by renaming that file to "go" or "go-hidden" (reopen in the tray),
/// or by deleting it, which makes the installer clean up and leave everything as it is. (WaitForShuttleToQuit in
/// shuttle_windows-inno.iss)
Future<UpdateInstallResult> superviseStagedInstall({
  required Directory staging,
  required Future<int> installerExit,
  required Future<UpdateQuit> Function() whenReady,
  void Function()? onPoll,
  Duration interval = const Duration(milliseconds: 100),
  Duration limit = const Duration(minutes: 5),
}) async {
  int? exitCode;
  unawaited(
    installerExit.then(
      (code) => exitCode = code,
      onError: (Object e) {
        _logger.warning('Could not start the installer', e);
        exitCode = -1;
      },
    ),
  );
  final ready = File(p.join(staging.path, 'ready'));
  final watch = Stopwatch()..start();
  while (!ready.existsSync()) {
    if (exitCode != null || watch.elapsed > limit) {
      _logger.warning('The new version did not get ready in ${watch.elapsedMilliseconds} ms (installer: ${exitCode ?? 'still running'})');
      return UpdateInstallResult.failed;
    }
    onPoll?.call();
    await Future<void>.delayed(interval);
  }
  final unpacked = watch.elapsedMilliseconds;
  final answer = await whenReady();
  _logger.info('New version unpacked in $unpacked ms, quit: ${answer.name}');
  // The installer may not have let go of the file yet, or a virus scanner looks at it
  for (var i = 0; i < 20 && ready.existsSync(); i++) {
    try {
      switch (answer) {
        case UpdateQuit.thenShow:
          ready.renameSync(p.join(staging.path, 'go'));
          return UpdateInstallResult.quitNow;
        case UpdateQuit.thenHide:
          ready.renameSync(p.join(staging.path, 'go-hidden'));
          return UpdateInstallResult.quitNow;
        case UpdateQuit.notNow:
          ready.deleteSync();
          return UpdateInstallResult.postponed;
      }
    } on FileSystemException catch (_) {
      await Future<void>.delayed(interval);
    }
  }
  // It has stopped waiting, and cleaned up
  _logger.warning('The installer is not waiting any more');
  return answer == UpdateQuit.notNow ? UpdateInstallResult.postponed : UpdateInstallResult.failed;
}

/// How far the installer is, 0–1. Half of the time passes before it unpacks the first file (Windows checks the installer first),
/// so the first part only goes by the clock.
double stagedInstallProgress({required Duration elapsed, required int unpackedBytes, required int programBytes}) {
  final starting = 1 - math.exp(-elapsed.inMilliseconds / 4000);
  final unpacking = programBytes <= 0 ? 0.0 : (unpackedBytes / programBytes).clamp(0.0, 1.0);
  return 0.35 * math.max(starting, unpacking) + 0.65 * unpacking;
}

int _folderBytes(Directory folder, {bool Function(File file)? where, bool recursive = true}) {
  var sum = 0;
  try {
    for (final entity in folder.listSync(recursive: recursive)) {
      if (entity is File && (where == null || where(entity))) sum += entity.lengthSync();
    }
  } on FileSystemException catch (_) {
    // Not there yet, or just being moved or deleted
  }
  return sum;
}

class WindowsUpdateInstaller extends UpdateInstaller {
  String get _appDir => File(Platform.resolvedExecutable).parent.path;

  Directory get _staging => Directory(p.join(_appDir, updateStagingFolder));

  /// Whether the build in this folder is the installed one rather than portable. See [isInstalledShuttle].
  bool _isInstalledHere() {
    final hasUninstaller = File(p.join(_appDir, shuttleInnoUninstaller)).existsSync();
    final registered = _registeredLocation();
    final installed = isInstalledShuttle(appDir: _appDir, hasUninstaller: hasUninstaller, registeredLocation: registered);
    _logger.info(
      'Install mode for $_appDir: ${installed ? 'installed' : 'portable'} (uninstaller: $hasUninstaller, registered location: ${registered ?? 'none'})',
    );
    return installed;
  }

  /// The install location from the uninstall entry; null if there is no entry (or it can't be read).
  String? _registeredLocation() {
    try {
      final key = Registry.openPath(RegistryHive.currentUser, path: shuttleInnoUninstallKey);
      try {
        return key.getStringValue('InstallLocation');
      } finally {
        key.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// In the program folder if settings.json is next to Shuttle.exe (portable mode settings);
  /// otherwise in %LOCALAPPDATA%\Shuttle\updates.
  @override
  Future<Directory> downloadDirectory() async {
    if (SharedPreferencesPortable().exists()) return Directory(p.join(_appDir, 'updates'));
    final local = Platform.environment['LOCALAPPDATA'];
    if (local != null && local.isNotEmpty) return Directory(p.join(local, 'Shuttle', 'updates'));
    return Directory(p.join((await getApplicationSupportDirectory()).path, 'updates'));
  }

  @override
  Future<UpdateInstallResult> install(
    File file, {
    required bool quiet,
    required Future<UpdateQuit> Function() whenReady,
    void Function(double progress)? onProgress,
  }) async {
    final args = windowsInstallerArgs(
      appDir: _appDir,
      portable: !_isInstalledHere(),
      quiet: quiet,
      logPath: p.join(file.parent.path, 'install.log'),
    );
    _logger.info('Starting installer ${file.path} ${args.join(' ')}');
    try {
      // From an update that was cut off: it would look as if the installer was ready already
      for (final name in const ['ready', 'go', 'go-hidden']) {
        final left = File(p.join(_staging.path, name));
        if (left.existsSync()) left.deleteSync();
      }
      final watch = Stopwatch()..start();
      final programBytes = _programBytes();
      final unpacked = Directory(p.join(_staging.path, 'new'));
      var unpackedBytes = 0;
      return await superviseStagedInstall(
        staging: _staging,
        installerExit: _runInstaller(file.path, args),
        whenReady: whenReady,
        onPoll: onProgress == null
            ? null
            : () {
                // A file that is being given its name just then is missing from the sum
                unpackedBytes = math.max(unpackedBytes, _folderBytes(unpacked));
                onProgress(stagedInstallProgress(elapsed: watch.elapsed, unpackedBytes: unpackedBytes, programBytes: programBytes));
              },
      );
    } catch (e) {
      _logger.warning('Could not install', e);
      return UpdateInstallResult.failed;
    }
  }

  /// Returns its exit code. On an isolate of its own, because Windows checks the file before it starts it: for half a second Shuttle's
  /// window would stand still.
  static Future<int> _runInstaller(String path, List<String> args) => Isolate.run(() async {
    final setup = await Process.start(path, args);
    unawaited(setup.stdout.drain<void>());
    unawaited(setup.stderr.drain<void>());
    return setup.exitCode;
  });

  /// The size of this version, which the new one's will be close to
  int _programBytes() =>
      _folderBytes(Directory(p.join(_appDir, 'data'))) +
      _folderBytes(Directory(_appDir), recursive: false, where: (file) => const ['.exe', '.dll'].contains(p.extension(file.path).toLowerCase()));

  /// The installer deletes its folder itself, also if the update fails. It only stays if the PC was switched off in the middle of it.
  /// A fresh one belongs to an installer that is at work right now: Shuttle can be opened meanwhile.
  @override
  Future<void> removeLeftovers() async {
    final staging = _staging;
    if (!staging.existsSync() || DateTime.now().difference(staging.statSync().modified) < const Duration(hours: 1)) return;
    _logger.info('Deleting what an interrupted update left in ${staging.path}');
    await staging.delete(recursive: true);
  }
}

class AndroidUpdateInstaller extends UpdateInstaller {
  /// The app's own cache directory (open_file's FileProvider can hand files there to the system installer).
  @override
  Future<Directory> downloadDirectory() async => Directory(p.join((await getTemporaryDirectory()).path, 'updates'));

  /// The first time, the user must allow Shuttle to install apps in system settings (upstream already declares REQUEST_INSTALL_PACKAGES).
  @override
  Future<UpdateInstallResult> install(
    File file, {
    required bool quiet,
    required Future<UpdateQuit> Function() whenReady,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final result = await OpenFile.open(file.path, type: 'application/vnd.android.package-archive');
      if (result.type == ResultType.done) return UpdateInstallResult.handedOver;
      _logger.warning('System installer did not open: ${result.type} ${result.message}');
      return UpdateInstallResult.failed;
    } catch (e) {
      _logger.warning('Could not open the system installer', e);
      return UpdateInstallResult.failed;
    }
  }
}
