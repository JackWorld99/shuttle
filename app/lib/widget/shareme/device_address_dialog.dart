import 'dart:async';

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/rust/api/model.dart' show ProtocolType;
import 'package:localsend_isolates/util/rust.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Shuttle: an address typed for one of "my devices": IPv4, optionally with ":port" (otherwise [defaultPort]); null if the
/// text isn't one
({String ip, int port})? parseDeviceAddress(String input, {required int defaultPort}) {
  final match = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{1,5}))?$').firstMatch(input.trim());
  if (match == null) return null;
  final ip = match.group(1)!;
  if (ip.split('.').any((part) => int.parse(part) > 255)) return null;
  final port = match.group(2) == null ? defaultPort : int.parse(match.group(2)!);
  if (port < 1 || port > 65535) return null;
  return (ip: ip, port: port);
}

/// Shuttle: "Enter its address" for one of "my devices" that isn't found on its own. Example (2026-11-29): a PC that goes online
/// through a phone's USB tethering can reach the home PC through the phone but can't discover it, and only knew its address from
/// the office where they were paired. Typing the other PC's address once (its Tailscale address, or the one on this network) is
/// enough: from then on it is asked there, and a later new address on the same network is found on its own (presence).
///
/// With encryption only that device's certificate is accepted (pinned), so another device at the address can't pose as it.
/// Returns the device as it answered, or null (canceled).
Future<Device?> showDeviceAddressDialog(BuildContext context, FavoriteDevice favorite) {
  return showDialog<Device>(
    context: context,
    builder: (_) => _DeviceAddressDialog(favorite: favorite),
  );
}

class _DeviceAddressDialog extends StatefulWidget {
  final FavoriteDevice favorite;

  const _DeviceAddressDialog({required this.favorite});

  @override
  State<_DeviceAddressDialog> createState() => _DeviceAddressDialogState();
}

class _DeviceAddressDialogState extends State<_DeviceAddressDialog> with Refena {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final favorite = widget.favorite;
    final address = parseDeviceAddress(_controller.text, defaultPort: favorite.port);
    if (address == null) {
      setState(() => _error = t.shareme.home.addressInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final found = await _ask(address.ip, address.port);
    if (!mounted) return;
    if (found == null) {
      setState(() {
        _busy = false;
        _error = t.shareme.home.addressNotFound(name: favorite.alias);
      });
      return;
    }
    // Remember the address and show it online; discovery merges it as when it registers itself (and, for a paired device,
    // records the address in its pairing record)
    ref.redux(favoritesProvider).dispatch(UpdateFavoriteAction(favorite.copyWith(ip: found.ip, port: found.port)));
    ref.redux(parentIsolateProvider).dispatch(IsolateDiscoveryAddDeviceAction(device: found));
    Navigator.of(context).pop(found);
  }

  /// Asks the address the way the presence check does (shareme_presence.dart): one register request, pinned to the device's
  /// certificate when encryption is on
  Future<Device?> _ask(String ip, int port) async {
    final favorite = widget.favorite;
    final https = ref.read(settingsProvider).https;
    final http = ref.read(httpProvider);
    final client = https ? http.pinnedTo(favorite.fingerprint, timeoutMs: 5000) : http.discovery;
    try {
      final response = await client
          .register(
            protocol: https ? ProtocolType.https : ProtocolType.http,
            ip: ip,
            port: port,
            payload: ref.read(deviceFullInfoProvider).toRegisterDto(),
          )
          .timeout(const Duration(seconds: 7));
      final device = response.body.toDevice(ip, port, https);
      return device.fingerprint == favorite.fingerprint ? device : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return AlertDialog(
      title: Text(t.shareme.home.addressTitle(name: widget.favorite.alias)),
      // A fixed width: in a wide PC window the text field would otherwise stretch the dialog across it (narrower screens
      // clamp it)
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.shareme.home.addressHelp, style: ShareMeText.meta.copyWith(color: c.ink2)),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(hintText: t.shareme.home.addressHint, fillColor: c.bg, errorText: _error, errorMaxLines: 3),
              style: ShareMeText.body.copyWith(color: c.ink),
              onSubmitted: (_) => unawaited(_connect()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(t.shareme.settings.cancel)),
        TextButton(
          onPressed: _busy ? null : () => unawaited(_connect()),
          style: TextButton.styleFrom(foregroundColor: c.accent),
          child: _busy
              ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent))
              : Text(t.shareme.home.addressConnect),
        ),
      ],
    );
  }
}
