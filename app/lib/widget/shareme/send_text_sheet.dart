import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/util/message_preview.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart' show queueAndTell;
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:uuid/uuid.dart';

/// Shuttle: text longer than this doesn't go into the text field, which lays out all of it at once however few lines it shows
/// (one word of 256 KB took 6 seconds, 1 MB took 98): it is shown as a card instead and still sent in full. Same length as the
/// beginning [messageExcerpt] shows of a received text.
const longTextLimit = 8000;

/// Shuttle: hands an edit that would make the field longer than [longTextLimit] (usually a paste) to [onLong] and empties the
/// field, before the field lays it out
class LongTextFormatter extends TextInputFormatter {
  final void Function(String text) onLong;

  LongTextFormatter(this.onLong);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length <= longTextLimit) return newValue;
    onLong(newValue.text);
    return TextEditingValue.empty;
  }
}

/// "Send text or a link" sheet.
///
/// - Reads the clipboard once when opened (since Android 10 only the foreground app may read it); if it has content,
///   a "Paste" suggestion appears at the top.
/// - Below, the target is chosen ([SendTargetList], shared with the send-files sheet); the only online "My devices" entry is preselected.
/// - Text is sent on its own, not added to the selected files, so it doesn't get mixed up with photos the user already picked.
///
/// [to]: the device (fingerprint) to send to unless the user picks another one
Future<void> showSendTextSheet(BuildContext context, {String? to}) {
  return showSmSheet<void>(context, maxWidth: 480, scroll: false, builder: (_) => _SendTextSheet(to: to));
}

class _SendTextSheet extends StatefulWidget {
  final String? to;

  const _SendTextSheet({this.to});

  @override
  State<_SendTextSheet> createState() => _SendTextSheetState();
}

class _SendTextSheetState extends State<_SendTextSheet> with Refena {
  final _controller = TextEditingController();
  String? _clipboard;
  late String? _selected = widget.to;
  bool _userChose = false;

  /// A text too long for the field ([longTextLimit]), sent as it is, and its size in bytes
  String? _long;
  int _longBytes = 0;

  void _setLong(String text) => setState(() {
    _long = text;
    _longBytes = utf8.encode(text).length;
  });

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
    unawaited(_readClipboardOnce());
  }

  Future<void> _readClipboardOnce() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (mounted && text != null && text.isNotEmpty) setState(() => _clipboard = text);
    } catch (_) {
      // Clipboard unreadable (system restriction or no content): no suggestion
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final vm = ref.read(sendTabVmProvider);
    final device = sendTargetDevice(vm, _selected);
    final offline = device == null ? offlineMineTarget(vm, _selected) : null;
    final text = _long ?? _controller.text;
    if ((device == null && offline == null) || (_long == null && text.trim().isEmpty)) return;
    final bytes = utf8.encode(text);
    // Built the same way as LocalSend's AddMessageAction (the text is sent as an in-memory text/plain file)
    final file = CrossFile(
      name: '${const Uuid().v4()}.txt',
      fileType: FileType.text,
      size: bytes.length,
      thumbnail: null,
      asset: null,
      path: null,
      bytes: bytes,
      lastModified: null,
      lastAccessed: null,
    );
    Navigator.of(context).pop();
    if (device == null) {
      // Shuttle send queue: an offline "my device": the text waits and goes out once it is back
      await queueAndTell(ref, fingerprint: offline!.fingerprint, alias: offline.alias, files: [file]);
      return;
    }
    await ref.notifier(sendProvider).startSession(target: device, files: [file], background: false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final vm = context.watch(sendTabVmProvider);
    if (!_userChose && _selected == null) _selected = defaultSendTarget(vm);
    final device = sendTargetDevice(vm, _selected) ?? offlineMineTarget(vm, _selected);
    final queued = device != null && sendTargetDevice(vm, _selected) == null;
    final text = _controller.text;
    final long = _long;
    final clip = _clipboard;
    final showClip = clip != null && clip != text.trim() && clip != long?.trim();
    final clipIsLink = clip != null && looksLikeLink(clip);
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                child: Text(t.shareme.text.sheetTitle, style: ShareMeText.title.copyWith(color: c.ink, fontSize: 18)),
              ),
              if (showClip)
                DecoratedBox(
                  decoration: smInsetDecoration(c),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    child: Row(
                      children: [
                        Icon(clipIsLink ? LucideIcons.link : LucideIcons.clipboard, size: 18, color: c.ink2),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                clipIsLink ? t.shareme.text.clipboardLink : t.shareme.text.clipboardText,
                                style: ShareMeText.meta.copyWith(color: c.ink2),
                              ),
                              Text(
                                messageLabel(clip),
                                style: (clipIsLink ? ShareMeText.data : ShareMeText.body).copyWith(color: c.ink, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            if (clip.length > longTextLimit) {
                              _setLong(clip);
                              return;
                            }
                            _controller.text = clip;
                            _controller.selection = TextSelection.collapsed(offset: clip.length);
                          },
                          child: Text(t.shareme.text.paste),
                        ),
                      ],
                    ),
                  ),
                ),
              if (showClip) const SizedBox(height: 10),
              if (long != null)
                _LongTextCard(text: long, bytes: _longBytes, onRemove: () => setState(() => _long = null))
              else
                TextField(
                  controller: _controller,
                  minLines: 3,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  inputFormatters: [LongTextFormatter(_setLong)],
                  decoration: InputDecoration(hintText: t.shareme.text.hint, fillColor: c.bg),
                  style: ShareMeText.body.copyWith(color: c.ink),
                ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Text(t.shareme.text.sendTo, style: ShareMeText.section.copyWith(color: c.ink2)),
              ),
              Flexible(
                child: SendTargetList(
                  selected: _selected,
                  onSelect: (fp) => setState(() {
                    _selected = fp;
                    _userChose = true;
                  }),
                ),
              ),
              const SizedBox(height: 14),
              SendToButton(
                device: device,
                enabled: long != null || text.trim().isNotEmpty,
                label: queued ? t.shareme.send.queueTo(name: device.alias) : t.shareme.text.send,
                onPressed: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shuttle: a text too long for the field: its size and how it begins, and a button to remove it
class _LongTextCard extends StatelessWidget {
  final String text;
  final int bytes;
  final VoidCallback onRemove;

  const _LongTextCard({required this.text, required this.bytes, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return DecoratedBox(
      decoration: smInsetDecoration(c),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.fileText, size: 18, color: c.ink2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.shareme.text.longText(size: formatSize(bytes)),
                    style: ShareMeText.meta.copyWith(color: c.ink2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    messageLabel(text),
                    style: ShareMeText.body.copyWith(color: c.ink, fontSize: 13),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: t.shareme.text.remove,
              onPressed: onRemove,
              icon: Icon(LucideIcons.x, size: 18, color: c.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

/// Same check as LocalSend's ReceivePageVm.isLink: no whitespace, a complete absolute URL.
/// Shuttle security: only http / https URLs with a host count as a "link" and get an "Open" button.
/// Any "xxx://" used to count (as in LocalSend): e.g. if someone sends file://some-computer/x, one tap on "Open" on Windows
/// could send your login credentials to that computer, or launch another program.
bool looksLikeLink(String text) {
  final s = text.trim();
  if (s.contains(RegExp(r'\s'))) return false;
  final uri = Uri.tryParse(s);
  return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}
