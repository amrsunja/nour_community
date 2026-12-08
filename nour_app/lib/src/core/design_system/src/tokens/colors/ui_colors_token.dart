import 'package:flutter/widgets.dart';

class UIColorsToken {
  final Color bgColor;
  final Color iconColor;

  const UIColorsToken({
      required this.bgColor,
      required this.iconColor,
    });

  factory UIColorsToken.light() => UIColorsToken(
    bgColor: Color(0xffffffff),
    iconColor: Color(0xff000000),
  );

  factory UIColorsToken.dark() => UIColorsToken(
    bgColor: bgPrimary,
    iconColor: Color(0xffffffff),
  );

  static const Color shadow = Color(0xff0A0D12);
  static final Color overlay = Color(0x00000000).withValues(alpha: 0.5);

  static const bgPriYellow = LinearGradient(
    colors: [
      Color(0xffC59F54),
      Color(0xffDCB770)
    ]
  );

  static final bgSecondYellow = LinearGradient(
    colors: [
      Color(0xffC59F54).withValues(alpha: 0.2),
      Color(0xffDCB770).withValues(alpha: 0.2),
    ]
  );

  static const bgPriGreen = LinearGradient(
    colors: [
      Color(0xff404F3B),
      Color(0xff272E22)
    ]
  );

  /// Premium upsell surfaces (dashboard banner): warm dark bronze that lets
  /// the gold star and glow stand out.
  static const bgPremiumBanner = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xff2C271C),
      Color(0xff221E15)
    ]
  );

  static final Color bgDeemphasize = white.withValues(alpha: .3);
  static const Color bgTertiaryGreen = Color(0xff353F32);
  static const Color bgSurface = Color(0xff1A1A1A);
  static const Color bgSecondaryGreen = Color(0xff2C3427);
  static const Color bgPrimary = Color(0xff101010);

  static const Color white = Color(0xffffffff);
  static const Color black = Color(0xff000000);
  static const Color black80 = Color (0xff1A1A1A);
  static final Color textParagraph = white.withValues(alpha: 0.6);
  static const Color textYellow = Color(0xffE8C570);
  static const Color textYellowDarker = Color(0xff817045);
  static final Color stroke = white.withValues(alpha: 0.3);
  static const Color yellow = Color(0xffC59F54);
  static const Color red = Color(0xffFF5454);
  static const Color green = Color(0xff135911);
  static const Color greenAccent = Color(0xff09CCA3);
  static const Color pastelGreen = Color(0xff00A280);
}
