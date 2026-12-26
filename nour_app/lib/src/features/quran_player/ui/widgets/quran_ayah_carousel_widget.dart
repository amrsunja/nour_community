import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../state_management/quran_player_provider.dart';
import 'quran_edge_fade_widget.dart';

/// Width of one ayah slot in the carousel.
const double _kSlot = 48;
const double _kCurrentSize = 44;
const double _kOtherSize = 34;

/// How far the outer bubbles drop, to give the row a gentle arc.
const double _kArcDepth = 10;

const _kFollowDuration = Duration(milliseconds: 420);

/// Horizontal row of round ayah numbers above the transport controls. The
/// ayah being recited sits in the middle, bigger and gold; the row glides to
/// it on every ayah change. Swipe or tap a number to jump to that ayah.
class QuranAyahCarouselWidget extends ConsumerStatefulWidget {
  const QuranAyahCarouselWidget({super.key});

  @override
  ConsumerState<QuranAyahCarouselWidget> createState() => _QuranAyahCarouselWidgetState();
}

class _QuranAyahCarouselWidgetState extends ConsumerState<QuranAyahCarouselWidget> {
  PageController? _controller;
  double? _viewportWidth;

  /// The user is dragging the row: don't follow the audio meanwhile.
  bool _userScrolling = false;

  int _firstAyah(bool hasBasmala) => hasBasmala ? 0 : 1;

  int _indexOf(int ayah, bool hasBasmala) => ayah - _firstAyah(hasBasmala);

  /// (Re)creates the controller when the available width changes, so one
  /// page stays exactly one slot wide.
  PageController _controllerFor(double width, int initialPage) {
    if (_controller == null || _viewportWidth != width) {
      final old = _controller;
      final page = old != null && old.hasClients && old.position.haveDimensions ? old.page!.round() : initialPage;
      _controller = PageController(initialPage: page, viewportFraction: (_kSlot / width).clamp(0.05, 1.0));
      _viewportWidth = width;
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    return _controller!;
  }

  void _follow(int index, {required bool jump}) {
    final c = _controller;
    if (c == null || !c.hasClients || _userScrolling) return;
    if (jump) {
      c.jumpToPage(index);
    } else {
      c.animateToPage(index, duration: _kFollowDuration, curve: Curves.easeOutCubic);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _userScrolling = true;
    } else if (n is ScrollEndNotification && _userScrolling) {
      _userScrolling = false;
      final c = _controller;
      if (c == null || !c.hasClients || !c.position.haveDimensions) return false;
      final s = ref.read(quranPlayerProvider);
      final ayah = c.page!.round() + _firstAyah(s.hasBasmala);
      if (ayah != s.ayahNumber) {
        ref.read(quranPlayerProvider.notifier).seekToAyah(ayah);
      }
    }
    return false;
  }

  void _onTapAyah(int index, int ayah) {
    if (ayah == ref.read(quranPlayerProvider).ayahNumber) return;
    _controller?.animateToPage(index, duration: _kFollowDuration, curve: Curves.easeOutCubic);
    ref.read(quranPlayerProvider.notifier).seekToAyah(ayah);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ayahNumber = ref.watch(quranPlayerProvider.select((s) => s.ayahNumber));
    final versesCount = ref.watch(quranPlayerProvider.select((s) => s.versesCount));
    final hasBasmala = ref.watch(quranPlayerProvider.select((s) => s.hasBasmala));
    final count = versesCount + (hasBasmala ? 1 : 0);
    final currentIndex = _indexOf(ayahNumber, hasBasmala).clamp(0, count - 1);

    ref.listen(quranPlayerProvider.select((s) => (s.surahNumber, s.ayahNumber, s.hasBasmala)), (prev, next) {
      final (surah, ayah, basmala) = next;
      final index = _indexOf(ayah, basmala);
      if (prev == null || prev.$1 != surah) {
        // New surah: the item count changes, wait for the rebuilt list.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _follow(index, jump: true);
        });
      } else if (prev.$2 != ayah) {
        _follow(index, jump: false);
      }
    });

    return SizedBox(
      height: _kCurrentSize + _kArcDepth + 2,
      child: LayoutBuilder(
        builder: (context, c) {
          final controller = _controllerFor(c.maxWidth, currentIndex);
          return QuranEdgeFadeWidget(
            axis: Axis.horizontal,
            fadeExtent: math.min(72, c.maxWidth / 4),
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: PageView.builder(
                controller: controller,
                itemCount: count,
                physics: const BouncingScrollPhysics(),
                itemBuilder: (context, index) {
                  final ayah = index + _firstAyah(hasBasmala);
                  return _AyahBubble(
                    controller: controller,
                    index: index,
                    fallbackPage: currentIndex.toDouble(),
                    ayah: ayah,
                    versesCount: versesCount,
                    onTap: () => _onTapAyah(index, ayah),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AyahBubble extends StatelessWidget {
  const _AyahBubble({
    required this.controller,
    required this.index,
    required this.fallbackPage,
    required this.ayah,
    required this.versesCount,
    required this.onTap,
  });

  final PageController controller;
  final int index;
  final double fallbackPage;

  /// 0 = basmala.
  final int ayah;
  final int versesCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final l10n = AppLocale.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? controller.page ?? fallbackPage
            : fallbackPage;
        final distance = (index - page).abs();
        // 0 = centred (current), 1 = one slot away or more.
        final t = distance.clamp(0.0, 1.0);
        final size = lerpDouble(_kCurrentSize, _kOtherSize, t)!;
        final drop = math.min(_kArcDepth, distance * distance * 1.1);
        final bg = Color.lerp(UIColorsToken.yellow, UIColorsToken.black.withValues(alpha: 0.35), t)!;
        final fg = Color.lerp(UIColorsToken.bgPrimary, UIColorsToken.white, t)!;

        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: drop + (_kCurrentSize - size) / 2),
            child: Semantics(
              button: true,
              selected: distance < 0.5,
              label: ayah == 0 ? l10n.quran_player_basmala : l10n.quran_player_ayah_of(ayah, versesCount),
              child: UITap(
                onTap: onTap,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bg,
                    boxShadow: t < 0.5 ? UIShadowToken.kMd : null,
                  ),
                  padding: const EdgeInsets.all(5),
                  child: Center(
                    child: ayah == 0
                        ? Icon(Icons.auto_awesome_rounded, size: lerpDouble(18, 14, t), color: fg)
                        : FittedBox(
                            child: Text(
                              '$ayah',
                              style: typo.inter.bodyMedium.copyWith(
                                color: fg,
                                fontSize: lerpDouble(16, 12, t),
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
