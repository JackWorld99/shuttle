import 'package:collection/collection.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart' show knownDeviceType;
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Shuttle: who things go to.
class SendGoal {
  final String fingerprint;
  final String name;
  final DeviceType? type;
  final bool mine;

  /// Where it can be reached; null while it is away or not found yet
  final Device? device;

  const SendGoal({required this.fingerprint, required this.name, required this.type, required this.mine, required this.device});
}

/// The device [chosen] by the user (its fingerprint), or else the likely one of my own. Null if there is none.
SendGoal? findSendGoal(Ref ref, SendTabVm vm, {String? chosen}) {
  SendGoal? of(String? fingerprint) {
    if (fingerprint == null) return null;
    final favorite = vm.favoriteDevices.firstWhereOrNull((f) => f.fingerprint == fingerprint);
    final device = vm.nearbyDevices.firstWhereOrNull((d) => d.fingerprint == fingerprint && d.ip != null);
    if (favorite == null && device == null) return null;
    return SendGoal(
      fingerprint: fingerprint,
      name: favorite?.alias ?? device!.alias,
      type: device?.deviceType ?? knownDeviceType(fingerprint),
      mine: favorite != null,
      device: device,
    );
  }

  final mine = vm.favoriteDevices.map((f) => f.fingerprint).toList();
  final last = lastSendTarget(ref);
  // The one from last time also while it is away: things must not go to another device without being asked
  return of(chosen) ??
      (mine.contains(last) ? of(last) : null) ??
      of(defaultSendTarget(vm)) ??
      mine.map(of).firstWhereOrNull((g) => g?.device != null) ??
      of(mine.firstOrNull);
}
