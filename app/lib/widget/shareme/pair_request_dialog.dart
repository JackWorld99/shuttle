import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/shareme_pairing/pair_protocol.dart' show PairPeerInfo;

/// Shuttle: "X wants to pair with this computer: Ignore / Accept", for a request that arrives while no pairing page is open
/// (shareme_pair_requests.dart). Resolves to true (accept), false (ignore) or null when [gone] turns true first (the other
/// computer gave up).
Future<bool?> showPairRequestDialog(BuildContext context, {required PairPeerInfo peer, required ValueListenable<bool> gone}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PairRequestDialog(peer: peer, gone: gone),
  );
}

class _PairRequestDialog extends StatefulWidget {
  final PairPeerInfo peer;
  final ValueListenable<bool> gone;

  const _PairRequestDialog({required this.peer, required this.gone});

  @override
  State<_PairRequestDialog> createState() => _PairRequestDialogState();
}

class _PairRequestDialogState extends State<_PairRequestDialog> {
  @override
  void initState() {
    super.initState();
    widget.gone.addListener(_onGone);
  }

  @override
  void dispose() {
    widget.gone.removeListener(_onGone);
    super.dispose();
  }

  void _onGone() {
    if (widget.gone.value && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final s = t.shareme.pair;
    final peer = widget.peer;
    return AlertDialog(
      title: Text(s.requestTitle(name: peer.alias)),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (peer.model != null) ...[
              Text(peer.model!, style: ShareMeText.meta.copyWith(color: c.ink2)),
              const SizedBox(height: 10),
            ],
            Text(
              s.requestHintPopup(name: peer.alias),
              style: ShareMeText.body.copyWith(color: c.ink2),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(s.requestIgnore)),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: c.accent),
          child: Text(s.requestAccept),
        ),
      ],
    );
  }
}
