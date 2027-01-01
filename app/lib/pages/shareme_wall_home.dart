import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/pages/home_page.dart' show HomeTab;
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/shareme_history_page.dart';
import 'package:localsend_app/pages/shareme_pair_host_page.dart';
import 'package:localsend_app/pages/shareme_send_page.dart';
import 'package:localsend_app/pages/shareme_settings_page.dart';
import 'package:localsend_app/pages/tabs/send_tab.dart' show pickerOptions;
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/send_queue_runner.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/selection/shareme_handed_files.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/util/message_preview.dart' show messageLabelOf;
import 'package:localsend_app/util/native/clipboard_files.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/stay_awake.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/util/shareme_own_send.dart';
import 'package:localsend_app/util/shareme_send_goal.dart';
import 'package:localsend_app/util/shareme_send_pace.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrivals.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart';
import 'package:localsend_app/widget/shareme/message_sheet.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/photo/device_sheet.dart';
import 'package:localsend_app/widget/shareme/receive_off.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart';
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
import 'package:localsend_app/widget/shareme/send_text_sheet.dart';
import 'package:localsend_app/widget/shareme/sm_menu.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_app/widget/shareme/wall/wall_layout.dart';
import 'package:localsend_app/widget/shareme/wall/wall_shelf.dart';
import 'package:localsend_app/widget/shareme/wall/wall_tiles.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:logging/logging.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:uuid/uuid.dart';

final _logger = Logger('WallHome');

/// The PC's home page: everything it has received, as a wall of pictures, texts and files. The newest comes first and is the largest.
///
/// Above it who things go to (a click changes that) and one red button that sends. Files can be dropped anywhere. What is picked in
/// another way (pasted, or handed over by another program) is shown once more before it goes.
///
/// Nothing opens while something goes to one of my own devices: the header shows it. Other devices have to accept first, so they keep the
/// send page ([SmSendPage]), and so does everything that goes wrong.
class SmWallHome extends StatefulWidget {
  const SmWallHome({super.key});

  @override
  State<SmWallHome> createState() => _SmWallHomeState();
}

/// A send to one of my own devices that the header shows
class _Sending {
  final String id = const Uuid().v4();

  /// It takes longer than a moment: the header shows how far it is
  bool slow = false;

  /// As far as it is known (0 to 1)
  double sent = 0;

  /// Everything has arrived
  bool over = false;
}

class _SmWallHomeState extends State<SmWallHome> with Refena {
  /// After the app is opened, a device may take this long to show up before it counts as away
  static const _lookFor = Duration(seconds: 4);

  final _shelf = WallShelf();
  final _scroll = ScrollController();
  final _sendKey = GlobalKey();
  final _deviceKey = GlobalKey();

  /// How far down the wall is, in steps: what is far away isn't built
  final _step = ValueNotifier<int>(0);
  static const _stepHeight = 300.0;
  final _scrolled = ValueNotifier<bool>(false);

  /// The device picked in the sheet (fingerprint)
  String? _chosen;

  bool _looking = true;
  Timer? _lookingEnds;

  /// What goes to my own devices right now, by fingerprint
  final _sendings = <String, _Sending>{};

  /// Where something has just arrived (fingerprint)
  String? _delivered;
  Timer? _deliveredEnds;

  /// The send that "Stop sending?" is about
  String? _asked;

  /// Files are held over the window
  bool _dragged = false;

  /// Something is being picked, and goes out right after
  bool _busy = false;

  /// The settings or the history are open
  bool _pageOpen = false;

  /// What hung on the wall before; the others come in visibly
  Set<String>? _known;
  final _fresh = <String>{};

  /// The transfer that has just been copied
  String? _copied;
  Timer? _copiedEnds;

  final List<StreamSubscription<Object?>> _watches = [];
  late final AppLifecycleListener _lifecycle;

  /// Asked by [SmArrivals] when something comes: whether it can be seen here
  bool _inView() => mounted && (ModalRoute.of(context)?.isCurrent ?? false) && ref.read(settingsProvider).saveToHistory;

  @override
  void initState() {
    super.initState();
    _lookingEnds = Timer(_lookFor, () => setState(() => _looking = false));
    _shelf.addListener(_shelfChanged);
    _scroll.addListener(_scrolledTo);
    SmArrivals.inView = _inView;
    SmArrivals.live.addListener(_liveChanged);
    SmArrivals.copied.addListener(_copiedChanged);
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_shelf.lookAgain()),
      onShow: () => unawaited(_shelf.lookAgain()),
    );
    ensureRef((ref) {
      unawaited(_shelf.show(ref.read(receiveHistoryProvider)));
      _watches
        ..add(ref.stream(receiveHistoryProvider).listen((e) => unawaited(_shelf.show(e.next))))
        ..add(ref.stream(homePageControllerProvider).listen((e) => _tabAsked(e.next.currentTab)))
        ..add(ref.stream(sendProvider).listen((e) => _sendsChanged(e.next)))
        ..add(ref.stream(selectedSendingFilesProvider).listen((e) => _selectionChanged(e.next)));
      unawaited(ref.global.dispatchAsync(SendTabInitAction(context)));
    });
  }

  @override
  void dispose() {
    if (SmArrivals.inView == _inView) SmArrivals.inView = null;
    SmArrivals.live.removeListener(_liveChanged);
    SmArrivals.copied.removeListener(_copiedChanged);
    for (final watch in _watches) {
      unawaited(watch.cancel());
    }
    _lifecycle.dispose();
    _lookingEnds?.cancel();
    _deliveredEnds?.cancel();
    _copiedEnds?.cancel();
    _shelf.dispose();
    _scroll.dispose();
    _step.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  // ───────────────────────── The wall ─────────────────────────

  void _shelfChanged() {
    if (!mounted) return;
    final ids = {for (final i in _shelf.items) i.id};
    final known = _known;
    if (known != null) {
      final fresh = ids.difference(known);
      if (fresh.isNotEmpty) {
        _fresh.addAll(fresh);
        // Scrolled out and in again, it doesn't come in a second time
        Timer(const Duration(milliseconds: 900), () => _fresh.removeAll(fresh));
        _toTop();
      }
    }
    _known = ids;
    setState(() {});
  }

  void _toTop() {
    if (!_scroll.hasClients || _scroll.offset < 1) return;
    unawaited(_scroll.animateTo(0, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic));
  }

  void _liveChanged() {
    if (!mounted) return;
    if (SmArrivals.live.value != null && !_comingShown) _toTop();
    setState(() {});
  }

  bool _comingShown = false;

  void _copiedChanged() {
    final batch = SmArrivals.copied.value;
    if (batch == null || !mounted) return;
    SmArrivals.copied.value = null;
    setState(() => _copied = batch);
    _copiedEnds?.cancel();
    _copiedEnds = Timer(const Duration(milliseconds: 2800), () => setState(() => _copied = null));
  }

  void _scrolledTo() {
    final offset = _scroll.offset;
    _step.value = (offset / _stepHeight).floor();
    _scrolled.value = offset > 2;
  }

  Future<void> _open(WallItem item) async {
    final e = item.entry;
    if (!e.isMessage) {
      await openFile(context, e.fileType, e.path!);
      return;
    }
    final link = looksLikeLink(e.fileName);
    final who = link ? t.shareme.history.receivedLink(name: e.senderAlias) : t.shareme.history.receivedText(name: e.senderAlias);
    await showHistoryMessageSheet(context, message: e.fileName, header: who, sealFingerprint: e.senderFingerprint);
  }

  static Future<bool> _copy(WallItem item) async {
    final e = item.entry;
    return e.isMessage ? copyText(e.fileName) : copyFiles([e.path!]);
  }

  static void _showFolder(WallItem item) => unawaited(showInFolder(item.entry.path!));

  Future<void> _menu(WallItem item, Offset at) async {
    final text = item.kind == WallKind.text;
    final picked = await showSmMenu<_Do>(
      context,
      below: at & Size.zero,
      items: [
        SmMenuItem(_Do.open, LucideIcons.squareArrowOutUpRight, t.shareme.receive.open),
        SmMenuItem(_Do.copy, LucideIcons.copy, t.shareme.text.copy),
        if (!text) SmMenuItem(_Do.folder, LucideIcons.folder, t.shareme.safety.showInFolder),
        SmMenuItem(_Do.delete, LucideIcons.trash2, t.shareme.history.delete, grave: true),
      ],
    );
    if (!mounted) return;
    switch (picked) {
      case _Do.open:
        await _open(item);
      case _Do.copy:
        if (await _copy(item)) _say(t.shareme.arrive.copied);
      case _Do.folder:
        _showFolder(item);
      case _Do.delete:
        await deleteHistoryRecords(context, buildHistoryRecords([item.entry], const [], ({required isMessage, required type}) => true));
      case null:
        break;
    }
  }

  // ───────────────────────── Devices and sending ─────────────────────────

  SendGoal? _goal(SendTabVm vm) => findSendGoal(ref, vm, chosen: _chosen);

  SendGoal? get _goalNow => _goal(ref.read(sendTabVmProvider));

  static Rect _placeOf(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _pickDevice() async {
    final fingerprint = await showDeviceSheet(context, current: _goalNow?.fingerprint, below: _placeOf(_deviceKey));
    if (fingerprint == null || !mounted) return;
    setState(() => _chosen = fingerprint);
    if (_goalNow?.mine ?? false) await rememberSendTarget(ref, fingerprint);
  }

  Future<void> _addDevice() async => context.push(() => const SmPairHostPage());

  /// Below the red button: what to send
  Future<void> _askWhat() async {
    final option = await showSmMenu<FilePickerOption>(
      context,
      below: _placeOf(_sendKey),
      items: [
        for (final o in const [FilePickerOption.file, FilePickerOption.folder, FilePickerOption.text, FilePickerOption.clipboard])
          if (pickerOptions.contains(o))
            switch (o) {
              FilePickerOption.file => SmMenuItem(o, LucideIcons.file, t.shareme.home.file),
              FilePickerOption.folder => SmMenuItem(o, LucideIcons.folder, t.shareme.home.pickFolder),
              FilePickerOption.text => SmMenuItem(o, LucideIcons.type, t.shareme.home.text),
              _ => SmMenuItem(o, LucideIcons.clipboard, o.label),
            },
      ],
    );
    if (option != null && mounted) await _pickAndSend(option);
  }

  Future<void> _pickAndSend(FilePickerOption option) async {
    if (option == FilePickerOption.text) {
      final file = await showWriteTextSheet(context);
      if (file != null && mounted) await _send([file]);
      return;
    }
    if (option == FilePickerOption.clipboard) {
      // Nobody knows what is in there: it is shown first
      await ref.global.dispatchAsync(PickFileAction(option: option, context: context));
      if (mounted && ref.read(selectedSendingFilesProvider).isEmpty) _say(t.shareme.text.clipEmpty);
      return;
    }
    _busy = true;
    // What was pasted before and still waits there
    final waiting = ref.read(selectedSendingFilesProvider);
    try {
      _clearSelection();
      await ref.global.dispatchAsync(PickFileAction(option: option, context: context));
      if (mounted) await _sendSelection();
    } finally {
      if (mounted && waiting.isNotEmpty) await _askAbout(waiting);
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  /// They wait at the bottom until they are sent or put away
  Future<void> _askAbout(List<CrossFile> files) =>
      ref.redux(selectedSendingFilesProvider).dispatchAsync(AddFilesAction(files: files, converter: (CrossFile f) async => f));

  void _clearSelection() {
    if (ref.read(selectedSendingFilesProvider).isNotEmpty) ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction());
  }

  Future<void> _sendSelection() async {
    final files = ref.read(selectedSendingFilesProvider);
    if (files.isNotEmpty) await _send(files, onStart: _clearSelection);
  }

  /// To the device named above; puts it into the queue while that one is away. False if there is none.
  Future<bool> _send(List<CrossFile> files, {VoidCallback? onStart}) async {
    if (_goalNow == null) await _pickDevice();
    if (!mounted) return false;
    final goal = _goalNow;
    if (goal == null) return false;
    onStart?.call();
    if (goal.mine) {
      unawaited(_sendToOwn(goal, files));
    } else {
      // It has to accept, which the page of the transfer waits for
      await ref.notifier(sendProvider).startSession(target: goal.device!, files: files, background: false);
    }
    return true;
  }

  Future<void> _sendToOwn(SendGoal goal, List<CrossFile> files) async {
    unawaited(rememberSendTarget(ref, goal.fingerprint));
    Future<void> queue([QueueWait until = QueueWait.back]) =>
        queueAndTell(ref, fingerprint: goal.fingerprint, alias: goal.name, files: files, until: until);
    // One after another, which the queue does by itself, also if the app is closed meanwhile
    if (_sendings.containsKey(goal.fingerprint) || isSendingTo(ref, goal.fingerprint)) return queue(QueueWait.turn);

    final sending = _Sending();
    setState(() {
      _sendings[goal.fingerprint] = sending;
      _delivered = null;
    });
    final slow = Timer(ownSendMoment, () {
      if (!mounted) return;
      setState(() => sending.slow = true);
      StayAwake.begin();
    });
    try {
      final device = await findOwnDevice(ref, goal.fingerprint, looking: () => _looking && mounted);
      if (!mounted) return;
      if (device == null) {
        _end(goal, sending);
        await queue();
        return;
      }
      final notifier = ref.notifier(sendProvider)..trackResult(sending.id);
      await notifier.startSession(sessionId: sending.id, target: device, files: files, background: true);
      final result = notifier.takeResult(sending.id);
      slow.cancel();
      if (!mounted) return;
      if (hasArrived(result)) {
        await _arrived(goal, sending);
      } else {
        _end(goal, sending);
        await tellNotArrived(ref, result, sessionId: sending.id, name: goal.name, say: _say, queue: queue);
      }
    } finally {
      slow.cancel();
      if (sending.slow) StayAwake.end();
      _end(goal, sending);
    }
  }

  void _end(SendGoal goal, _Sending sending) {
    if (_sendings[goal.fingerprint] != sending) return;
    _sendings.remove(goal.fingerprint);
    if (mounted) setState(() {});
  }

  Future<void> _arrived(SendGoal goal, _Sending sending) async {
    if (sending.slow) {
      // The ring closes first
      setState(() => sending.over = true);
      await Future<void>.delayed(const Duration(milliseconds: 340));
      if (!mounted) return;
    }
    _end(goal, sending);
    if (_goalNow?.fingerprint != goal.fingerprint) return _say('${t.shareme.send.deliveredTo} ${goal.name}');
    setState(() => _delivered = goal.fingerprint);
    _deliveredEnds?.cancel();
    _deliveredEnds = Timer(ownSendDelivered, () => setState(() => _delivered = null));
  }

  Future<void> _stop(String sessionId) async {
    final start = ref.read(sendProvider)[sessionId]?.startTime;
    // What has only just begun is stopped without a question
    if (start != null && DateTime.now().millisecondsSinceEpoch - start > 12000) {
      _asked = sessionId;
      final stop = await confirmStopTransfer(context, sending: true);
      _asked = null;
      if (!stop || !mounted) return;
    }
    ref.notifier(sendProvider).cancelSession(sessionId);
  }

  /// There is nothing left to stop: the question goes away
  void _sendsChanged(Map<String, SendSessionState> sends) {
    final asked = _asked;
    final session = sends[asked];
    if (asked == null || !mounted || (session != null && isSendRunning(session))) return;
    _asked = null;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) Navigator.of(context).popUntil((route) => route is! PopupRoute);
  }

  Future<void> _openQueue(SendGoal goal) async {
    final result = await showSendQueueSheet(context, fingerprint: goal.fingerprint);
    // "Add more"
    if (result == SendQueueSheetResult.pick && mounted) await _pickAndSend(FilePickerOption.file);
  }

  /// One after another: it may take a while to read a folder
  Future<void> _drops = Future.value();

  void _dropped(DropDoneDetails details) {
    setState(() => _dragged = false);
    // The settings or the history would hide that it is being sent
    if (_pageOpen) Navigator.of(context).popUntil((route) => route.isFirst);
    _drops = _drops.then((_) => _sendDropped(details.files)).catchError((Object e) => _logger.warning('Could not send what was dropped', e));
  }

  Future<void> _sendDropped(List<DropItem> items) async {
    if (!mounted) return;
    ref.dispose(droppedFilesProvider);
    await addFilesAndFolders(ref.redux(droppedFilesProvider), items);
    if (!mounted) return;
    final files = ref.read(droppedFilesProvider);
    if (files.isNotEmpty && !await _send(files) && mounted) await _askAbout(files);
  }

  // ───────────────────────── Other pages ─────────────────────────

  Future<void> _openPage(Widget page) async {
    if (_pageOpen) return;
    _pageOpen = true;
    try {
      await context.push(() => SmScaffold(body: SafeArea(bottom: false, child: page)));
    } finally {
      _pageOpen = false;
    }
  }

  void _openHistory() => unawaited(_openPage(const SmHistoryPage()));

  void _openSettings() => unawaited(_openPage(const SmSettingsPage()));

  /// A shortcut or the tray asks for one of the former tabs
  void _tabAsked(HomeTab tab) {
    if (tab == HomeTab.transfer || !mounted) return;
    if (tab == HomeTab.settings) {
      _openSettings();
    } else {
      _openHistory();
    }
    ref.redux(homePageControllerProvider).dispatch(ChangeTabAction(HomeTab.transfer));
  }

  /// Something was pasted or handed over while the settings are open: it is asked about here
  void _selectionChanged(List<CrossFile> files) {
    if (files.isEmpty || !_pageOpen || _busy || !mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _say(String text) {
    if (mounted) showNotice(context, text);
  }

  // ───────────────────────── What it looks like ─────────────────────────

  @override
  Widget build(BuildContext context) {
    Translations.of(context); // rebuild on locale change
    final vm = context.watch(sendTabVmProvider);
    final goal = _goal(vm);
    final selection = context.watch(selectedSendingFilesProvider);
    final asking = selection.isNotEmpty && !_busy;
    final side = MediaQuery.sizeOf(context).width >= 600 ? 24.0 : 16.0;
    return PopScope(
      // Escape puts away what is about to be sent
      canPop: !asking,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _clearSelection();
      },
      child: NoticeSpot(
        bottom: asking ? 20 + _Ready.height + 10 : 20,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: DropTarget(
            onDragEntered: (_) => setState(() => _dragged = true),
            onDragExited: (_) => setState(() => _dragged = false),
            onDragDone: _dropped,
            child: Stack(
              children: [
                Column(
                  children: [
                    _Header(
                      goal: goal,
                      looking: _looking,
                      sending: _sendings[goal?.fingerprint],
                      delivered: goal != null && _delivered == goal.fingerprint,
                      sendKey: _sendKey,
                      deviceKey: _deviceKey,
                      scrolled: _scrolled,
                      // Without any device there is nothing to choose from
                      onDevice: goal == null && vm.nearbyDevices.isEmpty ? null : () => unawaited(_pickDevice()),
                      onQueue: goal == null ? null : () => unawaited(_openQueue(goal)),
                      onStop: (id) => unawaited(_stop(id)),
                      onSend: goal == null ? () => unawaited(_addDevice()) : () => unawaited(_askWhat()),
                      onSettings: _openSettings,
                    ),
                    if (context.watch(serverProvider) == null) SmReceiveOff(margin: EdgeInsets.fromLTRB(side, 0, side, 10)),
                    Expanded(child: _wall(context, bare: goal == null)),
                  ],
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 20,
                  child: _Ready(
                    files: asking ? selection : const [],
                    onSend: () => unawaited(_sendSelection()),
                    onClear: _clearSelection,
                  ),
                ),
                Positioned.fill(
                  child: _DropVeil(shown: _dragged, goal: goal),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double? _lastWidth;

  Widget _wall(BuildContext context, {required bool bare}) {
    if (_shelf.days == null) return const SizedBox.expand();
    final live = SmArrivals.live.value;
    _comingShown = live != null;
    if (_shelf.days!.isEmpty && live == null) {
      final recorded = context.watch(settingsProvider.select((s) => s.saveToHistory));
      return _Bare(
        text: recorded ? t.shareme.wall.empty : t.shareme.history.off,
        onHistory: context.watch(receiveHistoryProvider).isEmpty ? null : _openHistory,
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth >= 600 ? 24.0 : 16.0;
        final width = box.maxWidth - 2 * side;
        // Follows the edge of the window at once, everything else moves there
        final resized = _lastWidth != null && _lastWidth != width;
        _lastWidth = width;
        final still = resized || MediaQuery.disableAnimationsOf(context);
        final layout = WallLayout.of(
          _shelf.layoutDays(coming: live == null ? null : _thingOf(live.arrival)),
          width: width,
          letters: MediaQuery.textScalerOf(context).scale(1),
        );
        return PrimaryScrollController(
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(top: 6, bottom: 24),
            child: Column(
              children: [
                SizedBox(
                  width: box.maxWidth,
                  height: layout.height,
                  child: ValueListenableBuilder(
                    valueListenable: _step,
                    builder: (context, step, _) => _Hanging(
                      layout: layout,
                      items: {for (final i in _shelf.items) i.id: i},
                      side: side,
                      from: step * _stepHeight - 500,
                      to: (step + 1) * _stepHeight + box.maxHeight + 500,
                      still: still,
                      fresh: _fresh,
                      copied: _copied == null ? null : _shelf.items.firstWhereOrNull((i) => i.entry.batchId == _copied)?.id,
                      actions: WallActions(
                        onOpen: (item) => unawaited(_open(item)),
                        onCopy: _copy,
                        onFolder: _showFolder,
                        onMenu: (item, at) => unawaited(_menu(item, at)),
                      ),
                      live: live,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                _AllRecords(onTap: _openHistory),
              ],
            ),
          ),
        );
      },
    );
  }

  static WallThing _thingOf(Arrival arrival) =>
      arrival is PictureArrival ? const WallThing.picture('coming', 4 / 3) : const WallThing.paper('coming', slots: 2);
}

enum _Do { open, copy, folder, delete }

/// Everything in its place. Whatever gets another place moves there.
class _Hanging extends StatelessWidget {
  final WallLayout layout;
  final Map<String, WallItem> items;
  final double side;

  /// What is above or below isn't built
  final double from;
  final double to;
  final bool still;
  final Set<String> fresh;

  /// Has just been copied
  final String? copied;
  final WallActions actions;
  final LiveArrival? live;

  const _Hanging({
    required this.layout,
    required this.items,
    required this.side,
    required this.from,
    required this.to,
    required this.still,
    required this.fresh,
    required this.copied,
    required this.actions,
    required this.live,
  });

  static const _move = Duration(milliseconds: 520);
  static const _curve = Cubic(0.16, 1, 0.3, 1);

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final near = {
      for (final MapEntry(key: id, value: place) in layout.places.entries)
        if (place.bottom > from && place.top < to) id: place.translate(side, 0),
    };
    final live = this.live;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final d in layout.days)
          if (d.at.dy > from - 40 && d.at.dy < to)
            AnimatedPositioned(
              key: ValueKey(d.day),
              duration: still ? Duration.zero : _move,
              curve: _curve,
              left: side + d.at.dx + 2,
              top: d.at.dy,
              child: Text(
                historyDayLabel(context, d.day),
                style: ShareMeText.section.copyWith(color: c.ink2, fontSize: 15, height: 1.35, fontWeight: FontWeight.w600),
                maxLines: 1,
              ),
            ),
        // The light of all pictures lies below all of them
        for (final MapEntry(key: id, value: place) in near.entries)
          if (items[id] case final item? when item.kind == WallKind.picture)
            _Placed(
              key: ValueKey('glow $id'),
              place: wallGlowRect(place),
              still: still,
              child: _Coming(
                animate: fresh.contains(id),
                child: WallGlow(picture: wallPicture(item, place.size, pixelRatio)),
              ),
            ),
        for (final MapEntry(key: id, value: place) in near.entries)
          if (items[id] case final item?)
            _Placed(
              key: ValueKey(id),
              place: place,
              still: still,
              child: _Coming(
                animate: fresh.contains(id),
                child: WallTile(item: item, actions: actions, copied: id == copied),
              ),
            )
          else if (live != null)
            _Placed(
              key: ValueKey(id),
              place: place,
              still: still,
              child: _Coming(
                animate: true,
                child: ComingTile(arrival: live.arrival, onCancel: live.onCancel),
              ),
            ),
      ],
    );
  }
}

class _Placed extends StatelessWidget {
  final Rect place;
  final bool still;
  final Widget child;

  const _Placed({required this.place, required this.still, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedPositioned.fromRect(
      rect: place,
      duration: still ? Duration.zero : _Hanging._move,
      curve: _Hanging._curve,
      child: child,
    );
  }
}

/// Comes in once, when it is built.
class _Coming extends StatefulWidget {
  final bool animate;
  final Widget child;

  const _Coming({required this.animate, required this.child});

  @override
  State<_Coming> createState() => _ComingState();
}

class _ComingState extends State<_Coming> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: _Hanging._move, value: widget.animate ? 0 : 1);
  late final _curved = CurvedAnimation(parent: _in, curve: _Hanging._curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.value > 0 || _in.isAnimating) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curved,
    child: ScaleTransition(
      scale: Tween(begin: 0.86, end: 1.0).animate(_curved),
      child: widget.child,
    ),
  );
}

// ───── Header ─────

/// Who things go to, the red button, and the settings.
class _Header extends StatelessWidget {
  final SendGoal? goal;
  final bool looking;
  final _Sending? sending;
  final bool delivered;
  final GlobalKey sendKey;
  final GlobalKey deviceKey;
  final ValueNotifier<bool> scrolled;
  final VoidCallback? onDevice;
  final VoidCallback? onQueue;
  final ValueChanged<String> onStop;
  final VoidCallback onSend;
  final VoidCallback onSettings;

  const _Header({
    required this.goal,
    required this.looking,
    required this.sending,
    required this.delivered,
    required this.sendKey,
    required this.deviceKey,
    required this.scrolled,
    required this.onDevice,
    required this.onQueue,
    required this.onStop,
    required this.onSend,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final goal = this.goal;
    final hasUpdate = context.watch(smUpdateProvider.select((s) => s.hasNewVersion));
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return ValueListenableBuilder(
      valueListenable: scrolled,
      builder: (context, scrolled, child) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scrolled ? c.line : c.line.withValues(alpha: 0))),
        ),
        child: child,
      ),
      child: SizedBox(
        height: 72,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(
            children: [
              SizedBox(width: narrow ? 8 : 16),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _DeviceButton(
                    key: deviceKey,
                    goal: goal,
                    looking: looking,
                    own: sending,
                    delivered: delivered,
                    onTap: onDevice,
                    onQueue: onQueue,
                    onStop: onStop,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SmPressable(
                scale: 0.96,
                child: FilledButton(
                  key: sendKey,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: onSend,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(goal == null ? LucideIcons.plus : LucideIcons.arrowUp, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        switch (goal?.type) {
                          _ when goal == null => t.shareme.home.addDevice,
                          DeviceType.mobile => t.shareme.wall.toPhone,
                          DeviceType.desktop => t.shareme.wall.toPc,
                          _ => t.shareme.text.send,
                        },
                        maxLines: 1,
                        style: ShareMeText.label.copyWith(height: 1.3),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: t.shareme.nav.settings,
                  onPressed: onSettings,
                  icon: Badge(
                    isLabelVisible: hasUpdate,
                    smallSize: 8,
                    backgroundColor: c.accent,
                    child: Icon(LucideIcons.settings, size: 22, color: c.ink),
                  ),
                ),
              ),
              SizedBox(width: narrow ? 6 : 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// The device's picture and name. What goes there is a ring around the picture and a line under the name.
class _DeviceButton extends StatelessWidget {
  final SendGoal? goal;
  final bool looking;

  /// The send to it that has begun here
  final _Sending? own;
  final bool delivered;

  /// Null if there is nothing to choose from
  final VoidCallback? onTap;
  final VoidCallback? onQueue;
  final ValueChanged<String> onStop;

  const _DeviceButton({
    required this.goal,
    required this.looking,
    required this.own,
    required this.delivered,
    required this.onTap,
    required this.onQueue,
    required this.onStop,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final goal = this.goal;
    final own = this.own;
    final away = goal != null && goal.device == null && !looking;
    // What has only just begun is over in a moment, mostly
    final sends = context.watch(sendProvider).values.where((s) => s.background && isSendRunning(s) && (s.sessionId != own?.id || own!.slow)).toList();
    final here = sends.firstWhereOrNull((s) => s.target.fingerprint == goal?.fingerprint);
    final session = here ?? sends.firstOrNull;
    final pace = session == null ? null : sendPace(session, context.watch(fileTransferProvider));
    if (own != null && here != null && here.sessionId == own.id) own.sent = pace!.sent;
    final sent = own != null && own.slow
        ? (own.over ? 1.0 : own.sent)
        : here == null
        ? null
        : pace!.sent;
    return Semantics(
      container: true,
      button: onTap != null,
      child: SmPressable(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            hoverColor: c.tonal.withValues(alpha: c.tonal.a * 0.6),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 14, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (goal == null)
                    const SmAppLogo(size: 40)
                  else
                    _Ringed(
                      sent: sent,
                      arrived: delivered,
                      child: DotAvatar(
                        deviceType: goal.type,
                        size: 40,
                        mine: goal.mine,
                        online: goal.device != null && sent == null,
                        offline: away,
                      ),
                    ),
                  const SizedBox(width: 13),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SmSwap(
                          duration: const Duration(milliseconds: 280),
                          alignment: Alignment.centerLeft,
                          child: delivered
                              ? Semantics(
                                  key: const ValueKey('delivered'),
                                  liveRegion: true,
                                  child: Text(t.shareme.send.delivered, style: _name.copyWith(color: c.okInk), maxLines: 1),
                                )
                              : Row(
                                  key: ValueKey(goal?.name),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        goal?.name ?? 'Shuttle',
                                        style: _name.copyWith(color: c.ink),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (onTap != null) ...[
                                      const SizedBox(width: 6),
                                      Icon(LucideIcons.chevronDown, size: 17, color: c.ink3),
                                    ],
                                  ],
                                ),
                        ),
                        if (goal != null) _note(context, goal, away: away, session: session, pace: pace),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static final _name = ShareMeText.deviceName.copyWith(fontSize: 19, height: 1.3, fontWeight: FontWeight.w600);

  /// One line under the name, only while there is something to say
  Widget _note(
    BuildContext context,
    SendGoal goal, {
    required bool away,
    required SendSessionState? session,
    required ({double sent, double speed, Duration? left})? pace,
  }) {
    final waiting = queuedFor(
      context.watch(sendQueueProvider),
      goal.fingerprint,
    ).where((e) => !(SendQueueRunner.instance?.isSending(e.id) ?? false)).fold(0, (n, e) => n + e.files.length);
    if (session != null) {
      final other = session.target.fingerprint != goal.fingerprint;
      final left = pace!.left;
      return _Note(
        text: [
          if (session.status == SessionStatus.waiting)
            session.hashedFileCount < session.files.length
                ? t.shareme.photos.preparing
                // One that isn't mine always asks its user
                : session.deciding || (!other && !goal.mine)
                ? t.shareme.send.waitingTitle(name: session.target.alias)
                : t.shareme.send.connecting
          else if (other)
            '${t.shareme.send.sendingTo} ${session.target.alias} ${(pace.sent * 100).floor()}%'
          else
            t.shareme.photos.sendingLine(percent: (pace.sent * 100).floor()),
          if (left != null && left.inSeconds > 4) t.shareme.home.remaining(time: formatLeft(left)),
          if (waiting > 0) t.shareme.home.queued(n: waiting),
        ].join(' · '),
        onTap: () {
          // In front again: otherwise it would close by itself at the end and "Delivered" would never show
          context.notifier(sendProvider).setBackground(session.sessionId, false);
          unawaited(context.push(() => SmSendPage(sessionId: session.sessionId)));
        },
        onStop: () => onStop(session.sessionId),
      );
    }
    final own = this.own;
    if (own != null && own.slow) return _Note(text: own.over ? t.shareme.photos.sendingLine(percent: 100) : t.shareme.send.connecting);
    if (waiting > 0) {
      return _Note(
        text: t.shareme.home.queued(n: waiting),
        onTap: onQueue,
      );
    }
    return _Note(text: away ? t.shareme.home.offline : null);
  }
}

class _Note extends StatelessWidget {
  final String? text;
  final VoidCallback? onTap;

  /// Stops what the line is about
  final VoidCallback? onStop;

  const _Note({required this.text, this.onTap, this.onStop});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final text = this.text;
    final onStop = this.onStop;
    return SmReveal(
      alignment: Alignment.topLeft,
      child: text == null
          ? null
          : Row(
              key: const ValueKey('note'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: MouseRegion(
                    cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTap,
                      child: Text(
                        text,
                        style: ShareMeText.data.copyWith(
                          color: onTap == null ? c.ink3 : c.accent,
                          fontSize: 13,
                          height: 1.35,
                          fontWeight: onTap == null ? FontWeight.w400 : FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                if (onStop != null)
                  Tooltip(
                    message: t.shareme.send.cancelSend,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onStop,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
                          child: Icon(LucideIcons.x, size: 14, color: c.ink2, semanticLabel: t.shareme.send.cancelSend),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The picture of a device. While something goes there, it steps back a little, and a ring around it closes; it hops when that has arrived.
class _Ringed extends StatefulWidget {
  /// 0 to 1, null while nothing goes there
  final double? sent;
  final bool arrived;
  final Widget child;

  const _Ringed({required this.sent, required this.arrived, required this.child});

  @override
  State<_Ringed> createState() => _RingedState();
}

class _RingedState extends State<_Ringed> {
  /// Stays while the ring disappears
  late double _last = widget.sent ?? 0;

  /// Every ring starts from nothing
  int _rings = 0;

  @override
  void didUpdateWidget(_Ringed old) {
    super.didUpdateWidget(old);
    if (old.sent == null && widget.sent != null) _rings++;
    _last = widget.sent ?? _last;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.arrived ? 1 : 0),
      duration: widget.arrived && !still ? const Duration(milliseconds: 420) : Duration.zero,
      builder: (context, v, child) => Transform.scale(scale: 1 + 0.2 * math.sin(math.pi * Curves.easeOut.transform(v)), child: child),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.sent == null ? 0 : 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (context, there, child) => Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.scale(scale: 1 - 0.16 * there, child: child),
            if (there > 0)
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(_rings),
                  tween: Tween(begin: 0, end: _last),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                  builder: (context, sent, _) => CustomPaint(
                    painter: _Ring(
                      sent: sent,
                      color: c.accent.withValues(alpha: there),
                      track: c.line.withValues(alpha: c.line.a * there),
                    ),
                  ),
                ),
              ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

class _Ring extends CustomPainter {
  final double sent;
  final Color color;
  final Color track;

  const _Ring({required this.sent, required this.color, required this.track});

  static const _width = 2.6;

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).inflate(2);
    final r = Radius.circular(box.width * 0.36); // around the corners of the picture, at the same distance everywhere
    // Clockwise from the top
    final way = Path()
      ..moveTo(box.center.dx, box.top)
      ..lineTo(box.right - r.x, box.top)
      ..arcToPoint(Offset(box.right, box.top + r.y), radius: r)
      ..lineTo(box.right, box.bottom - r.y)
      ..arcToPoint(Offset(box.right - r.x, box.bottom), radius: r)
      ..lineTo(box.left + r.x, box.bottom)
      ..arcToPoint(Offset(box.left, box.bottom - r.y), radius: r)
      ..lineTo(box.left, box.top + r.y)
      ..arcToPoint(Offset(box.left + r.x, box.top), radius: r)
      ..close();
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(way, pen..color = track);
    if (sent <= 0) return;
    final whole = way.computeMetrics().first;
    canvas.drawPath(whole.extractPath(0, whole.length * sent.clamp(0, 1)), pen..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.sent != sent || old.color != color || old.track != track;
}

/// Everything that ever came and went, also what isn't on the disk any more
class _AllRecords extends StatelessWidget {
  final VoidCallback onTap;

  const _AllRecords({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return TextButton(
      style: TextButton.styleFrom(foregroundColor: c.ink2, padding: const EdgeInsets.fromLTRB(18, 12, 12, 12)),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t.shareme.home.allHistory,
            style: ShareMeText.label.copyWith(fontSize: 14, height: 1.3, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 3),
          const Icon(LucideIcons.chevronRight, size: 16),
        ],
      ),
    );
  }
}

/// Nothing there yet: where things are going to hang, and one sentence.
class _Bare extends StatelessWidget {
  final String text;
  final VoidCallback? onHistory;

  const _Bare({required this.text, required this.onHistory});

  static final _days = [
    WallDay(DateTime(2000), [
      for (final (i, ratio) in const [1.5, 0.75, 0.0, 0.0, 0.0, 0.46, 1.33, 0.0, 0.0, 0.75, 1.5, 1.0, 0.0, 0.0, 0.75].indexed)
        ratio == 0 ? WallThing.paper('$i') : WallThing.picture('$i', ratio),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth >= 600 ? 24.0 : 16.0;
        final layout = WallLayout.of(_days, width: box.maxWidth - 2 * side);
        return Stack(
          fit: StackFit.expand,
          children: [
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black, Color(0x00000000)],
                stops: [0.1, 0.86],
              ).createShader(rect),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  for (final place in layout.places.values)
                    Positioned.fromRect(
                      rect: place.translate(side, 6 - layout.label),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: dark ? const Color(0x0DFFFFFF) : const Color(0x80FFFFFF),
                          borderRadius: BorderRadius.circular(wallRadius),
                          border: Border.all(color: c.line),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Align(
              alignment: const Alignment(0, 0.52),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: ShareMeText.body.copyWith(color: c.ink, fontSize: 18, height: 1.6),
                    ),
                  ),
                  if (onHistory != null) ...[const SizedBox(height: 10), _AllRecords(onTap: onHistory!)],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───── About to be sent ─────

/// What was pasted or handed over by another program: shown before it goes.
class _Ready extends StatelessWidget {
  static const height = 14 + 48.0 + 14;

  final List<CrossFile> files;
  final VoidCallback onSend;
  final VoidCallback onClear;

  const _Ready({required this.files, required this.onSend, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 360),
        reverseDuration: const Duration(milliseconds: 200),
        switchInCurve: const Cubic(0.16, 1, 0.3, 1),
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(animation),
            child: child,
          ),
        ),
        child: files.isEmpty ? const SizedBox.shrink() : _card(context),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final c = context.sm;
    final only = files.length == 1 ? files.first : null;
    final text = only != null && only.fileType == FileType.text && only.bytes != null ? messageLabelOf(only.bytes!) : null;
    final size = formatSize(files.fold(0, (sum, f) => sum + f.size));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ConstrainedBox(
      key: const ValueKey('ready'),
      constraints: const BoxConstraints(maxWidth: 520),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.sheet,
          borderRadius: BorderRadius.circular(ShareMeSize.radiusGroup),
          border: Border.all(color: c.cardBorder),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0xCC000000) : const Color(0x47461E0C),
              blurRadius: 44,
              offset: const Offset(0, 16),
              spreadRadius: -4,
            ),
            BoxShadow(color: dark ? const Color(0x80000000) : const Color(0x1F461E0C), blurRadius: 10, offset: const Offset(0, 2)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                if (text == null) ...[_Few(files: files), const SizedBox(width: 14)] else const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text ?? only?.name ?? t.shareme.history.fileCount(n: files.length),
                        style: ShareMeText.deviceNameSm.copyWith(
                          color: c.ink,
                          height: 1.4,
                          fontWeight: text == null ? FontWeight.w600 : FontWeight.w400,
                        ),
                        maxLines: text == null ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (text == null)
                        Text(
                          size,
                          style: ShareMeText.meta.copyWith(color: c.ink2),
                          maxLines: 1,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: t.shareme.home.clear,
                  onPressed: onClear,
                  icon: Icon(LucideIcons.x, size: 19, color: c.ink2),
                ),
                const SizedBox(width: 6),
                SmPressable(
                  scale: 0.96,
                  child: FilledButton(
                    autofocus: true,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: onSend,
                    child: Text(t.shareme.text.send, maxLines: 1, style: ShareMeText.label.copyWith(height: 1.3)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The first ones as a small fan.
class _Few extends StatelessWidget {
  final List<CrossFile> files;

  const _Few({required this.files});

  @override
  Widget build(BuildContext context) {
    final shown = files.take(3).toList().reversed.toList();
    return SizedBox(
      width: 48 + 10.0 * (shown.length - 1),
      height: 48,
      child: Stack(
        children: [
          for (final (i, f) in shown.indexed)
            Positioned(
              left: 10.0 * (shown.length - 1 - i),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: FileThumb(
                  frame: FilmFrame(fileName: f.name, fileType: f.fileType, path: f.path, bytes: f.thumbnail),
                  size: 48,
                  radius: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// While files are held over the window: who gets them when they are let go.
class _DropVeil extends StatelessWidget {
  final bool shown;
  final SendGoal? goal;

  const _DropVeil({required this.shown, required this.goal});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final goal = this.goal;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: ColoredBox(
          color: c.bgTop.withValues(alpha: 0.86),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.accent.withValues(alpha: 0.75), width: 2),
              ),
              child: Center(
                child: AnimatedScale(
                  scale: shown ? 1 : 0.9,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (goal == null)
                        const DotAvatar(deviceType: null, size: 84, online: false, mine: false, icon: LucideIcons.arrowUp)
                      else
                        DotAvatar(deviceType: goal.type, size: 84, mine: goal.mine, online: goal.device != null, offline: goal.device == null),
                      const SizedBox(height: 20),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          goal == null ? t.shareme.home.dropActive : t.shareme.home.dropActiveTo(name: goal.name),
                          textAlign: TextAlign.center,
                          style: ShareMeText.title.copyWith(color: c.ink, fontSize: 22, height: 1.4, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
