// Shuttle auto-update: state and flow.
//
// - Checks 1 minute after the app opens, then every 24 hours (automatic checks can be turned off in settings).
// - New version: the PC downloads it right away; the phone downloads automatically only on Wi-Fi (or Ethernet) and waits for
//   the user to tap "Update" on mobile data.
// - Downloaded and verified (signature + size + SHA-256): a small dot on the settings icon + a "New version … · Update" row at
//   the top of the settings page. No pop-ups, no notifications.
// - Tapping "Update": nothing is installed during a file transfer. PC: the installer prepares the new version while Shuttle stays
//   open, covered by "Updating Shuttle" (update_cover.dart); then Shuttle closes for a moment and opens as the new version. Phone:
//   the system asks for confirmation once.
// - PC, with automatic updates on: a downloaded update also installs by itself while Shuttle is out of sight (its window hidden
//   in the tray) and nothing is being sent or received, checked right after the download and every 5 minutes; the installer
//   reopens it in the tray. Asked for on 2026-12-01 ("it can't be that I have to click every update myself").
// - PC: if an update was cut off and left files of two builds behind, the next check finds that and installs again, also with
//   automatic updates off (installed_version.dart).
// - Not on the phone: tried 2026-12-02 on the user's Xiaomi (Android 12, MIUI 14) with a PackageInstaller session asking for no
//   confirmation (Android 12+ allows that for an app updating itself), and Google Play Protect still put up its own "install
//   anyway?" dialog for the app from outside the Play Store; dismissed, the install was aborted. Done in the background, that
//   dialog would pop up over whatever app the user is in, so the phone keeps "Update" + the system's confirmation.
// - Any verification mismatch: the download is deleted, nothing is installed, and the settings page shows "failed verification".
// - A downloaded update isn't discarded by a single failed check (offline, timeout, manifest failing verification); it is only
//   replaced by a confirmed newer version, or once the latest manifest no longer lists it (see [stateAfterFailedCheck], [isSameUpdate]).
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/util/coalesced_save.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:localsend_app/util/shareme_diagnostics.dart';
import 'package:localsend_app/util/shareme_update/installed_version.dart';
import 'package:localsend_app/util/shareme_update/quiet_installs.dart';
import 'package:localsend_app/util/shareme_update/update_config.dart';
import 'package:localsend_app/util/shareme_update/update_download.dart';
import 'package:localsend_app/util/shareme_update/update_installer.dart';
import 'package:localsend_app/util/shareme_update/update_manifest.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:window_manager/window_manager.dart';

final _logger = Logger('Update');

enum SmUpdatePhase {
  /// Not checked yet (or not supported on this platform)
  idle,
  checking,
  upToDate,

  /// Network unreachable, host not found, etc.; try again next time
  checkFailed,

  /// A new version exists but isn't downloaded yet (on mobile data the phone waits for the user to tap)
  available,
  downloading,

  /// Downloaded and verified, waiting for the user to tap "Update"
  ready,

  /// The manifest signature, the format or the downloaded file didn't check out: not installed
  verifyFailed,

  /// Handed over to the installer / the system package installer
  installing,
}

/// Why "Update" didn't work
enum SmUpdateProblem {
  downloadFailed,

  /// Something is being sent or received
  busy,

  /// The installer could not be opened, or could not install (PC)
  installFailed,
}

class SmUpdateState {
  final SmUpdatePhase phase;

  /// The version newer than this one (set while available / downloading / ready / installing)
  final UpdateManifest? manifest;

  /// Download progress 0–1; while installing on the PC, how far the installer is
  final double progress;
  final bool autoCheck;

  /// Installing by itself: nobody asked for it just now ([shouldInstallQuietly])
  final bool quiet;

  const SmUpdateState({required this.phase, required this.manifest, required this.progress, required this.autoCheck, this.quiet = false});

  /// Whether to show the dot on the settings icon and the row at the top of the settings page
  bool get hasNewVersion => switch (phase) {
    SmUpdatePhase.available || SmUpdatePhase.downloading || SmUpdatePhase.ready || SmUpdatePhase.installing => manifest != null,
    _ => false,
  };

  SmUpdateState copyWith({
    SmUpdatePhase? phase,
    UpdateManifest? manifest,
    bool clearManifest = false,
    double? progress,
    bool? autoCheck,
    bool? quiet,
  }) {
    return SmUpdateState(
      phase: phase ?? this.phase,
      manifest: clearManifest ? null : (manifest ?? this.manifest),
      progress: progress ?? this.progress,
      autoCheck: autoCheck ?? this.autoCheck,
      quiet: quiet ?? this.quiet,
    );
  }
}

/// Shuttle: the state after a check that got no trustworthy manifest (offline, timeout, manifest failing verification).
/// A new version confirmed earlier — downloaded and verified ([SmUpdatePhase.ready], [readyKept] meaning the file is still
/// tracked) or not downloaded yet ([SmUpdatePhase.available]) — is kept: its manifest's signature was verified, and one failed
/// check doesn't make it wrong. This used to always reset to "check failed", and a downloaded update only came back after the
/// next successful check. In all other cases the state shows [failure].
SmUpdateState stateAfterFailedCheck(
  SmUpdateState current, {
  required SmUpdatePhase previousPhase,
  required UpdateManifest? previousManifest,
  required bool readyKept,
  required SmUpdatePhase failure,
}) {
  final keep = previousManifest != null && ((previousPhase == SmUpdatePhase.ready && readyKept) || previousPhase == SmUpdatePhase.available);
  return keep ? current.copyWith(phase: previousPhase, manifest: previousManifest) : current.copyWith(phase: failure, clearManifest: true);
}

/// PC: how often a downloaded update is offered to install by itself ([shouldInstallQuietly]; also right after the download)
const updateQuietInstallInterval = Duration(minutes: 5);

/// PC: whether to install a downloaded update by itself now: automatic updates on, downloaded and verified, nothing being sent
/// or received, and Shuttle out of sight ([inUse] false: its window hidden in the tray), so nobody is using it or waits for it.
bool shouldInstallQuietly({required bool autoUpdate, required SmUpdatePhase phase, required bool transferActive, required bool inUse}) =>
    autoUpdate && phase == SmUpdatePhase.ready && !transferActive && !inUse;

final smUpdateProvider = NotifierProvider<SmUpdateNotifier, SmUpdateState>((ref) => SmUpdateNotifier(), debugLabel: 'SmUpdateProvider');

class SmUpdateNotifier extends Notifier<SmUpdateState> {
  final String? _platform;
  final UpdateInstaller? _installer;
  final String _manifestUrl;
  final List<String> _trustedKeys;

  /// The arguments are for tests. The app itself only ever takes [updateManifestUrl] and [updateTrustedKeys].
  SmUpdateNotifier({
    String? platform,
    UpdateInstaller? installer,
    String manifestUrl = updateManifestUrl,
    List<String> trustedKeys = updateTrustedKeys,
  }) : _platform = platform ?? currentUpdatePlatform(),
       _installer = installer ?? updateInstallerForCurrentPlatform(),
       _manifestUrl = manifestUrl,
       _trustedKeys = trustedKeys;

  Timer? _firstCheck;
  Timer? _periodicCheck;

  /// The downloaded, verified build waiting to be installed (present together with [SmUpdatePhase.ready])
  ({UpdateManifest manifest, File file})? _ready;

  /// PC: files of two builds are installed here, which has to be repaired ([InstalledVersion.complete])
  bool _incomplete = false;

  /// Whether this platform supports auto-update (Windows x64, Android arm64; macOS isn't wired up yet)
  bool get supported => _platform != null && _installer != null;

  @override
  SmUpdateState init() {
    return SmUpdateState(phase: SmUpdatePhase.idle, manifest: null, progress: 0, autoCheck: ref.read(persistenceProvider).getAutoUpdate());
  }

  /// Called once from postInit. [onAskedUpdateFailed]: Shuttle was closed for an update somebody asked for, and is still the old version.
  void start({required void Function() onAskedUpdateFailed}) {
    if (!supported || _firstCheck != null) return;
    unawaited(_lookAtInstallation());
    unawaited(() async {
      if (await askedUpdateFailed()) onAskedUpdateFailed();
      await _cleanup();
    }());
    _firstCheck = Timer(updateFirstCheckDelay, _scheduledCheck);
    _periodicCheck = Timer.periodic(updateCheckInterval, (_) => _scheduledCheck());
    if (checkPlatformIsDesktop()) Timer.periodic(updateQuietInstallInterval, (_) => unawaited(maybeInstallQuietly()));
  }

  /// PC: installs a downloaded update by itself if [shouldInstallQuietly] says so
  @visibleForTesting
  Future<void> maybeInstallQuietly() async {
    if (!supported || !checkPlatformIsDesktop()) return;
    final ready = _ready;
    final file = state.manifest?.files[_platform];
    if (ready == null || file == null) return;
    final inUse = await windowManager.isVisible();
    final automatic = state.autoCheck || _incomplete;
    if (!shouldInstallQuietly(autoUpdate: automatic, phase: state.phase, transferActive: transferActive, inUse: inUse)) return;
    final build = ready.manifest.build;
    if (!QuietInstalls.mayInstall(QuietInstalls.read(ready.file.parent), build: build, now: DateTime.now())) return;
    _logger.info('Installing build ${ready.manifest.build} by itself: Shuttle is out of sight and nothing is being transferred');
    await _install(ready.file, file, quiet: true);
  }

  void _scheduledCheck() {
    if (state.autoCheck || _incomplete) unawaited(check());
  }

  /// In the download folder while Shuttle is closed for an update somebody asked for; contains the build
  static const _askedFileName = 'asked';

  /// PC: whether the update somebody asked for before Shuttle closed did not work out. Says so only once.
  @visibleForTesting
  Future<bool> askedUpdateFailed() async {
    try {
      final asked = File('${(await _installer!.downloadDirectory()).path}${Platform.pathSeparator}$_askedFileName');
      if (!asked.existsSync()) return false;
      final build = int.parse(asked.readAsStringSync());
      asked.deleteSync();
      final current = await _currentBuild();
      if (build <= current) return false;
      _logger.warning('The update to build $build did not work out, this is still $current');
      return true;
    } catch (e) {
      _logger.info('Could not look back at the last update: $e');
      return false;
    }
  }

  Future<void> _lookAtInstallation() async {
    final installed = await readInstalledVersion();
    _incomplete = !installed.complete;
    if (_incomplete) _logger.warning('An update was cut off: files of two builds are installed, the older one is ${installed.build}');
  }

  Future<void> setAutoCheck(bool enabled) async {
    await ref.read(persistenceProvider).setAutoUpdate(enabled);
    state = state.copyWith(autoCheck: enabled);
  }

  /// Whether a file is being received or sent (waiting for acceptance counts). No update is installed then: once the desktop
  /// app quits, the transfer breaks.
  bool get transferActive {
    bool active(SessionStatus? s) => s == SessionStatus.waiting || s == SessionStatus.sending;
    if (active(ref.read(serverProvider)?.session?.status)) return true;
    return ref.read(sendProvider).values.any((s) => active(s.status));
  }

  /// Used by both the scheduled check (when automatic checks are on) and the user tapping "Check for updates".
  Future<void> check() async {
    if (!supported) return;
    if (const [SmUpdatePhase.checking, SmUpdatePhase.downloading, SmUpdatePhase.installing].contains(state.phase)) return;
    final previousPhase = state.phase;
    final previousManifest = state.manifest;
    SmUpdateState afterFailure(SmUpdatePhase failure) => stateAfterFailedCheck(
      state,
      previousPhase: previousPhase,
      previousManifest: previousManifest,
      readyKept: _ready != null,
      failure: failure,
    );
    state = state.copyWith(phase: SmUpdatePhase.checking);
    final client = newUpdateHttpClient();
    try {
      final current = await _currentBuild();
      final UpdateManifest manifest;
      try {
        final body = await fetchUpdateText(client, Uri.parse(_manifestUrl), maxBytes: updateManifestMaxBytes);
        manifest = await verifyUpdateEnvelope(body, trustedKeys: _trustedKeys, downloadPrefix: updateDownloadPrefix);
      } on UpdateVerifyException catch (e) {
        _logger.warning('Update manifest did not pass verification: ${e.message}');
        state = afterFailure(SmUpdatePhase.verifyFailed);
        return;
      } catch (e) {
        _logger.info('Update check failed: $e');
        state = afterFailure(SmUpdatePhase.checkFailed);
        return;
      }
      final ready = _ready;
      if (ready != null) {
        if (isSameUpdate(ready.manifest, manifest, _platform!)) {
          _logger.info('Latest is still the downloaded build ${manifest.build}');
          state = state.copyWith(phase: SmUpdatePhase.ready, manifest: manifest, progress: 1);
          return;
        }
        // A newer version is confirmed, or the latest manifest no longer lists it (withdrawn): replace it
        _logger.info('Downloaded build ${ready.manifest.build} is no longer the latest (${manifest.build}), dropping it');
        _ready = null;
        await _deleteQuietly(ready.file);
      }
      final file = manifest.files[_platform];
      if (file == null || manifest.build <= current) {
        _logger.info('Up to date (local $current, latest ${manifest.build}, file for $_platform: ${file != null})');
        state = state.copyWith(phase: SmUpdatePhase.upToDate, clearManifest: true);
        return;
      }
      _logger.info('New version ${manifest.version} (${manifest.build}), local $current');
      state = state.copyWith(phase: SmUpdatePhase.available, manifest: manifest);
      if (!await _canDownloadWithoutAsking()) return;
      await _download(manifest, file);
    } on UpdateVerifyException catch (e) {
      // The downloaded file doesn't match the signed manifest: don't install
      _logger.warning('Update did not pass verification, not installing: ${e.message}');
      state = state.copyWith(phase: SmUpdatePhase.verifyFailed, clearManifest: true);
    } catch (e) {
      // The download broke off (_download already went back to "available"): keep it, tapping "Update" downloads again; this
      // used to reset to "check failed" as well
      _logger.info('Update download failed: $e');
      if (state.phase != SmUpdatePhase.available) state = state.copyWith(phase: SmUpdatePhase.checkFailed, clearManifest: true);
    } finally {
      client.close();
    }
  }

  /// "Update" was tapped: download first if needed (on the phone even on mobile data), then install.
  /// Returns what went wrong, for a notice.
  Future<SmUpdateProblem?> update() async {
    final manifest = state.manifest;
    final file = manifest?.files[_platform];
    if (!supported || manifest == null || file == null) return SmUpdateProblem.installFailed;
    if (state.phase == SmUpdatePhase.available) {
      try {
        await _download(manifest, file);
      } on UpdateVerifyException catch (e) {
        _logger.warning('Update did not pass verification, not installing: ${e.message}');
        state = state.copyWith(phase: SmUpdatePhase.verifyFailed, clearManifest: true);
        return null;
      } catch (e) {
        _logger.info('Update download failed: $e');
        state = state.copyWith(phase: SmUpdatePhase.available);
        return SmUpdateProblem.downloadFailed;
      }
    }
    final ready = _ready;
    if (state.phase != SmUpdatePhase.ready || ready == null) return SmUpdateProblem.installFailed;
    return _install(ready.file, file);
  }

  Future<void> _download(UpdateManifest manifest, UpdateFile file) async {
    final dir = await _installer!.downloadDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}${updateFileName(manifest.build, file.url)}');
    state = state.copyWith(phase: SmUpdatePhase.downloading, progress: 0);
    var lastProgress = 0.0;
    // Log duration and speed (into the desktop diagnostics log, see shareme_diagnostics.dart), so a slow download shows up there.
    // Downloads once crawled at about 117 KB/s while running on the main isolate; see downloadUpdateFileInBackground
    final watch = Stopwatch()..start();
    _logger.info('Downloading ${file.size} bytes for build ${manifest.build}');
    try {
      // Download on a background isolate (see downloadUpdateFileInBackground)
      await downloadUpdateFileInBackground(
        file,
        target,
        onProgress: (received, total) {
          final progress = received / total;
          if (progress - lastProgress >= 0.01 || received == total) {
            lastProgress = progress;
            state = state.copyWith(progress: progress);
          }
        },
      );
    } catch (e) {
      _logger.info('Download stopped after ${watch.elapsedMilliseconds} ms at ${(lastProgress * 100).floor()}%: $e');
      if (state.phase == SmUpdatePhase.downloading) state = state.copyWith(phase: SmUpdatePhase.available);
      rethrow;
    }
    _ready = (manifest: manifest, file: target);
    final ms = watch.elapsedMilliseconds;
    _logger.info('Downloaded and verified ${target.path} in $ms ms (${ms == 0 ? '-' : (file.size / ms).round()} KB/s)');
    state = state.copyWith(phase: SmUpdatePhase.ready, progress: 1);
    unawaited(maybeInstallQuietly());
  }

  Future<SmUpdateProblem?> _install(File target, UpdateFile file, {bool quiet = false}) async {
    state = state.copyWith(phase: SmUpdatePhase.installing, progress: 0, quiet: quiet);
    // A long time may have passed since the download, so verify again before handing it to the system
    if (!await updateFileMatches(target, file)) {
      _logger.warning('Downloaded file changed since it was verified, not installing');
      await _deleteQuietly(target);
      _ready = null;
      state = state.copyWith(phase: SmUpdatePhase.verifyFailed, clearManifest: true);
      return null;
    }
    final result = await _installer!.install(
      target,
      quiet: quiet,
      whenReady: () => _whenReady(quiet: quiet),
      onProgress: quiet ? null : (progress) => state = state.copyWith(progress: progress),
    );
    _noteInstall(target.parent, result, quiet: quiet);
    switch (result) {
      case UpdateInstallResult.quitNow:
        // Quit right away, like the tray's "Quit"; the installer is waiting for this process to exit
        await destroyTray();
        CoalescedSave.flushAllBeforeExit(); // Shuttle: write out pending transfer history first
        markCleanExit('update');
        exit(0);
      case UpdateInstallResult.handedOver:
        // The user may have canceled in the system UI, so keep the "Update" button
        state = state.copyWith(phase: SmUpdatePhase.ready);
        return null;
      case UpdateInstallResult.postponed:
        state = state.copyWith(phase: SmUpdatePhase.ready);
        return SmUpdateProblem.busy;
      case UpdateInstallResult.failed:
        state = state.copyWith(phase: SmUpdatePhase.ready);
        return SmUpdateProblem.installFailed;
    }
  }

  /// PC: the new version lies ready, may Shuttle close for it? Things may have changed in the seconds this took.
  Future<UpdateQuit> _whenReady({required bool quiet}) async {
    // The user waits for the update, so give what has just begun to arrive some time. (The installer waits for 2 minutes.)
    for (var seconds = 0; !quiet && transferActive && seconds < 90; seconds++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    final visible = await windowManager.isVisible();
    if (transferActive || (quiet && visible)) return UpdateQuit.notNow;
    return visible ? UpdateQuit.thenShow : UpdateQuit.thenHide;
  }

  void _noteInstall(Directory folder, UpdateInstallResult result, {required bool quiet}) {
    final build = state.manifest!.build;
    try {
      if (quiet && result != UpdateInstallResult.postponed) QuietInstalls.add(folder, build: build, now: DateTime.now());
      if (!quiet && result == UpdateInstallResult.quitNow) File('${folder.path}${Platform.pathSeparator}$_askedFileName').writeAsStringSync('$build');
    } catch (e) {
      _logger.info('Could not note the installation: $e');
    }
  }

  /// PC: may always download. Phone: downloads automatically only on Wi-Fi or Ethernet (on mobile data it waits for "Update").
  Future<bool> _canDownloadWithoutAsking() async {
    if (!checkPlatform([TargetPlatform.android])) return true;
    try {
      final types = await Connectivity().checkConnectivity();
      return types.contains(ConnectivityResult.wifi) || types.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }

  Future<int> _currentBuild() async => (await readInstalledVersion()).build;

  /// At startup, deletes partial downloads and builds that are already installed or older (build number not above the local one).
  /// Fully downloaded newer builds are kept and reused by the next check.
  Future<void> _cleanup() async {
    try {
      await _installer!.removeLeftovers();
      final dir = await _installer.downloadDirectory();
      if (!dir.existsSync()) return;
      final current = await _currentBuild();
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name == 'install.log') continue;
        if (name == QuietInstalls.fileName && (QuietInstalls.read(dir)?.build ?? 0) > current) continue;
        final build = int.tryParse(RegExp(r'^Shuttle-(\d+)\.').firstMatch(name)?.group(1) ?? '');
        if (name.endsWith('.part') || build == null || build <= current) await _deleteQuietly(entity);
      }
    } catch (e) {
      _logger.info('Update cleanup failed: $e');
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } catch (_) {
      // The file is still in use (e.g. the installer just exited); it is deleted on the next launch
    }
  }

  @override
  void dispose() {
    _firstCheck?.cancel();
    _periodicCheck?.cancel();
    super.dispose();
  }
}
