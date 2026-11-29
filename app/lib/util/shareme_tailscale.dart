import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:logging/logging.dart';

final _logger = Logger('Tailscale');

// Shuttle: finding your own devices over Tailscale without typing an address.
//
// Found 2026-11-29: once the company PC had Tailscale, it still only found the home laptop after the user typed the laptop's
// Tailscale address ("If I don't know the IP, do I have to type it myself?"). Discovery can't find it on its own: Tailscale
// carries no multicast, and its addresses are spread over 100.64.0.0/10 at random, so there is no subnet to scan.
// Tailscale itself knows them: `tailscale status --json` lists every device of the tailnet with its address and whether it is
// online (the usual way tools find their tailnet peers, e.g. Taildrop's device list). On a PC, Shuttle reads that list and asks
// each of your own online devices once whenever it looks for devices (start, network change, Refresh), as it asks the devices
// of a LAN; whichever runs Shuttle answers and shows up, and the other one learns this one's address from the request.
// - Only devices of the same Tailscale user: a node someone else shared with you is not yours to announce yourself to.
// - Phones can't read the list (Tailscale on Android has no command line for other apps), but they don't need to: the PCs ask
//   them, and they keep the PC's Tailscale address in its pairing record.
// - Without Tailscale, or when it isn't running, the list is empty and nothing changes.

/// How long one read of the list is reused (one search asks several times within a few seconds)
const _cacheFor = Duration(seconds: 15);

/// How long `tailscale status` may take; after a timeout the list is not read again for [_backOff]
const _timeout = Duration(seconds: 3);
const _backOff = Duration(minutes: 2);

/// One device of the tailnet as listed by `tailscale status --json`
typedef TailnetPeer = ({String name, String ip, String os});

/// The online devices of the same user in the output of `tailscale status --json`, with their Tailscale IPv4 address. Empty
/// when Tailscale isn't running or the output can't be read.
List<TailnetPeer> parseTailnetPeers(String json) {
  try {
    final status = jsonDecode(json);
    if (status is! Map<String, dynamic> || status['BackendState'] != 'Running') return const [];
    final self = status['Self'];
    final myUser = self is Map<String, dynamic> ? self['UserID'] : null;
    final peers = status['Peer'];
    if (peers is! Map<String, dynamic>) return const [];
    final result = <TailnetPeer>[];
    for (final peer in peers.values) {
      if (peer is! Map<String, dynamic>) continue;
      if (peer['Online'] == false) continue;
      if (myUser == null || peer['UserID'] != myUser) continue;
      final ips = peer['TailscaleIPs'];
      if (ips is! List) continue;
      final ip = ips.whereType<String>().where(isTailscaleIp).firstOrNull;
      if (ip == null) continue;
      result.add((name: '${peer['HostName'] ?? ''}', ip: ip, os: '${peer['OS'] ?? ''}'));
    }
    return result;
  } catch (_) {
    return const [];
  }
}

/// Where the Tailscale command line is: the installers' places first (a GUI app doesn't always get the shell's PATH), then PATH
List<String> _commands() {
  if (Platform.isWindows) {
    final programFiles = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
    return ['$programFiles\\Tailscale\\tailscale.exe', 'tailscale'];
  }
  if (Platform.isMacOS) {
    return ['/Applications/Tailscale.app/Contents/MacOS/Tailscale', '/opt/homebrew/bin/tailscale', '/usr/local/bin/tailscale'];
  }
  if (Platform.isLinux) return ['/usr/bin/tailscale', '/usr/sbin/tailscale', '/usr/local/bin/tailscale', 'tailscale'];
  return const [];
}

List<TailnetPeer>? _cached;
DateTime? _cachedAt;
DateTime? _failedAt;
Future<List<TailnetPeer>>? _reading;

/// This computer's own online devices on Tailscale (PCs only; empty on phones, without Tailscale or when it isn't running)
Future<List<TailnetPeer>> tailnetPeers() {
  final now = DateTime.now();
  final cachedAt = _cachedAt;
  if (_cached != null && cachedAt != null && now.difference(cachedAt) < _cacheFor) return Future.value(_cached);
  final failedAt = _failedAt;
  if (failedAt != null && now.difference(failedAt) < _backOff) return Future.value(const []);
  return _reading ??= _read().whenComplete(() => _reading = null);
}

Future<List<TailnetPeer>> _read() async {
  for (final command in _commands()) {
    if (command.contains(Platform.pathSeparator) && !File(command).existsSync()) continue;
    try {
      final result = await Process.run(command, const ['status', '--json'], stdoutEncoding: utf8).timeout(_timeout);
      // Exit code 1 with a valid status when stopped or logged out: parseTailnetPeers returns nothing for those
      final peers = parseTailnetPeers(result.stdout as String);
      _cached = peers;
      _cachedAt = DateTime.now();
      _failedAt = null;
      return peers;
    } on TimeoutException {
      _logger.info('tailscale status took too long');
      _failedAt = DateTime.now();
      return const [];
    } on ProcessException {
      continue; // not at this place
    } catch (e) {
      _logger.info('could not read the Tailscale devices', e);
      continue;
    }
  }
  // Not installed: don't look for it again on every search
  _failedAt = DateTime.now();
  return const [];
}
