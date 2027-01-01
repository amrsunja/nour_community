import 'package:flutter/material.dart';
import 'package:nour/gen/fonts.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Scaffold with a dark surface, a top green gradient, and subtle
/// sun-ray lines fanning out from an origin above the screen.
///
/// Use it as a drop-in replacement for [Scaffold] on screens that need
/// the branded "sunrise" backdrop (onboarding, splash, intro pages).
class UIGradientLinedScaffold extends StatelessWidget {
  const UIGradientLinedScaffold({
    super.key,
    this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.resizeToAvoidBottomInset,
    this.safeArea = true,
    this.gradientHeightFactor = 0.55,
    this.rayCount = 9,
    this.rayOpacity = 0.07,
    this.centerRayWidth = 64,
    this.edgeRayWidth = 34,
    this.bgArabicText,
  });

  final Widget? body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final bool? resizeToAvoidBottomInset;

  /// Wraps [body] in a [SafeArea] when true.
  final bool safeArea;

  /// Portion of the screen height the green gradient covers (0..1).
  final double gradientHeightFactor;

  /// Number of sun rays painted.
  final int rayCount;

  /// Peak opacity at the origin of each ray (fades to 0).
  final double rayOpacity;

  /// Stroke width of the centermost ray.
  final double centerRayWidth;

  /// Stroke width of the outermost rays. Widths interpolate linearly
  /// from edge → center across [rayCount].
  final double edgeRayWidth;

  final String? bgArabicText;

  @override
  Widget build(BuildContext context) {
    Widget? content = body;
    if (safeArea && content != null) {
      content = SafeArea(child: content);
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: appBar,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: floatingActionButtonLocation,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: Stack(
        children: [
            Positioned.fill(
              child: IgnorePointer(
                child: Builder(
                  builder: (context) {
                    if (bgArabicText != null) {
                      return Column(
                        children: [
                          UICard(
                            width: .infinity,
                            height: 250,
                            disableBorder: true,
                            colors: [
                              Color(0xff45513F),
                              Color(0xff2B3326),
                              Colors.transparent
                            ],
                            child: _BgArabicFillText(text: bgArabicText!),
                          ),
                        ],
                      );
                    }

                    return CustomPaint(
                      painter: UIGradientRaysPainter(
                        gradientHeightFactor: gradientHeightFactor,
                        rayCount: rayCount,
                        rayOpacity: rayOpacity,
                        centerRayWidth: centerRayWidth,
                        edgeRayWidth: edgeRayWidth,
                      ),
                    );
                  }
                ),
              ),
            ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: .topLeft,
                  end: .bottomCenter,
                  colors: [
                    UIColorsToken.black.withValues(alpha: 0.15),
                    UIColorsToken.black,
                    UIColorsToken.black,
                    UIColorsToken.black,
                  ]
                )
              ),
              child: content
            )
          ),
        ],
      ),
    );
  }
}

/// Decorative Arabic text behind the top bar.
///
/// Short text is scaled to fill the width on a single line. Text that would
/// get smaller than [minFontFactor] × box height that way wraps instead, at
/// the smallest size whose lines cover the whole box height, and whatever
/// runs past the bottom is clipped.
class _BgArabicFillText extends StatelessWidget {
  const _BgArabicFillText({required this.text});

  final String text;

  /// Smallest font size allowed, as a fraction of the box height.
  static const double minFontFactor = 0.3;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
          return const SizedBox.shrink();
        }

        final textDirection = TextDirection.rtl;
        final textScaler = MediaQuery.textScalerOf(context);
        TextStyle styleFor(double size) => TextStyle(
              fontFamily: FontFamily.aThuluth,
              fontSize: size,
              color: UIColorsToken.yellow.withValues(alpha: 0.07),
            );

        Size measure(double size, {double maxWidth = double.infinity}) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: styleFor(size)),
            textDirection: textDirection,
            textAlign: TextAlign.center,
            textScaler: textScaler,
          )..layout(maxWidth: maxWidth);
          final measured = painter.size;
          painter.dispose();
          return measured;
        }

        // Size that makes the text exactly one line as wide as the box.
        const probe = 100.0;
        final singleLineWidth = measure(probe).width;
        final fitWidthSize = singleLineWidth <= 0 ? probe : probe * width / singleLineWidth;
        final minSize = height * minFontFactor;

        // Short text: keep the one-line, fill-the-width look.
        if (fitWidthSize >= minSize) {
          return FittedBox(
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            child: Text(text, textDirection: textDirection, style: styleFor(probe)),
          );
        }

        // Long text: wrap, and grow the size until the lines fill the height.
        var low = minSize;
        var high = height;
        if (measure(low, maxWidth: width).height < height) {
          for (var i = 0; i < 12; i++) {
            final mid = (low + high) / 2;
            if (measure(mid, maxWidth: width).height >= height) {
              high = mid;
            } else {
              low = mid;
            }
          }
          low = high;
        }

        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minWidth: width,
            maxWidth: width,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Text(
              text,
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: styleFor(low),
            ),
          ),
        );
      },
    );
  }
}
