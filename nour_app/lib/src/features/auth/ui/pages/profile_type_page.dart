import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/url_launcher_service.dart';
import 'package:nour/src/features/legal/ui/widgets/legal_consent_checkbox.dart';
import 'package:nour/src/features/family/ui/widgets/family_code_entry_sheet.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/onboarding/domain/onboarding_step.dart';

enum _ProfileType { mosqueManager, worshipper }

/// "How will you use Nour?" — mosque manager vs worshipper (Figma
/// Onboarding 27 / 29). Worshipper → anonymous session + classic onboarding.
/// Mosque manager → sessionless mosque onboarding (draft stored locally).
///
/// Reachable again from the first onboarding step (back chevron) while an
/// anonymous session already exists; [AuthPresenter] handles both cases.
@RoutePage()
class ProfileTypePage extends HookConsumerWidget {
  const ProfileTypePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = UITheme.of(context);
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final auth = ref.read(authProvider.notifier);
    final isLoading = ref.watch(authProvider.select((s) => s.isLoading));
    final selected = useState(_ProfileType.worshipper);
    // Required legal checkboxes (docs/legal/01 §3). Reset when the account
    // type changes: each type has its own wording and documents.
    final acceptedTerms = useState(false);
    final acceptedReligiousData = useState(false);
    final showConsentError = useState(false);
    final consentKey = useMemoized(GlobalKey.new);
    final isWorshipper = selected.value == _ProfileType.worshipper;
    final canStart = acceptedTerms.value && (!isWorshipper || acceptedReligiousData.value);

    void select(_ProfileType type) {
      if (selected.value == type) return;
      selected.value = type;
      acceptedTerms.value = false;
      acceptedReligiousData.value = false;
      showConsentError.value = false;
    }

    LegalConsentLink link(String label, String url) =>
        LegalConsentLink(label: label, onTap: () => UrlLauncherService.openInApp(url));

    final links = {
      'terms': link(l10n.legal_link_terms, kTermsOfUseUrl),
      'privacy': link(l10n.legal_link_privacy, kPrivacyPolicyUrl),
      'mosqueTerms': link(l10n.legal_link_mosque_terms, kMosqueTermsUrl),
      'dpa': link(l10n.legal_link_dpa, kMosqueDpaUrl),
    };
    String m(String key) => LegalConsentCheckbox.marker(key);

    /// Blocks every way forward until the required boxes are ticked.
    bool ensureConsent() {
      if (canStart) return true;
      showConsentError.value = true;
      HapticFeedback.mediumImpact();
      // The boxes may be scrolled out of view on small screens.
      final consentContext = consentKey.currentContext;
      if (consentContext != null) {
        Scrollable.ensureVisible(
          consentContext,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
      ref.read(appEventProvider).send(ShowInfoMessageEvent(l10n.legal_consent_required));
      return false;
    }

    Future<void> onStart() async {
      if (isLoading) return;
      if (!ensureConsent()) return;
      ref.read(analyticsRepoProvider).trackOnboardingPage(OnboardingStep.profileType);
      switch (selected.value) {
        case _ProfileType.worshipper:
          await auth.startAsWorshipper();
        case _ProfileType.mosqueManager:
          await auth.startAsMosqueManager();
      }
    }

    return UIGradientLinedScaffold(
      body: UIBackButtonOverlay(
        onBack: isLoading ? null : nav.toWelcome,
        start: 30,
        top: 4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: Column(
            children: [
              // Room for the back button.
              const SizedBox(height: 32),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UIAppearAnimation(
                          delay: const Duration(milliseconds: 100),
                          child: Text(
                            l10n.profile_type_title,
                            textAlign: TextAlign.center,
                            style: theme.typo.inter.display.copyWith(color: UIColorsToken.white),
                          ),
                        ),
                        const SizedBox(height: 32),
                        UIAppearAnimation(
                          delay: const Duration(milliseconds: 250),
                          offsetY: 18,
                          child: _TypeCard(
                            title: l10n.profile_type_mosque_title,
                            subtitle: l10n.profile_type_mosque_subtitle,
                            image: Assets.images.masjid,
                            selected: selected.value == _ProfileType.mosqueManager,
                            onTap: () => select(_ProfileType.mosqueManager),
                          ),
                        ),
                        const SizedBox(height: 12),
                        UIAppearAnimation(
                          delay: const Duration(milliseconds: 350),
                          offsetY: 18,
                          child: _TypeCard(
                            title: l10n.profile_type_user_title,
                            subtitle: l10n.profile_type_user_subtitle,
                            image: Assets.images.prayMuslim,
                            selected: selected.value == _ProfileType.worshipper,
                            onTap: () => select(_ProfileType.worshipper),
                          ),
                        ),
                        const SizedBox(height: 24),
                        // Required acceptance, scrolls with the cards.
                        UIAppearAnimation(
                          delay: const Duration(milliseconds: 500),
                          offsetY: 12,
                          child: Column(
                            key: consentKey,
                            children: [
                              LegalConsentCheckbox(
                                value: acceptedTerms.value,
                                showError: showConsentError.value,
                                onChanged: (v) => acceptedTerms.value = v,
                                text: isWorshipper
                                    ? l10n.legal_consent_terms_user(m('terms'), m('privacy'))
                                    : l10n.legal_consent_terms_mosque(m('terms'), m('privacy'), m('mosqueTerms'), m('dpa')),
                                links: links,
                              ),
                              if (isWorshipper)
                                LegalConsentCheckbox(
                                  value: acceptedReligiousData.value,
                                  showError: showConsentError.value,
                                  onChanged: (v) => acceptedReligiousData.value = v,
                                  text: l10n.legal_consent_religious_data(m('privacy')),
                                  links: links,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const UISpace.vert(12),
              UIAppearAnimation(
                delay: const Duration(milliseconds: 600),
                offsetY: 16,
                child: UIButton.primary(
                  label: l10n.onboarding_lets_get_started,
                  fullWidth: true,
                  isBusy: isLoading,
                  onTap: onStart,
                ),
              ),
              // Worshipper path: a family invite code typed here replaces
              // deferred deep links (05 §6.4, 06 §2.5). Stored only; the join
              // preview opens after onboarding + account link.
              if (selected.value == _ProfileType.worshipper) ...[
                const UISpace.vert(16),
                UIButton.textual(
                  label: l10n.family_have_code,
                  fullWidth: true,
                  onTap: isLoading
                      ? null
                      : () async {
                          if (!ensureConsent()) return;
                          final saved = await FamilyCodeEntrySheet.show(context);
                          if (saved) await onStart();
                        },
                ),
              ],
              const UISpace.vert(10),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.title,
    required this.subtitle,
    required this.image,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final AssetGenImage image;
  final bool selected;
  final VoidCallback onTap;

  /// Rendered size of the 3D icon. Only its top-left is visible: the card
  /// clips the right/bottom overflow (see [_CardArt]).
  static const double _artSize = 150;

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);
    return UITap(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: UISelecteableCard(
          selected: selected,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -_artSize * 0.42,
                bottom: -_artSize * 0.36,
                child: _CardArt(image: image, size: _artSize, selected: selected),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 96, top: 8, bottom: 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.typo.inter.title.copyWith(
                        color: selected ? UIColorsToken.textYellow : UIColorsToken.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3D icon with a soft radial glow behind it. The glow warms up to gold when
/// the card is selected.
class _CardArt extends StatelessWidget {
  const _CardArt({required this.image, required this.size, required this.selected});

  final AssetGenImage image;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final glow = selected ? UIColorsToken.textYellow : UIColorsToken.white;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: size * 0.9,
            height: size * 0.9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  glow.withValues(alpha: selected ? 0.28 : 0.14),
                  glow.withValues(alpha: 0),
                ],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
          image.image(width: size, height: size, fit: BoxFit.contain),
        ],
      ),
    );
  }
}
