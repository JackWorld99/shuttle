import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/pages/language_page.dart';
import 'package:localsend_app/pages/shareme_advanced_page.dart';
import 'package:localsend_app/pages/shareme_history_page.dart';
import 'package:localsend_app/pages/shareme_pair_host_page.dart';
import 'package:localsend_app/pages/shareme_pair_scan_page.dart';
import 'package:localsend_app/pages/shareme_verify_device.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/pages/tabs/settings_tab_controller.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/security_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/shareme_auto_copy.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/util/i18n.dart';
import 'package:localsend_app/util/native/autostart_helper.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/macos_channel.dart';
import 'package:localsend_app/util/native/pick_directory_path.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:localsend_app/widget/dialogs/pin_dialog.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/confirm_remove_device.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:localsend_app/widget/shareme/rename_dialog.dart';
import 'package:localsend_app/widget/shareme/setting_rows.dart';
import 'package:localsend_app/widget/shareme/sm_card.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// The "Settings" tab, kept light on text:
///
/// - Each row on the main page shows only a name and the current value, no explanations: this device, Receive (including
///   a "Background receiving" row), My devices, General (theme, language, More).
/// - Rarely changed settings go under "More": receive from a browser, receive PIN, history, across networks (Tailscale),
///   this device's fingerprint, version, open-source licenses, plus LocalSend's original settings page (port,
///   encryption…; nothing is lost, and merging LocalSend updates stays easy).
/// - "Background receiving" (guidance only for now; always-on receiving comes later) shows how many items are missing and
///   opens a per-item page: the notification and battery optimization states can be read; Xiaomi autostart and battery
///   saver can't, so they only get a shortcut, never a "done" claim that can't be guaranteed.
class SmSettingsPage extends StatefulWidget {
  const SmSettingsPage({super.key});

  @override
  State<SmSettingsPage> createState() => _SmSettingsPageState();
}

class _SmSettingsPageState extends State<SmSettingsPage> with Refena, WidgetsBindingObserver, SmTabState {
  PermissionStatus? _notification;
  PermissionStatus? _battery;
  PermissionStatus? _mediaLocation;

  /// PC: whether start at sign-in is on (null = not read yet / not a PC)
  bool? _autoStart;

  bool get _android => checkPlatform([TargetPlatform.android]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onTabShown() {
    // ignore: discarded_futures
    _refreshStatus();
    // ignore: discarded_futures
    _readAutoStart();
  }

  /// Start at sign-in used to be hidden in LocalSend's original settings and off by default, so after a reboot nothing
  /// arrived until someone opened Shuttle. It now lives in the main settings, still off by default.
  Future<void> _readAutoStart() async {
    if (!checkPlatformIsDesktop()) return;
    try {
      final enabled = await isAutoStartEnabled();
      if (mounted) setState(() => _autoStart = enabled);
    } catch (_) {
      // If it can't be read, hide this row
    }
  }

  /// When on, Shuttle starts minimized to the tray after sign-in, ready to receive (no window)
  Future<void> _setAutoStart(bool enabled) async {
    final ok = enabled ? await enableAutoStart(startHidden: true) : await disableAutoStart();
    if (ok && mounted) setState(() => _autoStart = enabled);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Re-read the status when coming back from the system settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // ignore: discarded_futures
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    if (!_android) return;
    try {
      final notification = await Permission.notification.status;
      final battery = await Permission.ignoreBatteryOptimizations.status;
      final mediaLocation = await Permission.accessMediaLocation.status;
      if (!mounted) return;
      setState(() {
        _notification = notification;
        _battery = battery;
        _mediaLocation = mediaLocation;
      });
    } catch (_) {
      // If it can't be read, show no status
    }
  }

  Future<void> _request(Permission permission, PermissionStatus? current) async {
    if (current == PermissionStatus.permanentlyDenied) {
      await openAppSettings();
    } else {
      await permission.request();
    }
    await _refreshStatus();
  }

  Future<void> _rename(String current) async {
    final name = await showRenameDialog(context, current: current, hint: t.shareme.settings.renameHint);
    final alias = name?.trim();
    if (alias == null || alias.isEmpty || alias == current || !mounted) return;
    await ref.notifier(settingsProvider).setAlias(alias);
    if (!mounted) return;
    // Same as LocalSend: a rename restarts the receive server so nearby devices see the new name
    ref.read(settingsTabControllerProvider).onTapRestartServer(context);
  }

  Future<void> _pickReceiveMode() async {
    final settings = ref.read(settingsProvider);
    final current = settings.quickSave
        ? _ReceiveMode.all
        : settings.quickSaveFromFavorites
        ? _ReceiveMode.favorites
        : _ReceiveMode.ask;
    final allVerified = _allVerified(ref.read(favoritesProvider), verifiedFingerprints(ref.read(pairedDevicesProvider)));
    final mode = await showSmSheet<_ReceiveMode>(
      context,
      builder: (context) => _ReceiveModeSheet(current: current, allVerified: allVerified),
    );
    if (mode == null || mode == current) return;
    final notifier = ref.notifier(settingsProvider);
    await notifier.setQuickSave(mode == _ReceiveMode.all);
    await notifier.setQuickSaveFromFavorites(mode == _ReceiveMode.favorites);
  }

  Future<void> _pickDestination() async {
    final directory = await pickDirectoryPath();
    if (directory != null) {
      // macOS sandbox: the picked folder is only writable for this run, so store a bookmark to keep access after a restart
      // (as in the upstream settings page).
      if (checkPlatform([TargetPlatform.macOS])) {
        await persistDestinationFolderAccess(directory);
      }
      await ref.notifier(settingsProvider).setDestination(directory);
    }
  }

  Future<void> _resetDestination() async {
    if (checkPlatform([TargetPlatform.macOS])) {
      await removeExistingDestinationAccess();
    }
    await ref.notifier(settingsProvider).setDestination(null);
  }

  Future<void> _removeFavorite(FavoriteDevice f) async {
    final ok = await confirmRemoveDevice(context, f.alias);
    if (ok && mounted) {
      ref.redux(favoritesProvider).dispatch(RemoveFavoriteAction(deviceFingerprint: f.fingerprint));
      ref.redux(pairedDevicesProvider).dispatch(RemovePairedRecordAction(f.fingerprint)); // drop its verification record too
    }
  }

  /// The name shown here for one of "my devices" (empty, or its own name, follows its own name again)
  Future<void> _renameFavorite(FavoriteDevice f, Device? online) async {
    final name = await showRenameDialog(context, current: f.alias, hint: t.shareme.home.renameHint);
    if (name == null || !mounted) return;
    renameMyDevice(ref, f.fingerprint, name, ownName: online?.alias ?? f.alias);
  }

  Future<void> _onUpdate() async => startShuttleUpdate(context, ref);

  Future<void> _pickTheme() async {
    final current = ref.read(settingsProvider).theme;
    final mode = await showSmSheet<ThemeMode>(
      context,
      maxWidth: 380,
      builder: (context) => _ChoiceSheet<ThemeMode>(
        title: t.shareme.settings.theme,
        current: current,
        options: {
          ThemeMode.system: t.shareme.settings.themeSystem,
          ThemeMode.light: t.shareme.settings.themeLight,
          ThemeMode.dark: t.shareme.settings.themeDark,
        },
      ),
    );
    if (mode != null && mode != current) await ref.notifier(settingsProvider).setTheme(mode);
  }

  /// A row under "My devices". Verified devices get a small green check on the avatar, so no "verified" text here;
  /// unverified ones (whose files aren't auto-accepted) say "Not verified", with a "Verify" button on the right when possible.
  Widget _deviceRow(FavoriteDevice f, {required bool verified, required Device? online}) {
    final c = context.sm;
    final s = t.shareme.settings;
    final verifyPage = verified ? null : verifyPageFor(peerType: knownDeviceType(f.fingerprint), online: online);
    final menu = PopupMenuButton<void>(
      tooltip: s.moreShort,
      icon: Icon(LucideIcons.ellipsis, size: 20, color: c.ink3),
      itemBuilder: (context) => [
        PopupMenuItem(
          onTap: () async => _renameFavorite(f, online),
          child: Row(
            children: [
              Icon(LucideIcons.pencil, size: 18, color: c.ink2),
              const SizedBox(width: 12),
              Text(s.rename, style: ShareMeText.body.copyWith(color: c.ink)),
            ],
          ),
        ),
        PopupMenuItem(
          onTap: () async => _removeFavorite(f),
          child: Row(
            children: [
              Icon(LucideIcons.unlink, size: 18, color: c.warn),
              const SizedBox(width: 12),
              Text(s.remove, style: ShareMeText.body.copyWith(color: c.warn)),
            ],
          ),
        ),
      ],
    );
    return SmRow(
      lead: DeviceAvatar(
        deviceType: knownDeviceType(f.fingerprint),
        size: 40,
        mine: true,
        verified: verified,
        offline: online == null,
      ),
      title: f.alias,
      titleStyle: ShareMeText.deviceNameSm.copyWith(color: online != null ? c.ink : c.ink2),
      subtitle: [online != null ? s.online : s.offline, if (!verified) t.shareme.home.unverified].join(' · '),
      trailing: verifyPage == null
          ? menu
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(onPressed: () async => context.push(verifyPage), child: Text(s.verify)),
                menu,
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final settings = context.watch(settingsProvider);
    final server = context.watch(serverProvider);
    final favorites = context.watch(favoritesProvider);
    final verified = verifiedFingerprints(context.watch(pairedDevicesProvider));
    final updateState = context.watch(smUpdateProvider);
    final nearby = context.watch(sendTabVmProvider).nearbyDevices;
    final alias = server?.alias ?? settings.alias;
    final s = t.shareme.settings;

    // The second option auto-accepts only from verified devices in "My devices". Pairing verifies them, so usually that is all of them.
    final receiveMode = settings.quickSave
        ? s.modeAllShort
        : !settings.quickSaveFromFavorites
        ? s.modeAskShort
        : _allVerified(favorites, verified)
        ? s.modeFavoritesShort
        : s.modeVerifiedShort;
    // How many of the two readable items (notifications, battery optimization) aren't set up yet
    final backgroundMissing = [_notification, _battery].where((p) => p != null && !p.isGranted).length;
    final theme = switch (settings.theme) {
      ThemeMode.light => s.themeLight,
      ThemeMode.dark => s.themeDark,
      ThemeMode.system => s.themeSystem,
    };

    return SmPageList(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 22, 12),
          child: Align(alignment: Alignment.centerLeft, child: SmPageTitle(s.title)),
        ),

        // Auto-update: a new version only shows up as a row here (no popup); a failed verification is reported here too
        if (updateState.hasNewVersion || updateState.phase == SmUpdatePhase.verifyFailed) ...[
          _UpdateBanner(state: updateState, onUpdate: _onUpdate),
          const SizedBox(height: 14),
        ],

        // This device: avatar + name (as others see it) + rename
        SmRowGroup(
          children: [
            SmRow(
              lead: DeviceAvatar(deviceType: checkPlatformIsDesktop() ? DeviceType.desktop : DeviceType.mobile, size: 46, mine: true),
              title: alias,
              titleStyle: ShareMeText.deviceName.copyWith(color: c.ink),
              trailing: Icon(LucideIcons.pencil, size: 18, color: c.ink3),
              onTap: () async => _rename(alias),
            ),
          ],
        ),

        // Receive
        SmRowTitle(s.receive),
        SmRowGroup(
          children: [
            SmRow(
              lead: const SmIconTile(icon: LucideIcons.inbox),
              title: s.whenReceiving,
              value: receiveMode,
              trailing: const SmRowChevron(),
              onTap: _pickReceiveMode,
            ),
            if (checkPlatformWithFileSystem())
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.folderDown),
                title: s.saveTo,
                value: _folderName(settings.destination),
                trailing: settings.destination != null
                    ? TextButton(
                        onPressed: _resetDestination,
                        child: Text(s.resetLocation),
                      )
                    : const SmRowChevron(),
                onTap: _pickDestination,
              ),
            // On a phone it is on the home screen
            if (checkPlatformIsDesktop())
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.history),
                title: t.shareme.nav.history,
                trailing: const SmRowChevron(),
                onTap: () async => context.push(() => const SmScaffold(body: SafeArea(bottom: false, child: SmHistoryPage()))),
              ),
            if (checkPlatformWithGallery())
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.images),
                title: s.galleryShort,
                trailing: Switch(value: settings.saveToGallery, onChanged: (v) async => ref.notifier(settingsProvider).setSaveToGallery(v)),
                onTap: () async => ref.notifier(settingsProvider).setSaveToGallery(!settings.saveToGallery),
              ),
            if (_android && _mediaLocation != null)
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.mapPin),
                title: s.keepLocationShort,
                value: _mediaLocation!.isGranted ? s.turnedOn : s.turnOn,
                valueColor: _mediaLocation!.isGranted ? null : c.warn,
                trailing: _mediaLocation!.isGranted ? null : const SmRowChevron(),
                onTap: _mediaLocation!.isGranted ? null : () async => _request(Permission.accessMediaLocation, _mediaLocation),
              ),
            if (_android)
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.zap),
                title: s.background,
                value: backgroundMissing > 0 ? s.missing(n: backgroundMissing) : s.view,
                valueColor: backgroundMissing > 0 ? c.warn : null,
                trailing: const SmRowChevron(),
                onTap: () async {
                  await context.push(() => const _BackgroundPage());
                  await _refreshStatus();
                },
              ),
          ],
        ),

        // My devices
        SmRowTitle(s.devices),
        SmRowGroup(
          children: [
            for (final f in favorites)
              _deviceRow(f, verified: verified.contains(f.fingerprint), online: nearby.firstWhereOrNull((d) => d.fingerprint == f.fingerprint)),
            SmRow(
              lead: const DeviceAvatar(size: 40, icon: LucideIcons.plus),
              title: t.shareme.home.addDevice,
              onTap: () async => context.push(() => checkPlatformIsDesktop() ? const SmPairHostPage() : const SmPairScanPage()),
            ),
          ],
        ),

        // General
        SmRowTitle(s.general),
        SmRowGroup(
          children: [
            if (_autoStart != null)
              SmRow(
                lead: const SmIconTile(icon: LucideIcons.power),
                title: s.autoStart,
                subtitle: s.autoStartNote,
                trailing: Switch(value: _autoStart!, onChanged: (v) async => _setAutoStart(v)),
                onTap: () async => _setAutoStart(!_autoStart!),
              ),
            SmRow(
              lead: const SmIconTile(icon: LucideIcons.sunMoon),
              title: s.theme,
              value: theme,
              trailing: const SmRowChevron(),
              onTap: _pickTheme,
            ),
            SmRow(
              lead: const SmIconTile(icon: LucideIcons.languages),
              title: s.language,
              value: settings.locale?.getLocaleName() ?? s.languageSystem,
              trailing: const SmRowChevron(),
              onTap: () async => context.push(() => const LanguagePage()),
            ),
            SmRow(
              lead: const SmIconTile(icon: LucideIcons.ellipsis),
              title: s.moreShort,
              trailing: const SmRowChevron(),
              onTap: () async => context.push(() => const _SmMorePage()),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
          child: Text(
            s.footer,
            style: ShareMeText.meta.copyWith(color: c.ink3),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// Tapping "Update" (the row at the top of Settings, or the row under "More" once a new version is found): doesn't install
/// during a transfer (on the PC, quitting would cut the transfer off).
Future<void> startShuttleUpdate(BuildContext context, Ref ref) async {
  final update = ref.notifier(smUpdateProvider);
  final u = t.shareme.update;
  if (update.transferActive) {
    showNotice(context, u.busy);
    return;
  }
  final problem = await update.update();
  if (problem == null || !context.mounted) return;
  showNotice(context, switch (problem) {
    SmUpdateProblem.downloadFailed => u.downloadFailed,
    SmUpdateProblem.busy => u.busy,
    SmUpdateProblem.installFailed => checkPlatformIsDesktop() ? u.failed : u.openFailed,
  });
}

/// The "New version … · Update" row at the top of Settings.
class _UpdateBanner extends StatelessWidget {
  final SmUpdateState state;
  final Future<void> Function() onUpdate;

  const _UpdateBanner({required this.state, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final u = t.shareme.update;
    if (state.phase == SmUpdatePhase.verifyFailed) {
      return SmRowGroup(
        children: [
          SmRow(
            lead: SmIconTile(icon: LucideIcons.triangleAlert, color: c.warn, background: c.warnContainer),
            title: u.verifyFailed,
            titleStyle: ShareMeText.body.copyWith(color: c.warn, fontWeight: FontWeight.w500, fontSize: 15.5),
          ),
        ],
      );
    }
    final busy = state.phase == SmUpdatePhase.downloading || state.phase == SmUpdatePhase.installing;
    return SmRowGroup(
      children: [
        SmRow(
          lead: SmIconTile(icon: LucideIcons.circleArrowUp, color: c.accent),
          title: u.found,
          subtitle: switch (state.phase) {
            SmUpdatePhase.downloading => u.downloading(percent: (state.progress * 100).floor()),
            SmUpdatePhase.installing => u.installing,
            // Include the build number: two releases from the same day share a date, so the date alone can't tell them apart
            _ => u.versionBuild(version: state.manifest!.version, build: '${state.manifest!.build}'),
          },
          trailing: FilledButton(onPressed: busy ? null : onUpdate, child: Text(u.install)),
          onTap: busy ? null : onUpdate,
        ),
      ],
    );
  }
}

/// The save location shows only the last folder name (the full path is visible when picking)
String _folderName(String? destination) {
  // The default is the system downloads folder (Download on Android, Downloads on Windows and macOS). Show its localized
  // name: Windows Explorer shows it localized too, and the English "Downloads" made it look like a different folder.
  if (destination == null) return t.shareme.settings.defaultDownloads;
  final parts = destination.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).toList();
  return parts.isEmpty ? destination : parts.last;
}

/// "More": rarely changed settings. Each row may have a short description.
class _SmMorePage extends StatefulWidget {
  const _SmMorePage();

  @override
  State<_SmMorePage> createState() => _SmMorePageState();
}

class _SmMorePageState extends State<_SmMorePage> with Refena {
  /// Like LocalSend's "Require PIN" setting: turning it off clears the PIN; turning it on asks for one first. The Rust server
  /// checks the PIN, so it only takes effect after a server restart.
  Future<void> _toggleReceivePin() async {
    if (ref.read(settingsProvider).receivePin != null) {
      await ref.notifier(settingsProvider).setReceivePin(null);
    } else {
      final pin = await showDialog<String>(
        context: context,
        builder: (_) => const PinDialog(obscureText: false, generateRandom: false),
      );
      if (pin == null || pin.isEmpty) return;
      await ref.notifier(settingsProvider).setReceivePin(pin);
    }
    if (ref.read(serverProvider) != null) {
      await ref.notifier(serverProvider).restartServerFromSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final s = t.shareme.settings;
    final settings = context.watch(settingsProvider);
    final fingerprint = context.watch(securityProvider).certificateHash;
    final tailscaleIp = context.watch(localIpProvider).localIps.firstWhereOrNull(isTailscaleIp);
    final version = context.watch(versionProvider);
    final updateState = context.watch(smUpdateProvider);
    final update = ref.notifier(smUpdateProvider);
    final u = t.shareme.update;
    final updateBusy = updateState.phase == SmUpdatePhase.downloading || updateState.phase == SmUpdatePhase.installing;
    return SmScaffold(
      appBar: AppBar(title: Text(s.moreShort)),
      body: SmPageList(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SmRowTitle(s.receive),
          SmRowGroup(
            children: [
              // Surfaces LocalSend's existing "receive via link" and "receive PIN" options
              SmRow(
                title: s.receiveLink,
                subtitle: s.receiveLinkNote,
                trailing: const SmRowChevron(),
                onTap: () async => context.push(() => const WebSharePage()),
              ),
              SmRow(
                title: s.receivePin,
                subtitle: s.receivePinNote,
                trailing: Switch(value: settings.receivePin != null, onChanged: (_) async => _toggleReceivePin()),
                onTap: _toggleReceivePin,
              ),
              if (checkPlatformIsDesktop())
                SmRow(
                  title: s.autoCopy,
                  subtitle: s.autoCopyNote,
                  trailing: Switch(value: context.watch(autoCopyProvider), onChanged: (v) async => ref.notifier(autoCopyProvider).set(v)),
                  onTap: () async => ref.notifier(autoCopyProvider).set(!ref.read(autoCopyProvider)),
                ),
              SmRow(
                title: s.saveToHistoryShort,
                trailing: Switch(value: settings.saveToHistory, onChanged: (v) async => ref.notifier(settingsProvider).setSaveToHistory(v)),
                onTap: () async => ref.notifier(settingsProvider).setSaveToHistory(!settings.saveToHistory),
              ),
            ],
          ),

          // Across networks: via Tailscale (instead of running our own signaling server)
          SmRowTitle(s.crossNetwork),
          SmRowGroup(
            children: [
              // The address is only of interest when something doesn't connect: hover or long-press
              Tooltip(
                message: tailscaleIp ?? '',
                child: SmRow(
                  lead: SmIconTile(icon: LucideIcons.globe, color: tailscaleIp == null ? c.ink3 : c.ok),
                  title: s.tailscaleRow,
                  value: tailscaleIp == null ? s.tailscaleNotConnected : s.tailscaleConnected,
                ),
              ),
            ],
          ),
          SmRowNote(s.crossNetworkNote),

          SmRowTitle(s.thisDevice),
          SmRowGroup(
            children: [
              SmRow(
                title: s.fingerprintLabel,
                subtitleWidget: Text(groupFingerprint(fingerprint), style: ShareMeText.data.copyWith(color: c.ink2)),
              ),
            ],
          ),

          SmRowTitle(s.about),
          SmRowGroup(
            children: [
              // Only the version and build number on the right (combined into one line, phones cut it to "2026.11.16 (2268…").
              // The "Based on LocalSend" attribution is on the "Open-source licenses" page (the UI doesn't name LocalSend, but
              // the attribution stays).
              SmRow(
                title: s.version,
                value: version.maybeWhen(
                  data: (v) => t.shareme.update.versionBuild(version: v.version, build: v.buildNumber),
                  orElse: () => '',
                ),
              ),
              // Shuttle: auto-update (Windows, Android; not wired up on macOS yet)
              if (update.supported) ...[
                // Once a new version is found, this row becomes "New version … (…) · Update": it used to say only "New
                // version available", which read as already updated, while the "Update" button was at the top of Settings
                if (updateState.hasNewVersion && updateState.manifest != null)
                  SmRow(
                    title: u.available(
                      version: u.versionBuild(version: updateState.manifest!.version, build: '${updateState.manifest!.build}'),
                    ),
                    subtitle: switch (updateState.phase) {
                      SmUpdatePhase.downloading => u.downloading(percent: (updateState.progress * 100).floor()),
                      SmUpdatePhase.installing => u.installing,
                      _ => null,
                    },
                    trailing: FilledButton(
                      onPressed: updateBusy ? null : () async => startShuttleUpdate(context, ref),
                      child: Text(u.install),
                    ),
                    onTap: updateBusy ? null : () async => startShuttleUpdate(context, ref),
                  )
                else
                  SmRow(
                    title: u.check,
                    value: switch (updateState.phase) {
                      SmUpdatePhase.checking => u.checking,
                      SmUpdatePhase.upToDate => u.upToDate,
                      SmUpdatePhase.checkFailed => u.checkFailed,
                      SmUpdatePhase.verifyFailed => u.verifyFailed,
                      _ => null,
                    },
                    valueColor: updateState.phase == SmUpdatePhase.verifyFailed ? c.warn : null,
                    onTap: updateState.phase == SmUpdatePhase.checking ? null : () async => update.check(),
                  ),
                SmRow(
                  title: u.auto,
                  trailing: Switch(value: updateState.autoCheck, onChanged: (v) async => update.setAutoCheck(v)),
                  onTap: () async => update.setAutoCheck(!updateState.autoCheck),
                ),
              ],
              SmRow(
                title: s.license,
                trailing: const SmRowChevron(),
                onTap: () => showLicensePage(context: context, applicationName: 'Shuttle', applicationLegalese: s.licenseNote),
              ),
              SmRow(
                title: s.localsendSettings,
                subtitle: s.localsendSettingsNote,
                trailing: const SmRowChevron(),
                onTap: () async => context.push(() => const SmAdvancedPage()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Background receiving": per-item explanations with one-tap fixes (Android only).
class _BackgroundPage extends StatefulWidget {
  const _BackgroundPage();

  @override
  State<_BackgroundPage> createState() => _BackgroundPageState();
}

class _BackgroundPageState extends State<_BackgroundPage> with WidgetsBindingObserver {
  PermissionStatus? _notification;
  PermissionStatus? _battery;
  bool _xiaomi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // ignore: discarded_futures
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Re-read the status when coming back from the system settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // ignore: discarded_futures
      _refresh();
    }
  }

  Future<void> _refresh() async {
    try {
      final notification = await Permission.notification.status;
      final battery = await Permission.ignoreBatteryOptimizations.status;
      final xiaomi = await android_channel.isXiaomiAndroid();
      if (!mounted) return;
      setState(() {
        _notification = notification;
        _battery = battery;
        _xiaomi = xiaomi;
      });
    } catch (_) {
      // If it can't be read, show no status
    }
  }

  Future<void> _openMiui(Future<String> Function() open) async {
    final opened = await open();
    if (opened == 'appDetails' && mounted) {
      showNotice(context, t.shareme.settings.openedAppDetails);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = t.shareme.settings;
    return SmScaffold(
      appBar: AppBar(title: Text(s.background)),
      body: SmPageList(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          SmRowGroup(
            children: [
              if (_notification != null)
                _StatusRow(
                  title: s.notifications,
                  ok: _notification!.isGranted,
                  okText: s.notificationsOn,
                  notOkText: s.notificationsOff,
                  onTap: _notification!.isGranted
                      ? null
                      : () async {
                          if (_notification == PermissionStatus.permanentlyDenied) {
                            await openAppSettings();
                          } else {
                            await Permission.notification.request();
                          }
                          await _refresh();
                        },
                ),
              if (_battery != null)
                _StatusRow(
                  title: s.battery,
                  ok: _battery!.isGranted,
                  okText: s.batteryOn,
                  notOkText: s.batteryOff,
                  onTap: _battery!.isGranted
                      ? null
                      : () async {
                          // Not permission_handler's request: on Xiaomi it pops up an app chooser instead; see MainActivity
                          await android_channel.requestIgnoreBatteryOptimizationsAndroid();
                          await _refresh();
                        },
                ),
              if (_xiaomi) ...[
                SmRow(
                  lead: const SmIconTile(icon: LucideIcons.rocket),
                  title: s.autostart,
                  trailing: const _External(),
                  onTap: () async => _openMiui(android_channel.openAutostartSettingsAndroid),
                ),
                SmRow(
                  lead: const SmIconTile(icon: LucideIcons.batteryCharging),
                  title: s.powerSaver,
                  trailing: const _External(),
                  onTap: () async => _openMiui(android_channel.openBatterySaverSettingsAndroid),
                ),
              ],
            ],
          ),
          if (_xiaomi) SmRowNote(s.backgroundPageNote),
          SmRowNote(s.backgroundLimit),
        ],
      ),
    );
  }
}

/// Single choice in a bottom sheet (theme etc.).
class _ChoiceSheet<T> extends StatelessWidget {
  final String title;
  final T current;
  final Map<T, String> options;

  const _ChoiceSheet({required this.title, required this.current, required this.options});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
              child: Text(title, style: ShareMeText.title.copyWith(color: c.ink, fontSize: 18)),
            ),
            for (final e in options.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 22),
                leading: Icon(e.key == current ? LucideIcons.circleCheck : LucideIcons.circle, color: e.key == current ? c.accent : c.ink3),
                title: Text(
                  e.value,
                  style: ShareMeText.body.copyWith(color: c.ink, fontWeight: FontWeight.w500),
                ),
                onTap: () => Navigator.of(context).pop(e.key),
              ),
          ],
        ),
      ),
    );
  }
}

enum _ReceiveMode { favorites, ask, all }

bool _allVerified(List<FavoriteDevice> mine, Set<String> verified) => mine.every((d) => verified.contains(d.fingerprint));

/// The three "When files arrive" options. "Accept from every device" spells out its risk in amber.
class _ReceiveModeSheet extends StatelessWidget {
  final _ReceiveMode current;

  /// None of "my devices" would still have to ask
  final bool allVerified;

  const _ReceiveModeSheet({required this.current, required this.allVerified});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final s = t.shareme.settings;
    Widget option(_ReceiveMode mode, String title, {String? warn}) {
      final selected = mode == current;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 22),
        leading: Icon(selected ? LucideIcons.circleCheck : LucideIcons.circle, color: selected ? c.accent : c.ink3),
        title: Text(
          title,
          style: ShareMeText.body.copyWith(color: c.ink, fontWeight: FontWeight.w500),
        ),
        subtitle: warn == null ? null : Text(warn, style: ShareMeText.meta.copyWith(color: c.warn)),
        onTap: () => Navigator.of(context).pop(mode),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
              child: Text(s.whenReceiving, style: ShareMeText.title.copyWith(color: c.ink, fontSize: 18)),
            ),
            option(_ReceiveMode.favorites, allVerified ? s.modeFavorites : s.modeVerified),
            option(_ReceiveMode.ask, s.modeAsk),
            option(_ReceiveMode.all, s.modeAll, warn: s.modeAllWarn),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Widgets ─────────────────────────

/// An item whose real status can be read: a green check when OK, otherwise an amber warning + tap to fix it.
class _StatusRow extends StatelessWidget implements SmHasLead {
  final String title;
  final bool ok;
  final String okText;
  final String notOkText;
  final VoidCallback? onTap;

  const _StatusRow({required this.title, required this.ok, required this.okText, required this.notOkText, required this.onTap});

  @override
  bool get hasLead => true;

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return SmRow(
      lead: ok
          ? SmIconTile(icon: LucideIcons.check, color: c.ok)
          : SmIconTile(icon: LucideIcons.triangleAlert, color: c.warn, background: c.warnContainer),
      title: title,
      titleStyle: ok ? null : ShareMeText.body.copyWith(color: c.warn, fontWeight: FontWeight.w500, fontSize: 15.5),
      subtitle: ok ? okText : notOkText,
      subtitleColor: ok ? null : c.warn,
      trailing: onTap == null ? null : const _External(),
      onTap: onTap,
    );
  }
}

class _External extends StatelessWidget {
  const _External();

  @override
  Widget build(BuildContext context) => Icon(LucideIcons.externalLink, size: 18, color: context.sm.ink3);
}
