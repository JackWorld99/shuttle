import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:localsend_app/model/persistence/paired_record.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/paired_devices_provider.dart';
import 'package:localsend_app/provider/security_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/shareme_pairing/pair_crypto.dart';
import 'package:localsend_app/util/shareme_pairing/pair_protocol.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';

final _logger = Logger('PairRequests');

/// How long the background pairing endpoint lives before it is replaced by a fresh one (which also resets its per-address limits)
const pairRequestHostLifetime = Duration(minutes: 30);

/// Replaced early when this little is left and nobody is asking, so a request never runs into the end of its lifetime
const _renewBefore = Duration(minutes: 3);

/// Shuttle: on a PC, another PC's "Pair" now reaches this one wherever it is, instead of only while its "Add device" page is open.
///
/// Found 2026-11-29: the user clicked "Pair" next to the company PC on the home laptop and nothing happened. The page waits for
/// the other PC to click "Pair" too (or to open "Add device"), but the company PC had kept the laptop in "My devices" from an
/// earlier pairing, so its "Nearby" had no "Pair" to click and the two waited for each other. Pairing requests now work like
/// Bluetooth's and KDE Connect's: they pop up on the other device.
///
/// While Shuttle runs on a PC and no pairing page is open, the pairing endpoint of the "Add device" page ([PairHost], fixed port
/// [pairNearbyPort]) stays open in the background, without a QR code. A request ("X wants to pair with this computer") is shown
/// as a dialog ([onRequest]); "Accept" hands the endpoint over to a pairing page where both people type the other computer's
/// code, exactly as on "Add device". This computer stays the side that is connected to, so it also works when only the other
/// direction gets through (a PC behind a phone's USB tethering can reach the home PC, not the other way round).
///
/// Nothing new is trusted: the request is the same unauthenticated `nearby-hello` the "Add device" page already took, a person
/// has to accept it, and only typing both codes pairs. Per-address limits and "Ignore" apply as there; ignored addresses stay
/// ignored until Shuttle restarts.
///
/// Pairing pages that open their own endpoint on that port call [hold] first and [release] when they close.
class PairRequestListener {
  /// One per app ([instance]); tests make their own
  @visibleForTesting
  PairRequestListener();

  static final instance = PairRequestListener();

  /// Opens the background endpoint on [pairNearbyPort] ([openBackgroundPairHost]); null when it can't (port taken)
  Future<PairHost?> Function()? _openHost;

  /// Shows the request; resolves to true (accept), false (ignore) or null (no answer, e.g. the other PC gave up: [gone]).
  /// Set by the app; without it requests are not taken.
  Future<bool?> Function(PairPeerInfo peer, ValueListenable<bool> gone)? _onRequest;

  /// Opens the pairing page for an accepted request; resolves when the page has closed (it closes [host])
  Future<void> Function(PairHost host)? _openPairing;

  PairHost? _host;
  int _holds = 0;
  Timer? _timer;
  Future<void>? _starting;

  /// Addresses whose requests were ignored (until Shuttle restarts)
  final _ignoredIps = <String>{};

  /// The request currently shown, and how to take it off the screen
  PairPeerInfo? _shown;
  ValueNotifier<bool>? _gone;

  /// Whether the endpoint is open (for tests and the log)
  @visibleForTesting
  PairHost? get host => _host;

  /// Starts listening (PCs only; once, later calls are ignored)
  void start({
    required Future<PairHost?> Function() openHost,
    required Future<bool?> Function(PairPeerInfo peer, ValueListenable<bool> gone) onRequest,
    required Future<void> Function(PairHost host) openPairing,
  }) {
    if (_openHost != null) return;
    _openHost = openHost;
    _onRequest = onRequest;
    _openPairing = openPairing;
    _schedule(Duration.zero);
  }

  /// A pairing page needs the port: closes the background endpoint until [release]
  Future<void> hold() async {
    _holds++;
    _timer?.cancel();
    await _starting;
    await _close();
  }

  void release() {
    if (_holds == 0) return;
    _holds--;
    if (_holds == 0) _schedule(const Duration(milliseconds: 300));
  }

  /// Stops listening (tests)
  @visibleForTesting
  Future<void> stop() async {
    _openHost = null;
    _timer?.cancel();
    await _starting;
    await _close();
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (_openHost == null || _holds > 0) return;
    _timer = Timer(delay, () => _starting = _open());
  }

  Future<void> _open() async {
    final openHost = _openHost;
    if (openHost == null || _holds > 0 || _host != null) return;
    PairHost? host;
    try {
      host = await openHost();
    } catch (e) {
      _logger.info('could not open the pairing endpoint', e);
    }
    if (host == null || _holds > 0 || _openHost == null) {
      // The port is taken (another Shuttle on this PC), or a page took it meanwhile
      await host?.close();
      _schedule(const Duration(seconds: 30));
      return;
    }
    _host = host;
    host.state.addListener(_onState);
    // Check now and then whether to replace it (old enough and nobody asking)
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _maybeRenew());
  }

  /// The background endpoint: the "Add device" page's, on [pairNearbyPort], without a QR code. Null if the port is taken.
  static Future<PairHost?> openBackgroundPairHost(Ref ref) async {
    final me = ref.read(deviceFullInfoProvider);
    final settings = ref.read(settingsProvider);
    final security = ref.read(securityProvider);
    final self = PairPeerInfo(
      fingerprint: security.certificateHash,
      alias: me.alias == '-' ? settings.alias : me.alias,
      model: me.deviceModel,
      type: me.deviceType.name,
      port: me.port > 0 ? me.port : settings.port,
      https: me.https,
      addresses: pairAddresses(ref.read(localIpProvider)),
    );
    final host = PairHost(
      self: self,
      certificatePem: security.certificate,
      privateKeyPem: security.privateKey,
      ips: const [], // no QR code is shown
      codeLifetime: pairRequestHostLifetime,
      onPaired: (peer, ip, secret) => savePairing(ref, peer, ip, secret, method: pairMethodNearby),
    );
    await host.start();
    if (host.acceptsNearby) return host;
    await host.close();
    return null;
  }

  Future<void> _close() async {
    final h = _host;
    _host = null;
    _gone?.value = true;
    if (h == null) return;
    h.state.removeListener(_onState);
    await h.close();
  }

  void _maybeRenew() {
    final st = _host?.state.value;
    if (st == null || st.request != null || _shown != null) return;
    final left = st.expiresAt?.difference(DateTime.now());
    if (st.stage == PairHostStage.showingCode && left != null && left > _renewBefore) return;
    unawaited(_replace());
  }

  Future<void> _replace() async {
    _timer?.cancel();
    await _close();
    _schedule(Duration.zero);
  }

  void _onState() {
    final host = _host;
    final st = host?.state.value;
    if (host == null || st == null) return;
    if (st.stage == PairHostStage.failed) {
      // Ran out: take a pop-up away and open a fresh endpoint (after the pop-up has gone, see [_ask])
      _gone?.value = true;
      if (_shown == null) unawaited(_replace());
      return;
    }
    final peer = st.request;
    if (peer == null) {
      _gone?.value = true; // the other PC gave up (closed its page): take the dialog away
      return;
    }
    if (_shown != null) return;
    if (_ignoredIps.contains(st.requestIp)) {
      host.ignoreNearby();
      return;
    }
    unawaited(_ask(host, peer, st.requestIp));
  }

  Future<void> _ask(PairHost host, PairPeerInfo peer, String? ip) async {
    final onRequest = _onRequest;
    if (onRequest == null) return;
    _shown = peer;
    final gone = _gone = ValueNotifier(false);
    _logger.info('${peer.alias} wants to pair (from $ip)');
    bool? accept;
    try {
      accept = await onRequest(peer, gone);
    } catch (e) {
      _logger.warning('could not show the pairing request', e);
    } finally {
      _shown = null;
      _gone = null;
      gone.dispose();
    }
    if (_host != host) return; // closed meanwhile (a pairing page took the port)
    if (host.state.value.request?.fingerprint != peer.fingerprint) {
      // That computer gave up, or the endpoint ran out: deal with whatever is there now (a new request, or a fresh endpoint)
      _onState();
      return;
    }
    if (accept == false) {
      if (ip != null) _ignoredIps.add(ip);
      host.ignoreNearby();
      return;
    }
    if (accept != true) return;
    if (host.state.value.stage != PairHostStage.showingCode) {
      _onState();
      return;
    }
    // Hand the endpoint over to the pairing page: it is no longer this listener's (the page closes it)
    _host = null;
    _timer?.cancel();
    host.state.removeListener(_onState);
    _holds++;
    host.acceptNearby();
    try {
      if (host.state.value.nearby) await _openPairing!(host);
    } finally {
      await host.close(); // the page closes it too; make sure the port is free before listening again
      release();
    }
  }
}
