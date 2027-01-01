import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival_views.dart';
import 'package:localsend_app/widget/shareme/warm_up.dart';

// The first popup after the start of the computer comes from the tray, where Flutter draws nothing by itself. It is there at once only if
// everything it needs was drawn before.

void main() {
  testWidgets('In the tray every kind of popup is drawn once, and nothing of it stays', variant: TargetPlatformVariant.only(TargetPlatform.windows), (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShareMeTheme(Brightness.light),
        home: const SmAmbient(beneath: SmWarmUp(), child: SizedBox.expand()),
      ),
    );
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    addTearDown(() {
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    });

    final drawn = <Type>{};
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (i < 12) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20))); // the photo is decoded
      drawn.addAll(tester.widgetList<ArrivalView>(find.byType(ArrivalView)).map((view) => view.arrival.runtimeType));
    }
    expect(drawn, {PictureArrival, TextArrival, FileArrival});
    expect(find.byType(ArrivalView), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'then the tray is quiet again');
  });
}
