import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_vibrations.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/dua_wall/ui/widgets/dua_wall_widgets.dart' show DuaWallColors, DuaWallGlow;

import '../../data/models/quiz_history_models.dart';
import '../state_management/quiz_history_providers.dart';
import '../widgets/quiz_history_widgets.dart';

/// Universes list ("Play" in the nav bar): a night sky where every universe
/// is a floating island. Tapping one zooms into it, then opens its map.
@RoutePage()
class QuizHistoryUniversesPage extends ConsumerStatefulWidget {
  const QuizHistoryUniversesPage({super.key});

  @override
  ConsumerState<QuizHistoryUniversesPage> createState() => _QuizHistoryUniversesPageState();
}

class _QuizHistoryUniversesPageState extends ConsumerState<QuizHistoryUniversesPage>
    with TickerProviderStateMixin {
  late final AnimationController _orbit = AnimationController(vsync: this, duration: const Duration(seconds: 40))
    ..repeat();
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  /// Island being entered: its centre on screen and its ground colour.
  Offset? _enterFrom;
  Color _enterColor = QhColors.ground;

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryOpened));
  }

  @override
  void dispose() {
    _orbit.dispose();
    _enter.dispose();
    super.dispose();
  }

  Future<void> _open(QhUniverse u, GlobalKey islandKey) async {
    if (_enter.isAnimating) return;
    unawaited(AppVibrations.medium());
    final box = islandKey.currentContext?.findRenderObject() as RenderBox?;
    setState(() {
      _enterFrom = box?.localToGlobal(box.size.center(Offset.zero));
      _enterColor = _QhHex.parse(u.theme.ground) ?? QhColors.ground;
    });
    await _enter.forward(from: 0);
    if (!mounted) return;
    await ref.read(navigationServicesProvider).toQuizHistoryMap(universeId: u.id);
    if (!mounted) return;
    // Coming back: zoom out of the island and refresh the progress.
    unawaited(ref.read(qhUniversesProvider.notifier).load());
    await _enter.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ref.watch(l10nProvider);
    final state = ref.watch(qhUniversesProvider);
    final presenter = ref.read(qhUniversesProvider.notifier);
    final lang = Localizations.localeOf(context).languageCode;
    final typo = UITheme.of(context).typo.inter;
    final size = MediaQuery.sizeOf(context);

    final Widget content;
    if (state.isLoading && state.items.isEmpty) {
      content = const Center(child: UICircularProgressBar());
    } else if (state.items.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.isOffline
                    ? l10n.qh_offline
                    : state.failed
                    ? l10n.error_api_qh_load_failed
                    : l10n.qh_coming_soon,
                textAlign: TextAlign.center,
                style: typo.body.copyWith(color: UIColorsToken.white),
              ),
              if (state.failed || state.isOffline) ...[
                const SizedBox(height: 16),
                UIButton.primary(label: l10n.common_retry, onTap: presenter.load),
              ],
            ],
          ),
        ),
      );
    } else {
      // Centred on screen while it fits (one universe today), scrolls after.
      content = LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - 40)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < state.items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 28),
                  _UniverseCard(
                    universe: state.items[i],
                    l10n: l10n,
                    lang: lang,
                    index: i,
                    onOpen: _open,
                  ),
                ],
                const SizedBox(height: 28),
                _ComingSoon(label: l10n.qh_coming_soon).animate().fadeIn(delay: 900.ms),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: UIColorsToken.bgPrimary,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Dua Wall backdrop (#101010 + tall green glow), then orbits and stars.
          const Positioned.fill(child: _WallGlow()),
          // The orbits are wider than the screen and CustomPaint doesn't clip:
          // without the ClipRect they paint over the previous page while this
          // one slides away.
          Positioned.fill(
            child: ClipRect(child: CustomPaint(painter: _OrbitsPainter(_orbit))),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                child: UiRepeatingStarsAnimation(
                  starCount: 40,
                  color: UIColorsToken.yellow,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      QhRoundButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        onTap: () => context.router.maybePop(),
                        semanticLabel: l10n.common_close,
                      ),
                      const Spacer(),
                      const UIUniverseIcon(size: 28, color: UIColorsToken.textYellow),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          ),
          // Entering: the island's ground fills the screen from its centre.
          AnimatedBuilder(
            animation: _enter,
            builder: (context, _) {
              final v = Curves.easeInCubic.transform(_enter.value);
              if (v == 0) return const SizedBox.shrink();
              final from = _enterFrom ?? size.center(Offset.zero);
              final radius = math.sqrt(size.width * size.width + size.height * size.height) * v;
              return IgnorePointer(
                child: CustomPaint(
                  size: size,
                  painter: _RevealPainter(center: from, radius: radius, color: _enterColor, opacity: v),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _UniverseCard extends StatefulWidget {
  const _UniverseCard({
    required this.universe,
    required this.l10n,
    required this.lang,
    required this.index,
    required this.onOpen,
  });

  final QhUniverse universe;
  final AppLocale l10n;
  final String lang;
  final int index;
  final Future<void> Function(QhUniverse, GlobalKey) onOpen;

  @override
  State<_UniverseCard> createState() => _UniverseCardState();
}

class _UniverseCardState extends State<_UniverseCard> {
  final _islandKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final u = widget.universe;
    final l10n = widget.l10n;
    final typo = UITheme.of(context).typo.inter;
    final ground = _QhHex.parse(u.theme.ground) ?? QhColors.ground;

    return UITap(
      onTap: () => widget.onOpen(u, _islandKey),
      child: Column(
        children: [
          Center(
            child: UIMapIsland(
              key: _islandKey,
              arts: u.theme.island,
              ground: ground,
              width: math.min(300, MediaQuery.sizeOf(context).width * 0.78),
            ),
          )
              .animate(delay: (150 * widget.index).ms)
              .fadeIn(duration: 600.ms)
              .scaleXY(begin: 0.85, end: 1, duration: 700.ms, curve: Curves.easeOutBack),
          const SizedBox(height: 4),
          QhPanel(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  u.title.of(widget.lang),
                  style: typo.largeTitle.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
                ),
                if (!u.subtitle.isEmpty) ...[
                  const SizedBox(height: 4),
                  Text(u.subtitle.of(widget.lang), style: typo.bodyMedium.copyWith(color: UIColorsToken.textParagraph)),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      l10n.qh_universe_levels(u.levelsPassed, u.levelCount),
                      style: typo.title.copyWith(color: UIColorsToken.textYellow),
                    ),
                    const SizedBox(width: 6),
                    Text('·', style: typo.title.copyWith(color: UIColorsToken.textParagraph)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.qh_universe_chapters(u.chapterCount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typo.title.copyWith(color: UIColorsToken.textParagraph),
                      ),
                    ),
                    const Spacer(),
                    const UIStarIcon(size: 16),
                    const SizedBox(width: 4),
                    Text('${u.stars}', style: typo.title.copyWith(color: UIColorsToken.textYellow)),
                  ],
                ),
                const SizedBox(height: 10),
                _GoldProgress(value: u.progress),
                const SizedBox(height: 18),
                UIButton.primary(
                  label: u.levelsPassed == 0 ? l10n.qh_enter : l10n.qh_continue,
                  fullWidth: true,
                  onTap: () => widget.onOpen(u, _islandKey),
                ),
              ],
            ),
          ).animate(delay: (150 * widget.index + 250).ms).fadeIn(duration: 500.ms).slideY(begin: 0.15, end: 0),
        ],
      ),
    );
  }
}

abstract final class _QhHex {
  static Color? parse(String? hex) {
    if (hex == null) return null;
    final h = hex.replaceFirst('#', '');
    if (h.length != 6) return null;
    final v = int.tryParse(h, radix: 16);
    return v == null ? null : Color(0xFF000000 | v);
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(shape: BoxShape.circle, color: QhColors.goldLight.withValues(alpha: 0.25)),
          )
              .animate(onPlay: (c) => c.repeat(reverse: true), delay: (200 * i).ms)
              .fade(begin: 0.3, end: 1, duration: 900.ms),
        const SizedBox(width: 10),
        Text(label, style: typo.bodySmall.copyWith(color: UIColorsToken.white.withValues(alpha: 0.6))),
      ],
    );
  }
}

/// Dua Wall backdrop glow (Ellipse 54): a tall blurred green oval down the
/// middle of the #101010 page, Figma positions on the 393×852 frame.
class _WallGlow extends StatelessWidget {
  const _WallGlow();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final sy = c.maxHeight / 852;
        const glowW = 245.0, glowH = 825.0, sigma = 62.0;
        final glowCenterY = (29 + glowH / 2) * sy;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: c.maxWidth / 2 - glowW / 2 - sigma * 3,
              top: glowCenterY - glowH / 2 - sigma * 3,
              child: const DuaWallGlow(width: glowW, height: glowH, color: DuaWallColors.wallGlow, sigma: sigma),
            ),
          ],
        );
      },
    );
  }
}

/// Thin gold progress bar of the universe card.
class _GoldProgress extends StatelessWidget {
  const _GoldProgress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(100),
      ),
      alignment: AlignmentDirectional.centerStart,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              gradient: UIColorsToken.bgPriYellow,
              boxShadow: UIShadowToken.sliderBull,
            ),
          ),
        ),
      ),
    );
  }
}

/// Faint orbits turning slowly behind the islands.
class _OrbitsPainter extends CustomPainter {
  _OrbitsPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.42);
    final ring = Paint()
      ..color = const Color(0x1FF6DD9B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final r = size.width * (0.55 + i * 0.28);
      final rect = Rect.fromCenter(center: c, width: r * 2, height: r * 0.8);
      canvas.drawOval(rect, ring);
      final a = math.pi * 2 * (t.value * (i.isEven ? 1 : -1) + i * 0.3);
      final p = Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r * 0.4);
      canvas.drawCircle(p, 2.5 + i * 0.6, Paint()..color = const Color(0x99F6DD9B));
    }
  }

  @override
  bool shouldRepaint(_OrbitsPainter old) => old.t != t;
}

class _RevealPainter extends CustomPainter {
  _RevealPainter({required this.center, required this.radius, required this.color, required this.opacity});

  final Offset center;
  final double radius;
  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(center, radius, Paint()..color = color.withValues(alpha: opacity.clamp(0, 1)));
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.center != center || old.radius != radius || old.color != color || old.opacity != opacity;
}
