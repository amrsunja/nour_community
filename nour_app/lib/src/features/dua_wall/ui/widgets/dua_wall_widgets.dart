import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/design_system/src/tokens/typography/styles/inter_style.dart';
import 'package:nour/src/core/locale/l10n.dart';

/// Figma "Dua wall" section (node 2516:46474) colour variables that have no
/// design-system token yet. Values are the Figma variables verbatim.
abstract final class DuaWallColors {
  /// `--yellow---low` rgba(232,197,112,0.1)
  static const yellowLow = Color(0x1AE8C570);

  /// `--yellow---blur` rgba(197,159,84,0.3)
  static const yellowBlur = Color(0x4DC59F54);

  /// `--red---low` rgba(193,78,81,0.2)
  static const redLow = Color(0x33C14E51);

  /// `--background---low` rgba(255,255,255,0.03)
  static const bgLow = Color(0x08FFFFFF);

  /// `--white---low` rgba(255,255,255,0.4)
  static const whiteLow = Color(0x66FFFFFF);

  /// Wall glow (Ellipse 54) #2A3125 @ 70%.
  static const wallGlow = Color(0xB32A3125);

  /// "Dua shared" header colours.
  static const sharedTop = Color(0xff404F3B);
  static const sharedRay = Color(0xff4B5947);
  static const sharedBand = Color(0xff364132);

  /// Button drop shadow `0 0 16 rgba(0,0,0,0.25)`.
  static const buttonShadow = BoxShadow(color: Color(0x40000000), blurRadius: 16);
}

/// Text styles of the section, on top of the design-system Saans scale
/// (Figma line heights: "normal" = null, 1.25 where specified).
extension DuaWallTypo on BuildContext {
  InterStyleSet get duaTypo => InterStyleSet(UITheme.of(this).typo.inter);
}

class InterStyleSet {
  InterStyleSet(this._s);
  final InterStyle _s;

  /// Display 32/600, line height 1.25.
  TextStyle get display => _s.display.copyWith(color: UIColorsToken.white, height: 1.25);
  TextStyle get largeTitle => _s.largeTitle.copyWith(color: UIColorsToken.white);
  TextStyle get title => _s.title.copyWith(color: UIColorsToken.white);
  TextStyle get body => _s.body.copyWith(color: UIColorsToken.textParagraph, height: 1.25);
  TextStyle get bodyLarge => _s.bodyLarge.copyWith(color: UIColorsToken.white);
  TextStyle get headline => _s.headline.copyWith(color: UIColorsToken.textParagraph);
  TextStyle get caption => _s.caption.copyWith(color: UIColorsToken.textParagraph);
  TextStyle get bodySmall => _s.bodySmall.copyWith(color: UIColorsToken.textParagraph, height: 1.25);
  TextStyle get buttonLabel => _s.buttonLabel.copyWith(color: UIColorsToken.white);
}

// ─────────────────────────────────────────────────────────────────────────────
// Formatting
// ─────────────────────────────────────────────────────────────────────────────

abstract final class DuaWallFormat {
  /// "Just now", "5m ago", "2h ago", "3d ago", then "23 Dec".
  static String timeAgo(DateTime t, AppLocale l10n) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return l10n.dua_wall_time_just_now;
    if (diff.inMinutes < 60) return l10n.dua_wall_time_minutes(diff.inMinutes);
    if (diff.inHours < 24) return l10n.dua_wall_time_hours(diff.inHours);
    if (diff.inDays < 7) return l10n.dua_wall_time_days(diff.inDays);
    return shortDate(t, l10n);
  }

  /// "23 dec" (My duas).
  static String shortDate(DateTime t, AppLocale l10n) {
    try {
      return DateFormat('d MMM', l10n.localeName).format(t).replaceAll('.', '').toLowerCase();
    } catch (_) {
      return DateFormat('d MMM').format(t).toLowerCase();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header: back chevron · title · optional trailing action (Figma "Frame 6")
// ─────────────────────────────────────────────────────────────────────────────

class DuaWallHeader extends StatelessWidget {
  const DuaWallHeader({super.key, required this.title, this.onBack, this.trailing = const []});

  final String title;
  final VoidCallback? onBack;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 72),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.duaTypo.title,
            ),
          ),
          Row(
            children: [
              if (onBack != null)
                DuaWallIconButton(
                  icon: Directionality.of(context) == TextDirection.rtl
                      ? Transform.flip(flipX: true, child: _chevron())
                      : _chevron(),
                  onTap: onBack!,
                  semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
                ),
              const Spacer(),
              ...trailing,
            ],
          ),
        ],
      ),
    );
  }

  Widget _chevron() => UIIconsToken.toIcon(UIIconsToken.icons.chevronLeft, color: UIColorsToken.yellow, size: 24);
}

/// 24 px icon with a 44 px hit area (Apple HIG) that doesn't change layout.
class DuaWallIconButton extends StatelessWidget {
  const DuaWallIconButton({super.key, required this.icon, required this.onTap, this.semanticLabel});

  final Widget icon;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 24,
          height: 24,
          child: OverflowBox(
            maxWidth: 44,
            maxHeight: 44,
            child: SizedBox(width: 44, height: 44, child: Center(child: icon)),
          ),
        ),
      ),
    );
  }
}

/// lucide/plus in Figma yellow (#C59F54).
Widget duaWallPlusIcon({double size = 24}) =>
    UIIconsToken.toIcon(UIIconsToken.icons.plus, color: UIColorsToken.yellow, size: size);

// ─────────────────────────────────────────────────────────────────────────────
// Backgrounds
// ─────────────────────────────────────────────────────────────────────────────

/// Blurred oval (Figma layer blur). [sigma] = Figma blur value.
class DuaWallGlow extends StatelessWidget {
  const DuaWallGlow({super.key, required this.width, required this.height, required this.color, required this.sigma});

  final double width;
  final double height;
  final Color color;
  final double sigma;

  @override
  Widget build(BuildContext context) {
    final pad = sigma * 3;
    return IgnorePointer(
      child: SizedBox(
        width: width + pad * 2,
        height: height + pad * 2,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal),
          child: Center(
            child: Container(
              width: width,
              height: height,
              decoration: ShapeDecoration(color: color, shape: const OvalBorder()),
            ),
          ),
        ),
      ),
    );
  }
}

/// The wall backdrop: #101010, a tall green glow (Ellipse 54) and gold dust
/// (Ellipses 55–78). Positions are the Figma ones on the 393×852 frame,
/// scaled to the screen. Also used, at card size, behind the dashboard's dua
/// cards ([color] = the dashboard block colour).
class DuaWallBackground extends StatelessWidget {
  const DuaWallBackground({super.key, required this.child, this.color = UIColorsToken.bgPrimary});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color,
      child: LayoutBuilder(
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
              const Positioned.fill(child: IgnorePointer(child: _TwinklingGoldDust())),
              Positioned.fill(child: child),
            ],
          );
        },
      ),
    );
  }
}

/// Gold dust that blinks softly. Each star fades between ~25% and its Figma
/// opacity on its own rhythm, so the sky never pulses as one block.
/// Reduce Motion → static stars at their Figma opacity.
class _TwinklingGoldDust extends StatefulWidget {
  const _TwinklingGoldDust();

  @override
  State<_TwinklingGoldDust> createState() => _TwinklingGoldDustState();
}

class _TwinklingGoldDustState extends State<_TwinklingGoldDust> with SingleTickerProviderStateMixin {
  // 60 s loop: every blink period below divides it, so the loop is seamless.
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    // Own layer: only the stars repaint each frame, not the page.
    return RepaintBoundary(child: CustomPaint(painter: _GoldDustPainter(reduceMotion ? null : _clock)));
  }
}

class _GoldDustPainter extends CustomPainter {
  _GoldDustPainter(this.clock) : super(repaint: clock);

  /// 0→1 over 60 s; null = static (Reduce Motion).
  final Animation<double>? clock;

  /// Blink periods in seconds (all divide 60) and the dimmest opacity factor.
  static const _periods = <double>[2.0, 2.5, 3.0, 4.0, 5.0, 6.0];
  static const _minFactor = 0.25;

  // (x, y, opacity) on the 393×852 frame (top-left of each 2×2 ellipse).
  static const _dots = <(double, double, double)>[
    (52, 850, .5),
    (14, 799, .5),
    (162, 767, .5),
    (235, 769, .5),
    (300, 823, .5),
    (366, 848, .5),
    (236, 849, .5),
    (319, 752, .5),
    (260, 703, .5),
    (311, 655, .5),
    (266, 617, .5),
    (298, 419, .5),
    (109, 478, .5),
    (91, 570, .5),
    (204, 459, .5),
    (43, 392, .5),
    (40, 204, .5),
    (187, 219, .5),
    (158, 310, .5),
    (247, 351, .5),
    (347, 351, .5),
    (39, 644, .5),
    (164, 712, .5),
    (88.5, 744.5, 1),
    (111, 825, .5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 393, sy = size.height / 852;
    final paint = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.25);
    final t = clock == null ? null : clock!.value * 60; // seconds into the loop
    for (var i = 0; i < _dots.length; i++) {
      final (x, y, o) = _dots[i];
      var alpha = o;
      if (t != null) {
        // Deterministic per-star rhythm and phase (golden-ratio spread).
        final period = _periods[(i * 7) % _periods.length];
        final phase = (i * 0.618033988749) % 1.0;
        final wave = 0.5 + 0.5 * math.sin(2 * math.pi * (t / period + phase)); // 0..1
        alpha = o * (_minFactor + (1 - _minFactor) * wave);
      }
      paint.color = UIColorsToken.yellow.withValues(alpha: alpha);
      canvas.drawCircle(Offset((x + 1) * sx, (y + 1) * sy), 1, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GoldDustPainter oldDelegate) => oldDelegate.clock != clock;
}

/// "Dua shared" backdrop: green top with light rays fanning out of the hands,
/// fading to #101010 (Figma 2516:46475).
class DuaWallSharedBackground extends StatelessWidget {
  const DuaWallSharedBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final dx = c.maxWidth / 2 - 196.5; // keep the Figma layout centred
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            const Positioned.fill(child: ColoredBox(color: DuaWallColors.sharedTop)),
            Positioned.fill(child: CustomPaint(painter: _RaysPainter(dx))),
            // Frame 139: blurred band behind the hands.
            Positioned(
              left: -87 + dx - 33.45 * 3,
              top: 227 - 33.45 * 3,
              child: IgnorePointer(
                child: SizedBox(
                  width: 621 + 33.45 * 6,
                  height: 121 + 33.45 * 6,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 33.45, sigmaY: 33.45, tileMode: TileMode.decal),
                    child: Center(child: Container(width: 621, height: 121, color: DuaWallColors.sharedBand)),
                  ),
                ),
              ),
            ),
            // Frame 137: transparent → #101010 over 145 px (12.09% of 1198),
            // starting at y = 91.
            Positioned(
              left: 0,
              right: 0,
              top: 91,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [Color(0x00101010), UIColorsToken.bgPrimary, UIColorsToken.bgPrimary],
                    stops: [0, (145 / (c.maxHeight - 91)).clamp(0.0, 1.0), 1],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RaysPainter extends CustomPainter {
  const _RaysPainter(this.dx);

  final double dx;

  // Ray centre (x, y), rotation (deg, clockwise), opacity — Figma Vectors 1–7.
  static const _rays = <(double, double, double, double)>[
    (196, 217.75, 0, .5),
    (261.55, 180.79, 17.69, .5),
    (132.58, 164.79, -17.69, .5),
    (335.24, 165.49, 35.38, .5),
    (58.9, 149.49, -35.38, .5),
    (381.57, 227.13, 60.73, 1),
    (12.57, 211.13, -60.73, 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Trapezoid 68 wide at the top, 16 wide at the bottom, 435.5 tall.
    final path = Path()
      ..moveTo(-34, -217.75)
      ..lineTo(34, -217.75)
      ..lineTo(3, 217.75)
      ..lineTo(-13, 217.75)
      ..close();
    for (final (x, y, deg, o) in _rays) {
      canvas.save();
      canvas.translate(x + dx, y);
      canvas.rotate(deg * 3.141592653589793 / 180);
      canvas.drawPath(path, Paint()..color = DuaWallColors.sharedRay.withValues(alpha: o));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter old) => old.dx != dx;
}

// ─────────────────────────────────────────────────────────────────────────────
// Buttons
// ─────────────────────────────────────────────────────────────────────────────

enum DuaWallButtonTone { yellow, neutral, red }

/// Tonal button of the section: radius 12, padding 32×16, soft drop shadow.
/// yellow = "Go back to home" / "Share a dua", neutral = "Edit", red = "Delete".
class DuaWallTonalButton extends StatelessWidget {
  const DuaWallTonalButton({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.onTap,
    this.isBusy = false,
    this.horizontalPadding = 32,
  });

  final String label;
  final DuaWallButtonTone tone;
  final Widget? icon;
  final VoidCallback? onTap;
  final bool isBusy;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final (bg, border, borderWidth, fg) = switch (tone) {
      DuaWallButtonTone.yellow => (DuaWallColors.yellowLow, DuaWallColors.yellowLow, 1.0, UIColorsToken.textYellow),
      DuaWallButtonTone.neutral => (DuaWallColors.bgLow, UIColorsToken.stroke, 0.5, UIColorsToken.white),
      DuaWallButtonTone.red => (DuaWallColors.redLow, DuaWallColors.redLow, 1.0, UIColorsToken.red),
    };
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: UITap(
        onTap: isBusy ? null : onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: borderWidth),
            boxShadow: const [DuaWallColors.buttonShadow],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isBusy)
                SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
              else ...[
                if (icon != null) ...[icon!, const SizedBox(width: 10)],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.duaTypo.buttonLabel.copyWith(color: fg),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Gold gradient "Post" button (Figma Button instance 2516:46997).
class DuaWallPrimaryButton extends StatelessWidget {
  const DuaWallPrimaryButton({super.key, required this.label, this.onTap, this.isBusy = false});

  final String label;
  final VoidCallback? onTap;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !isBusy;
    return Semantics(
      button: true,
      enabled: enabled,
      child: UITap(
        onTap: enabled ? onTap : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: onTap == null ? 0.5 : 1,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              gradient: UIColorsToken.bgPriYellow,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8)],
            ),
            alignment: Alignment.center,
            child: isBusy
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(strokeWidth: 2, color: UIColorsToken.black),
                  )
                : Text(label, style: context.duaTypo.buttonLabel.copyWith(color: UIColorsToken.black)),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Author row
// ─────────────────────────────────────────────────────────────────────────────

/// Avatar · name · dot · time. Anonymous duas show an eye-off badge and the
/// "Anonymous" label (the server never sends their author).
class DuaWallAuthorRow extends StatelessWidget {
  const DuaWallAuthorRow({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.isAnonymous,
    required this.time,
    this.large = false,
  });

  final String? name;
  final String? avatarUrl;
  final bool isAnonymous;
  final String time;

  /// Feed (24 px avatar, 14 px name @60%) vs card (18 px avatar, 12 px white).
  final bool large;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    final typo = context.duaTypo;
    final size = large ? 24.0 : 18.0;
    final label = isAnonymous
        ? l10n.dua_wall_anonymous
        : (name?.trim().isNotEmpty == true ? name!.trim() : l10n.dua_wall_anonymous);
    final nameStyle = large ? typo.headline : typo.caption.copyWith(color: UIColorsToken.white);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isAnonymous)
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(color: UIColorsToken.bgTertiaryGreen, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: UIIconsToken.toIcon(
              Assets.icons.duaWallEyeOff,
              color: UIColorsToken.textParagraph,
              size: size * .58,
            ),
          )
        else
          UIAvatar(
            url: avatarUrl,
            initial: label.isEmpty ? '?' : label.characters.first.toUpperCase(),
            color: UIColorsToken.bgTertiaryGreen,
            size: size,
          ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: nameStyle),
        ),
        SizedBox(width: large ? 8 : 4),
        Container(
          width: 2,
          height: 2,
          decoration: BoxDecoration(color: UIColorsToken.textParagraph, shape: BoxShape.circle),
        ),
        SizedBox(width: large ? 8 : 4),
        Text(time, maxLines: 1, style: typo.bodySmall),
      ],
    );
  }
}

/// lucide/users 12 + "124 said Ameen".
class DuaWallAmeenCount extends StatelessWidget {
  const DuaWallAmeenCount({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        UIIconsToken.toIcon(Assets.icons.duaWallUsers, color: UIColorsToken.textParagraph, size: 12),
        const SizedBox(width: 4),
        Text(AppLocale.of(context).dua_wall_ameen_count(count), style: context.duaTypo.caption),
      ],
    );
  }
}

/// "In review" badge.
class DuaWallInReviewBadge extends StatelessWidget {
  const DuaWallInReviewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: DuaWallColors.yellowBlur,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: UIColorsToken.yellow, width: 0.5),
      ),
      child: Text(
        AppLocale.of(context).dua_wall_in_review,
        style: context.duaTypo.caption.copyWith(color: UIColorsToken.textYellow),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Green dua card (Figma "Component 2..5")
// ─────────────────────────────────────────────────────────────────────────────

class DuaWallCard extends StatelessWidget {
  const DuaWallCard({
    super.key,
    required this.author,
    required this.trailing,
    required this.body,
    this.onEdit,
    this.onDelete,
    this.isDeleting = false,
  });

  final Widget author;
  final Widget? trailing;
  final String body;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool isDeleting;

  // CSS linear-gradient(~104deg, #404F3B 0%, #272E22 99%).
  static const _gradient = LinearGradient(
    begin: Alignment(-0.97, -0.25),
    end: Alignment(0.97, 0.25),
    colors: [Color(0xff404F3B), Color(0xff272E22)],
    stops: [0, 0.99],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: _gradient),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final rtl = Directionality.of(context) == TextDirection.rtl;
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // Thuluth calligraphy watermarks, 5%.
                for (final (cx, top) in const [(-107.5, -479.45), (203.5, -321.45), (223.5, -171.45)])
                  Positioned(
                    left: w / 2 + (rtl ? -cx : cx) - 500,
                    top: top,
                    width: 1000,
                    height: 1000,
                    child: IgnorePointer(
                      child: Opacity(opacity: 0.05, child: Assets.images.duaWallThuluth.image(fit: BoxFit.cover)),
                    ),
                  ),
                // Ellipse 12: gold glow in the top-end corner.
                PositionedDirectional(
                  end: (w - 322 - 46) - 35.47 * 3,
                  top: -32 - 35.47 * 3,
                  child: const DuaWallGlow(width: 46, height: 47.769, color: UIColorsToken.yellow, sigma: 35.47),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Align(alignment: AlignmentDirectional.centerStart, child: author),
                          ),
                          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(body, style: context.duaTypo.largeTitle),
                      if (onEdit != null || onDelete != null) ...[
                        const SizedBox(height: 40),
                        Row(
                          children: [
                            Expanded(
                              child: DuaWallTonalButton(
                                label: l10n.dua_wall_edit,
                                tone: DuaWallButtonTone.neutral,
                                horizontalPadding: 12,
                                icon: UIIconsToken.toIcon(
                                  Assets.icons.duaWallPencil,
                                  color: UIColorsToken.white,
                                  size: 16,
                                ),
                                onTap: onEdit,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DuaWallTonalButton(
                                label: l10n.dua_wall_delete,
                                tone: DuaWallButtonTone.red,
                                horizontalPadding: 12,
                                isBusy: isDeleting,
                                icon: UIIconsToken.toIcon(Assets.icons.duaWallX, color: UIColorsToken.red, size: 16),
                                onTap: onDelete,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// States
// ─────────────────────────────────────────────────────────────────────────────

/// 88 px round badge ("Button pulse") used by Ameen and the offline state.
class DuaWallRoundBadge extends StatelessWidget {
  const DuaWallRoundBadge({
    super.key,
    required this.child,
    this.color = DuaWallColors.yellowLow,
    this.border = DuaWallColors.yellowLow,
  });

  final Widget child;
  final Color color;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 0.759),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// "You're offline" (Figma 2516:46797).
class DuaWallOfflineView extends StatelessWidget {
  const DuaWallOfflineView({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onRetry,
          child: DuaWallRoundBadge(
            color: DuaWallColors.bgLow,
            border: DuaWallColors.whiteLow,
            child: UIIconsToken.toIcon(Assets.icons.duaWallCloudOff, color: UIColorsToken.textParagraph, size: 30.345),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.dua_wall_offline_title, textAlign: TextAlign.center, style: context.duaTypo.title),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 210),
          child: Text(l10n.dua_wall_offline_subtitle, textAlign: TextAlign.center, style: context.duaTypo.bodySmall),
        ),
      ],
    );
  }
}

/// "The wall is quiet" (Figma 2516:46733).
class DuaWallEmptyView extends StatelessWidget {
  const DuaWallEmptyView({super.key, required this.onShare});

  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 202.825,
          height: 106.75,
          child: Assets.images.duaWallMoon.image(fit: BoxFit.cover, filterQuality: FilterQuality.high),
        ),
        const SizedBox(height: 24),
        Text(l10n.dua_wall_empty_title, textAlign: TextAlign.center, style: context.duaTypo.title),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 231),
          child: Text(l10n.dua_wall_empty_subtitle, textAlign: TextAlign.center, style: context.duaTypo.bodySmall),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 217),
          child: DuaWallTonalButton(
            label: l10n.dua_wall_share_cta,
            tone: DuaWallButtonTone.yellow,
            icon: duaWallPlusIcon(),
            onTap: onShare,
          ),
        ),
      ],
    );
  }
}

/// Generic error with retry (no Figma frame: same layout as the offline state).
class DuaWallErrorView extends StatelessWidget {
  const DuaWallErrorView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.error_api_dua_wall_load_failed, textAlign: TextAlign.center, style: context.duaTypo.title),
        const SizedBox(height: 16),
        DuaWallTonalButton(label: l10n.common_retry, tone: DuaWallButtonTone.yellow, onTap: onRetry),
      ],
    );
  }
}
