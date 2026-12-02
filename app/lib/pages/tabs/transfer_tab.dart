import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/pages/home_page.dart';
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/shareme_pair_host_page.dart';
import 'package:localsend_app/pages/shareme_pair_nearby_page.dart';
import 'package:localsend_app/pages/shareme_pair_scan_page.dart';
import 'package:localsend_app/pages/shareme_send_page.dart';
import 'package:localsend_app/pages/shareme_verify_device.dart';
import 'package:localsend_app/pages/tabs/send_tab.dart' show pickerOptions;
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/scan_facade.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/network/shareme_presence.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/confirm_remove_device.dart';
import 'package:localsend_app/widget/shareme/desktop_layout.dart';
import 'package:localsend_app/widget/shareme/device_address_dialog.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/progress_bar.dart';
import 'package:localsend_app/widget/shareme/rename_dialog.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart';
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
import 'package:localsend_app/widget/shareme/send_text_sheet.dart';
import 'package:localsend_app/widget/shareme/sm_card.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_status.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// Shuttle home page (the "Transfer" tab), in the warm-color design.
///
/// Phone, top to bottom: icon and wordmark, scan → Just received (within a day) → My devices → Nearby (only when devices
/// are found) → selected files → send dock.
/// PC: device column (My devices, Add device, Nearby) | drop zone + Just received.
/// Receiving always runs in the background; there is no separate receive page. Sending fully reuses LocalSend's
/// [sendTabVmProvider]; only the UI is replaced here.
class TransferTab extends StatefulWidget {
  const TransferTab({super.key});

  @override
  State<TransferTab> createState() => _TransferTabState();
}

class _TransferTabState extends State<TransferTab> with Refena, SmTabState {
  /// Offline devices in "My devices": when some devices are online and 2 or more are offline, the offline ones collapse
  /// into one "N more offline" row by default.
  bool _showOffline = false;

  /// Looks for devices if none are known
  @override
  void onTabShown() {
    ensureRef((ref) async {
      await ref.global.dispatchAsync(SendTabInitAction(context));
    });
  }

  Future<void> _rescan() async {
    ref.redux(nearbyDevicesProvider).dispatch(ClearFoundDevicesAction());
    // Shuttle: also ask "my devices" again, which looks for one that moved to a new address (shareme_presence.dart)
    unawaited(ref.global.dispatchAsync(CheckPresenceAction(force: true)));
    await ref.global.dispatchAsync(StartSmartScan());
  }

  /// Send dock: pick content → "Send to" sheet → send.
  Future<void> _pick(FilePickerOption option) => pickAndSend(context, option);

  /// Tapping a device: opens the send page if a transfer is running, otherwise sends (LocalSend shows a picker first when
  /// nothing is selected).
  Future<void> _tapDevice(Device device, SendSessionState? session) async {
    if (session != null) {
      // Back to the foreground: otherwise a finished background send is removed automatically and "Delivered" never shows
      ref.notifier(sendProvider).setBackground(session.sessionId, false);
      await context.push(() => SmSendPage(sessionId: session.sessionId));
      return;
    }
    if (ref.read(selectedSendingFilesProvider).isEmpty) {
      // Nothing picked yet: ask what to send, then send it to this device right away
      final favorite = ref.read(favoritesProvider).firstWhereOrNull((f) => f.fingerprint == device.fingerprint);
      final option = await showSendOptions(
        context,
        name: favorite?.alias ?? device.alias,
        avatar: DeviceAvatar(deviceType: device.deviceType, size: 40, mine: favorite != null),
        options: _sendOptions(),
      );
      if (option == null || !mounted) return;
      if (option == FilePickerOption.text) {
        await rememberSendTarget(ref, device.fingerprint);
        if (!mounted) return;
        await showSendTextSheet(context, to: device.fingerprint);
        return;
      }
      await ref.global.dispatchAsync(PickFileAction(option: option, context: context));
      if (!mounted || ref.read(selectedSendingFilesProvider).isEmpty) return;
      // Picking may have taken a while: use the address the device has now
      await _sendSelectedTo(ref, sendTargetDevice(ref.read(sendTabVmProvider), device.fingerprint) ?? device);
      return;
    }
    await rememberSendTarget(ref, device.fingerprint);
    if (!mounted) return;
    await ref.read(sendTabVmProvider).onTapDevice(context, device);
  }

  /// Shuttle send queue: a row in "My devices" was tapped.
  /// - Online with nothing waiting, sending, or something picked: as before ([_tapDevice]).
  /// - Offline with something picked: it is queued for this device.
  /// - Otherwise "Waiting for X" opens (offline with nothing waiting: it explains that what is picked goes out once X is back).
  Future<void> _tapMine(FavoriteDevice f, Device? device, SendSessionState? session) async {
    final waiting = queuedFor(ref.read(sendQueueProvider), f.fingerprint).isNotEmpty;
    final picked = ref.read(selectedSendingFilesProvider).isNotEmpty;
    if (device != null && (session != null || picked || !waiting)) {
      await _tapDevice(device, session);
      return;
    }
    if (device == null && picked) {
      await rememberSendTarget(ref, f.fingerprint);
      await queueSelectionFor(ref, f);
      return;
    }
    final result = await showSendQueueSheet(context, fingerprint: f.fingerprint);
    if (result == SendQueueSheetResult.pick && mounted) await _pickAndQueue(f);
  }

  /// Asks what to send to an offline "my device", picks it and queues it (sends it right away if the device came back meanwhile)
  Future<void> _pickAndQueue(FavoriteDevice f) async {
    final option = await showSendOptions(
      context,
      name: f.alias,
      avatar: DeviceAvatar(deviceType: knownDeviceType(f.fingerprint), size: 40, mine: true, offline: true),
      options: _sendOptions(),
    );
    if (option == null || !mounted) return;
    await rememberSendTarget(ref, f.fingerprint);
    if (!mounted) return;
    if (option == FilePickerOption.text) {
      await showSendTextSheet(context, to: f.fingerprint);
      return;
    }
    await ref.global.dispatchAsync(PickFileAction(option: option, context: context));
    if (!mounted || ref.read(selectedSendingFilesProvider).isEmpty) return;
    final online = sendTargetDevice(ref.read(sendTabVmProvider), f.fingerprint);
    if (online != null) {
      await _sendSelectedTo(ref, online);
      return;
    }
    await queueSelectionFor(ref, f);
  }

  /// What can be sent, the usual things first
  static List<FilePickerOption> _sendOptions() {
    const order = [
      FilePickerOption.media,
      FilePickerOption.file,
      FilePickerOption.text,
      FilePickerOption.clipboard,
      FilePickerOption.folder,
      FilePickerOption.app,
    ];
    return order.where(pickerOptions.contains).toList();
  }

  Future<void> _deviceMenu(FavoriteDevice? favorite, Device? device) async {
    final add = favorite == null && device != null && device.ip != null;
    // Unverified devices in "My devices" get an extra "Verify this device" item: only verified ones are auto-accepted and auto-copied
    final verifyPage = favorite == null || verifiedFingerprints(ref.read(pairedDevicesProvider)).contains(favorite.fingerprint)
        ? null
        : verifyPageFor(peerType: knownDeviceType(favorite.fingerprint), online: device);
    final result = await showSmSheet<_MenuChoice>(
      context,
      maxWidth: 380,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (verifyPage != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(LucideIcons.shieldCheck),
                title: Text(t.shareme.home.verifyDevice),
                onTap: () => Navigator.of(context).pop(_MenuChoice.verify),
              ),
            // Shuttle: the name shown here for one of "my devices" can be changed any time, not only right after pairing
            if (favorite != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(LucideIcons.pencil),
                title: Text(t.shareme.settings.rename),
                onTap: () => Navigator.of(context).pop(_MenuChoice.rename),
              ),
            // Shuttle: for one of "my devices" that isn't found on its own (device_address_dialog.dart)
            if (favorite != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(LucideIcons.network),
                title: Text(t.shareme.home.enterAddress),
                onTap: () => Navigator.of(context).pop(_MenuChoice.address),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(add ? LucideIcons.plus : LucideIcons.unlink, color: add ? null : context.sm.warn),
              title: Text(
                add ? t.shareme.home.addToMine : t.shareme.home.removeFromMine,
                style: add ? null : ShareMeText.title.copyWith(color: context.sm.warn),
              ),
              onTap: () => Navigator.of(context).pop(_MenuChoice.addOrRemove),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (result == _MenuChoice.verify) {
      await context.push(verifyPage!);
      return;
    }
    if (result == _MenuChoice.rename) {
      final name = await showRenameDialog(context, current: favorite!.alias, hint: t.shareme.home.renameHint);
      if (name == null || !mounted) return;
      // Empty, or the device's own name, follows its own name again (renameMyDevice); offline its own name isn't known, so the
      // current one stays then
      renameMyDevice(ref, favorite.fingerprint, name, ownName: device?.alias ?? favorite.alias);
      return;
    }
    if (result == _MenuChoice.address) {
      final found = await showDeviceAddressDialog(context, favorite!);
      if (found != null && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(t.shareme.home.addressFound(name: favorite.alias))));
      }
      return;
    }
    if (add) {
      _addToMine(device);
    } else if (favorite != null) {
      if (!await confirmRemoveDevice(context, favorite.alias) || !mounted) return;
      ref.redux(favoritesProvider).dispatch(RemoveFavoriteAction(deviceFingerprint: favorite.fingerprint));
      ref.redux(pairedDevicesProvider).dispatch(RemovePairedRecordAction(favorite.fingerprint)); // drop its verification record too
    }
  }

  /// "Add" next to a nearby device: one tap adds it to "My devices" (unverified, so its transfers still ask; see
  /// [_deviceMenu] for verifying). Long-press a device row to remove it.
  void _addToMine(Device device) {
    final ip = device.ip;
    if (ip == null) return;
    ref
        .redux(favoritesProvider)
        .dispatch(AddFavoriteAction(FavoriteDevice.fromValues(fingerprint: device.fingerprint, ip: ip, port: device.port, alias: device.alias)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final vm = context.watch(sendTabVmProvider);
    final server = context.watch(serverProvider);
    final history = context.watch(receiveHistoryProvider);
    final sessions = context.watch(sendProvider);
    final transfers = context.watch(fileTransferProvider);

    final nearby = vm.nearbyDevices.toList();
    for (final d in nearby) {
      rememberDeviceType(d.fingerprint, d.deviceType);
    }
    final favorites = vm.favoriteDevices;
    final verified = verifiedFingerprints(context.watch(pairedDevicesProvider));
    final favoriteFingerprints = favorites.map((f) => f.fingerprint).toSet();
    final unpaired = nearby.where((d) => !favoriteFingerprints.contains(d.fingerprint)).toList();
    final batch = _latestBatch(history);
    // "Just received" only covers the last day; older items are in "History"
    final recent = batch != null && DateTime.now().difference(batch.first.timestamp) < const Duration(days: 1) ? batch : null;
    // One-tap send: with a default device (the only one of my devices online, or the last target when several are
    // online), show it and send to it right after content is picked
    final target = sendTargetDevice(vm, defaultSendTarget(vm, lastTarget: lastSendTarget(ref)));
    Future<void> changeTarget() async {
      final fp = await showChooseMyDeviceSheet(context, current: target?.fingerprint);
      if (fp == null || !mounted) return;
      await rememberSendTarget(ref, fp);
      if (mounted) setState(() {});
    }

    final queue = context.watch(sendQueueProvider);
    SendSessionState? activeSession(String fingerprint) => sessions.values.firstWhereOrNull(
      (s) => s.target.fingerprint == fingerprint && (s.status == SessionStatus.waiting || s.status == SessionStatus.sending),
    );

    // ── Sections shared by the phone layout and the three-column desktop layout ──

    List<Widget> justReceived() {
      if (recent == null) return const [];
      return [
        _SectionHeader(title: t.shareme.home.justReceived, note: () => formatAgo(recent.first.timestamp)),
        SmPressable(
          scale: 0.98,
          child: _RecentCard(
            frames: [
              for (final e in recent)
                FilmFrame(fileName: e.fileName, fileType: e.fileType, path: e.path, isMessage: e.isMessage, inGallery: e.savedToGallery),
            ],
            fromAlias: recent.first.senderAlias,
            totalBytes: recent.fold<int>(0, (s, e) => s + e.fileSize),
            // The "original" tag gets a check only if every file in the batch had its SHA-256 verified (old entries are null)
            verified: recent.every((e) => e.checksumVerified == true),
            onTap: () => context.redux(homePageControllerProvider).dispatch(ChangeTabAction(HomeTab.history)),
          ),
        ),
      ];
    }

    Widget mineRow(FavoriteDevice f, double avatarSize) {
      final device = nearby.firstWhereOrNull((d) => d.fingerprint == f.fingerprint);
      final session = activeSession(f.fingerprint);
      return _DeviceRow(
        avatar: DeviceAvatar(
          deviceType: device?.deviceType ?? knownDeviceType(f.fingerprint),
          size: avatarSize,
          mine: true,
          verified: verified.contains(f.fingerprint),
          offline: device == null,
        ),
        name: f.alias,
        device: device,
        unverified: !verified.contains(f.fingerprint),
        queued: queue.where((e) => e.targetFingerprint == f.fingerprint).fold(0, (n, e) => n + e.files.length),
        session: session,
        transfers: transfers,
        onTap: () async => _tapMine(f, device, session),
        onLongPress: () async => _deviceMenu(f, device),
      );
    }

    List<Widget> mineSection({required double avatarSize, VoidCallback? onScan, Widget? headerAction}) {
      final online = favorites.where((f) => nearby.any((d) => d.fingerprint == f.fingerprint)).toList();
      final offline = favorites.where((f) => !nearby.any((d) => d.fingerprint == f.fingerprint)).toList();
      final collapse = online.isNotEmpty && offline.length >= 2 && !_showOffline;
      return [
        _SectionHeader(title: t.shareme.home.myDevices, trailing: headerAction),
        if (favorites.isEmpty)
          _EmptyMine(onScan: onScan)
        else
          _Group(
            dividerIndent: 16 + avatarSize + 14,
            children: [
              for (final f in online) mineRow(f, avatarSize),
              if (collapse)
                _MoreRow(
                  text: t.shareme.home.offlineMore(n: offline.length),
                  indent: 16 + avatarSize + 14,
                  onTap: () => setState(() => _showOffline = true),
                )
              else
                for (final f in offline) mineRow(f, avatarSize),
            ],
          ),
      ];
    }

    List<Widget> nearbySection({required double avatarSize}) {
      if (unpaired.isEmpty) return const [];
      return [
        _SectionHeader(title: t.shareme.home.nearby),
        _Group(
          dividerIndent: 16 + avatarSize + 14,
          children: unpaired.map((d) {
            final session = activeSession(d.fingerprint);
            return _DeviceRow(
              avatar: DeviceAvatar(deviceType: d.deviceType, size: avatarSize),
              name: d.alias,
              device: d,
              showStatus: false,
              session: session,
              transfers: transfers,
              onTap: () async => _tapDevice(d, session),
              onLongPress: () async => _deviceMenu(null, d),
              // A PC seeing another PC: "Pair" (both sides compare 12 digits); other devices keep "Add"
              trailing: d.ip == null
                  ? null
                  : checkPlatformIsDesktop() && d.deviceType == DeviceType.desktop
                  ? _AddButton(
                      icon: LucideIcons.link,
                      label: t.shareme.pair.nearbyButton,
                      onTap: () async => context.push(() => SmPairNearbyPage(device: d)),
                    )
                  : _AddButton(onTap: () => _addToMine(d)),
            );
          }).toList(),
        ),
      ];
    }

    final selectionBar = vm.selectedFiles.isEmpty
        ? null
        : _SelectionBar(
            count: vm.selectedFiles.length,
            bytes: vm.selectedFiles.fold<int>(0, (sum, f) => sum + f.size),
            onClear: () => context.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction()),
          );

    // Only shown while receiving is off (server not running); normally there is no "Nearby devices can find you" line
    final receiveOff = server == null ? const _ReceiveOff() : null;

    // ── PC: three columns (the navigation rail lives in HomePage) → device column 300 | content ──
    if (useDesktopLayout(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 300,
            child: ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              children: [
                ?receiveOff,
                ...mineSection(
                  avatarSize: 40,
                  // PCs have no pull-to-refresh, so a small refresh button sits right of the title
                  headerAction: _HeaderIcon(icon: LucideIcons.refreshCw, tooltip: t.shareme.home.refresh, onTap: _rescan),
                ),
                _AddDeviceLink(onTap: () async => context.push(() => const SmPairHostPage())),
                ...nearbySection(avatarSize: 40),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final recentRow = justReceived();
                // The drop zone takes whatever height is left (the recent card needs about 130), so the window has no empty half
                final zone = math.max(280.0, box.maxHeight - 16 - 20 - (recentRow.isEmpty ? 0 : 130) - (selectionBar == null ? 0 : 72));
                return ListView(
                  padding: const EdgeInsets.only(top: 16, bottom: 20) + EdgeInsets.symmetric(horizontal: smSideInset(box.maxWidth, maxWidth: 1100)),
                  children: [
                    ?selectionBar,
                    _DropZone(
                      height: zone,
                      // Use the name from "My devices" (it may have been renamed) to match the list on the left, not the peer's own name
                      targetName: target == null
                          ? null
                          : (favorites.firstWhereOrNull((f) => f.fingerprint == target.fingerprint)?.alias ?? target.alias),
                      onFiles: () async => pickAndSend(context, FilePickerOption.file),
                      onFolder: () async => pickAndSend(context, FilePickerOption.folder),
                      onText: () async => showSendTextSheet(context),
                    ),
                    ...recentRow,
                  ],
                );
              },
            ),
          ),
        ],
      );
    }

    // ── Phone ──
    // A narrow PC window also uses this phone layout; PCs don't scan (no camera permission on macOS) but show a QR code
    // instead, like "Add device" in Settings.
    Future<void> openScan() async => context.push(() => checkPlatformIsDesktop() ? const SmPairHostPage() : const SmPairScanPage());
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: c.accent,
            backgroundColor: c.group,
            onRefresh: _rescan,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                _TopBar(onScan: openScan),
                ?receiveOff,
                // Sections that come and go open up smoothly; a new batch fades in over the old one
                SmReveal(
                  child: recent == null ? null : Column(key: ValueKey(recent.first.id), children: justReceived()),
                ),
                // A single device gets a larger avatar, so the home screen doesn't look empty
                ...mineSection(avatarSize: favorites.length == 1 ? 64 : 50, onScan: openScan),
                SmReveal(
                  child: unpaired.isEmpty ? null : Column(children: nearbySection(avatarSize: 46)),
                ),
              ],
            ),
          ),
        ),
        ?selectionBar,
        _SendDock(
          target: target,
          onChangeTarget: changeTarget,
          onMedia: () async => _pick(FilePickerOption.media),
          onFile: () async => _pick(FilePickerOption.file),
          onText: () async => showSendTextSheet(context), // send-text sheet
        ),
      ],
    );
  }
}

/// The latest received batch: the newest entry plus consecutive entries from the same sender within 2 minutes of each other.
List<ReceiveHistoryEntry>? _latestBatch(List<ReceiveHistoryEntry> history) {
  // Photos, videos and files only; received text / links are in "History"
  final files = history.where((e) => !e.isMessage).toList();
  if (files.isEmpty) return null;
  final sorted = files..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  final batch = <ReceiveHistoryEntry>[sorted.first];
  for (final e in sorted.skip(1)) {
    final prev = batch.last;
    if (e.senderAlias != prev.senderAlias || prev.timestamp.difference(e.timestamp).inMinutes >= 2) break;
    batch.add(e);
  }
  return batch;
}

/// Pick content → "Send to" sheet → send. Shared by the home page send dock and the "History" empty-state button.
Future<void> pickAndSend(BuildContext context, FilePickerOption option) async {
  final ref = context.ref;
  final effective = pickerOptions.contains(option) ? option : FilePickerOption.file;
  await ref.global.dispatchAsync(PickFileAction(option: effective, context: context));
  if (!context.mounted) return;
  await chooseTargetAndSend(context);
}

/// After content is picked: sends straight to the default device ([defaultSendTarget]) if there is one; otherwise shows
/// "Send to". Files dropped onto the PC window also come through here.
///
/// [confirm]: always show "Send to", so the user taps once before anything is sent. Used for content shared in from other
/// apps: any app on the phone can share text or files to Shuttle, and these used to go straight to the default device,
/// where the PC treated them as coming from "My devices": text went to the clipboard and files were saved automatically.
Future<void> chooseTargetAndSend(BuildContext context, {bool confirm = false}) async {
  final ref = context.ref;
  final files = ref.read(selectedSendingFilesProvider);
  if (files.isEmpty) return;
  final vm = ref.read(sendTabVmProvider);
  final direct = confirm ? null : sendTargetDevice(vm, defaultSendTarget(vm, lastTarget: lastSendTarget(ref)));
  if (direct != null) {
    await _sendSelectedTo(ref, direct);
    return;
  }
  final device = await showSendTargetSheet(
    context,
    count: files.length,
    bytes: files.fold<int>(0, (a, f) => a + f.size),
    // The peer doesn't have Shuttle: fall back to LocalSend's existing "share via link" (downloaded in a browser)
    onShareLink: () async => context.push(() => WebSharePage(files: files)),
  );
  if (device == null || !context.mounted) return; // sheet dismissed: keep the selection so a device row can still send it
  await rememberSendTarget(ref, device.fingerprint);
  if (!context.mounted) return;
  // Shuttle send queue: an offline "my device" was picked: queue it, it goes out once the device is back
  final offlineMine = sendTargetDevice(ref.read(sendTabVmProvider), device.fingerprint) == null
      ? ref.read(favoritesProvider).firstWhereOrNull((f) => f.fingerprint == device.fingerprint)
      : null;
  if (offlineMine != null) {
    await queueSelectionFor(ref, offlineMine);
    return;
  }
  // Must read the latest vm: the vm captured on tap still has no selected files, and sending with it would show "Add
  // files" once more
  await ref.read(sendTabVmProvider).onTapDevice(context, device);
}

/// Shuttle send queue: queues the current selection for [favorite] (offline) and clears it, as sending does
Future<void> queueSelectionFor(Ref ref, FavoriteDevice favorite) async {
  final files = ref.read(selectedSendingFilesProvider);
  if (files.isEmpty) return;
  final entry = await queueAndTell(ref, fingerprint: favorite.fingerprint, alias: favorite.alias, files: files);
  if (entry != null) ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction());
}

/// Starts sending the current selection directly. Not vm.onTapDevice: it uses the selection snapshot from when the vm was
/// built, which lacks the content just added, so it would show "Add to selection" once more.
Future<void> _sendSelectedTo(Ref ref, Device device) async {
  final files = ref.read(selectedSendingFilesProvider);
  ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction()); // don't leave "N selected" on the home page
  await rememberSendTarget(ref, device.fingerprint);
  await ref.notifier(sendProvider).startSession(target: device, files: files, background: false);
}

/// Sends the clipboard contents (text, image or files) to "My devices" (used by the PC tray menu and the phone's quick
/// settings tile). With a default device (the only one of my devices online, or the last target when several are online)
/// it sends directly, otherwise it shows "Send to". Devices may not be found yet right after the app opens, so it waits
/// up to 5 s.
Future<void> sendClipboard(BuildContext context) async {
  final ref = context.ref;
  ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction());
  await ref.global.dispatchAsync(PickFileAction(option: FilePickerOption.clipboard, context: context));
  if (!context.mounted) return;
  if (ref.read(selectedSendingFilesProvider).isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.shareme.text.clipEmpty)));
    return;
  }
  final last = lastSendTarget(ref);
  var vm = ref.read(sendTabVmProvider);
  var target = defaultSendTarget(vm, lastTarget: last);
  for (var i = 0; target == null && i < 10; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    vm = ref.read(sendTabVmProvider);
    target = defaultSendTarget(vm, lastTarget: last);
  }
  if (!context.mounted) return;
  final device = sendTargetDevice(vm, target);
  if (device == null) {
    await chooseTargetAndSend(context);
    return;
  }
  await _sendSelectedTo(ref, device);
}

// ───────────────────────── Widgets ─────────────────────────

/// Top bar: app icon + wordmark + scan button (a small card), 64 high.
class _TopBar extends StatelessWidget {
  final VoidCallback onScan;

  const _TopBar({required this.onScan});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.only(left: 20, right: 16),
        child: Row(
          children: [
            const SmAppLogo(size: 36),
            const SizedBox(width: 12),
            Text('Shuttle', style: ShareMeText.brand.copyWith(color: c.ink, fontSize: 24)),
            const Spacer(),
            Tooltip(
              message: t.shareme.home.scanToPair,
              excludeFromSemantics: true,
              child: Semantics(
                container: true,
                button: true,
                label: t.shareme.home.scanToPair,
                child: SmPressable(
                  scale: 0.92,
                  child: DecoratedBox(
                    decoration: smCardDecoration(c, radius: 16),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: onScan,
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Icon(LucideIcons.scanQrCode, color: c.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A banner that only appears when something is wrong (currently only "receiving is off").
/// Receiving is off. Not said at once: while the app starts it is off for an instant.
class _ReceiveOff extends StatefulWidget {
  const _ReceiveOff();

  @override
  State<_ReceiveOff> createState() => _ReceiveOffState();
}

class _ReceiveOffState extends State<_ReceiveOff> {
  late final Timer _timer;
  var _shown = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () => setState(() => _shown = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _shown ? _Banner(text: t.shareme.home.meHidden) : const SizedBox.shrink();
}

class _Banner extends StatelessWidget {
  final String text;

  const _Banner({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: c.warnContainer, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(LucideIcons.wifiOff, size: 18, color: c.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: ShareMeText.meta.copyWith(color: c.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section header: title on the left (ink2); on the right, an optional small gray note (e.g. "12 h ago") or a small button.
class _SectionHeader extends StatelessWidget {
  final String title;
  final String Function()? note;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.note, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 18, trailing == null ? 22 : 12, 8),
      child: Row(
        children: [
          Text(title, style: ShareMeText.section.copyWith(color: c.ink2)),
          const Spacer(),
          if (note != null) SmTicking(note!, style: ShareMeText.meta.copyWith(color: c.ink2)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Grouped list: white card (dark gray in dark mode), radius 22, soft shadow, 16 from the screen edge; the 1px row
/// dividers start where the text starts.
class _Group extends StatelessWidget {
  final List<Widget> children;
  final double dividerIndent;

  const _Group({required this.children, this.dividerIndent = 76});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SmCard(
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, indent: dividerIndent, color: c.line),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// No "My devices" yet: a title, one line on how to add one, and on phones a "Scan to pair" button.
class _EmptyMine extends StatelessWidget {
  final VoidCallback? onScan;

  const _EmptyMine({this.onScan});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return _Group(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          child: Column(
            children: [
              const DeviceAvatar(size: 52, icon: LucideIcons.monitorSmartphone),
              const SizedBox(height: 14),
              Text(
                t.shareme.home.emptyTitle,
                style: ShareMeText.title.copyWith(color: c.ink),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                t.shareme.home.emptyBody,
                style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              if (onScan != null) ...[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: onScan,
                  icon: const Icon(LucideIcons.scanQrCode, size: 18),
                  label: Text(t.shareme.home.scanToPair),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// "N more offline": tap to show them all.
class _MoreRow extends StatelessWidget {
  final String text;
  final double indent;
  final VoidCallback onTap;

  const _MoreRow({required this.text, required this.indent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: EdgeInsets.only(left: indent, right: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(text, style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: 14)),
              ),
              Icon(LucideIcons.chevronDown, size: 20, color: c.ink3),
            ],
          ),
        ),
      ),
    );
  }
}

enum _MenuChoice { addOrRemove, verify, address, rename }

/// Device row: "avatar | name and status | trailing control"; during a transfer, a transfer block expands under the name.
/// The status only says "Online / Online · remote / Offline"; verified devices get a small green check at the avatar's
/// bottom right, unverified ones get "· Not verified" after the status.
class _DeviceRow extends StatelessWidget {
  final Widget avatar;
  final String name;
  final Device? device;
  final SendSessionState? session;
  final FileTransferNotifier transfers;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  /// Nearby devices are online by definition, so no status is shown
  final bool showStatus;

  /// An unverified device in "My devices" (its transfers aren't auto-accepted)
  final bool unverified;

  /// Items waiting for it in the send queue
  final int queued;

  const _DeviceRow({
    required this.avatar,
    required this.name,
    required this.device,
    required this.session,
    required this.transfers,
    required this.onTap,
    this.onLongPress,
    this.trailing,
    this.showStatus = true,
    this.unverified = false,
    this.queued = 0,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final online = device != null;
    // Found via Tailscale (or WebRTC across networks): say "remote", a hint that the speed depends on both networks
    final remote = device?.signalingId != null || isTailscaleIp(device?.ip);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      // Shuttle: on the PC the device menu opens with a right click as well (holding the mouse button down isn't obvious)
      onSecondaryTap: onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            avatar,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: ShareMeText.deviceName.copyWith(color: online ? c.ink : c.ink2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showStatus && session == null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (online) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: c.ok,
                              shape: BoxShape.circle,
                              boxShadow: Theme.of(context).brightness == Brightness.dark
                                  ? [BoxShadow(color: c.ok.withValues(alpha: 0.7), blurRadius: 6)]
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            (!online
                                    ? t.shareme.home.offline
                                    : remote
                                    ? t.shareme.home.viaTailscale
                                    : t.shareme.home.sameWifi) +
                                (queued > 0 ? ' · ${t.shareme.home.queued(n: queued)}' : '') +
                                (unverified ? ' · ${t.shareme.home.unverified}' : ''),
                            style: ShareMeText.meta.copyWith(color: c.ink2),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (session != null) _TransferBlock(session: session!, transfers: transfers),
                ],
              ),
            ),
            // Keep a gap when the name fills the row exactly (a long name used to run into the "Pair" button)
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 10), child: trailing!)
            else
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(LucideIcons.chevronRight, size: 20, color: c.ink3),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Add" next to a nearby device ("Pair" when a PC sees another PC).
class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final String? label;

  const _AddButton({required this.onTap, this.icon = LucideIcons.plus, this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    // Taps just beside the pill count too: otherwise they would hit the row, which sends
    return Semantics(
      container: true,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true, // the pill inside is the button for screen readers
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Material(
            color: c.tonal,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: c.ink),
                    const SizedBox(width: 4),
                    Text(label ?? t.shareme.home.add, style: ShareMeText.label.copyWith(color: c.ink, fontSize: 14)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Transfer block under a device's name: progress bar and percentage, time left and speed.
class _TransferBlock extends StatelessWidget {
  final SendSessionState session;
  final FileTransferNotifier transfers;

  const _TransferBlock({required this.session, required this.transfers});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    var total = 0;
    var current = 0;
    for (final f in session.files.values) {
      if (transfers.getStatus(sessionId: session.sessionId, fileId: f.file.id) == FileStatus.skipped) continue;
      total += f.file.size;
      current += (transfers.getProgress(sessionId: session.sessionId, fileId: f.file.id) * f.file.size).round();
    }
    final waiting = session.status == SessionStatus.waiting;
    final ratio = total == 0 ? 0.0 : (current / total).clamp(0.0, 1.0);
    final start = session.startTime;
    final elapsedMs = start == null ? 0 : DateTime.now().millisecondsSinceEpoch - start;
    final speed = elapsedMs > 500 ? current / (elapsedMs / 1000) : 0.0;
    final remaining = speed > 0 ? Duration(seconds: ((total - current) / speed).round()) : null;

    final caption = waiting
        // Checksums are computed before the request goes out, so it isn't "waiting for acceptance" yet
        ? (session.hashedFileCount < session.files.length
              ? t.shareme.send.preparing(curr: session.hashedFileCount, n: session.files.length)
              : t.shareme.home.waiting(n: session.files.length))
        : formatPace(left: remaining, speed: speed);
    return Padding(
      padding: const EdgeInsets.only(top: 9, right: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SmProgressBar(value: waiting ? null : ratio, height: 7)),
              if (!waiting) ...[
                const SizedBox(width: 10),
                Text(
                  '${(ratio * 100).floor()}%',
                  style: ShareMeText.data.copyWith(color: c.ink, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          const SizedBox(height: 5),
          Text(
            caption,
            style: ShareMeText.meta.copyWith(color: c.ink2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// "Just received" card: thumbnails (up to 3 stacked) + "N items · size" + "From `name`" + an "original" tag. Tapping it
/// opens "History".
class _RecentCard extends StatelessWidget {
  final List<FilmFrame> frames;
  final String fromAlias;
  final int totalBytes;
  final bool verified;
  final VoidCallback onTap;

  const _RecentCard({required this.frames, required this.fromAlias, required this.totalBytes, required this.verified, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return _Group(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                _ThumbStack(frames: frames),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${t.shareme.home.edgeCount(n: frames.length)} · ${formatSize(totalBytes)}',
                        style: ShareMeText.title.copyWith(color: c.ink, fontSize: 15.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              t.shareme.home.fromName(name: fromAlias),
                              style: ShareMeText.meta.copyWith(color: c.ink2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          OriginalChip(verified: verified),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 20, color: c.ink3),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Up to 3 stacked thumbnails (the first on top); a single-item batch is one 60 square.
class _ThumbStack extends StatelessWidget {
  final List<FilmFrame> frames;

  const _ThumbStack({required this.frames});

  static const _size = 60.0;
  static const _step = 16.0;

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final shown = frames.take(3).toList();
    final stacked = shown.length > 1;
    return SizedBox(
      width: _size + (shown.length - 1) * _step,
      height: _size,
      child: Stack(
        children: [
          for (var i = shown.length - 1; i >= 0; i--)
            Positioned(
              left: i * _step,
              top: 0,
              child: Container(
                decoration: stacked
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Color.alphaBlend(c.cardTop, c.bgTop), width: 2),
                      )
                    : null,
                child: FileThumb(frame: shown[i], size: stacked ? _size - 4 : _size, radius: 14),
              ),
            ),
        ],
      ),
    );
  }
}

/// Selected-files bar (above the send dock).
class _SelectionBar extends StatelessWidget {
  final int count;
  final int bytes;
  final VoidCallback onClear;

  const _SelectionBar({required this.count, required this.bytes, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: smCardDecoration(c, radius: ShareMeSize.radiusButton),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.shareme.home.selected(n: count, size: formatSize(bytes)),
                      style: ShareMeText.title.copyWith(color: c.ink, fontSize: 15),
                    ),
                    Text(t.shareme.home.selectedHint, style: ShareMeText.meta.copyWith(color: c.ink2)),
                  ],
                ),
              ),
              TextButton(onPressed: onClear, child: Text(t.shareme.home.clear)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Send dock: "warm primary button | 74 | 74", 56 high, radius 18, pinned above the navigation bar.
/// With a default device, a "Send to [avatar] name ▾" pill above it says who picked content goes to; tap it to switch.
class _SendDock extends StatelessWidget {
  final Device? target;
  final VoidCallback onChangeTarget;
  final VoidCallback onMedia;
  final VoidCallback onFile;
  final VoidCallback onText;

  const _SendDock({
    required this.target,
    required this.onChangeTarget,
    required this.onMedia,
    required this.onFile,
    required this.onText,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final target = this.target;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, target == null ? 6 : 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (target != null) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true, // the pill inside is the button for screen readers
              onTap: onChangeTarget,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: DecoratedBox(
                  decoration: smCardDecoration(c, radius: ShareMeSize.radiusPill),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onChangeTarget,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(t.shareme.home.sendTo, style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: 13.5)),
                            const SizedBox(width: 8),
                            DeviceAvatar(deviceType: target.deviceType, size: 22, mine: true),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                target.alias,
                                style: ShareMeText.label.copyWith(color: c.ink, fontSize: 13.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(LucideIcons.chevronDown, size: 16, color: c.ink2),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
          ],
          _dockButtons(),
        ],
      ),
    );
  }

  Widget _dockButtons() {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: onMedia,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16), minimumSize: const Size(64, 62)),
            icon: const Icon(LucideIcons.images, size: 21),
            // Scales down instead of truncating when the system font size is larger (e.g. 1.25x)
            label: FittedBox(fit: BoxFit.scaleDown, child: Text(t.shareme.home.sendMedia, maxLines: 1)),
          ),
        ),
        const SizedBox(width: 10),
        _DockButton(icon: LucideIcons.file, label: t.shareme.home.file, onTap: onFile),
        const SizedBox(width: 10),
        _DockButton(icon: LucideIcons.type, label: t.shareme.home.text, onTap: onText),
      ],
    );
  }
}

class _DockButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DockButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final radius = BorderRadius.circular(ShareMeSize.radiusButton);
    return SmPressable(
      scale: 0.95,
      child: DecoratedBox(
        decoration: smCardDecoration(c, radius: ShareMeSize.radiusButton),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: SizedBox(
              width: 74,
              height: 62,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: c.ink),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: ShareMeText.labelSm.copyWith(color: c.ink, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop drop zone: card with a warm light behind the glossy upload icon + a title + "or press Ctrl+V to send the clipboard" +
/// three small buttons.
/// - While dragging over: accent border, light warm background, "Release, then choose who to send to"; nothing jumps.
///   The OS doesn't say how many files or how big while dragging (desktop_drop only gives the file list on drop), so no
///   count is shown.
/// - "Drop onto a device on the left to send directly" isn't done yet: each row would need its own drop target, which
///   would compete with the window-wide one; left for later.
class _DropZone extends StatelessWidget {
  /// With a default device the title says "Drop here to send to `name`" (dropping sends right away)
  final String? targetName;
  final double height;
  final VoidCallback onFiles;
  final VoidCallback onFolder;
  final VoidCallback onText;

  const _DropZone({required this.targetName, required this.height, required this.onFiles, required this.onFolder, required this.onText});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return ValueListenableBuilder<bool>(
      valueListenable: shareMeDragActive,
      builder: (context, active, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          // The height follows the window at once; only the colors are animated
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(decoration: smCardDecoration(c, radius: ShareMeSize.radiusGroup)),
                // Faded in on top: blending the card's translucent color into this one would flash light gray halfway in dark mode
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  opacity: active ? 1 : 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(ShareMeSize.radiusGroup),
                      border: Border.all(color: c.accent, width: 2),
                    ),
                  ),
                ),
                // A soft warm light behind the icon
                SmGlow(
                  color: c.glow1.withValues(alpha: c.glow1.a * 0.45),
                  center: const Alignment(0, -0.42),
                  radius: 0.75,
                  corner: ShareMeSize.radiusGroup - 1,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: active ? 1 : 0),
                        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        // Everything keeps its place while a file is dragged over; the buttons only fade and the icon and title glide to
                        // the middle, so nothing jumps
                        builder: (context, v, _) => Transform.translate(
                          offset: Offset(0, 46 * v),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.scale(scale: 1 + 0.14 * v, child: _DropIcon(active ? LucideIcons.download : LucideIcons.upload)),
                              const SizedBox(height: 18),
                              SmSwap(
                                duration: const Duration(milliseconds: 280),
                                alignment: Alignment.center,
                                child: Text(
                                  targetName == null
                                      ? (active ? t.shareme.home.dropActive : t.shareme.home.dropTitle)
                                      : (active ? t.shareme.home.dropActiveTo(name: targetName!) : t.shareme.home.dropTitleTo(name: targetName!)),
                                  key: ValueKey(active),
                                  style: ShareMeText.title.copyWith(color: c.ink, fontSize: 21, height: 28 / 21, fontWeight: FontWeight.w700),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              IgnorePointer(
                                ignoring: active,
                                child: ExcludeSemantics(
                                  excluding: active,
                                  child: Opacity(
                                    opacity: (1 - v * 1.6).clamp(0.0, 1.0),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(height: 6),
                                        Text(
                                          checkPlatform([TargetPlatform.macOS]) ? t.shareme.home.dropHintMac : t.shareme.home.dropHint,
                                          style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: 14),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 22),
                                        // One row at every width: a narrow window makes the buttons a little smaller
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            children: [
                                              FilledButton.icon(
                                                onPressed: onFiles,
                                                style: FilledButton.styleFrom(
                                                  minimumSize: const Size(64, 46),
                                                  padding: const EdgeInsets.symmetric(horizontal: 22),
                                                ),
                                                icon: const Icon(LucideIcons.file, size: 18),
                                                label: Text(t.shareme.home.pickFiles),
                                              ),
                                              const SizedBox(width: 10),
                                              _TonalChipButton(icon: LucideIcons.folder, label: t.shareme.home.pickFolder, onTap: onFolder),
                                              const SizedBox(width: 10),
                                              _TonalChipButton(icon: LucideIcons.type, label: t.shareme.home.sendTextOrLink, onTap: onText),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The drop zone's round icon: brand gradient with a glossy upper edge, like the device avatars and the app icon.
class _DropIcon extends StatelessWidget {
  final IconData icon;

  const _DropIcon(this.icon);

  static const _size = 72.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        gradient: ShareMeGradients.brand,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: ShareMeGradients.glow.withValues(alpha: 0.42),
            blurRadius: 26,
            spreadRadius: -8,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: _size * 0.12,
            right: _size * 0.12,
            top: _size * 0.04,
            height: _size * 0.46,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_size * 0.4),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white.withValues(alpha: 0.36), Colors.white.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            // Out first, then in: two arrows on top of each other would look like a third icon
            switchInCurve: const Interval(0.5, 1),
            switchOutCurve: const Interval(0.5, 1),
            child: Icon(icon, key: ValueKey(icon), size: 30, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _TonalChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _TonalChipButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(minimumSize: const Size(64, 46), padding: const EdgeInsets.symmetric(horizontal: 18)),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

/// "+ Add device" in the desktop device column (opens the QR code page for a phone to scan).
class _AddDeviceLink extends StatelessWidget {
  final VoidCallback onTap;

  const _AddDeviceLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 16, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onTap,
          icon: Icon(LucideIcons.plus, size: 18, color: c.ink2),
          label: Text(t.shareme.home.addDevice, style: ShareMeText.label.copyWith(color: c.ink2, fontSize: 14)),
        ),
      ),
    );
  }
}

/// Small icon button right of a section title ("Refresh" on the PC).
class _HeaderIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderIcon({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.standard,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 28),
      iconSize: 17,
      icon: Icon(icon, color: c.ink3),
    );
  }
}
