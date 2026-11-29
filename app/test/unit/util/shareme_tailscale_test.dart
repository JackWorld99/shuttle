import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/util/shareme_tailscale.dart';

/// The shape of `tailscale status --json` (fields Shuttle reads; made-up addresses)
String _status({String state = 'Running', List<Map<String, dynamic>> peers = const []}) => jsonEncode({
  'BackendState': state,
  'Self': {
    'HostName': 'SoulCompiler',
    'UserID': 7,
    'TailscaleIPs': ['100.114.1.1', 'fd7a:115c:a1e0::1'],
    'Online': true,
  },
  'Peer': {for (var i = 0; i < peers.length; i++) 'nodekey:$i': peers[i]},
});

Map<String, dynamic> _peer(String name, String ip, {int user = 7, bool? online = true, String os = 'windows'}) => {
  'HostName': name,
  'OS': os,
  'UserID': user,
  'TailscaleIPs': [ip, 'fd7a:115c:a1e0::2'],
  'Online': ?online,
};

void main() {
  test('your own online devices, with their Tailscale IPv4 address', () {
    final peers = parseTailnetPeers(
      _status(
        peers: [
          _peer('DESKTOP-UJ6UD0H', '100.100.253.90'),
          _peer('M2007J3SG', '100.95.103.9', os: 'android'),
        ],
      ),
    );
    expect(peers, [
      (name: 'DESKTOP-UJ6UD0H', ip: '100.100.253.90', os: 'windows'),
      (name: 'M2007J3SG', ip: '100.95.103.9', os: 'android'),
    ]);
  });

  test('offline devices and devices of other people are left out', () {
    final peers = parseTailnetPeers(
      _status(
        peers: [
          _peer('off', '100.100.1.1', online: false),
          _peer('shared-with-me', '100.100.1.2', user: 99),
          _peer('older-tailscale-without-online-flag', '100.100.1.3', online: null),
        ],
      ),
    );
    expect(peers.map((p) => p.name), ['older-tailscale-without-online-flag']);
  });

  test('nothing when Tailscale is not running or the output is not a status', () {
    expect(parseTailnetPeers(_status(state: 'Stopped', peers: [_peer('a', '100.100.1.1')])), isEmpty);
    expect(parseTailnetPeers(_status(state: 'NeedsLogin', peers: [_peer('a', '100.100.1.1')])), isEmpty);
    expect(parseTailnetPeers(''), isEmpty);
    expect(parseTailnetPeers('failed to connect to local tailscaled'), isEmpty);
    expect(parseTailnetPeers('[]'), isEmpty);
    expect(parseTailnetPeers(jsonEncode({'BackendState': 'Running', 'Peer': null})), isEmpty);
  });

  test('an address outside the Tailscale range is not used', () {
    final peers = parseTailnetPeers(_status(peers: [_peer('odd', '192.168.0.5')]));
    expect(peers, isEmpty);
  });
}
