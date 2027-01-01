import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/app_router.gr.dart';
import 'package:nour/src/core/utils/app_vibrations.dart';
import 'package:nour/src/features/dhikr/ui/state_management/dhikr_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/reward_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_notices_listener.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';
import 'package:nour/src/features/quran_player/ui/widgets/quran_mini_player_widget.dart';

@RoutePage()
class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dhikrP= ref.read(dhikrProvider.notifier);
    final l10n = ref.watch(l10nProvider);
    final quizHistoryEnabled = ref.watch(appConfigProvider.select((c) => c.quizHistoryEnabled));

    // Reward coordinator: pushes the streak / daily-dhikr reward pages off the
    // realtime daily_activity stream (once per day, claimed server-side).
    ref.watch(rewardListenerProvider);

    // Premium: refresh the server status on resume (+ 24 h store sync), and
    // show one-time notices (family pack ended, …).
    useOnAppLifecycleStateChange((_, current) {
      if (current == AppLifecycleState.resumed) {
        ref.read(premiumProvider.notifier).refresh();
      }
    });
    usePremiumNotices(context, ref);

    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) async {
          await dhikrP.init();
          // Keep the streak live + start watching for reward triggers.
          ref.read(profileProvider.notifier).subscribeRealtime();
          ref.read(rewardProvider.notifier).init();
        }
      );
      return null;
    }, const []);

    return Scaffold(
			body: AutoTabsRouter(
				lazyLoad: true,
		    duration: const Duration(milliseconds: 300),
				routes: const [
					DashboardRouterRoute(),
					SourceRouterRoute(),
					ImpactRouterRoute(),
					ToolsRouterRoute(),
				],
				transitionBuilder: (context, child, animation) {
					final tabsRouter = context.tabsRouter;

					return Scaffold(
						extendBody: true,
						body: Stack(
            alignment: .bottomCenter,
						  children: [
						    SafeArea(
                  bottom: false,
						      child: FadeTransition(
						      	alwaysIncludeSemantics: true,
						      	opacity: animation,
						      	child: child,
						      ),
						    ),

                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Quran mini-player, just above the nav bar on every tab.
                      const QuranMiniPlayerWidget(),
                      Theme(
                  							    // for removing splash effect on icon tap
                    data: ThemeData(
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                    ),
                    child: UINavBar(
                      homeLabel: l10n.nav_home,
                      sourceLabel: l10n.nav_source,
                      impactLabel: l10n.nav_impact,
                      toolsLabel: l10n.nav_tools,
                      dhikrLabel: l10n.nav_dhikr,
                      currentPage: tabsRouter.activeIndex,
                      onPageChange: (index) {
                        AppVibrations.buttonClick();
                        if (index == tabsRouter.activeIndex) {
                          tabsRouter.stackRouterOfIndex(index)?.popUntilRoot();
                        }
                        tabsRouter.setActiveIndex(index);
                      },
                      onDhikrTap: () {
                        AppVibrations.buttonClick();
                        ref.read(navigationServicesProvider).toDhikrsList();
                      },
                      // Quiz History replaces Dhikr in the nav bar (kill
                      // switch app_config.quiz_history_enabled). Dhikr stays
                      // reachable from the dashboard.
                      playLabel: l10n.nav_play,
                      onPlayTap: quizHistoryEnabled
                          ? () {
                              AppVibrations.buttonClick();
                              ref.read(navigationServicesProvider).toQuizHistory();
                            }
                          : null,
                    )
                  ),
                    ],
                  ),
                )
						  ],
						)
					).animate(effects: [FadeEffect(duration: Durations.long3)]);
				},
			)
		);

  }
}


