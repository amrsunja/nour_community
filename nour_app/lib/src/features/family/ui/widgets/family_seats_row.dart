import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/family_member_model.dart';

/// Deterministic avatar background per user (Figma: blue / green tiles).
Color familyAvatarColor(String seed) {
  const palette = [
    Color(0xff1E88E5),
    Color(0xff00A280),
    Color(0xffC59F54),
    Color(0xff8E44AD),
    Color(0xffE5734A),
  ];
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
  const FamilyAvatar({super.key, required this.seed, this.name, this.avatarUrl, this.size = 64, this.badge});

  final String seed;
  final String? name;
  final String? avatarUrl;
  final double size;
  final Widget? badge;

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
            child: ClipRRect(
              borderRadius: radius,
              child: ColoredBox(
                color: familyAvatarColor(seed),
                child: avatarUrl == null || avatarUrl!.isEmpty
                    ? fallback
                    : CachedNetworkImage(
                        imageUrl: avatarUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => fallback,
                        placeholder: (_, _) => fallback,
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
    return SizedBox(
      width: 76,
      child: Column(
        children: [
          child,
          const UISpace.vert(8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: typo.inter.caption.copyWith(color: labelColor ?? UIColorsToken.white),
          ),
        ],
      ),
    );
  }
}

class _EmptySeat extends StatelessWidget {
  const _EmptySeat({this.onTap});
  final VoidCallback? onTap;
  static const double size = 64;

  @override
  Widget build(BuildContext context) {
    return UITap(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedRRectPainter(color: UIColorsToken.stroke),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(Icons.add, color: onTap == null ? UIColorsToken.stroke : UIColorsToken.textYellow, size: 26),
        ),
      ),
    );
  }
}

/// 5 seats: members (owner first), pending invites, then empty "+" slots.
class FamilySeatsRow extends ConsumerWidget {
  const FamilySeatsRow({
    super.key,
    required this.members,
    this.pendingInvites = 0,
    this.seatsTotal = 5,
    this.onInvite,
    this.onMemberTap,
  })  : _previewOwnerName = null,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final seats = <Widget>[];

    if (_previewOwnerLabel != null) {
      seats.add(_Seat(
        label: _previewOwnerLabel,
        child: FamilyAvatar(seed: _previewOwnerName ?? 'me', name: _previewOwnerName),
      ));
    }
    for (final m in members) {
      seats.add(UITap(
        onTap: onMemberTap == null ? null : () => onMemberTap!(m),
        child: _Seat(
          label: m.isMe ? l10n.family_you : (m.name ?? l10n.family_member_fallback),
          child: FamilyAvatar(seed: m.userId, name: m.name, avatarUrl: m.avatarUrl),
        ),
      ));
    }
    for (var i = 0; i < pendingInvites && seats.length < seatsTotal; i++) {
      seats.add(_Seat(
        label: l10n.family_seat_pending,
        labelColor: UIColorsToken.textYellow,
        child: const _EmptySeat(),
      ));
    }
    while (seats.length < seatsTotal) {
      seats.add(_Seat(
        label: l10n.family_seat_invite,
        labelColor: UIColorsToken.textParagraph,
        child: _EmptySeat(onTap: onInvite),
      ));
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 16,
      children: seats,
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
