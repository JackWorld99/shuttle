import 'dart:async';

import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/util/ui/snackbar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Says that receiving is off, and turns it on. Not at once: while the app starts it is off for an instant.
class SmReceiveOff extends StatefulWidget {
  final EdgeInsets margin;

  const SmReceiveOff({this.margin = const EdgeInsets.fromLTRB(16, 4, 16, 4), super.key});

  @override
  State<SmReceiveOff> createState() => _SmReceiveOffState();
}

class _SmReceiveOffState extends State<SmReceiveOff> with Refena {
  late final Timer _timer;
  var _shown = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () => setState(() => _shown = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _turnOn() async {
    try {
      await ref.notifier(serverProvider).startServerFromSettings();
    } catch (e) {
      // For example another program uses the port
      if (mounted) context.showSnackBar('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final c = context.sm;
    return Padding(
      padding: widget.margin,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(color: c.warnContainer, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Icon(LucideIcons.wifiOff, size: 18, color: c.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Text(t.shareme.home.meHidden, style: ShareMeText.meta.copyWith(color: c.ink)),
            ),
            TextButton(onPressed: _turnOn, child: Text(t.shareme.home.turnOn)),
          ],
        ),
      ),
    );
  }
}
