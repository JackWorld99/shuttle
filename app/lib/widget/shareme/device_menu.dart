import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/pages/shareme_verify_device.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/widget/shareme/confirm_remove_device.dart';
import 'package:localsend_app/widget/shareme/device_address_dialog.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:localsend_app/widget/shareme/rename_dialog.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

enum _MenuChoice { addOrRemove, verify, address, rename }

/// The menu of a device (long press, or a right click on a PC): verify, rename, enter its address, add it to or remove it from
/// "My devices".
Future<void> showDeviceMenu(BuildContext context, {required FavoriteDevice? favorite, required Device? device}) async {
  final ref = context.ref;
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
  if (result == null || !context.mounted) return;
  if (result == _MenuChoice.verify) {
    await context.push(verifyPage!);
    return;
  }
  if (result == _MenuChoice.rename) {
    final name = await showRenameDialog(context, current: favorite!.alias, hint: t.shareme.home.renameHint);
    if (name == null || !context.mounted) return;
    // Empty, or the device's own name, follows its own name again (renameMyDevice); offline its own name isn't known, so the
    // current one stays then
    renameMyDevice(ref, favorite.fingerprint, name, ownName: device?.alias ?? favorite.alias);
    return;
  }
  if (result == _MenuChoice.address) {
    final found = await showDeviceAddressDialog(context, favorite!);
    if (found != null && context.mounted) {
      showNotice(context, t.shareme.home.addressFound(name: favorite.alias));
    }
    return;
  }
  if (add) {
    addToMyDevices(ref, device);
  } else if (favorite != null) {
    if (!await confirmRemoveDevice(context, favorite.alias) || !context.mounted) return;
    ref.redux(favoritesProvider).dispatch(RemoveFavoriteAction(deviceFingerprint: favorite.fingerprint));
    ref.redux(pairedDevicesProvider).dispatch(RemovePairedRecordAction(favorite.fingerprint)); // drop its verification record too
  }
}

/// "Add" next to a nearby device: one tap adds it to "My devices" (unverified, so its transfers still ask; see
/// [showDeviceMenu] for verifying). Long-press a device row to remove it.
void addToMyDevices(Ref ref, Device device) {
  final ip = device.ip;
  if (ip == null) return;
  ref
      .redux(favoritesProvider)
      .dispatch(AddFavoriteAction(FavoriteDevice.fromValues(fingerprint: device.fingerprint, ip: ip, port: device.port, alias: device.alias)));
}
