import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/quiz_history_models.dart';

/// Colours of the Quiz History screens: the app's own dark greens and golds
/// (nav bar Dhikr button, UIGradientLinedScaffold, UIColorsToken). The map
/// ground keeps the Figma "Nour carte" colours.
abstract final class QhColors {
  /// Dark green behind the map and the universes (bgPriGreen end).
  static const sky = Color(0xFF272E22);

  /// Lighter green of the gradients (bgPriGreen start / navbar #45513F).
  static const skyLight = Color(0xFF404F3B);

  /// Deepest background (UIColorsToken.bgPrimary).
  static const skyDeep = UIColorsToken.bgPrimary;
  static const ground = Color(0xFF87936B);
  static const gold = UIColorsToken.yellow;
  static const goldLight = Color(0xFFF6DD9B);
  static const goldDark = Color(0xFF8D7034);
  static const brown = Color(0xFF553F13);

  /// Black surface of the overlaid cards, pills and buttons (Figma map).
  static const panel = Color(0xFF121212);

  /// Gold-brown lip under the chapter and universe cards.
  static const panelEdge = Color(0xFF6B5631);

  /// Warm glow in the top corner of the cards.
  static const panelGlow = Color(0x55C59F54);
  static const panelBorder = Color(0x33E8C570);

  /// Soft drop shadow of the Dua Wall buttons: `0 0 16 rgba(0,0,0,0.25)`.
  static const shadow = BoxShadow(color: Color(0x40000000), blurRadius: 16);
}

/// "1:23:45" / "12:05".
String qhFormatDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// Ticks every second while mounted; returns now.
DateTime useQhNow() {
  final now = useState(DateTime.now());
  useEffect(() {
    final t = Timer.periodic(const Duration(seconds: 1), (_) => now.value = DateTime.now());
    return t.cancel;
  }, const []);
  return now.value;
}

/// Black card of the Figma map: rounded, a gold-brown lip along the bottom
/// edge and a warm glow in the top-end corner.
class QhPanel extends StatelessWidget {
  const QhPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 24,
    this.edge = 3,
    this.glow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Height of the gold lip; 0 = none.
  final double edge;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: edge > 0 ? QhColors.panelEdge : QhColors.panel,
        borderRadius: r,
        boxShadow: const [QhColors.shadow],
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: edge),
        child: ClipRRect(
          borderRadius: r,
          child: Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: QhColors.panel)),
              if (glow)
                const PositionedDirectional(
                  top: -90,
                  end: -70,
                  child: IgnorePointer(
                    child: SizedBox.square(
                      dimension: 220,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [QhColors.panelGlow, Color(0x00C59F54)]),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status pill of the map header (ajr, energy, streak): black, radius 12,
/// an icon and a gold value.
class QhStatPill extends StatelessWidget {
  const QhStatPill({super.key, required this.icon, required this.value, this.trailing, this.onTap, this.semanticLabel});

  final Widget icon;
  final String value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: UITap(
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: QhColors.panel,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [QhColors.shadow],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(dimension: 24, child: Center(child: icon)),
              const SizedBox(width: 8),
              Text(
                value,
                style: typo.headline.copyWith(
                  color: UIColorsToken.textYellow,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Earned ajr: the gold heart + the balance.
class QhAjrPill extends StatelessWidget {
  const QhAjrPill({super.key, required this.ajr});

  final int ajr;

  @override
  Widget build(BuildContext context) {
    return QhStatPill(
      icon: Assets.images.illustration5.image(width: 26, fit: BoxFit.contain),
      value: '$ajr',
      semanticLabel: AppLocale.of(context).qh_result_ajr_label,
    );
  }
}

/// Daily streak: the flame + "2/7".
class QhStreakPill extends StatelessWidget {
  const QhStreakPill({super.key, required this.streak, this.total = 7});

  final int streak;
  final int total;

  @override
  Widget build(BuildContext context) {
    return QhStatPill(
      icon: Assets.images.illustration10.image(height: 22, fit: BoxFit.contain),
      value: '$streak/$total',
    );
  }
}

/// Energy glyph (assets/images/energy.png), at the asset's own size.
class QhEnergyIcon extends StatelessWidget {
  const QhEnergyIcon({super.key, this.height = 18});

  final double height;

  @override
  Widget build(BuildContext context) =>
      Assets.images.energy.image(height: height, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
}

/// Energy pill of the map header and the game top bar: battery + "2/3", and
/// the time to the next point while not full.
class QhEnergyPill extends HookWidget {
  const QhEnergyPill({super.key, required this.energy, this.onTap, this.compact = false});

  final QhEnergy energy;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final now = useQhNow();
    final value = energy.at(now);
    final next = energy.untilNext(now);
    return QhStatPill(
      onTap: onTap,
      icon: const QhEnergyIcon(),
      value: '$value/${energy.max}',
      trailing: !compact && next != null
          ? Text(
              qhFormatDuration(next),
              style: typo.caption.copyWith(color: UIColorsToken.textParagraph),
            )
          : null,
    );
  }
}

/// Square dark button with a gold icon (back / close), same surface as the
/// status pills.
class QhRoundButton extends StatelessWidget {
  const QhRoundButton({super.key, required this.icon, required this.onTap, required this.semanticLabel});

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final glyph = Icon(icon, size: 26, color: UIColorsToken.textYellow);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: UITap(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: QhColors.panel,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [QhColors.shadow],
          ),
          child: rtl && icon == Icons.arrow_back_ios_new_rounded ? Transform.flip(flipX: true, child: glyph) : glyph,
        ),
      ),
    );
  }
}

/// Map header (Figma): close and the status pills (ajr, energy, streak) on
/// one line, then the current chapter card (follows the scroll).
class QhMapHeader extends StatelessWidget {
  const QhMapHeader({
    super.key,
    required this.chapterLabel,
    required this.chapterTitle,
    required this.energy,
    required this.ajr,
    required this.streak,
    required this.onBack,
    required this.backLabel,
    this.onEnergyTap,
  });

  final String chapterLabel;
  final String chapterTitle;
  final QhEnergy? energy;
  final int? ajr;
  final int? streak;
  final VoidCallback onBack;
  final String backLabel;
  final VoidCallback? onEnergyTap;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final pills = <Widget>[
      if (ajr != null) QhAjrPill(ajr: ajr!),
      if (energy != null) QhEnergyPill(energy: energy!, onTap: onEnergyTap, compact: true),
      if (streak != null) QhStreakPill(streak: streak!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            QhRoundButton(icon: Icons.close_rounded, onTap: onBack, semanticLabel: backLabel),
            const SizedBox(width: 12),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < pills.length; i++) ...[if (i > 0) const SizedBox(width: 8), pills[i]],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ).animate().fadeIn(duration: 350.ms).slideY(begin: -0.2, end: 0, curve: Curves.easeOutCubic),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(a),
              child: child,
            ),
          ),
          child: QhPanel(
            key: ValueKey(chapterLabel),
            radius: 14,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(chapterLabel, style: typo.caption.copyWith(color: UIColorsToken.textParagraph)),
                const SizedBox(height: 4),
                Text(
                  chapterTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: typo.titleMedium.copyWith(color: UIColorsToken.white),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Popover under a level pad (Figma "Begin" / "Continue"): an arrow pointing
/// up at the pad, the level, its progress, the energy cost and the CTA.
class QhLevelPopover extends StatelessWidget {
  const QhLevelPopover({
    super.key,
    required this.level,
    required this.l10n,
    required this.languageCode,
    required this.busy,
    required this.onStart,
    required this.arrowX,
  });

  static const double width = 300;
  static const double arrowHeight = 12;

  /// Tallest it gets (two-line title, stars or hint, CTA), arrow included.
  static const double maxHeight = 220;

  final QhLevel level;
  final AppLocale l10n;
  final String languageCode;
  final bool busy;
  final VoidCallback onStart;

  /// Horizontal position of the arrow inside the popover, in px.
  final double arrowX;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final running = level.attempt;
    final current = running == null ? 0 : running.answered.clamp(0, math.max(0, running.total)).toInt();
    final total = running?.total ?? level.questionCount;
    final title = level.title.of(languageCode);
    final cta = running != null
        ? l10n.qh_continue_ajr(level.maxAjr)
        : level.passed
        ? l10n.qh_replay
        : l10n.qh_begin_ajr(level.maxAjr);

    final card = SizedBox(
      width: width,
      child: QhPanel(
        edge: 0,
        glow: false,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? l10n.qh_level(level.number) : title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: typo.titleMedium.copyWith(color: UIColorsToken.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.qh_question_of(current, total),
                        style: typo.bodySmall.copyWith(color: UIColorsToken.textYellow),
                      ),
                    ],
                  ),
                ),
                if (running == null) ...[
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const QhEnergyIcon(),
                        const SizedBox(width: 6),
                        Text(
                          '-${level.energyCost}',
                          style: typo.headline.copyWith(color: UIColorsToken.textYellow),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            if (level.bestStars > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    UIStarIcon(size: 16, filled: i < level.bestStars),
                    const SizedBox(width: 4),
                  ],
                ],
              ),
            ] else if (!level.passed) ...[
              const SizedBox(height: 8),
              Text(
                l10n.qh_pass_hint(level.passAjr),
                style: typo.caption.copyWith(color: UIColorsToken.textParagraph),
              ),
            ],
            const SizedBox(height: 18),
            UIButton.primary(label: cta, fullWidth: true, isBusy: busy, onTap: onStart),
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: (arrowX - 12).clamp(24, width - 48)),
          child: CustomPaint(size: const Size(24, arrowHeight), painter: _ArrowPainter()),
        ),
        card,
      ],
    ).animate().fadeIn(duration: 180.ms).scaleXY(begin: 0.92, end: 1, alignment: Alignment.topCenter, curve: Curves.easeOutBack);
  }
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height + 1)
      ..lineTo(size.width / 2 - 3, 2)
      ..quadraticBezierTo(size.width / 2, -1, size.width / 2 + 3, 2)
      ..lineTo(size.width, size.height + 1)
      ..close();
    canvas.drawPath(path, Paint()..color = QhColors.panel);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "Out of energy" sheet with the live countdown. Buying energy comes later
/// (devis 2.6 skipped): energy only refills with time.
abstract final class QhNoEnergySheet {
  static Future<void> show(BuildContext context, {required QhEnergy energy, required AppLocale l10n}) {
    return UIBottomSheet.show<void>(
      context: context,
      builder: (ctx) => _NoEnergyBody(energy: energy, l10n: l10n),
    );
  }
}

class _NoEnergyBody extends HookWidget {
  const _NoEnergyBody({required this.energy, required this.l10n});

  final QhEnergy energy;
  final AppLocale l10n;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final now = useQhNow();
    final next = energy.untilNext(now);
    final value = energy.at(now);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UIBatteryIcon(level: energy.max == 0 ? 0 : value / energy.max, size: 64)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(begin: 0.6, end: 1, duration: 900.ms),
            const SizedBox(height: 18),
            Text(
              l10n.qh_no_energy_title,
              textAlign: TextAlign.center,
              style: typo.largeTitle.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.qh_no_energy_body,
              textAlign: TextAlign.center,
              style: typo.body.copyWith(color: UIColorsToken.white.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: QhColors.panelBorder),
              ),
              child: Text(
                next == null ? l10n.qh_energy_full : l10n.qh_no_energy_next(qhFormatDuration(next)),
                style: typo.title.copyWith(
                  color: UIColorsToken.textYellow,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 22),
            UIButton.primary(label: l10n.qh_got_it, fullWidth: true, onTap: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

/// Row of 3 stars popping in one after the other.
class QhStarsRow extends StatelessWidget {
  const QhStarsRow({super.key, required this.stars, this.size = 44});

  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0, left: 6, right: 6),
            child: UIStarIcon(size: i == 1 ? size * 1.25 : size, filled: i < stars)
                .animate(delay: (350 + i * 260).ms)
                .scaleXY(begin: 0, end: 1, duration: 420.ms, curve: Curves.elasticOut)
                .fadeIn(duration: 160.ms),
          ),
      ],
    );
  }
}
