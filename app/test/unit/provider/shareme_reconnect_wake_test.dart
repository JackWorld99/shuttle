import 'package:localsend_app/provider/network/shareme_reconnect_wake.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:test/test.dart';

void main() {
  test('a network change wakes now and at the follow-up times; a new change starts them over', () async {
    // Real time, with the follow-ups scaled down from 5, 15 and 30 s (testWidgets' fake clock hung here)
    final wake = ReconnectWake(times: const [Duration.zero, Duration(milliseconds: 400), Duration(milliseconds: 1200)]);
    final seen = <Device?>[];
    final subscription = wake.wakes.listen(seen.add);
    final clock = Stopwatch()..start();
    Future<void> at(int ms) => Future<void>.delayed(Duration(milliseconds: ms - clock.elapsedMilliseconds));

    wake.networkChanged();
    await at(100);
    expect(seen, [null]);
    await at(700);
    expect(seen, [null, null], reason: 'the 400 ms wake came');

    // Another change at 700 ms: the first change's 1200 ms wake is dropped, the second change's come at 1100 and 1900 ms
    wake.networkChanged();
    await at(800);
    expect(seen, hasLength(3));
    await at(2600);
    expect(seen, [null, null, null, null, null], reason: 'two more from the second change, none left from the first');

    await subscription.cancel();
  });

  test('a device confirmed again wakes what waits for it, with the address it was confirmed at', () async {
    final wake = ReconnectWake(times: const [Duration.zero]);
    final seen = <Device?>[];
    final subscription = wake.wakes.listen(seen.add);

    wake.deviceConfirmed(
      const Device(
        signalingId: null,
        ip: '100.64.0.9',
        version: '2.1',
        port: 53317,
        https: true,
        fingerprint: 'pc',
        alias: 'PC',
        deviceModel: null,
        deviceType: DeviceType.desktop,
        download: false,
        channels: [],
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(seen.map((d) => (d?.fingerprint, d?.ip)), [('pc', '100.64.0.9')]);

    await subscription.cancel();
  });
}
