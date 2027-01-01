import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import '../../data/dua_wall_repo.dart';
import '../../data/models/dua_wall_my_dua_model.dart';
import '../state_management/dua_wall_mine_provider.dart';
import '../widgets/dua_wall_sheets.dart';
import '../widgets/dua_wall_widgets.dart';

/// "Your dua is shared" (Figma 2516:46475). Shown once after posting, with
/// the new dua and Edit / Delete.
@RoutePage()
class DuaWallSharedPage extends HookConsumerWidget {
  const DuaWallSharedPage({super.key, required this.dua});

  final DuaWallMyDuaModel dua;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final current = useState(dua);
    final deleting = useState(false);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final profile = ref.watch(profileProvider.select((s) => s.profile));
    final typo = context.duaTypo;

    useEffect(() {
      HapticFeedback.mediumImpact();
      return null;
    }, const []);

    Future<void> onEdit() async {
      final saved = await nav.toDuaWallCreate(editing: current.value);
      if (saved != null) current.value = saved;
    }

    Future<void> onDelete() async {
      if (!await DuaWallSheets.confirmDelete(context)) return;
      deleting.value = true;
      final res = await ref.read(duaWallRepoProvider).delete(current.value.id);
      if (!context.mounted) return;
      deleting.value = false;
      res.when((_) {
        if (ref.exists(duaWallMineProvider)) ref.read(duaWallMineProvider.notifier).load();
        context.router.maybePop();
      }, (failure) => ref.read(appEventProvider).send(ShowErrorEvent(failure)));
    }

    Widget hands = SizedBox(
      width: 203,
      height: 174.892,
      child: Assets.images.duaWallHands.image(fit: BoxFit.cover, filterQuality: FilterQuality.high),
    );
    if (!reduceMotion) {
      hands = hands
          .animate()
          .fadeIn(duration: 400.ms)
          .scale(begin: const Offset(.92, .92), end: const Offset(1, 1), duration: 500.ms, curve: Curves.easeOutBack);
    }

    final d = current.value;

    return Scaffold(
      backgroundColor: UIColorsToken.bgPrimary,
      body: Stack(
        children: [
          const Positioned.fill(child: DuaWallSharedBackground()),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, math.max(32, MediaQuery.paddingOf(context).bottom)),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Hands + Ellipse 22 (gold glow drawn over them, as in Figma).
                            Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.topCenter,
                              children: [
                                hands,
                                const Positioned(
                                  top: -54.3 * 3,
                                  child: DuaWallGlow(width: 132, height: 201, color: Color(0x66E8C570), sigma: 54.3),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: 292,
                              child: Column(
                                children: [
                                  Text(
                                    l10n.dua_wall_shared_title,
                                    textAlign: TextAlign.center,
                                    style: typo.display.copyWith(letterSpacing: -0.96),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(l10n.dua_wall_shared_subtitle, textAlign: TextAlign.center, style: typo.body),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 329),
                              child: DuaWallCard(
                                author: DuaWallAuthorRow(
                                  name: profile?.name,
                                  avatarUrl: profile?.avatar,
                                  isAnonymous: d.isAnonymous,
                                  time: DuaWallFormat.timeAgo(d.createdAt, l10n),
                                ),
                                trailing: d.isUnderReview ? const DuaWallInReviewBadge() : null,
                                body: d.body,
                                onEdit: onEdit,
                                onDelete: onDelete,
                                isDeleting: deleting.value,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: DuaWallTonalButton(
                      label: l10n.dua_wall_back_home,
                      tone: DuaWallButtonTone.yellow,
                      onTap: nav.backToDashboard,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
