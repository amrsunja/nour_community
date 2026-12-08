import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/family_member_model.dart';

/// Deterministic avatar background per user (Figma: blue / green tiles).
Color familyAvatarColor(String seed) {
  const palette = [Color(0xff1E88E5), Color(0xff00A280), Color(0xffC59F54), Color(0xff8E44AD), Color(0xffE5734A)];
  return palette[seed.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
}

String _initials(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  String first(String s) => String.fromCharCode(s.runes.first);
  if (parts.length == 1) {
    final r = parts.first.runes.take(2).map(String.fromCharCode).join();
    return r.toUpperCase();
  }
  return (first(parts[0]) + first(parts[1])).toUpperCase();
}

/// Rounded-square avatar with initials fallback.
class FamilyAvatar extends StatelessWidget {
  const FamilyAvatar({super.key, required this.seed, this.name, this.avatarUrl, this.size = 64, this.badge, this.ring});

  final String seed;
  final String? name;
  final String? avatarUrl;
  final double size;
  final Widget? badge;

  /// Optional border around the tile (gold for "me").
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final radius = BorderRadius.circular(size * 0.18);
    final fallback = Center(
      child: Text(
        _initials(name),
        style: typo.inter.largeTitle.copyWith(color: UIColorsToken.white, fontSize: size * 0.34),
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: ring == null ? null : Border.all(color: ring!, width: 2),
                boxShadow: [BoxShadow(color: familyAvatarColor(seed).withValues(alpha: 0.35), blurRadius: size * 0.25, offset: Offset(0, size * 0.06))],
              ),
              padding: ring == null ? null : const EdgeInsets.all(2),
              child: ClipRRect(
                borderRadius: ring == null ? radius : BorderRadius.circular(size * 0.18 - 3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.lerp(familyAvatarColor(seed), UIColorsToken.white, 0.18)!, familyAvatarColor(seed)],
                    ),
                  ),
                  child: avatarUrl == null || avatarUrl!.isEmpty
                      ? fallback
                      : CachedNetworkImage(imageUrl: avatarUrl!, fit: BoxFit.cover, errorWidget: (_, _, _) => fallback, placeholder: (_, _) => fallback),
                ),
              ),
            ),
          ),
          if (badge != null) PositionedDirectional(end: -4, bottom: -4, child: badge!),
        ],
      ),
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({required this.child, required this.label, this.labelColor});
  final Widget child;
  final String label;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const UISpace.vert(10),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: typo.inter.caption.copyWith(color: labelColor ?? UIColorsToken.white),
        ),
      ],
    );
  }
}

class _EmptySeat extends StatelessWidget {
  const _EmptySeat({required this.size, this.onTap, this.pulse = false});
  final double size;
  final VoidCallback? onTap;

  /// Gently breathes to invite a tap (first free seat only).
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    Widget seat = UITap(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedRRectPainter(color: enabled ? UIColorsToken.textYellow.withValues(alpha: 0.55) : UIColorsToken.stroke),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: enabled ? UIColorsToken.yellow.withValues(alpha: 0.08) : UIColorsToken.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(size * 0.18),
          ),
          child: Icon(Icons.add_rounded, color: enabled ? UIColorsToken.textYellow : UIColorsToken.stroke, size: size * 0.4),
        ),
      ),
    );
    if (pulse && enabled && !MediaQuery.of(context).disableAnimations) {
      seat = seat
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scaleXY(begin: 1, end: 1.06, duration: 1100.ms, curve: Curves.easeInOut)
          .boxShadow(
            begin: const BoxShadow(color: Colors.transparent, blurRadius: 0),
            end: BoxShadow(color: UIColorsToken.yellow.withValues(alpha: 0.35), blurRadius: 18),
            borderRadius: BorderRadius.circular(size * 0.18),
            duration: 1100.ms,
          );
    }
    return seat;
  }
}

/// 5 seats on one line: members (owner first, crowned), pending invites,
/// then empty "+" slots. Seats scale down to fit narrow screens.
class FamilySeatsRow extends ConsumerWidget {
  const FamilySeatsRow({super.key, required this.members, this.pendingInvites = 0, this.seatsTotal = 5, this.onInvite, this.onMemberTap})
    : _previewOwnerName = null,
      _previewOwnerLabel = null;

  /// Owner alone + 4 invite slots (welcome screen, before any data exists).
  const FamilySeatsRow.preview({super.key, String? ownerName, required String ownerLabel})
    : members = const [],
      pendingInvites = 0,
      seatsTotal = 5,
      onInvite = null,
      onMemberTap = null,
      _previewOwnerName = ownerName,
      _previewOwnerLabel = ownerLabel;

  final List<FamilyMemberModel> members;
  final int pendingInvites;
  final int seatsTotal;
  final VoidCallback? onInvite;
  final void Function(FamilyMemberModel member)? onMemberTap;
  final String? _previewOwnerName;
  final String? _previewOwnerLabel;

  static const double _gap = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return LayoutBuilder(
      builder: (context, box) {
        final cell = (box.maxWidth - _gap * (seatsTotal - 1)) / seatsTotal;
        final size = cell.clamp(40.0, 64.0);
        final seats = <Widget>[];

        Widget crown(Widget avatar) => Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            avatar,
            Positioned(
              top: -size * 0.32,
              child: Assets.images.premiumCrown.image(width: size * 0.42, filterQuality: FilterQuality.medium),
            ),
          ],
        );

        if (_previewOwnerLabel != null) {
          seats.add(
            _Seat(
              label: _previewOwnerLabel,
              child: crown(FamilyAvatar(seed: _previewOwnerName ?? 'me', name: _previewOwnerName, size: size, ring: UIColorsToken.textYellow)),
            ),
          );
        }
        for (final m in members) {
          final avatar = FamilyAvatar(
            seed: m.userId,
            name: m.name,
            avatarUrl: m.avatarUrl,
            size: size,
            ring: m.isMe ? UIColorsToken.textYellow : UIColorsToken.white.withValues(alpha: 0.15),
          );
          seats.add(
            UITap(
              onTap: onMemberTap == null ? null : () => onMemberTap!(m),
              child: _Seat(
                label: m.isMe ? l10n.family_you : (m.name ?? l10n.family_member_fallback),
                labelColor: m.isMe ? UIColorsToken.textYellow : null,
                child: m.isOwner ? crown(avatar) : avatar,
              ),
            ),
          );
        }
        for (var i = 0; i < pendingInvites && seats.length < seatsTotal; i++) {
          seats.add(
            _Seat(
              label: l10n.family_seat_pending,
              labelColor: UIColorsToken.textYellow,
              child: _EmptySeat(size: size),
            ),
          );
        }
        var first = true;
        while (seats.length < seatsTotal) {
          seats.add(
            _Seat(
              label: l10n.family_seat_invite,
              labelColor: UIColorsToken.textParagraph,
              child: _EmptySeat(size: size, onTap: onInvite, pulse: first),
            ),
          );
          first = false;
        }

        return Padding(
          // Room for the owner's crown above the row.
          padding: EdgeInsets.only(top: size * 0.32),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < seats.length; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                Expanded(
                  child: reduceMotion
                      ? seats[i]
                      : seats[i]
                            .animate(delay: Duration(milliseconds: 250 + 80 * i))
                            .fadeIn(duration: 350.ms)
                            .scaleXY(begin: 0.6, end: 1, duration: 600.ms, curve: Curves.easeOutBack),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.18));
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) => old.color != color;
}
