import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/pages/shareme_history_page.dart';
import 'package:localsend_app/pages/shareme_pair_scan_page.dart';
import 'package:localsend_app/pages/shareme_photo_wall_page.dart';
import 'package:localsend_app/pages/shareme_send_page.dart';
import 'package:localsend_app/pages/shareme_settings_page.dart';
import 'package:localsend_app/pages/tabs/send_tab.dart' show pickerOptions;
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/selection/shareme_handed_files.dart';
import 'package:localsend_app/provider/send_queue_provider.dart';
import 'package:localsend_app/provider/shareme_update_provider.dart';
import 'package:localsend_app/provider/tv_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/util/native/stay_awake.dart';
import 'package:localsend_app/util/shareme_format.dart';
import 'package:localsend_app/util/shareme_own_send.dart';
import 'package:localsend_app/util/shareme_send_goal.dart';
import 'package:localsend_app/util/shareme_send_pace.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/device_avatar.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart' show galleryAssetId;
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:localsend_app/widget/shareme/page_motion.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/photo/device_sheet.dart';
import 'package:localsend_app/widget/shareme/photo/photo_light.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart';
import 'package:localsend_app/widget/shareme/receive_off.dart';
import 'package:localsend_app/widget/shareme/send_queue_sheet.dart';
import 'package:localsend_app/widget/shareme/send_target_sheet.dart';
import 'package:localsend_app/widget/shareme/send_text_sheet.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:logging/logging.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:uuid/uuid.dart';

final _logger = Logger('PhotoHome');

/// Whether this device has the home screen made of photos: phones and tablets. A TV keeps the tabs, a remote gets along better with
/// lists.
bool hasPhotoHome(Ref ref) => checkPlatform([TargetPlatform.android, TargetPlatform.iOS]) && !ref.read(tvProvider);

// Variables so tests can shorten them
/// Opening the app is a new visit after this long: the newest photo is ready to go again, whatever was picked before...
Duration photoPickKept = const Duration(minutes: 30);

/// ...and sooner if a newer photo has come in meanwhile: then that one is why the app was opened
Duration photoPickKeptWithNewer = const Duration(minutes: 3);

/// The phone's home screen: the newest photo, large and picked already, and one red button that sends it.
///
/// Top to bottom: who it goes to (tap to change), history, settings → the picked photos → the newest ones and "All" → text, send,
/// files. The red button is always the next step, whatever that is: pair, allow the photos, send, stop. The large photo can be touched
/// too: sideways leads to the next one, pushing it up sends it.
///
/// Sending to one of "my devices" happens right here: the photo flies to the device once it has arrived. Other devices have to accept
/// first, so they keep the send page ([SmSendPage]), and so does everything that goes wrong.
class SmPhotoHome extends StatefulWidget {
  const SmPhotoHome({super.key});

  @override
  State<SmPhotoHome> createState() => _SmPhotoHomeState();
}

/// A send that is shown on this screen
class _Sending {
  final String id = const Uuid().v4();
  final SendGoal goal;
  final List<StageItem> items;
  final clock = Stopwatch()..start();

  /// It takes longer than a moment: the photo shows how far it is, and the button stops it
  bool slow = false;

  /// "Cancel" has stood there for a moment: a tap right after the button changed was still meant for "Send"
  bool stoppable = false;

  /// Still waiting for the device to show up
  bool connecting = true;

  /// Everything has arrived
  bool sent = false;

  /// Nothing more to stop
  bool over = false;
  bool canceled = false;

  _Sending({required this.goal, required this.items});
}

class _SmPhotoHomeState extends State<SmPhotoHome> with Refena, TickerProviderStateMixin {
  /// After the app is opened, a device may take this long to show up before it counts as away
  static const _lookFor = Duration(seconds: 4);

  /// How long a text or file takes to appear on the stage
  static const _appear = Duration(milliseconds: 420);

  /// Photos looked at when the gallery is read: enough for pushing the strip along, and for skipping what Shuttle itself received
  final _stageKey = GlobalKey();
  final _avatarKey = GlobalKey();
  final _stripKey = GlobalKey<PhotoStripState>();

  late final Gallery _gallery = ref.read(galleryProvider);
  final _pick = PhotoPick();
  GalleryAccess? _access;
  List<Shot> _newest = const [];
  List<Shot> _strip = const [];
  StreamSubscription<void>? _galleryWatch;
  Timer? _gallerySoon;

  /// The page with all photos gets ready once everything here is there
  Timer? _wallSoon;

  /// How often the gallery was asked, and which answer is shown: a slow one must not replace a newer one
  int _asked = 0;
  int _shown = 0;

  /// It was read while a send was on the stage: what is new has its turn once that has arrived
  bool _missed = false;

  /// The device picked in the sheet (fingerprint)
  String? _chosen;

  bool _looking = true;
  Timer? _lookingEnds;

  /// Since when the app is out of sight, and what was the newest photo then
  ({DateTime at, Shot? newest})? _left;

  /// It is back after having been [away], and what was the newest photo before. Until the gallery has been read.
  ({Duration away, Shot? newest})? _back;
  late final AppLifecycleListener _lifecycle;

  _Sending? _sending;

  /// Something is being handed over to the queue or to the send page
  bool _busy = false;

  /// "Stop sending?" is open
  bool _asking = false;

  /// "Delivered" in place of the name
  bool _delivered = false;
  Timer? _deliveredEnds;

  /// The way of the pictures to the device: up to [stageLifted] they are taken off the stage
  late final _flight = AnimationController(vsync: this);
  Offset _way = Offset.zero;

  /// They are off the stage, or about to be
  bool _held = false;

  /// Counts the flights
  int _round = 0;

  /// How far the finger pushes them towards the device
  final _push = ValueNotifier(0.0);
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _pick.addListener(_pickChanged);
    _look();
    _lifecycle = AppLifecycleListener(
      onResume: _resumed,
      onHide: () => _left = (at: DateTime.now(), newest: _own.firstOrNull),
    );
    ensureRef((ref) {
      unawaited(ref.global.dispatchAsync(SendTabInitAction(context)));
      _galleryWatch = _gallery.changes.listen((_) {
        // A burst of changes (a photo is written, then its details): read once
        _gallerySoon?.cancel();
        _gallerySoon = Timer(const Duration(milliseconds: 400), () => unawaited(_readGallery()));
      });
      unawaited(_readGallery());
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_galleryWatch?.cancel());
    _gallerySoon?.cancel();
    _wallSoon?.cancel();
    _lookingEnds?.cancel();
    _deliveredEnds?.cancel();
    _flight.dispose();
    _pulse.dispose();
    _push.dispose();
    _pick.dispose();
    super.dispose();
  }

  void _pickChanged() => setState(() {});

  void _look() {
    _looking = true;
    _lookingEnds?.cancel();
    _lookingEnds = Timer(_lookFor, () => setState(() => _looking = false));
  }

  void _resumed() {
    // Null if it never was out of sight, only behind the notifications
    if (_left case final left?) {
      _left = null;
      final away = DateTime.now().difference(left.at);
      _back = (away: away, newest: left.newest);
      if (away > const Duration(seconds: 10) && _goal(ref.read(sendTabVmProvider))?.device == null) setState(_look);
    }
    unawaited(_readGallery());
  }

  // ───────────────────────── Photos ─────────────────────────

  Future<void> _readGallery() async {
    final question = ++_asked;
    final GalleryAccess access;
    var shots = const <Shot>[];
    final gone = <String>{};
    try {
      access = await _gallery.access();
      if (access != GalleryAccess.none) shots = await _gallery.newest(start: 0, count: homeShots);
      // Picked ones that aren't among the newest may just be older
      await Future.wait([
        for (final s in _pick.shots.toSet().difference(shots.toSet()))
          () async {
            if (!await _gallery.has(s)) gone.add(s.id);
          }(),
      ]);
    } catch (e) {
      _logger.warning('Could not read the gallery', e);
      return;
    }
    if (!mounted || question < _shown) return;
    _shown = question;
    setState(() {
      _access = access;
      _newest = shots;
    });
    _pick
      ..remove(gone)
      ..refresh(shots);
    final newest = _own.firstOrNull;
    final back = _back;
    _back = null;
    _missed = _sending != null;
    if (_missed) {
      // What is being sent stays where it is
    } else if (back != null && (back.away > photoPickKept || (back.away > photoPickKeptWithNewer && newest != back.newest))) {
      _pick.reset(newest);
    } else {
      _pick.offer(newest);
    }
    _layStrip();
    _wallSoon?.cancel();
    _wallSoon = Timer(const Duration(seconds: 1), () => unawaited(SmPhotoWallPage.warmUp(context, _newest)));
  }

  void _catchUp() {
    if (_missed && _sending == null) unawaited(_readGallery());
  }

  /// Without the pictures that Shuttle itself received: right after receiving some, the newest photo would be one of the PC's
  List<Shot> get _own {
    final ids = <String>{};
    final names = <String>{};
    for (final e in ref.read(receiveHistoryProvider)) {
      if (!e.savedToGallery) continue;
      final id = galleryAssetId(e.galleryUri);
      id != null ? ids.add(id) : names.add(e.fileName);
    }
    final own = [
      for (final s in _newest)
        if (s.ownFolder || !(ids.contains(s.id) || names.contains(s.name))) s,
    ];
    return own.isEmpty ? _newest : own;
  }

  /// Decides what lies in the strip: the photos as they came, and those picked from further back at their place. Not on every tap:
  /// nothing moves away under the finger.
  void _layStrip() {
    final row = [..._own];
    for (final s in _pick.shots) {
      if (row.contains(s)) continue;
      final at = row.indexWhere((other) => other.time.isBefore(s.time));
      at < 0 ? row.add(s) : row.insert(at, s);
    }
    setState(() => _strip = row);
  }

  /// Swiped to on the stage
  void _show(Shot shot) => _pick.show(shot, newest: shot == _own.firstOrNull);

  Future<void> _allow() async {
    await _gallery.ask();
    await _readGallery();
  }

  Future<void> _openWall() async {
    final send = await context.push<bool, SmPhotoWallPage>(
      () => SmPhotoWallPage(
        gallery: _gallery,
        pick: _pick,
        sendLabel: () => _go(_goal(ref.read(sendTabVmProvider))).label,
        sendIcon: _go(_goal(ref.read(sendTabVmProvider))).icon,
        first: _newest,
        access: _access ?? GalleryAccess.all,
      ),
      transition: _still ? null : const SmRiseTransition(),
    );
    if (!mounted) return;
    _layStrip();
    if (send != true) return;
    // Lets the page leave first, so the photos are seen flying off
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (mounted) await _sendPicked();
  }

  // ───────────────────────── Device ─────────────────────────

  SendGoal? _goal(SendTabVm vm) => findSendGoal(ref, vm, chosen: _chosen);

  Future<void> _pickDevice() async {
    final fingerprint = await showDeviceSheet(context, current: _goal(ref.read(sendTabVmProvider))?.fingerprint);
    if (fingerprint == null || !mounted) return;
    setState(() => _chosen = fingerprint);
    if (_goal(ref.read(sendTabVmProvider))?.mine ?? false) await rememberSendTarget(ref, fingerprint);
  }

  /// What waits for [goal]
  Future<void> _openQueue(SendGoal goal) async {
    final result = await showSendQueueSheet(context, fingerprint: goal.fingerprint);
    // "Add more"
    if (result == SendQueueSheetResult.pick && mounted && _access != GalleryAccess.none) await _openWall();
  }

  /// Asks for a device first where there is none yet
  Future<SendGoal?> _goalOrAsk() async {
    if (_goal(ref.read(sendTabVmProvider)) == null) await _pickDevice();
    return mounted ? _goal(ref.read(sendTabVmProvider)) : null;
  }

  // ───────────────────────── Sending ─────────────────────────

  Future<void> _sendPicked() async {
    final goal = _goal(ref.read(sendTabVmProvider));
    final shots = _pick.shots;
    if (goal == null || shots.isEmpty) return;
    await _send(goal, [for (final s in shots) StageShot(s)], () => _files(shots));
  }

  /// Whether they stay up now, because they are being sent from here
  bool _pushedUp() {
    unawaited(_sendPicked());
    return _sending != null;
  }

  Future<void> _sendText() async {
    if (await _goalOrAsk() == null || !mounted) return;
    final file = await showWriteTextSheet(context);
    if (file != null && mounted) await _sendNew([file]);
  }

  Future<void> _sendFiles(FilePickerOption option) async {
    if (await _goalOrAsk() == null || !mounted) return;
    // This screen doesn't show the selection. It only brings over what is picked now, and nothing stays behind to go out with the next
    // thing that is shared.
    final selection = ref.redux(selectedSendingFilesProvider)..dispatch(TakeSelectionAction());
    await ref.global.dispatchAsync(PickFileAction(option: option, context: context));
    final files = selection.dispatchTakeResult(TakeSelectionAction());
    if (files.isNotEmpty && mounted) await _sendNew(files);
  }

  /// Sends what was just written or picked. If the device has gone meanwhile (one that isn't mine), it asks for another one.
  Future<void> _sendNew(List<CrossFile> files) async {
    final goal = await _goalOrAsk();
    if (goal != null) await _send(goal, [for (final f in files) StageFile(f)], () async => files);
  }

  Future<void> _moreFiles() async {
    final goal = await _goalOrAsk();
    if (goal == null || !mounted) return;
    final option = await showSendOptions(
      context,
      name: goal.name,
      avatar: DeviceAvatar(deviceType: goal.type, size: 44, mine: goal.mine, offline: goal.device == null),
      options: [
        FilePickerOption.file,
        FilePickerOption.folder,
        FilePickerOption.app,
        FilePickerOption.clipboard,
      ].where(pickerOptions.contains).toList(),
    );
    if (option != null && mounted) await _sendFiles(option);
  }

  /// The original files of [shots], without those that no longer exist
  Future<List<CrossFile>> _files(List<Shot> shots) async {
    final files = <CrossFile>[];
    final gone = <String>{};
    for (final some in shots.slices(12)) {
      final part = await Future.wait([
        for (final s in some)
          () async {
            try {
              return await s.toFile();
            } catch (e) {
              _logger.warning('Could not open ${s.id}', e);
              gone.add(s.id);
              return null;
            }
          }(),
      ]);
      files.addAll(part.nonNulls);
    }
    if (gone.isNotEmpty && mounted) {
      _pick.remove(gone);
      unawaited(_readGallery());
      _say(t.shareme.photos.gone);
    }
    return files;
  }

  Future<void> _send(SendGoal goal, List<StageItem> items, Future<List<CrossFile>> Function() load) async {
    final device = goal.device;
    final photos = items.first is StageShot;
    // Two taps on "Send" are one. A text or a file is something new each time.
    if (photos && (_sending != null || _busy)) return;
    if (device == null && !_looking) {
      await _queue(goal, load, photos: photos);
      return;
    }
    if (!goal.mine) {
      if (device != null) await _sendToOther(device, load, photos: photos);
      return;
    }
    if (_sending != null) {
      await _queue(goal, load, photos: photos, until: QueueWait.turn);
      return;
    }

    final sending = _Sending(goal: goal, items: items);
    final appear = photos ? Duration.zero : _appear;
    setState(() {
      _sending = sending;
      _held = true;
      _delivered = false;
    });
    unawaited(HapticFeedback.selectionClick());
    final lifted = _lift(sending, after: appear);
    final slow = Timer(ownSendMoment + appear, () => unawaited(_showProgress(sending)));
    try {
      final found = await findOwnDevice(ref, goal.fingerprint, looking: () => _looking && mounted && !sending.canceled);
      if (sending.canceled) return;
      if (found == null) {
        await _putBack();
        _end(sending);
        await _queue(goal, load, photos: photos);
        return;
      }
      if (mounted) setState(() => sending.connecting = false);
      final files = await load();
      if (sending.canceled) return;
      if (files.isEmpty) {
        await _putBack();
        return;
      }
      // What waited for it in the queue may just be on its way
      while (isSendingTo(ref, goal.fingerprint)) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted || sending.canceled) return;
      }
      unawaited(rememberSendTarget(ref, goal.fingerprint));
      final notifier = ref.notifier(sendProvider)..trackResult(sending.id);
      await notifier.startSession(sessionId: sending.id, target: found, files: files, background: true);
      final result = notifier.takeResult(sending.id);
      sending.over = true;
      _closeStopSheet();
      if (sending.canceled) return;
      if (hasArrived(result)) {
        slow.cancel();
        await lifted;
        await _deliver(sending);
        _end(sending);
        _catchUp();
      } else {
        await _putBack();
        _end(sending);
        await tellNotArrived(
          ref,
          result,
          sessionId: sending.id,
          name: goal.name,
          say: _say,
          queue: (until) => _queue(goal, () async => files, photos: photos, until: until),
        );
      }
    } catch (e, st) {
      _logger.severe('Sending failed', e, st);
      sending.over = true;
      _closeStopSheet();
      await _putBack();
      _say(t.shareme.send.notSent(name: goal.name));
    } finally {
      slow.cancel();
      _end(sending);
    }
  }

  void _end(_Sending sending) {
    if (sending.slow) StayAwake.end();
    sending.slow = false;
    if (_sending != sending) return;
    _sending = null;
    _held = false;
    if (mounted) setState(() {});
  }

  Future<void> _cancel() async {
    final sending = _sending;
    if (sending == null || sending.over || !sending.stoppable) return;
    if (sending.clock.elapsed > const Duration(seconds: 12)) {
      _asking = true;
      final stop = await confirmStopTransfer(context, sending: true);
      _asking = false;
      if (!stop || sending.over) return;
    }
    sending.canceled = true;
    ref.notifier(sendProvider).cancelSession(sending.id);
    _end(sending);
  }

  void _closeStopSheet() {
    if (!_asking || !mounted) return;
    _asking = false;
    if (ModalRoute.of(context)?.isCurrent ?? true) return;
    Navigator.of(context).popUntil((route) => route is! PopupRoute);
  }

  Future<void> _queue(
    SendGoal goal,
    Future<List<CrossFile>> Function() load, {
    required bool photos,
    QueueWait until = QueueWait.back,
  }) async {
    if (photos) _busy = true;
    try {
      unawaited(HapticFeedback.selectionClick());
      final files = await load();
      if (files.isEmpty || !mounted) return;
      final entry = await queueAndTell(ref, fingerprint: goal.fingerprint, alias: goal.name, files: files, until: until);
      if (entry != null && photos && mounted) _photosSent();
    } finally {
      if (photos) _busy = false;
    }
  }

  /// Not one of my devices: it has to accept, which the send page waits for
  Future<void> _sendToOther(Device device, Future<List<CrossFile>> Function() load, {required bool photos}) async {
    final List<CrossFile> files;
    if (photos) _busy = true;
    try {
      files = await load();
    } finally {
      if (photos) _busy = false;
    }
    if (files.isEmpty || !mounted) return;
    final id = const Uuid().v4();
    final notifier = ref.notifier(sendProvider)..trackResult(id);
    // Its page is open from here on
    await notifier.startSession(sessionId: id, target: device, files: files, background: false);
    // Turned down or stopped: they stay picked
    if (hasArrived(notifier.takeResult(id)) && photos && mounted) _photosSent();
  }

  /// The last photo stays, and the next tap on another one replaces it
  void _photosSent() {
    _pick.reset(_pick.shots.lastOrNull);
    _layStrip();
  }

  void _say(String text) {
    if (mounted) showNotice(context, text);
  }

  // ───────────────────────── What it looks like ─────────────────────────

  static Offset _middleOf(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  /// Takes the pictures off the stage
  Future<void> _lift(_Sending sending, {Duration after = Duration.zero}) async {
    if (after > Duration.zero) await Future<void>.delayed(after);
    if (!mounted || _still || sending.canceled || sending.slow) return;
    setState(() => _way = _middleOf(_avatarKey) - _middleOf(_stageKey));
    await _flight.animateTo(stageLifted, duration: const Duration(milliseconds: 130)).orCancel.catchError((_) {});
  }

  /// Lays them down again
  Future<void> _putBack() async {
    if (!mounted) return;
    setState(() => _held = false);
    if (_flight.value == 0) return;
    await _flight.animateBack(0, duration: const Duration(milliseconds: 160), curve: Curves.easeOut).orCancel.catchError((_) {});
  }

  Future<void> _showProgress(_Sending sending) async {
    if (!mounted || _sending != sending || sending.over || sending.canceled) return;
    setState(() => sending.slow = true);
    Timer(const Duration(milliseconds: 450), () => sending.stoppable = true);
    StayAwake.begin();
    await _putBack();
  }

  /// Everything has arrived: the pictures fly to the device
  Future<void> _deliver(_Sending sending) async {
    if (!mounted) return;
    if (sending.slow) {
      setState(() => sending.sent = true);
      await Future<void>.delayed(const Duration(milliseconds: 340));
      if (!mounted) return;
      StayAwake.end();
      setState(() {
        sending.slow = false;
        _held = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 140));
      await _lift(sending);
    }
    if (!mounted) return;
    if (_flight.value == 0) {
      _landed();
    } else {
      // The name has made way by then: what comes back in its place is "Delivered"
      final gone = Timer(const Duration(milliseconds: 170), () {
        _deliveredEnds?.cancel();
        if (mounted) setState(() => _delivered = true);
      });
      final landing = Timer(const Duration(milliseconds: 430), _landed);
      await _flight.animateTo(1, duration: const Duration(milliseconds: 512)).orCancel.catchError((_) {});
      if (!mounted) {
        gone.cancel();
        landing.cancel();
        return;
      }
    }
    // They are gone. What lies on the stage next comes in anew: the last of the photos; after a text or a file, what was picked before.
    if (sending.items.first is StageShot) _photosSent();
    setState(() {
      _round++;
      _held = false;
    });
    _flight.value = 0;
    // The stage itself says so one frame later: until then the name would be gone once more
    _push.value = 0;
  }

  void _landed() {
    if (!mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    if (!_still) unawaited(_pulse.forward(from: 0));
    setState(() => _delivered = true);
    _deliveredEnds?.cancel();
    _deliveredEnds = Timer(ownSendDelivered, () => setState(() => _delivered = false));
  }

  /// What the red button does now
  ({IconData icon, String label, VoidCallback? onTap, bool quiet}) _go(SendGoal? goal) {
    if (_sending?.slow ?? false) return (icon: LucideIcons.x, label: t.shareme.send.cancel, onTap: _cancel, quiet: true);
    if (goal == null) {
      return (
        icon: LucideIcons.scanQrCode,
        label: t.shareme.home.scanToPair,
        onTap: () => context.push(() => const SmPairScanPage()),
        quiet: false,
      );
    }
    if (_access == GalleryAccess.none) return (icon: LucideIcons.images, label: t.shareme.photos.allow, onTap: _allow, quiet: false);
    final shots = _pick.shots;
    final n = shots.length;
    final onTap = _access != null && shots.isEmpty ? null : _sendPicked;
    if (goal.device == null && !_looking) return (icon: LucideIcons.clock3, label: t.shareme.photos.whenBack, onTap: onTap, quiet: false);
    return (
      icon: LucideIcons.arrowUp,
      label: n < 2
          ? t.shareme.text.send
          : shots.any((s) => s.isVideo)
          ? t.shareme.photos.sendItems(n: n)
          : t.shareme.photos.sendPhotos(n: n),
      onTap: onTap,
      quiet: false,
    );
  }

  Future<void> _openPage(Widget page) => context.push(() => SmScaffold(body: SafeArea(bottom: false, child: page)));

  @override
  Widget build(BuildContext context) {
    Translations.of(context); // rebuild on locale change
    final vm = context.watch(sendTabVmProvider);
    for (final d in vm.nearbyDevices) {
      rememberDeviceType(d.fingerprint, d.deviceType);
    }
    final goal = _goal(vm);
    final sending = _sending;
    final photos = goal != null && _access != GalleryAccess.none;
    final receiving = context.watch(serverProvider) != null;

    final go = _go(goal);
    final header = _Header(
      avatarKey: _avatarKey,
      pulse: _pulse,
      push: _push,
      flight: _flight,
      goal: goal,
      looking: _looking,
      delivered: _delivered,
      own: sending?.id,
      onTap: sending == null ? () => unawaited(_pickDevice()) : null,
      onQueue: goal == null ? null : () => unawaited(_openQueue(goal)),
      onHistory: () => unawaited(_openPage(const SmHistoryPage())),
      onSettings: () => unawaited(_openPage(const SmSettingsPage())),
    );
    final stage = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox.expand(
        key: _stageKey,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          layoutBuilder: (current, previous) => Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [...previous, ?current]),
          child: sending == null && !photos
              ? _Invite(key: ValueKey(goal == null), pair: goal == null)
              : sending == null && _access != null && _newest.isEmpty
              ? _Invite(key: const ValueKey('none'), text: t.shareme.photos.none)
              : _LiveStage(
                  key: const ValueKey('photos'),
                  sending: sending,
                  builder: (progress) => PhotoStage(
                    items: sending?.items ?? [for (final s in _pick.shots) StageShot(s)],
                    row: _strip,
                    round: _round,
                    flight: _flight,
                    way: _way,
                    held: _held,
                    progress: progress,
                    onShow: sending == null ? _show : null,
                    onTurn: sending == null ? _pick.turnOver : null,
                    // Not to someone else's device: that takes the button
                    onPush: sending == null && (goal?.mine ?? false) && go.onTap == _sendPicked ? _pushedUp : null,
                    push: _push,
                    tileOf: (shot) => _stripKey.currentState?.rectOf(shot),
                  ),
                ),
        ),
      ),
    );
    final strip = photos && _strip.isNotEmpty
        ? AnimatedOpacity(
            opacity: sending?.slow ?? false ? 0.4 : 1,
            duration: const Duration(milliseconds: 260),
            child: IgnorePointer(
              ignoring: sending != null,
              child: PhotoStrip(key: _stripKey, shots: _strip, pick: _pick, onTap: _pick.tap, onAll: () => unawaited(_openWall())),
            ),
          )
        : null;
    final buttons = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: SideButton(
                icon: LucideIcons.type,
                label: t.shareme.home.text,
                onTap: sending?.slow ?? false ? null : () => unawaited(_sendText()),
              ),
            ),
            Hero(
              tag: goButtonTag,
              child: ShutterButton(icon: go.icon, label: go.label, onTap: go.onTap, quiet: go.quiet),
            ),
            Expanded(
              child: SideButton(
                icon: LucideIcons.file,
                label: t.shareme.home.file,
                onTap: sending?.slow ?? false ? null : () => unawaited(_sendFiles(FilePickerOption.file)),
                onLongPress: () => unawaited(_moreFiles()),
              ),
            ),
          ],
        ),
      ),
    );
    final off = receiving ? null : const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 8), child: SmReceiveOff());

    Widget page(BoxConstraints box, double inset) {
      final wide = box.maxWidth > box.maxHeight;
      final low = !wide && box.maxHeight < 540;
      final bottom = inset + goButtonBelow(inset);
      return Stack(
        fit: StackFit.expand,
        children: [
          // The colors of the photo in front, on the page around it
          Positioned(
            left: -70,
            right: -70,
            top: -70,
            height: 70 + box.maxHeight * 0.79,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: PhotoLightBuilder(
                  shot: photos ? _pick.shots.lastOrNull : null,
                  builder: (context, light) => SoftPicture(image: light),
                ),
              ),
            ),
          ),
          // Notices: on the lower edge of the large photo, clear of the small ones and the buttons
          NoticeSpot(
            left: 32,
            right: wide ? _besideStage + 32 : 32,
            bottom: 12 + (wide ? bottom - inset : (strip != null && !low ? PhotoStrip.height : 0) + 15 + _aboveButtons),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              // The keyboard belongs to the sheet on top
              resizeToAvoidBottomInset: false,
              body: SafeArea(
                bottom: false,
                child: wide
                    ? Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: 12, bottom: bottom),
                              child: stage,
                            ),
                          ),
                          SizedBox(
                            width: _besideStage,
                            child: Column(
                              children: [
                                const SizedBox(height: 6),
                                header,
                                ?off,
                                const Spacer(),
                                if (strip != null && box.maxHeight > 270) ...[strip, const SizedBox(height: 12)],
                                buttons,
                                SizedBox(height: bottom),
                              ],
                            ),
                          ),
                        ],
                      )
                    : SmMaxWidth(
                        maxWidth: 640,
                        child: Stack(
                          fit: StackFit.passthrough,
                          children: [
                            Column(
                              children: [
                                const SizedBox(height: 6 + _Header.height + 12),
                                ?off,
                                Expanded(child: stage),
                                const SizedBox(height: 15),
                                if (strip != null && !low) strip,
                                const SizedBox(height: _aboveButtons),
                              ],
                            ),
                            // In front of the photo: that goes in behind the device
                            Positioned(left: 0, right: 0, top: 6, child: header),
                          ],
                        ),
                      ),
              ),
              bottomNavigationBar: wide
                  ? null
                  : Padding(
                      padding: EdgeInsets.only(bottom: bottom),
                      child: SmMaxWidth(maxWidth: 640, maxHeightFree: true, child: buttons),
                    ),
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(builder: (context, box) => page(box, MediaQuery.viewPaddingOf(context).bottom));
  }

  /// Lying on its side, the phone has everything but the photo in a column of this width
  static const _besideStage = 356.0;

  /// Between the small photos and the buttons
  static const _aboveButtons = 22.0;
}

/// How far the send on the stage is. Its own widget: that arrives many times a second.
class _LiveStage extends StatelessWidget {
  final _Sending? sending;
  final Widget Function(StageProgress? progress) builder;

  const _LiveStage({required this.sending, required this.builder, super.key});

  @override
  Widget build(BuildContext context) {
    final sending = this.sending;
    return builder(sending != null && sending.slow ? _progress(context, sending) : null);
  }

  static StageProgress _progress(BuildContext context, _Sending sending) {
    if (sending.sent) return const StageProgress(sent: 1);
    final session = context.watch(sendProvider)[sending.id];
    final transfers = context.watch(fileTransferProvider);
    if (session == null) return StageProgress(text: sending.connecting ? t.shareme.send.connecting : t.shareme.photos.preparing);
    if (session.status == SessionStatus.waiting) {
      return StageProgress(
        text: session.hashedFileCount < session.files.length
            ? t.shareme.photos.preparing
            : session.deciding
            ? t.shareme.send.waitingTitle(name: sending.goal.name)
            : t.shareme.send.connecting,
      );
    }
    final pace = sendPace(session, transfers);
    final left = pace.left;
    return StageProgress(
      sent: pace.sent,
      left: left == null || left.inSeconds < 4 ? null : t.shareme.home.remaining(time: formatLeft(left)),
    );
  }
}

/// Who it goes to, and the way to history and settings.
class _Header extends StatelessWidget {
  static const height = 72.0;

  final GlobalKey avatarKey;
  final Animation<double> pulse;

  /// What comes towards the device, by finger or by itself
  final ValueListenable<double> push;
  final Animation<double> flight;
  final SendGoal? goal;
  final bool looking;
  final bool delivered;

  /// The send that the stage shows
  final String? own;
  final VoidCallback? onTap;
  final VoidCallback? onQueue;
  final VoidCallback onHistory;
  final VoidCallback onSettings;

  const _Header({
    required this.avatarKey,
    required this.pulse,
    required this.push,
    required this.flight,
    required this.goal,
    required this.looking,
    required this.delivered,
    required this.own,
    required this.onTap,
    required this.onQueue,
    required this.onHistory,
    required this.onSettings,
  });

  /// Everything but the device makes way for the photo that comes by. "Delivered" is there when it is in.
  Widget _aside(Widget child) => AnimatedBuilder(
    animation: Listenable.merge([push, flight]),
    child: child,
    builder: (context, child) {
      final photo = math.max(
        const Interval(0.2, 0.8).transform(push.value),
        const Interval(stageLifted, 0.45).transform(flight.value),
      );
      return Opacity(opacity: 1 - photo * (1 - const Interval(0.84, 1).transform(flight.value)), child: child);
    },
  );

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final goal = this.goal;
    final hasUpdate = context.watch(smUpdateProvider.select((s) => s.hasNewVersion));
    final avatar = goal == null
        ? const DotAvatar(deviceType: null, size: 46, online: false, mine: false, icon: LucideIcons.plus)
        : DotAvatar(
            deviceType: goal.type,
            size: 46,
            mine: goal.mine,
            online: goal.device != null,
            offline: goal.device == null && !looking,
          );
    return SizedBox(
      height: height,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  container: true,
                  button: true,
                  child: SmPressable(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTap,
                      child: SizedBox(
                        height: height,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 20),
                            AnimatedBuilder(
                              animation: Listenable.merge([pulse, push, flight]),
                              child: KeyedSubtree(key: avatarKey, child: avatar),
                              builder: (context, child) {
                                // It makes itself large for what is coming, and jumps when it has it
                                final coming =
                                    math.max(push.value, (flight.value / stageLifted).clamp(0.0, 1.0)) *
                                    (1 - const Interval(stageLifted, 0.75).transform(flight.value));
                                final has = math.sin(math.pi * Curves.easeOut.transform(pulse.value));
                                return Transform.scale(scale: 1 + 0.13 * coming + 0.2 * has, child: child);
                              },
                            ),
                            const SizedBox(width: 13),
                            Flexible(
                              child: _aside(
                                Column(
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
                                                    goal?.name ?? t.shareme.home.addDevice,
                                                    style: _name.copyWith(color: c.ink),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 5),
                                                Icon(LucideIcons.chevronDown, size: 19, color: c.ink3),
                                              ],
                                            ),
                                    ),
                                    if (goal != null) _Note(goal: goal, own: own, onQueue: onQueue),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _aside(
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Corner(icon: LucideIcons.history, label: t.shareme.nav.history, onTap: onHistory),
                  _Corner(icon: LucideIcons.settings, label: t.shareme.nav.settings, dot: hasUpdate, onTap: onSettings),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  static final _name = ShareMeText.deviceName.copyWith(fontSize: 22, height: 1.3);
}

/// One line under the name, only while there is something to say: a send in the background, or what waits for the device.
class _Note extends StatelessWidget {
  final SendGoal goal;
  final String? own;
  final VoidCallback? onQueue;

  const _Note({required this.goal, required this.own, required this.onQueue});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final other = context.watch(sendProvider).values.firstWhereOrNull((s) => s.sessionId != own && s.background && isSendRunning(s));
    final waiting = queuedFor(context.watch(sendQueueProvider), goal.fingerprint).fold(0, (n, e) => n + e.files.length);
    final (text, onTap) = other != null
        ? (
            t.shareme.photos.sendingLine(percent: (sendPace(other, context.watch(fileTransferProvider)).sent * 100).floor()),
            () {
              // In front again: otherwise it would close by itself at the end and "Delivered" would never show
              context.notifier(sendProvider).setBackground(other.sessionId, false);
              unawaited(context.push(() => SmSendPage(sessionId: other.sessionId)));
            },
          )
        : waiting > 0
        ? (t.shareme.home.queued(n: waiting), onQueue)
        : (null, null);
    return SmReveal(
      alignment: Alignment.topLeft,
      child: text == null
          ? null
          : GestureDetector(
              key: const ValueKey('note'),
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 1, 16, 5),
                child: Text(
                  text,
                  style: ShareMeText.data.copyWith(color: c.accent, fontSize: 14, height: 1.35, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
    );
  }
}

/// History and settings
class _Corner extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool dot;
  final VoidCallback onTap;

  const _Corner({required this.icon, required this.label, required this.onTap, this.dot = false});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return SizedBox.square(
      dimension: 48,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Badge(
          isLabelVisible: dot,
          smallSize: 8,
          backgroundColor: c.accent,
          child: Icon(icon, size: 24, color: c.ink),
        ),
      ),
    );
  }
}

/// Where the photo will be, while there is none to show: what the red button below does first.
class _Invite extends StatelessWidget {
  final bool pair;

  /// Only this line
  final String? text;

  const _Invite({this.pair = false, this.text, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final text = this.text;
    return DecoratedBox(
      // A pane that lets the lights of the page through: this large, a white card would be a blank wall
      decoration: Theme.of(context).brightness == Brightness.dark
          ? smCardDecoration(c, radius: stageRadius)
          : BoxDecoration(
              borderRadius: BorderRadius.circular(stageRadius),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99FFFFFF), Color(0xB3FFFFFF)],
              ),
              border: Border.all(color: const Color(0xD9FFFFFF), width: 1.5),
            ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pair) const _PhoneAndPc() else const _BlankPhotos(),
              const SizedBox(height: 34),
              Text(
                text ?? (pair ? t.shareme.home.emptyTitle : t.shareme.photos.allowTitle),
                style: ShareMeText.title.copyWith(color: c.ink, fontSize: 20, height: 1.4),
                textAlign: TextAlign.center,
              ),
              if (text == null) ...[
                const SizedBox(height: 8),
                Text(
                  pair ? t.shareme.home.emptyBody : t.shareme.photos.allowBody,
                  style: ShareMeText.body.copyWith(color: c.ink2, fontSize: 16, height: 1.5),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PhoneAndPc extends StatelessWidget {
  const _PhoneAndPc();

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const DotAvatar(deviceType: DeviceType.mobile, size: 74, online: false),
        for (final size in const [5.0, 7.0, 5.0])
          Padding(
            padding: const EdgeInsets.only(left: 11),
            child: SizedBox.square(
              dimension: size,
              child: DecoratedBox(
                decoration: BoxDecoration(color: c.ink3.withValues(alpha: 0.55), shape: BoxShape.circle),
              ),
            ),
          ),
        const SizedBox(width: 11),
        const DotAvatar(deviceType: DeviceType.desktop, size: 74, online: false),
      ],
    );
  }
}

/// Three photos without a picture yet
class _BlankPhotos extends StatelessWidget {
  const _BlankPhotos();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget card(String kind, {required double turn, required Offset at, IconData? icon}) {
      final colors = smKindColors(dark: dark, kind: kind);
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..translateByDouble(at.dx, at.dy, 0, 1)
          ..rotateZ(turn * math.pi / 180),
        child: Container(
          width: 96,
          height: 120,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [colors.top, colors.bottom]),
            border: Border.all(color: photoEdge(context)),
            boxShadow: context.sm.cardShadow,
          ),
          child: icon == null ? null : Icon(icon, size: 34, color: colors.icon),
        ),
      );
    }

    return SizedBox(
      width: 200,
      height: 146,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          card('video', turn: -9, at: const Offset(-34, -4)),
          card('text', turn: 8, at: const Offset(34, -2)),
          card('image', turn: 0, at: const Offset(0, 6), icon: LucideIcons.image),
        ],
      ),
    );
  }
}
