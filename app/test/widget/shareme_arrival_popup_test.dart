import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival_popup.dart';
import 'package:localsend_isolates/model/device.dart';

// Closing says that the text is copied. While another program holds the clipboard it isn't, and the next paste would bring out something old.

void main() {
  testWidgets('"Copy" closes the popup only once it has worked', variant: TargetPlatformVariant.only(TargetPlatform.windows), (tester) async {
    var free = false;
    var tries = 0;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(navigatorKey: navigator, theme: buildShareMeTheme(Brightness.light), home: const SizedBox.expand()),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => SmArrivalPopup(
            arrival: const AlwaysStoppedAnimation(TextArrival(text: 'See you at eight', link: null, copied: false, from: DeviceType.mobile)),
            onOpen: () async {},
            onRead: () async {},
            onCopy: () async {
              tries++;
              return free;
            },
            onCancel: () {},
            onLeave: () {},
            wanted: () => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final copy = find.text(t.shareme.text.copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(tries, 1);
    expect(copy, findsOneWidget);

    free = true;
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(tries, 2);
    expect(find.byType(SmArrivalPopup), findsNothing);
  });
}
