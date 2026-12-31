import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/family_member_model.dart';
import 'family_decor.dart';
import 'family_seats_row.dart';

/// One member's progress (05 §7): avatar, name, streak flame, today's ajr,
/// today's activity chips. Whitelisted data only (R5.1).
class FamilyMemberCard extends ConsumerWidget {
  const FamilyMemberCard({super.key, required this.member, this.onMore});

  final FamilyMemberModel member;

  /// Owner only, for members: remove.
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final name = member.isMe ? l10n.family_you : (member.name ?? l10n.family_member_fallback);

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 14, 4, 14),
      decoration: familyCardDecoration(highlight: member.isMe),
      child: Row(
        children: [
          FamilyAvatar(
            seed: member.userId,
            name: member.name,
            avatarUrl: member.avatarUrl,
            size: 50,
            badge: member.isOwner ? Assets.images.premiumCrown.image(width: 20, filterQuality: FilterQuality.medium) : null,
          ),
          const UISpace.horz(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typo.inter.title.copyWith(color: UIColorsToken.white),
                      ),
                    ),
                    if (member.isOwner) ...[
                      const UISpace.horz(6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: UIColorsToken.yellow.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                        child: Text(l10n.family_role_owner, style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textYellow)),
                      ),
                    ],
                  ],
                ),
                const UISpace.vert(8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Chip(icon: Icons.local_fire_department_rounded, label: l10n.family_streak_days(member.currentStreak), on: member.currentStreak > 0),
                    _Chip(icon: Icons.blur_circular, label: l10n.family_chip_dhikr, on: member.today.dhikrDone),
                    _Chip(icon: Icons.menu_book_rounded, label: l10n.family_chip_quick_action, on: member.today.quickActionDone),
                  ],
                ),
              ],
            ),
          ),
          const UISpace.horz(8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Assets.images.illustration5.image(width: 16, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                  const UISpace.horz(4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: member.ajrToday.toDouble()),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Text(
                      '+${v.round()}',
                      style: typo.inter.titleMedium.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              Text(l10n.family_ajr_today, style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph)),
            ],
          ),
          if (onMore != null)
            UITap(
              onTap: onMore,
              child: SizedBox(width: 40, height: 44, child: Icon(Icons.more_vert, color: UIColorsToken.textParagraph, size: 20)),
            )
          else
            const UISpace.horz(10),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.on});
  final IconData icon;
  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final color = on ? UIColorsToken.textYellow : UIColorsToken.white.withValues(alpha: 0.35);
    return Semantics(
      label: label,
      checked: on,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: on ? UIColorsToken.yellow.withValues(alpha: 0.14) : UIColorsToken.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? UIColorsToken.textYellow.withValues(alpha: 0.35) : Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const UISpace.horz(3),
            Text(label, style: typo.inter.smallCaption.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
