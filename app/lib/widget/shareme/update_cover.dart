import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/progress_bar.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// PC: "Updating Shuttle" over the whole window while an update somebody asked for is being prepared, for 10 to 20 seconds. Shuttle
/// closes right after that, so nothing is to be begun here any more (a text typed now would be lost). The installer goes on with a
/// small window like this until the new version is there (ShowNotice in support/scripts/shuttle_windows-inno.iss).
class UpdateCover extends StatelessWidget {
  final Widget child;

  const UpdateCover({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    if (!checkPlatformIsDesktop()) return child;
    final (covered, progress) = context.watch(
      smUpdateProvider.select((s) => (s.phase == SmUpdatePhase.installing && !s.quiet, s.progress)),
    );
    return Stack(
      children: [
        ExcludeFocus(
          excluding: covered,
          child: ExcludeSemantics(excluding: covered, child: child),
        ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !covered,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
              child: covered ? _Updating(progress: progress) : const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }
}

class _Updating extends StatelessWidget {
  final double progress;

  const _Updating({required this.progress});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Material(
      color: c.bg,
      child: SmAmbient(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SmAppLogo(size: 76),
              const SizedBox(height: 26),
              Semantics(
                liveRegion: true,
                child: Text(t.shareme.update.updatingShuttle, style: ShareMeText.brand.copyWith(color: c.ink)),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 208,
                child: SmProgressBar(value: progress, height: 5, pace: const Duration(milliseconds: 800)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
