import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_vibrations.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_gate.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import '../../data/models/quiz_history_models.dart';
import '../state_management/quiz_history_providers.dart';
import '../widgets/quiz_history_widgets.dart';

/// The chapter map of a universe (Figma 2608-44848, popovers 2608-10846 /
/// 2608-19300).
///
/// Chapter 1 is at the bottom and the road climbs up (`ListView(reverse)`).
/// The first time, the map scrolls from the sky down to level 1, then clouds
/// roll in over what isn't revealed yet. Each time the clouds move
/// ([QhMap.cloudsUntil], a few levels at a time), they part once.
@RoutePage()
class QuizHistoryMapPage extends ConsumerStatefulWidget {
  const QuizHistoryMapPage({super.key, @PathParam('universe') required this.universeId});

  final String universeId;

  @override
  ConsumerState<QuizHistoryMapPage> createState() => _QuizHistoryMapPageState();
}

class _QuizHistoryMapPageState extends ConsumerState<QuizHistoryMapPage> with TickerProviderStateMixin {
  final _scroll = ScrollController();
  late final AnimationController _clock = AnimationController(vsync: this, duration: UIMapClock.period)..repeat();
  late final AnimationController _cloudCtrl = AnimationController(vsync: this);

  /// One seed for every tile, so the clouds join where two tiles meet.
  static const _cloudSeed = 7;

  /// Lower edge of the clouds, in px from the bottom of the map.
  final _cloud = ValueNotifier<double>(double.infinity);
  final _chapterIndex = ValueNotifier<int>(0);

  _MapLayout? _layout;
  double _viewport = 0;
  int? _selectedLevelId;

  /// [QhMap.cloudsUntil] / `frontier` the last sequence ran for.
  (int, int)? _sequencedFor;
  bool _sequenceRunning = false;
  QhFinishResult? _lastResult;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(
      ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryUniverseOpened, {
        'universe': widget.universeId,
      }),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    _clock.dispose();
    _cloudCtrl.dispose();
    _cloud.dispose();
    _chapterIndex.dispose();
    super.dispose();
  }

  void _onScroll() {
    final l = _layout;
    if (l == null || !_scroll.hasClients) return;
    final center = _scroll.offset + _viewport / 2;
    var i = 0;
    for (var t = 0; t < l.tiles.length; t++) {
      if (center >= l.tiles[t].bottom) i = t;
    }
    _chapterIndex.value = i;
  }

  // ─── Geometry ──────────────────────────────────────────────────────────────

  /// Scroll offset that shows a point of the map (px from the bottom) at
  /// [fromTop] × viewport height from the top of the screen.
  double _offsetFor(double fromBottom, {double fromTop = 0.55}) {
    final max = _scroll.hasClients ? _scroll.position.maxScrollExtent : double.infinity;
    return (fromBottom - _viewport * (1 - fromTop)).clamp(0, max).toDouble();
  }

  /// Cloud line hiding the levels after [cloudsUntil].
  double _boundaryFor(_MapLayout l, int cloudsUntil) {
    final a = l.pads[cloudsUntil];
    final b = l.pads[cloudsUntil + 1];
    if (b == null) return l.total + 2000;
    if (a == null) return b.fromBottom - 60 * l.scale;
    return a.fromBottom + (b.fromBottom - a.fromBottom) * 0.6;
  }

  Future<void> _animateCloud(double from, double to, Duration d, Curve curve) async {
    if (!mounted) return;
    _cloudCtrl.duration = d;
    final anim = Tween(begin: from, end: to).chain(CurveTween(curve: curve)).animate(_cloudCtrl);
    void listener() => _cloud.value = anim.value;
    anim.addListener(listener);
    try {
      await _cloudCtrl.forward(from: 0).orCancel;
    } on TickerCanceled {
      // Page closed mid-animation.
    } finally {
      anim.removeListener(listener);
    }
  }

  Future<void> _scrollTo(double offset, {Duration? duration, Curve curve = Curves.easeInOutCubic}) async {
    if (!_scroll.hasClients) return;
    final d = duration ?? Duration(milliseconds: (300 + (offset - _scroll.offset).abs() / 2).clamp(300, 1400).toInt());
    await _scroll.animateTo(offset, duration: d, curve: curve);
  }

  // ─── Sequences (intro, clouds parting) ─────────────────────────────────────

  void _maybeRunSequence(QhMap map) {
    final key = (map.cloudsUntil, map.frontier);
    if (_sequenceRunning || _sequencedFor == key || _layout == null) return;
    _sequencedFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) => _runSequence(map));
  }

  Future<void> _runSequence(QhMap map) async {
    final l = _layout;
    if (l == null || !mounted || !_scroll.hasClients) return;
    _sequenceRunning = true;
    final u = map.universeId;
    final target = _boundaryFor(l, map.cloudsUntil);
    final frontier = l.pads[math.min(map.frontier, map.totalLevels)];
    final frontierOffset = frontier == null ? 0.0 : _offsetFor(frontier.fromBottom);

    try {
      final introSeen = await QhMapMemory.introSeen(u);
      final shown = await QhMapMemory.revealShown(u);
      if (!mounted) return;

      if (!introSeen) {
        // 1. From the sky (last chapter) down to level 1, clouds away.
        _cloud.value = l.total + 2000;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (!mounted) return;
        final distance = (_scroll.offset - frontierOffset).abs();
        final ms = (distance / 1.1).clamp(2500, 9000).toInt();
        await _scrollTo(frontierOffset, duration: Duration(milliseconds: ms));
        // 2. Clouds roll in over everything not revealed yet.
        await _animateCloud(l.total + 300, target, const Duration(milliseconds: 1800), Curves.easeOutCubic);
        await QhMapMemory.setIntroSeen(u);
      } else if (shown != null && shown < map.cloudsUntil) {
        // Newly revealed levels: part the clouds where they were.
        final old = _boundaryFor(l, shown);
        _cloud.value = old;
        final lastShown = l.pads[shown];
        await _scrollTo(lastShown == null ? frontierOffset : _offsetFor(lastShown.fromBottom, fromTop: 0.62));
        await Future<void>.delayed(const Duration(milliseconds: 250));
        unawaited(AppVibrations.medium());
        await _animateCloud(old, target, const Duration(milliseconds: 1700), Curves.easeInOutCubic);
        await _scrollTo(frontierOffset);
      } else {
        _cloud.value = target;
        if (_lastResult == null) {
          _scroll.jumpTo(frontierOffset);
        } else {
          await _scrollTo(frontierOffset);
        }
      }
      await QhMapMemory.setRevealShown(u, map.cloudsUntil);
      if (!mounted) return;

      // Open the popover of the level to play.
      final level = frontier?.level;
      final justFinished = _lastResult;
      _lastResult = null;
      if (level != null && level.state.playable && (justFinished == null || justFinished.passed)) {
        _select(level, scroll: true);
      }
    } finally {
      _sequenceRunning = false;
    }
  }

  // ─── Actions ───────────────────────────────────────────────────────────────

  void _select(QhLevel level, {bool scroll = true}) {
    setState(() => _selectedLevelId = level.id);
    final pad = _layout?.pads[level.globalIndex];
    if (scroll && pad != null) unawaited(_scrollTo(_offsetFor(pad.fromBottom, fromTop: 0.36)));
  }

  void _deselect() {
    if (_selectedLevelId != null) setState(() => _selectedLevelId = null);
  }

  Future<void> _onPadTap(QhLevel level) async {
    final l10n = ref.read(l10nProvider);
    unawaited(AppVibrations.selection());
    switch (level.state) {
      case QhLevelState.completed:
      case QhLevelState.current:
      case QhLevelState.available:
        _selectedLevelId == level.id ? _deselect() : _select(level);
      case QhLevelState.locked:
        _deselect();
        ref.read(appEventProvider).send(ShowInfoMessageEvent(l10n.qh_locked_hint));
      case QhLevelState.premium:
        _deselect();
        unawaited(ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryPremiumTapped));
        await ref
            .read(premiumGateProvider)
            .run(
              context,
              PremiumFeature.quizHistory,
              onAllowed: () => ref.read(qhMapProvider(widget.universeId).notifier).load(),
            );
    }
  }

  Future<void> _start(QhLevel level) async {
    final presenter = ref.read(qhMapProvider(widget.universeId).notifier);
    final l10n = ref.read(l10nProvider);
    final res = await presenter.start(level);
    if (!mounted) return;
    await res.when(
      (attempt) async {
        unawaited(
          ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryLevelStarted, {
            'level_id': level.id,
            'resumed': attempt.resumed,
          }),
        );
        final result = await ref.read(navigationServicesProvider).toQuizHistoryGame(attempt: attempt);
        if (!mounted) return;
        _lastResult = result;
        _deselect();
        // Same clouds/frontier → no parting; still refresh stars, energy…
        await presenter.load();
        if (mounted && result != null) {
          final map = ref.read(qhMapProvider(widget.universeId)).map;
          if (map != null && _sequencedFor == (map.cloudsUntil, map.frontier)) {
            _sequencedFor = null;
            _maybeRunSequence(map);
          }
        }
      },
      (failure) async {
        switch (qhErrorKey(failure)) {
          case ApiErrorKey.qhNoEnergy:
            unawaited(ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryNoEnergy));
            final energy = ref.read(qhMapProvider(widget.universeId)).map?.energy;
            if (energy != null) await QhNoEnergySheet.show(context, energy: energy, l10n: l10n);
          case ApiErrorKey.premiumRequired:
            await _onPadTap(_asPremium(level));
          case ApiErrorKey.qhLevelLocked:
            await presenter.load();
            if (mounted) ref.read(appEventProvider).send(ShowInfoMessageEvent(l10n.qh_locked_hint));
          default:
            ref.read(appEventProvider).send(ShowErrorEvent(failure));
        }
      },
    );
  }

  QhLevel _asPremium(QhLevel l) => QhLevel(
    id: l.id,
    number: l.number,
    globalIndex: l.globalIndex,
    title: l.title,
    questionCount: l.questionCount,
    maxAjr: l.maxAjr,
    passAjr: l.passAjr,
    energyCost: l.energyCost,
    bestStars: l.bestStars,
    bestAjr: l.bestAjr,
    passed: l.passed,
    state: QhLevelState.premium,
  );

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = ref.watch(l10nProvider);
    final state = ref.watch(qhMapProvider(widget.universeId));
    final presenter = ref.read(qhMapProvider(widget.universeId).notifier);
    final lang = Localizations.localeOf(context).languageCode;
    final map = state.map;
    // Live profile row (realtime): the ajr balance and streak follow the
    // server as levels award ajr.
    final profile = ref.watch(profileProvider).profile;

    final Widget body;
    if (map == null) {
      body = state.isLoading
          ? const Center(child: UICircularProgressBar())
          : _MapMessage(
              text: state.isOffline ? l10n.qh_offline : l10n.error_api_qh_load_failed,
              retry: l10n.common_retry,
              onRetry: presenter.load,
            );
    } else {
      body = LayoutBuilder(
        builder: (context, c) {
          _viewport = c.maxHeight;
          // Room needed under level 1 for its popover: gap to the pad, the
          // popover, the home indicator and a small margin.
          final clearance =
              16 * c.maxWidth / UIMapScene.designWidth +
              QhLevelPopover.maxHeight +
              MediaQuery.paddingOf(context).bottom +
              16;
          final layout = _layout = _MapLayout.of(map, c.maxWidth, clearance, previous: _layout);
          _maybeRunSequence(map);
          return Stack(
            children: [
              // Seen only while bouncing past an end: sky above the sky cap,
              // ground under chapter 1.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [QhColors.sky, QhColors.sky, QhColors.ground, QhColors.ground],
                      stops: [0, 0.5, 0.5, 1],
                    ),
                  ),
                ),
              ),
              NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  if (n.dragDetails != null) _deselect();
                  return false;
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _deselect,
                  child: ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: EdgeInsets.zero,
                    physics: const BouncingScrollPhysics(),
                    // The chapters (chapter 1 first), then the sky cap.
                    itemCount: layout.tiles.length + (layout.cap == null ? 0 : 1),
                    itemExtentBuilder: (i, _) => i < layout.tiles.length ? layout.tiles[i].height : layout.capHeight,
                    itemBuilder: (context, i) =>
                        i < layout.tiles.length ? _chapterTile(map, layout, i) : _capTile(layout),
                  ),
                ),
              ),
              _popover(map, layout, state, l10n, lang),
            ],
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: QhColors.sky,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: body),
          // Positioned: a non-positioned child would make the Stack (and so
          // the map) only as tall as the header.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ValueListenableBuilder<int>(
                  valueListenable: _chapterIndex,
                  builder: (context, i, _) {
                    final chapter = map == null || map.chapters.isEmpty
                        ? null
                        : map.chapters[i.clamp(0, map.chapters.length - 1)];
                    return QhMapHeader(
                      chapterLabel: chapter == null ? map?.title.of(lang) ?? '' : l10n.qh_chapter(chapter.number),
                      chapterTitle: chapter?.title.of(lang) ?? map?.subtitle.of(lang) ?? '',
                      energy: map?.energy,
                      ajr: profile?.earnedAjrCount,
                      streak: profile?.currentStreak,
                      backLabel: l10n.common_close,
                      onBack: () => context.router.maybePop(),
                      onEnergyTap: map == null
                          ? null
                          : () => QhNoEnergySheet.show(context, energy: map.energy, l10n: l10n),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chapterTile(QhMap map, _MapLayout layout, int i) {
    final tile = layout.tiles[i];
    return RepaintBoundary(
      child: UIMapTile(
        key: ValueKey('qh_ch_${tile.chapter.id}'),
        scene: tile.scene,
        width: layout.width,
        clock: _clock,
        seed: _cloudSeed,
        trimRoad: i == layout.tiles.length - 1,
        cloudLine: _TileCloudLine(_cloud, tile.bottom, tile.height),
        pads: [
          for (final level in tile.chapter.levels)
            UIMapLevelPad(
              key: ValueKey('qh_pad_${level.id}'),
              state: _padState(level.state),
              stars: level.bestStars,
              scale: layout.scale,
              selected: level.id == _selectedLevelId,
              onTap: level.globalIndex > map.cloudsUntil ? null : () => _onPadTap(level),
            ),
        ],
      ),
    );
  }

  Widget _capTile(_MapLayout layout) {
    final bottom = layout.total - layout.capHeight;
    return RepaintBoundary(
      child: UIMapTile(
        scene: layout.cap!,
        width: layout.width,
        clock: _clock,
        seed: _cloudSeed,
        cloudLine: _TileCloudLine(_cloud, bottom, layout.capHeight),
        cloudTop: layout.capHeight * 0.45,
      ),
    );
  }

  Widget _popover(QhMap map, _MapLayout layout, QhMapState state, AppLocale l10n, String lang) {
    final level = _selectedLevelId == null ? null : map.levels.where((l) => l.id == _selectedLevelId).firstOrNull;
    final pad = level == null ? null : layout.pads[level.globalIndex];
    if (level == null || pad == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _scroll,
      builder: (context, child) {
        final offset = _scroll.hasClients ? _scroll.offset : 0.0;
        final padY = _viewport - (pad.fromBottom - offset);
        final top = padY + 16 * layout.scale;
        if (top < -200 || top > _viewport) return const SizedBox.shrink();
        final left = (pad.x - QhLevelPopover.width / 2).clamp(12.0, layout.width - QhLevelPopover.width - 12);
        return Positioned(left: left, top: top, child: child!);
      },
      child: QhLevelPopover(
        key: ValueKey('qh_pop_${level.id}'),
        level: level,
        l10n: l10n,
        languageCode: lang,
        busy: state.startingLevelId == level.id,
        arrowX: (pad.x - (pad.x - QhLevelPopover.width / 2).clamp(12.0, layout.width - QhLevelPopover.width - 12)),
        onStart: () => _start(level),
      ),
    );
  }

  static UIMapPadState _padState(QhLevelState s) => switch (s) {
    QhLevelState.completed => UIMapPadState.completed,
    QhLevelState.current => UIMapPadState.current,
    QhLevelState.available => UIMapPadState.available,
    QhLevelState.locked => UIMapPadState.locked,
    QhLevelState.premium => UIMapPadState.premium,
  };
}

/// Map-wide cloud line seen from one tile: px from the tile top.
class _TileCloudLine implements ValueListenable<double> {
  _TileCloudLine(this.source, this.bottom, this.height);

  final ValueListenable<double> source;
  final double bottom;
  final double height;

  @override
  double get value => height - (source.value - bottom);

  @override
  void addListener(VoidCallback listener) => source.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => source.removeListener(listener);

  @override
  bool operator ==(Object other) =>
      other is _TileCloudLine && other.source == source && other.bottom == bottom && other.height == height;

  @override
  int get hashCode => Object.hash(source, bottom, height);
}

class _TileInfo {
  _TileInfo(this.chapter, this.source, this.scene, this.bottom, this.height);

  final QhChapter chapter;

  /// The chapter's scene as the server sent it.
  final UIMapScene source;

  /// What is drawn: [source], or for chapter 1 [source] grown by the ground
  /// under it, with its entrance moved down ([UIMapScene.withLoweredEntrance]).
  final UIMapScene scene;

  /// px from the bottom of the map to the bottom of the tile.
  final double bottom;
  final double height;
}

class _PadInfo {
  _PadInfo(this.level, this.x, this.fromBottom);

  final QhLevel level;
  final double x;
  final double fromBottom;
}

/// Where every chapter and level sits, for one map at one width.
class _MapLayout {
  _MapLayout._(this.map, this.width, this.clearance, this.inset, this.tiles, this.cap, this.capHeight, this.pads);

  /// [clearance]: space the lowest level needs below it (its popover). When
  /// chapter 1 leaves less, [inset] px of ground are added at the bottom of
  /// its tile; every position below counts them. The road start and the gate
  /// of chapter 1 then move down to [entranceMargin] px above the bottom of
  /// the map, so no empty ground shows under them.
  factory _MapLayout.of(QhMap map, double width, double clearance, {_MapLayout? previous}) {
    if (previous != null &&
        identical(previous.map, map) &&
        previous.width == width &&
        previous.clearance == clearance) {
      return previous;
    }
    final scale = width / UIMapScene.designWidth;
    var tiles = <_TileInfo>[];
    var pads = <int, _PadInfo>{};
    var bottom = 0.0;
    for (final c in map.chapters) {
      // Reuse parsed scenes (and their cached paths) across reloads.
      final old = previous?.tiles.where((t) => t.chapter.id == c.id && mapEquals(t.chapter.map, c.map)).firstOrNull;
      final scene = old?.source ?? UIMapScene.fromJson(c.map, background: QhColors.ground);
      final h = scene.height * scale;
      tiles.add(_TileInfo(c, scene, scene, bottom, h));
      final positions = scene.padsFor(c.levels.length);
      for (var i = 0; i < c.levels.length; i++) {
        final p = positions[i];
        pads[c.levels[i].globalIndex] = _PadInfo(c.levels[i], p.dx * scale, bottom + h - p.dy * scale);
      }
      bottom += h;
    }
    final lowest = pads.values.fold<double?>(null, (m, p) => m == null || p.fromBottom < m ? p.fromBottom : m);
    final inset = lowest == null ? 0.0 : math.max(0.0, clearance - lowest).ceilToDouble();
    if (inset > 0) {
      pads = {for (final e in pads.entries) e.key: _PadInfo(e.value.level, e.value.x, e.value.fromBottom + inset)};
    }
    if (tiles.isNotEmpty) {
      final first = tiles.first;
      final scene = first.source.withLoweredEntrance(
        extra: inset / scale,
        margin: entranceMargin / scale,
        levelCount: first.chapter.levels.length,
      );
      tiles = [
        _TileInfo(first.chapter, first.source, scene, 0, scene.height * scale),
        for (final t in tiles.skip(1)) _TileInfo(t.chapter, t.source, t.scene, t.bottom + inset, t.height),
      ];
    }
    final universe = UIMapUniverseScene.fromJson(map.universeMap);
    final cap = universe.top;
    return _MapLayout._(map, width, clearance, inset, tiles, cap, cap == null ? 0 : cap.height * scale, pads);
  }

  /// Px between the bottom of the map and the bottom of chapter 1's gate.
  static const double entranceMargin = 16;

  final QhMap map;
  final double width;
  final double clearance;
  final double inset;
  final List<_TileInfo> tiles;
  final UIMapScene? cap;
  final double capHeight;

  /// By global level index.
  final Map<int, _PadInfo> pads;

  double get scale => width / UIMapScene.designWidth;
  double get total => (tiles.isEmpty ? inset : tiles.last.bottom + tiles.last.height) + capHeight;
}

class _MapMessage extends StatelessWidget {
  const _MapMessage({required this.text, required this.retry, required this.onRetry});

  final String text;
  final String retry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: typo.body.copyWith(color: UIColorsToken.white),
            ),
            const SizedBox(height: 16),
            UIButton.primary(label: retry, onTap: onRetry),
          ],
        ),
      ),
    );
  }
}
