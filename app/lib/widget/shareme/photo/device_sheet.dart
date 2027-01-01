import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/pages/shareme_pair_host_page.dart';
import 'package:localsend_app/pages/shareme_pair_nearby_page.dart';
import 'package:localsend_app/pages/shareme_pair_scan_page.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/network/scan_facade.dart';
import 'package:localsend_app/provider/network/shareme_presence.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:localsend_app/widget/shareme/device_avatar.dart' show knownDeviceType;
import 'package:localsend_app/widget/shareme/device_menu.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart';
import 'package:localsend_app/widget/shareme/sm_menu.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// "Send to": my devices, then others nearby, then adding one. Returns the one picked (its fingerprint). Looks for devices again each
/// time it opens. With [below] it hangs below that button (in window coordinates) instead of covering the page.
Future<String?> showDeviceSheet(BuildContext context, {required String? current, Rect? below}) {
  if (below != null) {
    return showSmPanel<String>(
      context,
      below: below,
      width: 380,
      builder: (_) => _DeviceSheet(current: current, small: true),
    );
  }
  return showSmSheet<String>(context, maxWidth: 480, scroll: false, builder: (_) => _DeviceSheet(current: current));
}

class _DeviceSheet extends StatefulWidget {
  final String? current;

  /// For a mouse
  final bool small;

  const _DeviceSheet({required this.current, this.small = false});

  @override
  State<_DeviceSheet> createState() => _DeviceSheetState();
}

class _DeviceSheetState extends State<_DeviceSheet> with Refena {
  bool _looking = true;

  @override
  void initState() {
    super.initState();
    ensureRef((_) => unawaited(_look()));
  }

  Future<void> _look() async {
    if (mounted) setState(() => _looking = true);
    try {
      // Keeps the list: a device that is there stays there while it is asked again
      unawaited(ref.global.dispatchAsync(CheckPresenceAction(force: true)));
      await Future.wait([
        ref.global.dispatchAsync(StartSmartScan()),
        // Long enough to be seen
        Future<void>.delayed(const Duration(milliseconds: 1500)),
      ]);
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _openQueue(String fingerprint) async {
    final result = await showSendQueueSheet(context, fingerprint: fingerprint);
    // "Add more": back on the home screen, with this device picked
    if (result == SendQueueSheetResult.pick && mounted) Navigator.of(context).pop(fingerprint);
  }

  /// A phone scans the code that a PC shows
  Future<void> _add() => _openPage(() => checkPlatformIsDesktop() ? const SmPairHostPage() : const SmPairScanPage());

  /// Two PCs have no camera: they pair over the network
  Future<void> _pair(Device device) => _openPage(() => SmPairNearbyPage(device: device));

  static bool _canPair(Device device) => checkPlatformIsDesktop() && device.deviceType == DeviceType.desktop;

  /// Over the home screen, not over this sheet
  Future<void> _openPage(Widget Function() page) async {
    final navigator = Routerino.context;
    Navigator.of(context).pop();
    await navigator.push(page);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final vm = context.watch(sendTabVmProvider);
    final queue = context.watch(sendQueueProvider);
    final verified = verifiedFingerprints(context.watch(pairedDevicesProvider));
    // Without an address nothing can be sent to it
    final nearby = vm.nearbyDevices.where((d) => d.ip != null).toList();
    Device? found(FavoriteDevice f) => nearby.firstWhereOrNull((d) => d.fingerprint == f.fingerprint);
    final mine = vm.favoriteDevices.map((f) => f.fingerprint).toSet();
    final others = nearby.where((d) => !mine.contains(d.fingerprint)).toList();
    final small = widget.small;
    final avatar = small ? 40.0 : 46.0;

    Widget mineRow(FavoriteDevice f) {
      final device = found(f);
      final waiting = queuedFor(queue, f.fingerprint).fold(0, (n, e) => n + e.files.length);
      final remote = device?.signalingId != null || isTailscaleIp(device?.ip);
      return _Row(
        avatar: DotAvatar(
          deviceType: device?.deviceType ?? knownDeviceType(f.fingerprint),
          size: avatar,
          online: device != null,
          offline: device == null,
        ),
        name: f.alias,
        // The dot says "online"; only what it doesn't say is written
        note: [
          if (device == null) t.shareme.home.offline else if (remote) t.shareme.home.viaTailscale,
          if (!verified.contains(f.fingerprint)) t.shareme.home.unverified,
        ].join(' · '),
        dimmed: device == null,
        picked: f.fingerprint == widget.current,
        small: small,
        trailing: waiting == 0
            ? null
            : _Pill(
                label: t.shareme.home.queued(n: waiting),
                onTap: () => unawaited(_openQueue(f.fingerprint)),
              ),
        onTap: () => Navigator.of(context).pop(f.fingerprint),
        onLongPress: () => unawaited(showDeviceMenu(context, favorite: f, device: device)),
      );
    }

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: small ? const EdgeInsets.fromLTRB(20, 8, 8, 0) : const EdgeInsets.fromLTRB(24, 0, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.shareme.send.sheetTitle,
                    style: small
                        ? ShareMeText.section.copyWith(color: c.ink2, fontSize: 14)
                        : ShareMeText.title.copyWith(color: c.ink, fontSize: 20, height: 1.3),
                  ),
                ),
                IconButton(
                  tooltip: t.shareme.home.refresh,
                  onPressed: _looking ? null : _look,
                  icon: _Turning(
                    turning: _looking,
                    child: Icon(LucideIcons.refreshCw, size: small ? 17 : 20, color: c.ink2),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: small ? const EdgeInsets.fromLTRB(8, 0, 8, 8) : const EdgeInsets.fromLTRB(10, 0, 10, 8),
              children: [
                for (final f in vm.favoriteDevices.where((f) => found(f) != null)) mineRow(f),
                for (final f in vm.favoriteDevices.where((f) => found(f) == null)) mineRow(f),
                SmReveal(
                  child: others.isEmpty
                      ? null
                      : Column(
                          key: const ValueKey('nearby'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (mine.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                                child: Text(t.shareme.home.nearby, style: ShareMeText.section.copyWith(color: c.ink2)),
                              ),
                            for (final d in others)
                              _Row(
                                avatar: DotAvatar(deviceType: d.deviceType, size: avatar, mine: false, online: true),
                                name: d.alias,
                                note: '',
                                small: small,
                                picked: d.fingerprint == widget.current,
                                trailing: _canPair(d)
                                    ? _Pill(label: t.shareme.pair.nearbyButton, icon: LucideIcons.plus, onTap: () => unawaited(_pair(d)))
                                    : _Pill(label: t.shareme.home.add, icon: LucideIcons.plus, onTap: () => addToMyDevices(ref, d)),
                                onTap: () => Navigator.of(context).pop(d.fingerprint),
                                onLongPress: () => unawaited(showDeviceMenu(context, favorite: null, device: d)),
                              ),
                          ],
                        ),
                ),
                _Row(
                  avatar: DotAvatar(
                    deviceType: null,
                    size: avatar,
                    mine: false,
                    online: false,
                    icon: checkPlatformIsDesktop() ? LucideIcons.plus : LucideIcons.scanQrCode,
                  ),
                  name: t.shareme.home.addDevice,
                  note: '',
                  small: small,
                  onTap: () => unawaited(_add()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final Widget avatar;
  final String name;
  final String note;
  final bool picked;
  final bool dimmed;
  final bool small;
  final Widget? trailing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _Row({
    required this.avatar,
    required this.name,
    required this.note,
    required this.onTap,
    this.picked = false,
    this.dimmed = false,
    this.small = false,
    this.trailing,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Semantics(
      container: true,
      selected: picked,
      child: Material(
        color: picked ? c.selected.withValues(alpha: c.selected.a * 0.55) : Colors.transparent,
        borderRadius: BorderRadius.circular(small ? 16 : 20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: small ? c.tonal.withValues(alpha: c.tonal.a * 0.6) : null,
          onTap: onTap,
          onLongPress: onLongPress,
          onSecondaryTap: onLongPress,
          child: Padding(
            padding: small ? const EdgeInsets.fromLTRB(12, 9, 12, 9) : const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                avatar,
                SizedBox(width: small ? 14 : 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: ShareMeText.deviceName.copyWith(color: dimmed ? c.ink2 : c.ink, fontSize: small ? 15.5 : 17.5, height: 1.35),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (note.isNotEmpty)
                        Text(
                          note,
                          style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: small ? 13 : 13.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) Padding(padding: const EdgeInsets.only(left: 10), child: trailing),
                if (picked)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Icon(LucideIcons.check, size: small ? 19 : 22, color: c.accent),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  const _Pill({required this.label, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Semantics(
      container: true,
      button: true,
      // Taps just beside the pill count too: otherwise they would hit the row
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: c.tonal,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.fromLTRB(icon == null ? 14 : 10, 7, 14, 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 16, color: c.ink), const SizedBox(width: 4)],
                    Text(label, style: ShareMeText.label.copyWith(color: c.ink, fontSize: 14)),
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

/// Turns while something is being looked for, and finishes the turn it is in.
class _Turning extends StatefulWidget {
  final bool turning;
  final Widget child;

  const _Turning({required this.turning, required this.child});

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..addStatusListener((status) {
      if (status.isCompleted) {
        _turn.value = 0;
        if (widget.turning) unawaited(_turn.forward());
      }
    });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(_Turning old) {
    super.didUpdateWidget(old);
    _start();
  }

  void _start() {
    if (widget.turning && !_turn.isAnimating && !MediaQuery.disableAnimationsOf(context)) unawaited(_turn.forward());
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _turn, child: widget.child);
}
