import 'dart:async';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/state/server/receive_session_state.dart';
import 'package:localsend_app/model/state/server/receiving_file.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/shareme_auto_copy.dart';
import 'package:localsend_app/util/native/clipboard_files.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/shell_open.dart';
import 'package:localsend_app/util/native/stay_awake.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:localsend_app/util/native/win_window.dart';
import 'package:localsend_app/util/shareme_file_safety.dart';
import 'package:localsend_app/util/shareme_resume.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival_popup.dart';
import 'package:localsend_app/widget/shareme/film_strip.dart';
import 'package:localsend_app/widget/shareme/message_sheet.dart';
import 'package:localsend_app/widget/shareme/notice.dart';
import 'package:localsend_app/widget/shareme/photo/file_picture.dart';
import 'package:localsend_app/widget/shareme/popup_window.dart';
import 'package:localsend_app/widget/shareme/quick_saved_notice.dart';
import 'package:localsend_app/widget/shareme/send_text_sheet.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

final _logger = Logger('SmArrivals');

// Variables so tests can shorten them
/// After this long without data the connection seems to be lost...
Duration arrivalSeemsLost = const Duration(seconds: 10);

/// ...and after this long nothing more is expected: the sender tries to go on for about as long
Duration arrivalGivenUp = const Duration(seconds: 90);

/// Then the way is free for others again. The server has noticed the loss by now (it takes it 160 s) and put the part that came away.
Duration arrivalClosed = const Duration(minutes: 3);

/// The same after files that failed, which the sender would try again right away
Duration arrivalRetried = const Duration(minutes: 1);

/// Something on its way, for the home page.
class LiveArrival {
  final Arrival arrival;
  final VoidCallback onCancel;

  const LiveArrival({required this.arrival, required this.onCancel});
}

/// Shuttle: what my own devices send to this PC.
///
/// It is accepted without asking, so there is nothing to decide, only something to see: the thing itself, already copied. Quick ones are
/// shown once they are there. Slower ones show how far they are, and become the result in the same place. While the window is open the
/// home page shows them, and no popup is needed.
class SmArrivals {
  SmArrivals._();

  /// What is on its way right now
  static final live = ValueNotifier<LiveArrival?>(null);

  /// The transfer that has just arrived and been copied
  static final copied = ValueNotifier<String?>(null);

  /// Whether the home page is in view and shows what arrives, so nothing else has to
  static bool Function()? inView;

  static _Incoming? _incoming;

  /// The one that broke off, as long as its sender can go on with it
  static _Incoming? _broken;

  /// The latest one counts: whatever came before stops showing itself
  static int _serial = 0;

  static int _next() {
    _incoming?.outdated();
    _broken?.forget();
    return ++_serial;
  }

  /// Files have been accepted and are about to come
  static void begin(Ref ref, String sessionId) {
    final serial = _next();
    _incoming = _Incoming(ref, sessionId, serial)..watch();
  }

  static bool handles(String sessionId) => _incoming?.isAbout(sessionId) ?? false;

  /// Something is coming. If its transfer had broken off and that has been said, it shows itself again from here.
  static void goesOn(Ref ref, String sessionId) {
    if (_broken?.isAbout(sessionId) ?? false) begin(ref, sessionId);
  }

  /// The connection broke off in the middle of a file. What has come of it is kept, and the sender can go on from there.
  static void interrupted(String sessionId) {
    if (handles(sessionId)) _incoming?.partKept = true;
  }

  /// Everything has arrived. The session closes right after this.
  static void finished(ReceiveSessionState session) {
    final incoming = _incoming;
    if (incoming != null && incoming.isAbout(session.sessionId)) unawaited(incoming.finish(session));
  }

  /// A text or a link. [late]: it waited at the sender for a while, so it doesn't replace what has been copied since.
  static Future<void> text(
    Ref ref, {
    required String message,
    required DeviceType? from,
    required String alias,
    required String fingerprint,
    required String batchId,
    required bool late,
  }) async {
    final serial = _next();
    final isCopied = !late && ref.read(autoCopyProvider) && await copyText(message);
    if (serial != _serial) return;
    final arrival = TextArrival(
      text: message,
      link: looksLikeLink(message) ? Uri.tryParse(message.trim()) : null,
      copied: isCopied,
      from: from,
    );
    final link = arrival.link;
    final place = await _place();
    if (serial != _serial) return;
    switch (place) {
      case _Place.popup:
        await SmArrivalPopup(
          arrival: AlwaysStoppedAnimation(arrival),
          onOpen: () async {
            if (link != null) await openLink(link);
          },
          onRead: () => showHistoryMessageSheet(Routerino.context, message: message, header: alias, sealFingerprint: fingerprint),
          onCopy: () => copyText(message),
          onCancel: () {},
          onLeave: () {},
          wanted: () => serial == _serial,
        ).show();
      case _Place.tray:
        _remind();
      case _Place.home:
        if (isCopied) copied.value = batchId;
      case _Place.window:
        showReceivedTextSnack(alias: alias, message: message, senderFingerprint: fingerprint, late: !isCopied);
    }
  }

  static Future<_Place> _place() async {
    if (await SmPopupWindow.shouldUse()) return screenUse == ScreenUse.whole ? _Place.tray : _Place.popup;
    if ((await WinWindow.main())?.onOtherDesktop ?? false) return _Place.tray;
    return inView?.call() ?? false ? _Place.home : _Place.window;
  }

  /// A little later: closing the session, which happens now, clears it
  static void _remind() => Timer(const Duration(milliseconds: 200), () => unawaited(setTrayReminder(true)));
}

/// Where to show what has arrived
enum _Place {
  popup,

  /// A film or a presentation fills the screen, or the window is on another desktop: only a dot on the tray icon
  tray,

  /// The window is open and shows it anyway
  home,

  /// The window is open with another page in it
  window,
}

/// Files on their way.
class _Incoming {
  final Ref ref;

  /// The session it began with; after a lost connection it continues in another one
  final String _id;
  final int _serial;

  _Incoming(this.ref, this._id, this._serial);

  bool partKept = false;

  final _began = DateTime.now();
  Timer? _timer;
  bool _over = false;

  /// (milliseconds, bytes) of the last seconds
  final _samples = <(int, int)>[];

  /// The first ones, as soon as they are here. Null if one has no picture.
  final _pictures = <String, ArrivedPicture?>{};
  final _loading = <String>{};

  /// What the popup shows, if there is one
  final _content = _Content();
  bool _open = false;

  /// The popup is being opened, or it couldn't be: asked again a little later
  DateTime? _asked;

  /// It was closed while files were still coming; only the result is shown then
  bool _dismissed = false;

  /// Some files failed: the sender may try them again
  Timer? _failure;

  /// After it broke off: whether there is more to come, and when to stop waiting for that
  Timer? _more;

  static const _tick = Duration(milliseconds: 300);

  /// Whatever takes less than this just arrives
  static const _quick = Duration(milliseconds: 700);
  static const _quickLeft = Duration(milliseconds: 1200);

  /// The popup doesn't wait any longer for its photos and for the clipboard: a frame of a video may take Windows a few seconds. Usually
  /// they are there after some 50 ms. Later ones show up only once it has come in, so a short wait shows them sooner than none.
  static const _patience = Duration(milliseconds: 700);

  /// A little more if only the picture itself can tell the shape (videos, HEIC): the popup would cut it otherwise
  static const _patienceForShape = Duration(milliseconds: 300);

  bool get _givenUp => _idle > arrivalGivenUp;

  bool isAbout(String sessionId) => ReceiveContinuation.continuesTo(_id, sessionId);

  bool get _latest => _serial == SmArrivals._serial;

  ReceiveSessionState? get _session {
    final session = ref.read(serverProvider)?.session;
    return session != null && isAbout(session.sessionId) ? session : null;
  }

  /// How long nothing has come
  Duration get _idle => switch (_session) {
    final session? => ReceiveContinuation.idleFor(session.sessionId) ?? DateTime.now().difference(_began),
    null => Duration.zero,
  };

  void watch() {
    StayAwake.begin();
    _timer = Timer.periodic(_tick, (_) => _look());
  }

  void _stop() {
    if (_over) return;
    _over = true;
    _timer?.cancel();
    _failure?.cancel();
    if (SmArrivals._incoming == this) SmArrivals._incoming = null;
    if (_latest) SmArrivals.live.value = null;
    StayAwake.end();
  }

  /// Something newer has come: this one is not going to arrive any more
  void outdated() {
    if (_over) return;
    _stop();
    SmArrivals.live.value = null;
    if (_open && _content.value.moving) _content.value = _stopped(t.shareme.arrive.kept);
  }

  void _look() {
    final session = _session;
    if (session == null) return outdated();
    switch (session.status) {
      case SessionStatus.finished:
        break; // [SmArrivals.finished] is about to be called
      case SessionStatus.finishedWithErrors:
        // The sender tries a damaged file once more by itself
        _failure ??= Timer(const Duration(milliseconds: 2500), () {
          if (_session?.status == SessionStatus.finishedWithErrors) _breakOff();
        });
      case SessionStatus.waiting || SessionStatus.sending:
        _failure?.cancel();
        _failure = null;
        if (_givenUp) {
          partKept = true;
          _breakOff();
        } else {
          _onTheWay(session);
        }
      default:
        _stop();
        ref.notifier(serverProvider).closeSession();
        if (_open) {
          _content.value = _stopped(t.shareme.receive.canceledBySender);
        } else if (SmArrivals.inView?.call() ?? false) {
          _say(t.shareme.receive.canceledBySender);
        }
    }
  }

  void _onTheWay(ReceiveSessionState session) {
    final files = _accepted(session);
    if (files.isEmpty) return;
    final transfers = ref.read(fileTransferProvider);
    var total = 0;
    var here = 0;
    for (final f in files) {
      total += f.file.size;
      here += (transfers.getProgress(sessionId: session.sessionId, fileId: f.file.id) * f.file.size).round();
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _samples
      ..add((now, here))
      ..removeWhere((s) => now - s.$1 > 3000);
    final (t0, b0) = _samples.first;
    final speed = now > t0 ? (here - b0) / (now - t0) : 0.0; // bytes per millisecond
    final left = speed > 0 ? Duration(milliseconds: ((total - here) / speed).round()) : null;
    final lost = _idle > arrivalSeemsLost;

    for (final f in _media(files).take(PictureArrival.strips)) {
      if (f.path != null && f.errorMessage == null) unawaited(_load(f));
    }

    final content = _moving(
      files,
      size: total,
      pace: ArrivalPace(part: total == 0 ? 0 : here / total, left: lost ? null : left, lost: lost),
      from: session.sender.deviceType,
    );
    final took = DateTime.now().difference(_began);
    // Not worth showing if it is about to be there
    final slow = took > _quick && (left != null ? left > _quickLeft : took > _quickLeft + const Duration(milliseconds: 300));
    if (_open) {
      if (!SmPopupWindow.comingIn) _content.value = content;
    } else if (slow && !lost) {
      unawaited(_show(content));
    }
    SmArrivals.live.value = slow || SmArrivals.live.value != null ? LiveArrival(arrival: content, onCancel: cancel) : null;
  }

  Future<void> _show(Arrival content) async {
    final now = DateTime.now();
    final asked = _asked;
    if (_dismissed || (asked != null && now.difference(asked) < const Duration(seconds: 1))) return;
    _asked = now;
    final place = await SmArrivals._place();
    if (place == _Place.popup && !_over && !_open && _latest) await _openPopup(content);
  }

  Future<void> _openPopup(Arrival content) async {
    _content.value = content;
    _open = true;
    await SmArrivalPopup(
      arrival: _content,
      onOpen: _openIt,
      onRead: () async {},
      onCopy: () async => true,
      onCancel: cancel,
      onLeave: () {
        _open = false;
        if (_content.value.moving) _dismissed = true;
      },
      wanted: () => _latest,
    ).show();
  }

  void cancel() {
    if (_over) return;
    final session = _session;
    _stop();
    if (session != null) ref.notifier(serverProvider).cancelSession();
  }

  /// Not everything came, and for now nothing more does. What is here is shown; the sender can still go on with the rest.
  void _breakOff() {
    final session = _session;
    if (_over || session == null) return;
    unawaited(finish(session));
    SmArrivals._broken = this;
    _more = Timer.periodic(_tick, (_) => _waitForMore());
  }

  /// Not for ever: until the session is closed nobody else can send anything, and updates wait for it. After that the sender can still
  /// go on, in a new one.
  void _waitForMore() {
    final session = _session;
    if (session == null) return forget();
    if (_idle < (session.status == SessionStatus.sending ? arrivalClosed : arrivalRetried)) return;
    forget();
    ref.notifier(serverProvider).giveUpSession();
  }

  void forget() {
    _more?.cancel();
    if (SmArrivals._broken == this) SmArrivals._broken = null;
  }

  /// Everything is there, or as much as is going to be.
  Future<void> finish(ReceiveSessionState session) async {
    final watch = Stopwatch()..start();
    _stop();
    final accepted = _accepted(session);
    final arrived = [
      for (final f in accepted)
        if (f.path != null && f.errorMessage == null) f,
    ];
    final paths = [for (final f in arrived) f.path!];
    final failed = accepted.length - arrived.length;
    final trouble = failed == 0 ? null : (partKept ? t.shareme.arrive.kept : t.shareme.receive.failedTitle(n: failed));
    final media = _media(arrived);
    final shown = media.take(PictureArrival.strips).toList();
    _first = media.firstOrNull?.path ?? paths.firstOrNull;
    // A popup that is already open keeps its shape
    final staged = _open;

    double? shape;
    final single = !staged && media.length == 1;
    if (single) unawaited(_shapeOf(media.first).then((s) => shape = s));
    var isCopied = false;
    final took = <String>[];
    final copying = paths.isNotEmpty && ref.read(autoCopyProvider) ? copyFiles(paths).then((done) => isCopied = done) : Future.value(false);
    final ready = Future.wait<void>([
      copying.then((_) => took.add('clipboard ${watch.elapsedMilliseconds}')),
      for (final f in shown) _load(f).then((_) => took.add('picture ${watch.elapsedMilliseconds}')),
    ]);
    await Future.any([ready, Future<void>.delayed(_patience)]);
    if (single && shape == null && !_pictures.containsKey(media.first.file.id)) {
      await Future.any([ready, Future<void>.delayed(_patienceForShape)]);
    }

    Arrival content() => _result(
      accepted: accepted,
      arrived: arrived,
      staged: staged,
      shape: shape,
      note: trouble == null ? ArrivalNote(_said(arrived, copied: isCopied)) : ArrivalNote(trouble, warn: true),
      from: session.sender.deviceType,
    );
    Future<void> update() async {
      await SmPopupWindow.still;
      if (_open) _content.value = content();
    }

    // Its popup is there until the one of the next takes its place, if that shows itself at all
    if (!_latest) return update();
    var complete = false;
    unawaited(
      ready.then((_) {
        complete = true;
        return update();
      }),
    );
    if (_open) return update();
    final place = await SmArrivals._place();
    if (!_latest) return;
    // Should it ever be slow to show up
    _logger.info('Arrival: ${place.name} after ${watch.elapsedMilliseconds} ms (${took.join(', ')})${complete ? '' : ', with more to come'}');
    switch (place) {
      case _Place.popup:
        await _openPopup(content());
      case _Place.tray:
        SmArrivals._remind();
      case _Place.home:
        if (trouble != null) _say(trouble);
        if (await copying && _latest) SmArrivals.copied.value = session.sessionId;
      case _Place.window:
        if (trouble != null) return _say(trouble);
        if (arrived.isEmpty) return;
        showQuickSavedNotice(
          senderAlias: session.senderAlias,
          files: [for (final f in arrived) FilmFrame(fileName: f.desiredName ?? f.file.fileName, fileType: f.file.fileType, path: f.path)],
        );
    }
  }

  static void _say(String text) => showNotice(Routerino.context, text);

  static Future<double?> _shapeOf(ReceivingFile f) async {
    final path = f.path!;
    if (f.file.fileType != FileType.image) return null;
    return Isolate.run(() => pictureShape(path)).catchError((_) => null);
  }

  // ───── What it looks like ─────

  List<ReceivingFile> _accepted(ReceiveSessionState session) => [
    for (final f in session.files.values)
      if (f.desiredName != null) f,
  ];

  List<ReceivingFile> _media(List<ReceivingFile> files) => [
    for (final f in files)
      if (f.file.fileType == FileType.image || f.file.fileType == FileType.video) f,
  ];

  Future<void> _load(ReceivingFile f) async {
    final id = f.file.id;
    if (!_loading.add(id)) {
      // Being loaded for the popup in progress
      while (!_pictures.containsKey(id)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return;
    }
    ArrivedPicture? picture;
    try {
      picture = await ArrivedPicture.load(
        ArrivedFile(path: f.path!, name: f.desiredName ?? f.file.fileName, type: f.file.fileType, size: f.file.size),
        pixelRatio: WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio,
      );
    } catch (e) {
      _logger.warning('No picture', e);
    }
    _pictures[id] = picture;
  }

  Arrival _moving(List<ReceivingFile> files, {required int size, required ArrivalPace? pace, required DeviceType? from, ArrivalNote? note}) {
    final media = _media(files);
    if (media.isNotEmpty) {
      return PictureArrival(
        pictures: [for (final f in media.take(PictureArrival.strips)) _pictures[f.file.id]],
        count: files.length,
        pace: pace,
        note: note,
        staged: true,
        opens: ArrivalOpens.nothing,
        from: from,
      );
    }
    final first = files.first;
    return FileArrival(
      name: first.desiredName ?? first.file.fileName,
      type: first.file.fileType,
      count: files.length,
      size: size,
      pace: pace,
      note: note,
      opens: ArrivalOpens.nothing,
      from: from,
    );
  }

  /// The popup stays what it is, and says that nothing more is coming
  Arrival _stopped(String why) {
    final note = ArrivalNote(why, warn: true);
    return switch (_content.value) {
      final PictureArrival a => PictureArrival(
        pictures: a.pictures,
        count: a.count,
        note: note,
        staged: true,
        opens: ArrivalOpens.nothing,
        from: a.from,
      ),
      final FileArrival a => FileArrival(
        name: a.name,
        type: a.type,
        count: a.count,
        size: a.size,
        note: note,
        opens: ArrivalOpens.nothing,
        from: a.from,
      ),
      final TextArrival a => a,
    };
  }

  /// [shape]: of the only photo, as long as it isn't there itself
  Arrival _result({
    required List<ReceivingFile> accepted,
    required List<ReceivingFile> arrived,
    required bool staged,
    required double? shape,
    required ArrivalNote note,
    required DeviceType? from,
  }) {
    final size = accepted.fold(0, (sum, f) => sum + f.file.size);
    if (arrived.isEmpty) return _moving(accepted, size: size, pace: null, note: note, from: from);
    final media = _media(staged ? accepted : arrived).take(PictureArrival.strips);
    final pictures = [
      for (final f in media)
        // Without a place of its own only if it is certain that it has no picture
        if (staged || _pictures[f.file.id] != null || !_pictures.containsKey(f.file.id)) _pictures[f.file.id],
    ];
    if (pictures.isNotEmpty) {
      return PictureArrival(
        pictures: pictures,
        count: staged ? accepted.length : arrived.length,
        note: note,
        staged: staged,
        shape: shape,
        from: from,
      );
    }
    final first = arrived.first;
    return FileArrival(
      name: first.desiredName ?? first.file.fileName,
      type: first.file.fileType,
      count: arrived.length,
      size: size,
      note: note,
      opens: arrived.length > 1 || isRunnableFile(first.path!) ? ArrivalOpens.folder : ArrivalOpens.file,
      from: from,
    );
  }

  String _said(List<ReceivingFile> files, {required bool copied}) {
    final n = files.length;
    if (n == 1) return copied ? t.shareme.arrive.copied : t.shareme.arrive.received;
    if (files.every((f) => f.file.fileType == FileType.image)) {
      return copied ? t.shareme.arrive.photosCopied(n: n) : t.shareme.arrive.photosReceived(n: n);
    }
    return copied ? t.shareme.arrive.itemsCopied(n: n) : t.shareme.arrive.itemsReceived(n: n);
  }

  // ───── Opening it ─────

  /// The one in front: the first picture, or the first file
  String? _first;

  /// Done once the other program has been asked. If it doesn't work, that is said afterwards, in the window.
  Future<void> _openIt() async {
    final path = _first;
    if (path == null) return;
    if (_content.value case FileArrival(opens: ArrivalOpens.folder)) return showInFolder(path);
    final asked = Completer<void>();
    void done() {
      if (!asked.isCompleted) asked.complete();
    }

    Future<void> inSight() async {
      done();
      await SmPopupWindow.makeWay();
      await showFromTray();
    }

    unawaited(openFile(Routerino.context, FileType.other, path, inSight: inSight).whenComplete(done));
    return asked.future;
  }
}

class _Content extends ValueNotifier<Arrival> {
  _Content() : super(const FileArrival(name: '', type: FileType.other, count: 0, size: 0, from: null));
}
