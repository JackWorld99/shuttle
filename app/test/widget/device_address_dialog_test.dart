import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/widget/shareme/device_address_dialog.dart';

void main() {
  group('an address typed for one of my devices', () {
    test('an IPv4 address, with or without a port', () {
      expect(parseDeviceAddress('192.168.0.11', defaultPort: 53317), (ip: '192.168.0.11', port: 53317));
      expect(parseDeviceAddress('  100.114.181.103 ', defaultPort: 53317), (ip: '100.114.181.103', port: 53317));
      expect(parseDeviceAddress('192.168.0.11:53347', defaultPort: 53317), (ip: '192.168.0.11', port: 53347));
    });

    test('anything else is refused', () {
      for (final text in [
        '',
        'soulcompiler',
        '192.168.0',
        '192.168.0.256',
        '192.168.0.11:0',
        '192.168.0.11:70000',
        'http://192.168.0.11',
        '192.168.0.11 x',
      ]) {
        expect(parseDeviceAddress(text, defaultPort: 53317), isNull, reason: text);
      }
    });
  });
}
