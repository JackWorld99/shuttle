import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/widget/shareme/update_cover.dart';
import 'package:refena_flutter/refena_flutter.dart';

// PC: "Updating Shuttle" covers the window while the installer prepares the update, because Shuttle closes right after that.

class _Update extends SmUpdateNotifier {
  @override
  SmUpdateState init() => const SmUpdateState(phase: SmUpdatePhase.ready, manifest: null, progress: 1, autoCheck: true);

  void show(SmUpdatePhase phase, {double progress = 0, bool quiet = false}) => state = state.copyWith(phase: phase, progress: progress, quiet: quiet);
}

void main() {
  late _Update update;
  late int taps;
  final field = FocusNode();
  tearDownAll(field.dispose);

  Future<void> open(WidgetTester tester) async {
    update = _Update();
    taps = 0;
    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpWidget(
      RefenaScope(
        overrides: [smUpdateProvider.overrideWithNotifier((ref) => update)],
        child: TranslationProvider(
          child: MaterialApp(
            theme: buildShareMeTheme(Brightness.light),
            builder: (context, child) => UpdateCover(child: child!),
            home: Scaffold(
              body: Column(
                children: [
                  TextButton(onPressed: () => taps++, child: const Text('Send')),
                  TextField(focusNode: field),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Covers the page, and nothing below it can be used any more', (tester) async {
    await open(tester);
    field.requestFocus();
    await tester.pump();
    expect(field.hasFocus, isTrue);
    await tester.tap(find.text('Send'));
    expect(taps, 1);
    expect(find.text('Updating Shuttle'), findsNothing);

    update.show(SmUpdatePhase.installing);
    await tester.pumpAndSettle();
    expect(find.text('Updating Shuttle'), findsOneWidget);
    expect(field.hasFocus, isFalse, reason: 'what is typed now would be lost');
    await tester.tap(find.text('Send'), warnIfMissed: false);
    expect(taps, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Goes away if the update did not work out, and the page is as it was', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'half a sentence');
    update.show(SmUpdatePhase.installing, progress: 0.4);
    await tester.pumpAndSettle();
    update.show(SmUpdatePhase.ready);
    await tester.pumpAndSettle();
    expect(find.text('Updating Shuttle'), findsNothing);
    expect(find.text('half a sentence'), findsOneWidget);
    await tester.tap(find.text('Send'));
    expect(taps, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Not for an update that installs by itself', (tester) async {
    await open(tester);
    update.show(SmUpdatePhase.installing, quiet: true);
    await tester.pumpAndSettle();
    expect(find.text('Updating Shuttle'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets("Not on the phone: there the system's installer comes up", (tester) async {
    await open(tester);
    update.show(SmUpdatePhase.installing);
    await tester.pumpAndSettle();
    expect(find.text('Updating Shuttle'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
