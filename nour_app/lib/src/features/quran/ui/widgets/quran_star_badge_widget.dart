import 'package:flutter/material.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Gold star holding a surah number (surah list, Quran mini-player).
class QuranStarBadgeWidget extends StatelessWidget {
  const QuranStarBadgeWidget({super.key, required this.number, this.size = 52});

  final int number;
  final double size;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          UIGlowingBlock(
            shadow: UIShadowToken.illustration,
            child: Image.asset(
              Assets.images.star.path,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              number.toString().padLeft(2, '0'),
              style: typo.inter.bodySmall.copyWith(
                color: UIColorsToken.textYellow,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
