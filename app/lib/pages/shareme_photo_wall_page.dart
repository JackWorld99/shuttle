import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:localsend_app/config/shareme_theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/util/native/shareme_gallery.dart';
import 'package:localsend_app/widget/shareme/ambient.dart';
import 'package:localsend_app/widget/shareme/motion.dart';
import 'package:localsend_app/widget/shareme/photo/controls.dart';
import 'package:localsend_app/widget/shareme/photo/stage.dart';
import 'package:localsend_app/widget/shareme/sm_sheets.dart';
import 'package:logging/logging.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final _logger = Logger('PhotoWall');

/// All photos of the phone, newest first. Picks into the same [PhotoPick] as the home screen; the button closes the page with `true`,
/// and the home screen sends.
class SmPhotoWallPage extends StatefulWidget {
  final Gallery gallery;
  final PhotoPick pick;

  /// What the send button says for the current pick
  final String Function() sendLabel;
  final IconData sendIcon;

  /// The newest ones, as far as they are known already: the page comes up with them, the others join in once it stands
  final List<Shot> first;
  final GalleryAccess access;

  const SmPhotoWallPage({
    required this.gallery,
    required this.pick,
    required this.sendLabel,
    required this.sendIcon,
    this.first = const [],
    this.access = GalleryAccess.all,
    super.key,
  });

  /// Gets the pictures of the first screen ready, one after the other, so that the page is full from the moment it comes up
  static Future<void> warmUp(BuildContext context, List<Shot> newest) async {
    final screen = MediaQuery.of(context);
    final (:columns, :cell, :large) = _divide(screen.size.width - screen.viewPadding.horizontal);
    final lead = columns == 3 ? 3 : 0;
    final count = columns * (screen.size.height / cell).ceil() - lead;
    for (final (i, shot) in newest.take(count).indexed) {
      if (!context.mounted) return;
      await SmallShot.prepare(context, shot, i == 0 && lead > 0 ? large : cell);
    }
  }

  static const _gap = 3.0;

  static ({int columns, double cell, double large}) _divide(double width) {
    final columns = math.max(3, (width / 160).floor());
    final cell = (width - _gap * (columns - 1)) / columns;
    return (columns: columns, cell: cell, large: cell * 2 + _gap);
  }

  @override
  State<SmPhotoWallPage> createState() => _SmPhotoWallPageState();
}

class _SmPhotoWallPageState extends State<SmPhotoWallPage> {
  static const _page = 120;

  /// A little longer than it takes the page to come up
  static const _rise = Duration(milliseconds: 460);

  final _scroll = ScrollController();
  Album? _album;
  late List<Shot> _shots = widget.first;
  late GalleryAccess _access = widget.access;

  /// The gallery has been read by this page
  bool _loaded = false;
  bool _end = false;
  Future<void>? _loading;
  StreamSubscription<void>? _changes;
  Timer? _risen;
  Timer? _changedSoon;

  @override
  void initState() {
    super.initState();
    _shots.isEmpty ? unawaited(_reload()) : _risen = Timer(_rise, () => unawaited(_reload()));
    _changes = widget.gallery.changes.listen((_) {
      _changedSoon?.cancel();
      _changedSoon = Timer(const Duration(milliseconds: 500), () => unawaited(_reload()));
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _risen?.cancel();
    _changedSoon?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// From the start, as many as are shown now
  Future<void> _reload() async {
    final album = _album;
    final count = math.max(_page, _shots.length);
    var access = _access;
    var shots = _shots;
    try {
      access = await widget.gallery.access();
      shots = await widget.gallery.newest(start: 0, count: count, album: album);
    } catch (e) {
      // Keeps what is there
      _logger.warning('Could not read the gallery', e);
    }
    if (!mounted || album != _album) return;
    setState(() {
      _access = access;
      _shots = shots;
      _loaded = true;
      _end = shots.length < count;
    });
  }

  void _more() {
    if (_end || _loading != null || !_loaded) return;
    final album = _album;
    final start = _shots.length;
    _loading = () async {
      final List<Shot> next;
      try {
        next = await widget.gallery.newest(start: start, count: _page, album: album);
      } catch (e) {
        _logger.warning('Could not read more of the gallery', e);
        _end = true;
        return;
      }
      if (!mounted || album != _album || start != _shots.length) return;
      final known = _shots.toSet();
      setState(() {
        // A photo taken meanwhile moves the others back by one
        _shots = [..._shots, ...next.where((s) => !known.contains(s))];
        _end = next.length < _page;
      });
    }().whenComplete(() => _loading = null);
  }

  Future<void> _pickAlbum() async {
    final picked = await showSmSheet<({Album? album})>(
      context,
      maxWidth: 480,
      scroll: false,
      builder: (_) => _AlbumSheet(gallery: widget.gallery, current: _album),
    );
    if (picked == null || !mounted || picked.album?.id == _album?.id) return;
    setState(() {
      _album = picked.album;
      _shots = const [];
      _loaded = false;
      _end = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await _reload();
  }

  Future<void> _chooseMore() async {
    await widget.gallery.chooseMore();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return SmScaffold(
      noticeBottom: goButtonBelow(bottom) + ShutterButton.height + 12,
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(c),
                  if (_access == GalleryAccess.some)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(t.shareme.photos.some, style: ShareMeText.meta.copyWith(color: c.ink2, fontSize: 14)),
                          ),
                          TextButton(onPressed: _chooseMore, child: Text(t.shareme.photos.change)),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(stageRadius)),
                      child: _loaded && _shots.isEmpty
                          ? Center(
                              child: Text(t.shareme.photos.none, style: ShareMeText.body.copyWith(color: c.ink2)),
                            )
                          : LayoutBuilder(builder: (context, box) => _wall(box.maxWidth, bottom: bottom)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The photos run to the lower edge; only behind the name of the button they fade out
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 76 + bottom,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c.bgBottom.withValues(alpha: 0), c.bgBottom.withValues(alpha: 0.9), c.bgBottom],
                    stops: const [0, 0.45, 0.8],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottom + goButtonBelow(bottom),
            child: Center(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: ListenableBuilder(
                  listenable: widget.pick,
                  builder: (context, _) => Hero(
                    tag: goButtonTag,
                    child: ShutterButton(
                      icon: widget.sendIcon,
                      label: widget.sendLabel(),
                      onTap: widget.pick.shots.isEmpty ? null : () => Navigator.of(context).pop(true),
                      raised: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(ShareMeColors c) {
    return SizedBox(
      height: 72,
      child: Row(
        children: [
          const SizedBox(width: 8),
          SizedBox.square(
            dimension: 48,
            child: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.of(context).pop(false),
              icon: Icon(LucideIcons.arrowLeft, size: 24, color: c.ink),
            ),
          ),
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _pickAlbum,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.35,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _album?.name ?? t.shareme.photos.allPhotos,
                          style: ShareMeText.deviceName.copyWith(color: c.ink, fontSize: 22, height: 1.3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Icon(LucideIcons.chevronDown, size: 19, color: c.ink3),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
        ],
      ),
    );
  }

  Widget _wall(double width, {required double bottom}) {
    const gap = SmPhotoWallPage._gap;
    final (:columns, :cell, :large) = SmPhotoWallPage._divide(width);
    Widget tile(Shot shot, double side) => _WallTile(key: ValueKey(shot.id), shot: shot, pick: widget.pick, side: side);
    // The first one is four tiles large, with two more beside it (on a phone)
    final lead = columns == 3 && _shots.length >= 3 ? 3 : 0;
    return CustomScrollView(
      controller: _scroll,
      physics: const _SharpOnceSlow(),
      // Far enough ahead that a picture is there before it comes into view. While the page comes up, only what is seen of it.
      scrollCacheExtent: ScrollCacheExtent.pixels(_loaded ? 900 : 0),
      slivers: [
        if (lead > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: gap),
              child: SizedBox(
                height: large,
                child: Row(
                  children: [
                    SizedBox.square(dimension: large, child: tile(_shots[0], large)),
                    const SizedBox(width: gap),
                    Column(
                      children: [
                        SizedBox.square(dimension: cell, child: tile(_shots[1], cell)),
                        const SizedBox(height: gap),
                        SizedBox.square(dimension: cell, child: tile(_shots[2], cell)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: gap, crossAxisSpacing: gap),
          itemCount: _shots.length - lead,
          itemBuilder: (context, i) {
            if (i > _shots.length - lead - 75) _more();
            return tile(_shots[i + lead], cell);
          },
        ),
        SliverToBoxAdapter(child: SizedBox(height: bottom + goButtonBelow(bottom) + ShutterButton.height + 10)),
      ],
    );
  }
}

/// The pictures the phone keeps ready are loaded however fast the wall flies by ([SmallShot] sees to that). Sharp ones have to be made
/// from the original: those asked for on the way would still be in the queue when the wall stands still, ahead of what is seen then.
class _SharpOnceSlow extends ScrollPhysics {
  const _SharpOnceSlow({super.parent});

  @override
  _SharpOnceSlow applyTo(ScrollPhysics? ancestor) => _SharpOnceSlow(parent: buildParent(ancestor));

  @override
  bool recommendDeferredLoading(double velocity, ScrollMetrics metrics, BuildContext context) => velocity.abs() > 600;
}

class _WallTile extends StatelessWidget {
  final Shot shot;
  final PhotoPick pick;
  final double side;

  const _WallTile({required this.shot, required this.pick, required this.side, super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final picture = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: c.tonal),
        SmallShot(shot: shot, side: side),
        if (ShotPill.of(shot) case final pill?)
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Transform.scale(
                scale: 0.86,
                alignment: Alignment.bottomLeft,
                child: pill,
              ),
            ),
          ),
      ],
    );
    return ListenableBuilder(
      listenable: pick,
      child: picture,
      builder: (context, child) {
        final picked = pick.contains(shot);
        return Semantics(
          container: true,
          button: true,
          image: true,
          selected: picked,
          label: shot.name,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => pick.tap(shot),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: picked ? 1 : 0),
              duration: const Duration(milliseconds: 240),
              curve: ShareMeMotion.enter,
              child: child,
              builder: (context, v, child) => Padding(
                padding: EdgeInsets.all(9 * v),
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18 * v + 1.5),
                        border: v == 0 ? null : Border.all(color: ShareMeGradients.go, width: 3 * v, strokeAlign: BorderSide.strokeAlignOutside),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18 * v),
                        clipBehavior: v == 0 ? Clip.none : Clip.antiAlias,
                        child: child,
                      ),
                    ),
                    if (v > 0)
                      Positioned(
                        right: 7,
                        top: 7,
                        width: 27,
                        height: 27,
                        child: Transform.scale(
                          scale: v,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: ShareMeGradients.go,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5, strokeAlign: BorderSide.strokeAlignOutside),
                            ),
                            child: const Icon(LucideIcons.check, size: 17, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AlbumSheet extends StatefulWidget {
  final Gallery gallery;
  final Album? current;

  const _AlbumSheet({required this.gallery, required this.current});

  @override
  State<_AlbumSheet> createState() => _AlbumSheetState();
}

class _AlbumSheetState extends State<_AlbumSheet> {
  List<(Album?, Shot?)>? _albums;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    var rows = const <(Album?, Shot?)>[(null, null)];
    try {
      final albums = await widget.gallery.albums();
      rows = await Future.wait([
        for (final album in [null, ...albums]) widget.gallery.newest(start: 0, count: 1, album: album).then((shots) => (album, shots.firstOrNull)),
      ]);
    } catch (e) {
      _logger.warning('Could not read the albums', e);
    }
    if (mounted) setState(() => _albums = rows);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final albums = _albums;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 10),
            child: Text(t.shareme.photos.albums, style: ShareMeText.title.copyWith(color: c.ink, fontSize: 20, height: 1.3)),
          ),
          Flexible(
            child: SmReveal(
              child: albums == null
                  ? null
                  : ListView(
                      key: const ValueKey('albums'),
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      children: [
                        for (final (album, cover) in albums)
                          _AlbumRow(
                            album: album,
                            cover: cover,
                            picked: album?.id == widget.current?.id,
                            onTap: () => Navigator.of(context).pop((album: album)),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlbumRow extends StatelessWidget {
  final Album? album;
  final Shot? cover;
  final bool picked;
  final VoidCallback onTap;

  const _AlbumRow({required this.album, required this.cover, required this.picked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sm;
    final cover = this.cover;
    return Semantics(
      container: true,
      selected: picked,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: c.tonal, borderRadius: BorderRadius.circular(17)),
                child: cover == null ? null : SmallShot(shot: cover, side: 56),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  album?.name ?? t.shareme.photos.allPhotos,
                  style: ShareMeText.deviceName.copyWith(color: c.ink, fontSize: 17, height: 1.35),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (album != null) Text('${album!.count}', style: ShareMeText.data.copyWith(color: c.ink3, fontSize: 14)),
              if (picked)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Icon(LucideIcons.check, size: 22, color: c.accent),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
