import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/model/state/network_state.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_isolates/util/network_interfaces.dart';
import 'package:logging/logging.dart';
import 'package:network_info_plus/network_info_plus.dart' as plugin;
import 'package:refena_flutter/refena_flutter.dart';

final _logger = Logger('NetworkInfo');

final localIpProvider = ReduxProvider<LocalIpService, NetworkState>((ref) {
  return LocalIpService(
    ref.notifier(settingsProvider),
  );
});

StreamSubscription? _subscription;

/// Shuttle: after each connectivity event the addresses are read again at these delays. The event can come before the new
/// network's address is set up, and no second one follows: measured on the phone (Xiaomi, Android), with the Wi-Fi back the
/// event came, the addresses read then had no Wi-Fi address (it appeared about 2 s later), and the app thought it had no Wi-Fi
/// until the next change, so nothing reacted to the Wi-Fi coming back (docs/wifi-test-2026-11-28.md).
const _refetchDelays = [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10)];
final _refetchTimers = <Timer>[];

/// Shuttle: Windows gets no connectivity events here (LocalSend left them out there, issues #12 and #78), so a PC never
/// noticed that it changed networks (plugged into a phone's USB tethering, another Wi-Fi): devices weren't looked for again and
/// waiting transfers didn't retry (home_page.dart reacts to changed addresses). The addresses are read again every 30 s instead.
const _windowsPollInterval = Duration(seconds: 30);
Timer? _windowsPoll;

/// Shuttle: whether the local addresses really changed (Wi-Fi ↔ mobile data, Tailscale connecting or disconnecting). If so, the
/// old device list should be cleared and a new scan started; otherwise, after the phone switches to mobile data, "my devices"
/// still show as being on the same Wi-Fi (direct). Only the address sets are compared (order ignored); the first addresses after
/// app start don't count, since startup scans anyway.
bool localIpsChanged(NetworkState prev, NetworkState next) {
  return prev.initialized && !const SetEquality<String>().equals(prev.localIps.toSet(), next.localIps.toSet());
}

class LocalIpService extends ReduxNotifier<NetworkState> {
  final SettingsService _settingsService;

  LocalIpService(this._settingsService);

  @override
  NetworkState init() {
    return const NetworkState(
      localIps: [],
      initialized: false,
    );
  }

  @override
  get initialAction => InitLocalIpAction();
}

/// Fetches the local IP address and registers a listener to update the IP address
class InitLocalIpAction extends ReduxAction<LocalIpService, NetworkState> {
  @override
  NetworkState reduce() {
    if (!kIsWeb) {
      // ignore: discarded_futures
      _subscription?.cancel();

      if (checkPlatform([TargetPlatform.windows])) {
        // https://github.com/localsend/localsend/issues/12
        // https://github.com/localsend/localsend/issues/78
        _windowsPoll?.cancel();
        // ignore: discarded_futures
        _windowsPoll = Timer.periodic(_windowsPollInterval, (_) => dispatchAsync(FetchLocalIpAction()));
      } else {
        _subscription = Connectivity().onConnectivityChanged.listen((_) async {
          for (final timer in _refetchTimers) {
            timer.cancel();
          }
          _refetchTimers.clear();
          for (final delay in _refetchDelays) {
            // ignore: discarded_futures
            _refetchTimers.add(Timer(delay, () => dispatchAsync(FetchLocalIpAction())));
          }
          await dispatchAsync(FetchLocalIpAction());
        });
      }
    }

    return state;
  }

  @override
  void after() {
    // ignore: discarded_futures
    dispatchAsync(FetchLocalIpAction());
  }
}

class FetchLocalIpAction extends AsyncReduxAction<LocalIpService, NetworkState> {
  @override
  Future<NetworkState> reduce() async {
    final result = await _getIp(
      whitelist: notifier._settingsService.state.networkWhitelist,
      blacklist: notifier._settingsService.state.networkBlacklist,
    );
    // Shuttle: unchanged (read again after an event or by the Windows poll): keep the state, so nothing rebuilds or logs
    if (state.initialized &&
        const ListEquality<String>().equals(state.localIps, result.ips) &&
        const MapEquality<String, String>().equals(state.interfaceNames, result.interfaceNames)) {
      return state;
    }
    _logger.info('Network state: ${[for (final a in result.ips) result.interfaceNames[a] == null ? a : '$a (${result.interfaceNames[a]})']}');
    return NetworkState(
      localIps: result.ips,
      interfaceNames: result.interfaceNames,
      initialized: true,
    );
  }
}

Future<({List<String> ips, Map<String, String> interfaceNames})> _getIp({
  required List<String>? whitelist,
  required List<String>? blacklist,
}) async {
  final info = plugin.NetworkInfo();
  String? ip;
  try {
    ip = await info.getWifiIP();
  } catch (e) {
    _logger.warning('Failed to get wifi IP', e);
  }

  final interfaces = await getNetworkInterfaces(
    whitelist: whitelist,
    blacklist: blacklist,
  );
  final nativeResult = interfaces
      .map((interface) => interface.addresses.map((a) => a.address).toList())
      .expand((ip) => ip)
      .where((ip) => !ip.contains(':')) // ignore IPv6 for now
      .toList();
  final interfaceNames = ipv4InterfaceNames(interfaces);

  final addresses = rankIpAddresses(nativeResult, ip);
  return (ips: addresses, interfaceNames: interfaceNames);
}

/// Shuttle: the network interface of each IPv4 address (Android: wlan0 / rmnet_data0 / tun0 …, Windows: Wi-Fi / Tailscale …).
/// Pairing uses it to drop addresses the peer can't reach, such as the mobile-data interface (pairAddresses), instead of guessing
/// Tailscale from the address range alone.
Map<String, String> ipv4InterfaceNames(Iterable<NetworkInterface> interfaces) {
  return {
    for (final interface in interfaces)
      for (final a in interface.addresses)
        if (a.type == InternetAddressType.IPv4) a.address: interface.name,
  };
}

List<String> rankIpAddresses(List<String> nativeResult, String? thirdPartyResult) {
  if (thirdPartyResult == null) {
    // only take the list
    return nativeResult._rankIpAddresses(null);
  } else if (nativeResult.isEmpty) {
    // only take the first IP from third party library
    return [thirdPartyResult];
  } else if (thirdPartyResult.endsWith('.1')) {
    // merge
    return {thirdPartyResult, ...nativeResult}.toList()._rankIpAddresses(null);
  } else {
    // merge but prefer result from third party library
    return {thirdPartyResult, ...nativeResult}.toList()._rankIpAddresses(thirdPartyResult);
  }
}

/// Sorts Ip addresses with first being the most likely primary local address
/// Currently,
/// - sorts ending with ".1" last
/// - primary is always first
extension ListIpExt on List<String> {
  List<String> _rankIpAddresses(String? primary) {
    return sorted((a, b) {
      int scoreA = a == primary ? 10 : (a.endsWith('.1') ? 0 : 1);
      int scoreB = b == primary ? 10 : (b.endsWith('.1') ? 0 : 1);
      return scoreB.compareTo(scoreA);
    });
  }
}
