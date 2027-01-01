import 'dart:async';

import 'package:collection/collection.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/server/receive_session_state.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart' show isTailscaleIp;
import 'package:localsend_isolates/isolate.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/rust/api/http.dart' show RsHttpClient;
import 'package:localsend_isolates/rust/api/model.dart' show ProtocolType;
import 'package:localsend_isolates/util/rust.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';

// Shuttle: devices that can't be reached are shown as "offline".
//
// LocalSend's discovery only says "I'm here", never "I'm gone": a found device stayed in the list until "Refresh" or a network
// change, so after Shuttle on the PC was closed, the phone kept showing it as online and a send only revealed it by failing.
//
// Following Warpinator (Linux Mint's LAN file-transfer tool), "my devices" are periodically asked whether they are still there:
// - Only "my devices" are asked. Asking unknown "Nearby" devices too would send them this device's name and fingerprint every
//   20 seconds and let them log when you are online.
// - Each is asked at its current address plus its other remembered addresses (LAN, Tailscale), even while offline, so it
//   comes back online as soon as it answers.
// - Asking means one LocalSend register request ("Nearby" discovery uses it too; the peer answers with its info). With
//   encryption on, the peer's certificate fingerprint is pinned.
// - Online PCs are asked every 20 s, online phones every 60 s (each ask wakes the phone's radio, which costs more on mobile
//   data), offline devices every 5 min (every minute while something waits for them in the send queue).
// - The LAN addresses of an offline device are asked every 20 s on top of that. Measured with real Wi-Fi loss
//   (docs/wifi-test-2026-11-28.md): when the phone came back to the Wi-Fi after a few minutes, its own requests to the PC
//   failed for about 50 s because the PC didn't answer the phone's ARP requests (the phone couldn't even find the PC's network
//   card on the LAN), while the PC could reach the phone; it resolved right after the PC itself asked the phone. With the PC
//   asking every 5 minutes, a returning phone once stayed "offline" (and its interrupted send waiting) for 4 min 49 s. LAN asks
//   cost nothing: a device that isn't on this LAN never receives them. Tailscale addresses keep the longer intervals: over
//   Tailscale an ask reaches the phone even when Shuttle isn't running there, and each one wakes its mobile radio.
// - After this device's network changed, every device is asked again right away and 5, 15 and 30 s later
//   (shareme_reconnect_wake.dart, home_page.dart).
// - An offline device that answers at none of its known addresses may simply have a new one (the router gave the PC another
//   address overnight). Normally discovery finds it again (multicast, or the subnet scan of this device's own networks), but
//   not from behind a phone's USB tethering or hotspot: a PC connected that way could still reach the home Wi-Fi through the
//   phone but never saw the other PC's new address, and kept showing it offline. So such a device is looked for at every
//   address of the subnets it was last seen in ([searchMoved]): once after the app starts and after each network change (or
//   "Refresh"), not periodically, since 254 knocks every few minutes on a network that isn't yours (a company's) could look
//   like a port scan. Only with encryption, and each knock only accepts that device's own certificate, so nothing about this
//   device reaches whoever else answers there.
// - If no address answers within 5 s, ask again after 2 s; only if that fails too is the device removed from the list (shown as
//   "offline"). A brief drop (phone Wi-Fi power saving) doesn't count.
// - Devices with an active transfer are asked every 20 s too, but a missing answer never makes them "offline" (a slow moment in
//   a large transfer shouldn't count). Asking them is what gets a dropped transfer going again: measured with real Wi-Fi loss,
//   the phone that was sending could only reach the PC again once the PC had sent something to it (see the ARP note above), and
//   the PC used to leave a device in a transfer alone. When the phone answers, its attempts to continue are woken
//   (shareme_reconnect_wake.dart).
// - While the LAN address is in use, ask only it first and skip Tailscale if it answers; while on Tailscale, ask all addresses
//   at once, so the LAN path is picked up again after returning to the same Wi-Fi.
// - A device is listed where it answers, not where its requests come from ([heardFrom]). Seen 2026-12-23: a PC's firewall let in
//   the Tailscale network but not the LAN. It asked us from its LAN address every 20 s, and each time the list went back to that
//   address: every send to it timed out and what waited for it in the send queue never went out, while it answered over
//   Tailscale all along.
// - The phone only asks while Shuttle is in the foreground (saves battery) and asks everyone once on returning to it; the PC
//   asks all the time (see home_page.dart).
// - An offline device that has something waiting in the send queue is asked every minute instead of every 5 (the queue goes out
//   as soon as it answers). While it is unreachable these asks never arrive, so they cost the other device nothing.

final _logger = Logger('Presence');

/// How often the timer ticks; also the interval for online PCs (Warpinator uses 20 seconds while online as well)
const presenceInterval = Duration(seconds: 20);

/// How often an online phone is asked
const presenceMobileInterval = Duration(seconds: 60);

/// How often an offline device from "my devices" is asked
const presenceOfflineInterval = Duration(minutes: 5);

/// How often an offline device is asked while something waits for it in the send queue
const presenceQueuedInterval = Duration(minutes: 1);

/// How often the LAN addresses (not Tailscale) of an offline device are asked in between (every tick)
const presenceOfflineLanInterval = Duration(seconds: 20);

/// How long a single ask may go unanswered before it counts as no answer
const presenceTimeout = Duration(seconds: 5);

/// Looking for a device at every address of its last subnets ([searchMoved]): how long each knock may take, how many at
/// once, at most how many subnets per device, and the least time between two searches for one device (network changes wake
/// the presence check at 0, 5, 15 and 30 s: this searches at 0 and 30 s)
const movedSearchTimeout = Duration(seconds: 2);
const movedSearchParallel = 32;
const movedSearchMaxSubnets = 3;
const movedSearchCooldown = Duration(seconds: 25);

/// Delay before asking again after the first missing answer
const presenceRetryDelay = Duration(seconds: 2);

typedef PresenceAddress = ({String ip, int port});

/// One device to ask in a presence round
class PresenceTarget {
  final String fingerprint;
  final bool https;

  /// Addresses to ask, with the one currently used in the list first
  final List<PresenceAddress> addresses;

  /// Its current list entry (shown as "online"); null means it is currently shown as "offline"
  final Device? listed;

  /// A transfer with it is in progress: asked every 20 s, never marked offline for not answering
  final bool busy;

  const PresenceTarget({required this.fingerprint, required this.https, required this.addresses, required this.listed, this.busy = false});
}

/// Devices with an active transfer (outgoing: connecting or sending; incoming: awaiting acceptance or receiving)
Set<String> busyFingerprints(Iterable<SendSessionState> sends, ReceiveSessionState? receive) {
  bool active(SessionStatus s) => s == SessionStatus.waiting || s == SessionStatus.sending;
  return {
    for (final s in sends)
      if (active(s.status)) s.target.fingerprint,
    if (receive != null && active(receive.status)) receive.sender.fingerprint,
  };
}

/// How often to ask this device: [presenceInterval] for an online PC or a device in a transfer, [presenceMobileInterval] for an
/// online phone, [presenceOfflineInterval] when offline ([presenceQueuedInterval] when something [waiting] for it in the send
/// queue)
Duration presenceIntervalFor(PresenceTarget target, {bool waiting = false}) {
  final listed = target.listed;
  if (listed == null) return waiting ? presenceQueuedInterval : presenceOfflineInterval;
  if (target.busy) return presenceInterval;
  return listed.deviceType == DeviceType.mobile ? presenceMobileInterval : presenceInterval;
}

/// Whether to ask it this round: never asked, [force] (the phone just returned to the foreground), or enough time since the last
/// ask. The interval has 2 seconds of slack: the timer ticks every 20 seconds, so without it a 60-second interval would become 80.
bool presenceDue(PresenceTarget target, DateTime? lastAsked, DateTime now, {bool force = false, bool waiting = false}) {
  if (force || lastAsked == null) return true;
  return now.difference(lastAsked) >= presenceIntervalFor(target, waiting: waiting) - const Duration(seconds: 2);
}

/// What to ask [target] this round: all its addresses when [presenceDue]; otherwise, for an offline device whose LAN addresses
/// were last asked at least [presenceOfflineLanInterval] ago ([lastAskedLan]), only those; otherwise nothing (null). `all` tells
/// which of the two it is.
({PresenceTarget target, bool all})? presenceAsk(
  PresenceTarget target, {
  required DateTime? lastAsked,
  required DateTime? lastAskedLan,
  required DateTime now,
  bool force = false,
  bool waiting = false,
}) {
  if (presenceDue(target, lastAsked, now, force: force, waiting: waiting)) return (target: target, all: true);
  if (target.listed != null) return null;
  if (lastAskedLan != null && now.difference(lastAskedLan) < presenceOfflineLanInterval - const Duration(seconds: 2)) return null;
  final lan = [
    for (final a in target.addresses)
      if (!isTailscaleIp(a.ip)) a,
  ];
  if (lan.isEmpty) return null;
  return (
    target: PresenceTarget(fingerprint: target.fingerprint, https: target.https, addresses: lan, listed: null, busy: target.busy),
    all: false,
  );
}

/// Devices and addresses that may be asked this round: only "my devices" (online ones at their current address, plus their other
/// remembered addresses). Devices with an active transfer ([busy]) are marked as such.
List<PresenceTarget> presenceTargets({
  required Iterable<Device> nearby,
  required List<FavoriteDevice> favorites,
  required List<PairedRecord> paired,
  required bool https,
  Set<String> busy = const {},
}) {
  List<PresenceAddress> known(String fingerprint) {
    final f = favorites.firstWhereOrNull((f) => f.fingerprint == fingerprint);
    if (f == null) return const [];
    final r = paired.firstWhereOrNull((r) => r.fingerprint == fingerprint);
    return [(ip: f.ip, port: f.port), for (final a in r?.addresses ?? const <String>[]) (ip: a, port: f.port)];
  }

  List<PresenceAddress> unique(List<PresenceAddress> list) {
    final seen = <String>{};
    return [
      for (final a in list)
        if (a.ip.isNotEmpty && seen.add('${a.ip}:${a.port}')) a,
    ];
  }

  final done = <String>{};
  final targets = <PresenceTarget>[];
  for (final f in favorites) {
    if (!done.add(f.fingerprint)) continue;
    final inTransfer = busy.contains(f.fingerprint);
    final d = nearby.firstWhereOrNull((d) => d.fingerprint == f.fingerprint && d.ip != null);
    if (d != null) {
      targets.add(
        PresenceTarget(
          fingerprint: f.fingerprint,
          https: d.https,
          addresses: unique([(ip: d.ip!, port: d.port), ...known(f.fingerprint)]),
          listed: d,
          busy: inTransfer,
        ),
      );
      continue;
    }
    final addresses = unique(known(f.fingerprint));
    if (addresses.isEmpty) continue;
    targets.add(PresenceTarget(fingerprint: f.fingerprint, https: https, addresses: addresses, listed: null, busy: inTransfer));
  }
  return targets;
}

/// Asks one address: returns the device that answered (with a matching fingerprint), or null on no answer, an error or a wrong fingerprint
typedef PresenceProbe = Future<Device?> Function(PresenceTarget target, PresenceAddress address);

/// Asks a device's addresses and uses the one that answered.
/// - On a LAN address: ask only that one first and stop if it answers (don't wake up the Tailscale path); otherwise ask the
///   other addresses together. When only Tailscale answers, ask the LAN address once more before leaving it for the slower path:
///   a brief drop (phone Wi-Fi power saving) doesn't count.
/// - On Tailscale, or offline: ask all addresses at once; if both LAN and Tailscale answer, use LAN (faster) — so the device
///   switches back to LAN once it is on the same Wi-Fi again.
Future<Device?> probeAllAddresses(PresenceTarget target, PresenceProbe probe) async {
  // Errors (unreachable, timeout, wrong certificate) count as no answer. Not using catchError: it requires the handler's return
  // type to match the future exactly, which easily fails at runtime
  Future<Device?> ask(PresenceAddress a) async {
    try {
      return await probe(target, a);
    } catch (_) {
      return null;
    }
  }

  Device? pick(List<Device?> results) {
    final answered = results.whereType<Device>().toList();
    return answered.firstWhereOrNull((d) => !isTailscaleIp(d.ip ?? '')) ?? answered.firstOrNull;
  }

  final listedIp = target.listed?.ip;
  final lanFirst = listedIp != null && !isTailscaleIp(listedIp) && target.addresses.isNotEmpty && target.addresses.first.ip == listedIp;
  if (lanFirst) {
    final first = await ask(target.addresses.first);
    if (first != null) return first;
    final other = pick(await Future.wait([for (final a in target.addresses.skip(1)) ask(a)]));
    if (other == null || !isTailscaleIp(other.ip)) return other;
    return await ask(target.addresses.first) ?? other;
  }
  return pick(await Future.wait([for (final a in target.addresses) ask(a)]));
}

/// Checks one device: an online one that doesn't answer is asked again after [retryDelay]; an offline one, or one in a transfer
/// (it isn't marked offline anyway), is asked once (it will be asked again in a later round)
Future<Device?> checkPresence(PresenceTarget target, PresenceProbe probe, {Duration retryDelay = presenceRetryDelay}) async {
  final first = await probeAllAddresses(target, probe);
  if (first != null || target.listed == null || target.busy) return first;
  await Future<void>.delayed(retryDelay);
  return probeAllAddresses(target, probe);
}

/// The /24 subnets ("192.168.0") of [target]'s private LAN addresses, in order, at most [movedSearchMaxSubnets]. Tailscale,
/// loopback, link-local and public addresses are left out: only a LAN the device was on is searched.
List<String> movedSearchSubnets(PresenceTarget target) {
  final subnets = <String>[];
  for (final a in target.addresses) {
    final parts = a.ip.split('.');
    if (parts.length != 4) continue;
    final n = parts.map(int.tryParse).toList();
    if (n.any((x) => x == null || x < 0 || x > 255)) continue;
    final x = n[0]!;
    final y = n[1]!;
    final private = x == 10 || (x == 172 && y >= 16 && y <= 31) || (x == 192 && y == 168);
    if (!private) continue;
    final subnet = parts.take(3).join('.');
    if (!subnets.contains(subnet)) subnets.add(subnet);
    if (subnets.length == movedSearchMaxSubnets) break;
  }
  return subnets;
}

/// Every address of [movedSearchSubnets] except those [target] is known by (already asked), at its port
List<PresenceAddress> movedSearchAddresses(PresenceTarget target) {
  if (target.addresses.isEmpty) return const [];
  final port = target.addresses.first.port;
  final known = {for (final a in target.addresses) a.ip};
  return [
    for (final subnet in movedSearchSubnets(target))
      for (var host = 1; host <= 254; host++)
        if (!known.contains('$subnet.$host')) (ip: '$subnet.$host', port: port),
  ];
}

/// Asks [addresses], [parallel] at a time, until one answers as [target] ([probe] must accept only its certificate), and
/// returns it; null if none did
Future<Device?> searchMoved(
  PresenceTarget target,
  List<PresenceAddress> addresses,
  PresenceProbe probe, {
  int parallel = movedSearchParallel,
}) async {
  Future<Device?> ask(PresenceAddress a) async {
    try {
      return await probe(target, a);
    } catch (_) {
      return null;
    }
  }

  for (var i = 0; i < addresses.length; i += parallel) {
    final results = await Future.wait([for (final a in addresses.skip(i).take(parallel)) ask(a)]);
    final found = results.whereType<Device>().firstOrNull;
    if (found != null) return found;
  }
  return null;
}

/// The addresses remembered for one of "my devices" (LAN, Tailscale); none for other devices
Set<String> rememberedIps(Ref ref, String fingerprint) {
  final favorite = ref.read(favoritesProvider).firstWhereOrNull((f) => f.fingerprint == fingerprint);
  final record = ref.read(pairedDevicesProvider).firstWhereOrNull((r) => r.fingerprint == fingerprint);
  return {?favorite?.ip, ...?record?.addresses};
}

/// Shuttle: asks [device] over a new connection whether it is there, at its current and its remembered addresses (pinned to its
/// certificate with encryption, so nobody else at an address counts). Returns it as it answered: at its current address if it
/// answers there, else on the LAN, else over Tailscale; null if it doesn't answer within [timeout]. Used while a transfer with it
/// is interrupted: by the sender to notice when it can continue, and by the receiver, whose request is what lets the sender
/// reach it again (see send_provider.dart and receive_controller.dart).
Future<Device?> askDeviceNow(Ref ref, Device device, {Duration timeout = const Duration(seconds: 3)}) async {
  final ip = device.ip;
  if (ip == null) return null;
  final http = ref.read(httpProvider);
  final client = device.https ? http.pinnedTo(device.fingerprint, timeoutMs: timeout.inMilliseconds) : http.discovery;
  final payload = ref.read(deviceFullInfoProvider).toRegisterDto();
  final ips = {ip, ...rememberedIps(ref, device.fingerprint)};
  Future<Device?> ask(String at) async {
    try {
      final response = await client
          .register(protocol: device.https ? ProtocolType.https : ProtocolType.http, ip: at, port: device.port, payload: payload)
          .timeout(timeout + const Duration(seconds: 1));
      final answered = response.body.toDevice(at, device.port, device.https);
      return answered.fingerprint == device.fingerprint ? answered : null;
    } catch (_) {
      return null;
    }
  }

  // All at the same time. An address where nobody is only fails when the time is up, which doesn't hold up an answer from here.
  final answers = {for (final at in ips) at: ask(at)};
  final here = await answers.remove(ip);
  if (here != null) return here;
  final elsewhere = (await Future.wait(answers.values)).nonNulls;
  return elsewhere.firstWhereOrNull((d) => !isTailscaleIp(d.ip)) ?? elsewhere.firstOrNull;
}

/// One set of fingerprint-pinned clients per certificate identity, so they aren't rebuilt every 20 seconds (when the local
/// certificate changes, httpProvider provides a new instance and these follow); and one with the shorter timeout of
/// [searchMoved]
final _pinnedClients = Expando<Map<String, RsHttpClient>>();
final _searchClients = Expando<Map<String, RsHttpClient>>();

/// Asks a device at one address with one register request
PresenceProbe _registerProbe(Ref ref) {
  final http = ref.read(httpProvider);
  final pinned = _pinnedClients[http] ??= {};
  final payload = ref.read(deviceFullInfoProvider).toRegisterDto();
  return (t, a) async {
    // With encryption, pin the certificate: another device that takes over the address can't fake "it's still there"
    final client = t.https ? pinned[t.fingerprint] ??= http.pinnedTo(t.fingerprint, timeoutMs: presenceTimeout.inMilliseconds) : http.discovery;
    final response = await client
        .register(protocol: t.https ? ProtocolType.https : ProtocolType.http, ip: a.ip, port: a.port, payload: payload)
        .timeout(presenceTimeout + const Duration(seconds: 1));
    final device = response.body.toDevice(a.ip, a.port, t.https);
    return device.fingerprint == t.fingerprint ? device : null;
  };
}

/// Hands a confirmed device to the discovery store, which merges it with what it knows about it; from there it enters the list
/// ([StartDiscoveryListener])
void _listDevice(Ref ref, Device device) => ref.redux(parentIsolateProvider).dispatch(IsolateDiscoveryAddDeviceAction(device: device));

/// Shuttle: [device] sent this device a request from its address, so it is there. One of "my devices" is asked back at that
/// address before it is listed there ([AskBackAction]), unless it has answered there already. LocalSend 1.19 tells the two
/// directions apart and "dials back" as well (localsend/localsend#3722). Other devices are listed as before: unknown devices are
/// never asked, see the header.
void heardFrom(Ref ref, Device device) {
  final mine = ref.read(favoritesProvider).any((f) => f.fingerprint == device.fingerprint);
  if (!mine || addressConfirmed(device.fingerprint, device.ip!)) return _listDevice(ref, device);
  unawaited(ref.global.dispatchAsync(AskBackAction(device)));
}

/// Asks one of "my devices" back at the address it sent a request from. It is listed there if it answers; if not, and it isn't
/// listed at another address yet, where it does answer.
class AskBackAction extends AsyncGlobalAction {
  final Device device;

  AskBackAction(this.device);

  /// The addresses (fingerprint@IP) being asked now: a device often sends several requests in a row
  static final _asking = <String>{};

  /// The addresses already noted in the log as silent: such a device keeps asking us, every 20 seconds
  static final _noted = <String>{};

  @override
  Future<void> reduce() async {
    final fingerprint = device.fingerprint;
    final address = '$fingerprint@${device.ip}';
    final target = presenceTargets(
      nearby: [device],
      favorites: ref.read(favoritesProvider),
      paired: ref.read(pairedDevicesProvider),
      https: device.https,
    ).firstWhereOrNull((t) => t.fingerprint == fingerprint);
    if (target == null || !_asking.add(address)) return;
    try {
      final probe = _registerProbe(ref);
      Future<Device?> ask(Iterable<PresenceAddress> addresses) => probeAllAddresses(
        PresenceTarget(fingerprint: fingerprint, https: target.https, addresses: addresses.toList(), listed: null),
        probe,
      );
      final here = await ask(target.addresses.take(1));
      if (here != null) return _listDevice(ref, here);
      addressSilent(fingerprint, device.ip!);
      if (_noted.add(address)) {
        _logger.info('${device.alias} asks from ${device.ip} but does not answer there (blocked by its firewall?)');
      }
      // Listed where it answers: the regular rounds go on asking its other addresses
      if (ref.read(nearbyDevicesProvider).devices.containsKey(fingerprint)) return;
      final elsewhere = await ask(target.addresses.skip(1));
      if (elsewhere != null) _listDevice(ref, elsewhere);
    } finally {
      _asking.remove(address);
    }
  }
}

/// Shuttle: a send got no answer from the device at [from], but it answers at [device]'s address: the list follows right away, so
/// the next send goes there at once
void movedTo(Ref ref, Device device, {required String from}) {
  addressSilent(device.fingerprint, from);
  _listDevice(ref, device);
}

/// Shuttle: a send got no answer from [device] at any address since [since], so it is shown as offline right away instead of after the
/// next presence check. Unless it got in touch by itself meanwhile.
void goneFrom(Ref ref, Device device, {required DateTime since}) {
  addressSilent(device.fingerprint, device.ip!);
  ref.redux(nearbyDevicesProvider).dispatch(RemoveUnreachableDeviceAction(fingerprint: device.fingerprint, since: since));
}

/// Runs one presence round; only one round runs at a time. [presenceDue] decides per device whether it is asked this round;
/// [force] asks every device (the phone returned to the foreground).
class CheckPresenceAction extends AsyncGlobalAction {
  final bool force;

  CheckPresenceAction({this.force = false});

  static bool _running = false;

  /// When each device (by fingerprint) was last asked at all its addresses, and at its LAN addresses
  static final _lastAsked = <String, DateTime>{};
  static final _lastAskedLan = <String, DateTime>{};

  /// When each device was last looked for in its subnets ([searchMoved]), and the searches running now
  static final _lastSearched = <String, DateTime>{};
  static final _searching = <String>{};

  @override
  Future<void> reduce() async {
    if (_running) return;
    _running = true;
    try {
      await _check();
    } finally {
      _running = false;
    }
  }

  Future<void> _check() async {
    final since = DateTime.now();
    final settings = ref.read(settingsProvider);
    final queued = ref.read(sendQueueProvider).map((e) => e.targetFingerprint).toSet();
    final asks = [
      for (final t in presenceTargets(
        nearby: ref.read(nearbyDevicesProvider).devices.values,
        favorites: ref.read(favoritesProvider),
        paired: ref.read(pairedDevicesProvider),
        https: settings.https,
        busy: busyFingerprints(ref.read(sendProvider).values, ref.read(serverProvider)?.session),
      ))
        ?presenceAsk(
          t,
          lastAsked: _lastAsked[t.fingerprint],
          lastAskedLan: _lastAskedLan[t.fingerprint],
          now: since,
          force: force,
          waiting: queued.contains(t.fingerprint),
        ),
    ];
    if (asks.isEmpty) return;
    for (final ask in asks) {
      _lastAskedLan[ask.target.fingerprint] = since;
      if (ask.all) _lastAsked[ask.target.fingerprint] = since;
    }
    final targets = [for (final ask in asks) ask.target];

    final probe = _registerProbe(ref);
    await Future.wait([for (final t in targets) _checkOne(t, probe, since)]);
  }

  Future<void> _checkOne(PresenceTarget t, PresenceProbe probe, DateTime since) async {
    final asked = <String>{};
    final answered = <String>{};
    final found = await checkPresence(t, (t, a) async {
      asked.add(a.ip);
      final device = await probe(t, a);
      if (device != null) answered.add(a.ip);
      return device;
    });
    // Not during a transfer, as for "offline": a slow moment in a large one shouldn't count
    if (!t.busy) {
      for (final ip in asked.difference(answered)) {
        addressSilent(t.fingerprint, ip);
      }
    }
    _apply(t, found, since);
    if (found == null && t.listed == null) _maybeSearch(t, since);
  }

  /// [t] is offline and answered at none of its known addresses: look for it in its subnets ([searchMoved]) once after the app
  /// started and after each network change or "Refresh" ([force]), not on the regular rounds. In the background: the next
  /// rounds go on meanwhile.
  void _maybeSearch(PresenceTarget t, DateTime since) {
    if (!t.https) return; // only with the certificate check, see the header
    final last = _lastSearched[t.fingerprint];
    if (last != null && (!force || since.difference(last) < movedSearchCooldown)) return;
    final addresses = movedSearchAddresses(t);
    if (addresses.isEmpty || !_searching.add(t.fingerprint)) return;
    _lastSearched[t.fingerprint] = since;
    final http = ref.read(httpProvider);
    final clients = _searchClients[http] ??= {};
    final payload = ref.read(deviceFullInfoProvider).toRegisterDto();
    Future<Device?> knock(PresenceTarget t, PresenceAddress a) async {
      final client = clients[t.fingerprint] ??= http.pinnedTo(t.fingerprint, timeoutMs: movedSearchTimeout.inMilliseconds);
      final response = await client
          .register(protocol: ProtocolType.https, ip: a.ip, port: a.port, payload: payload)
          .timeout(movedSearchTimeout + const Duration(seconds: 1));
      final device = response.body.toDevice(a.ip, a.port, true);
      return device.fingerprint == t.fingerprint ? device : null;
    }

    final subnets = movedSearchSubnets(t).map((s) => '$s.0/24').join(', ');
    _logger.info('Looking for ${t.fingerprint.substring(0, 8)} in $subnets: it answered at none of its known addresses');
    unawaited(
      searchMoved(t, addresses, knock)
          .then((found) {
            if (found == null) return;
            _logger.info('${found.alias} found at its new address ${found.ip}');
            _apply(t, found, since);
          })
          .whenComplete(() => _searching.remove(t.fingerprint)),
    );
  }

  void _apply(PresenceTarget t, Device? found, DateTime since) {
    final listed = t.listed;
    if (found == null) {
      if (listed == null || t.busy) return;
      _logger.info('${listed.alias} (${listed.ip}) did not answer twice: offline');
      ref.redux(nearbyDevicesProvider).dispatch(RemoveUnreachableDeviceAction(fingerprint: t.fingerprint, since: since));
      return;
    }
    final ip = found.ip!;
    if (listed != null && listed.ip == ip) {
      markDeviceSeen(found.fingerprint, ip);
      return;
    }
    // Back online, or at a new address
    _logger.info('${found.alias} answered at $ip: online');
    _listDevice(ref, found);
  }
}
