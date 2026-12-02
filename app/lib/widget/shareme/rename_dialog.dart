import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';

/// Shuttle: "Rename" with one text field: this device's own name (settings) or the name of one of "my devices" (device menu).
/// Returns the text as typed (null if cancelled).
Future<String?> showRenameDialog(BuildContext context, {required String current, required String hint}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameDialog(current: current, hint: hint),
  );
}

/// Owns its text controller, which must live until the dialog has faded out.
class _RenameDialog extends StatefulWidget {
  final String current;
  final String hint;

  const _RenameDialog({required this.current, required this.hint});

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.shareme.settings.rename),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(hintText: widget.hint, fillColor: context.sm.bg, counterText: ''),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.shareme.settings.cancel)),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          style: TextButton.styleFrom(foregroundColor: context.sm.accent),
          child: Text(t.shareme.settings.save),
        ),
      ],
    );
  }
}
