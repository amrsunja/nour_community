import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/quiz_history_models.dart';

/// Colours of the Quiz History screens (Figma "Nour carte").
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

  /// Cards and popovers (UIColorsToken.bgSecondaryGreen).
  static const panel = UIColorsToken.bgSecondaryGreen;
  static const panelBorder = Color(0x33E8C570);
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
    return UITap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: QhColors.panelBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UIBatteryIcon(level: energy.max == 0 ? 0 : value / energy.max, size: 20),
            const SizedBox(width: 6),
            Text(
              '$value/${energy.max}',
              style: typo.bodyMedium.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
            ),
            if (!compact && next != null) ...[
              const SizedBox(width: 6),
              Text(
                qhFormatDuration(next),
                style: typo.caption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.7)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Round dark button with a gold icon (back / close).
class QhRoundButton extends StatelessWidget {
  const QhRoundButton({super.key, required this.icon, required this.onTap, required this.semanticLabel});

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: UITap(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.35),
            border: Border.all(color: QhColors.panelBorder),
          ),
          child: Icon(icon, size: 20, color: UIColorsToken.textYellow),
        ),
      ),
    );
  }
}

/// Gold gradient call to action ("Begin · +40 ajr", "Validate").
class QhGoldButton extends StatelessWidget {
  const QhGoldButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.enabled = true,
    this.trailing,
  });

  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool enabled;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.45,
      child: IgnorePointer(
        ignoring: !enabled || busy,
        child: UITap(
          onTap: onTap,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF2D68D), Color(0xFFC59F54)],
              ),
              boxShadow: const [BoxShadow(color: Color(0x66C59F54), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: busy
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF2B2108)),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: typo.buttonLabel.copyWith(color: const Color(0xFF2B2108), fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Map header: back, current chapter (follows the scroll), energy.
class QhMapHeader extends StatelessWidget {
  const QhMapHeader({
    super.key,
    required this.chapterLabel,
    required this.chapterTitle,
    required this.energy,
    required this.onBack,
    required this.backLabel,
    this.onEnergyTap,
  });

  final String chapterLabel;
  final String chapterTitle;
  final QhEnergy? energy;
  final VoidCallback onBack;
  final String backLabel;
  final VoidCallback? onEnergyTap;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return Row(
      children: [
        QhRoundButton(icon: Icons.arrow_back_ios_new_rounded, onTap: onBack, semanticLabel: backLabel),
        const SizedBox(width: 10),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(a),
                child: child,
              ),
            ),
            child: Container(
              key: ValueKey(chapterLabel),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QhColors.panelBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    chapterLabel.toUpperCase(),
                    style: typo.caption.copyWith(
                      color: UIColorsToken.textYellow,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    chapterTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typo.bodyMedium.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (energy != null) ...[
          const SizedBox(width: 10),
          QhEnergyPill(energy: energy!, onTap: onEnergyTap, compact: true),
        ],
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

  static const double width = 280;
  static const double arrowHeight = 10;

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
    final current = running == null ? 1 : (running.answered + 1).clamp(1, math.max(1, running.total)).toInt();
    final total = running?.total ?? level.questionCount;
    final title = level.title.of(languageCode);
    final cta = running != null
        ? l10n.qh_continue_ajr(level.maxAjr)
        : level.passed
        ? l10n.qh_replay
        : l10n.qh_begin_ajr(level.maxAjr);

    final card = Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: QhColors.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: QhColors.panelBorder),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? l10n.qh_level(level.number) : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: typo.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.qh_question_of(current, total),
                      style: typo.bodySmall.copyWith(color: UIColorsToken.textYellow),
                    ),
                  ],
                ),
              ),
              if (running == null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '-${level.energyCost}',
                        style: typo.bodyMedium.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 5),
                      const UIBatteryIcon(size: 18),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (level.bestStars > 0) ...[
            const SizedBox(height: 8),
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
              style: typo.caption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.65)),
            ),
          ],
          const SizedBox(height: 14),
          QhGoldButton(label: cta, busy: busy, onTap: onStart),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: (arrowX - 10).clamp(16, width - 36)),
          child: CustomPaint(size: const Size(20, arrowHeight), painter: _ArrowPainter()),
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
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height + 1)
      ..close();
    canvas.drawPath(path, Paint()..color = QhColors.panel);
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height),
      Paint()
        ..color = QhColors.panelBorder
        ..style = PaintingStyle.stroke,
    );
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
