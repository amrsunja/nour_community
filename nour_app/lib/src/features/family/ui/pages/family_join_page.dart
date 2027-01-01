import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/features/premium/data/models/premium_status_model.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_widgets.dart';

import '../../data/models/family_invite_model.dart';
import '../../domain/family_code.dart';
import '../../domain/pending_family_invite.dart';
import '../state_management/family_join_provider.dart';
import '../state_management/family_provider.dart';
import '../widgets/family_seats_row.dart';

/// Join a family (05 §6.4, Figma "Family plan : Invited to join"):
/// code → preview ("Karim invites you to join") → explicit Join → hub.
/// A link or a scan only pre-fills the code; joining is always confirmed.
@RoutePage()
class FamilyJoinPage extends HookConsumerWidget {
  const FamilyJoinPage({
    super.key,
    @QueryParam('code') this.code,
    @QueryParam('entry') this.entry = 'typed',
  });

  final String? code;

  /// `link` | `qr` | `typed` | `onboarding` (analytics only).
  final String entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(familyJoinProvider);
    final presenter = ref.read(familyJoinProvider.notifier);
    final nav = ref.read(navigationServicesProvider);
    final controller = useTextEditingController(text: code == null ? '' : FamilyCode.format(code!));

    useEffect(() {
      presenter.setEntry(entry);
      final initial = FamilyCode.parse(code);
      if (initial != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => presenter.submit(initial));
      }
      return null;
    }, const []);

    Future<void> leavePage() async {
      // The code was handled (joined or dismissed): never replay it.
      await ref.read(pendingFamilyInviteProvider).clear();
      if (context.mounted) context.router.maybePop();
    }

    final body = switch (state.step) {
      FamilyJoinStep.enterCode || FamilyJoinStep.previewing => _CodeStep(
          controller: controller,
          loading: state.step == FamilyJoinStep.previewing,
          errorKey: state.errorKey,
          onSubmit: () => presenter.submit(controller.text),
          onScan: () async {
            final scanned = await nav.toFamilyScan();
            if (scanned != null) {
              controller.text = FamilyCode.format(scanned);
              presenter.setEntry('qr');
              await presenter.submit(scanned);
            }
          },
        ),
      FamilyJoinStep.preview || FamilyJoinStep.joining => _PreviewStep(
          preview: state.preview!,
          joining: state.step == FamilyJoinStep.joining,
          errorKey: state.errorKey,
          onJoin: () async {
            final ok = await presenter.join();
            if (ok) {
              HapticFeedback.mediumImpact();
              await ref.read(pendingFamilyInviteProvider).clear();
            }
          },
          onEdit: presenter.editCode,
          onLeaveCurrent: () async {
            final ok = await ref.read(familyProvider.notifier).leave();
            if (ok && state.code != null) await presenter.submit(state.code!);
          },
          onOpenHub: () => nav.toFamilyHub(replace: true),
        ),
      FamilyJoinStep.joined => _JoinedStep(
          ownerName: state.preview?.ownerName,
          onOpen: () async {
            await ref.read(pendingFamilyInviteProvider).clear();
            nav.toFamilyHub(replace: true);
          },
        ),
    };

    return UIGradientLinedScaffold(
      body: Column(
        children: [
          UIAppBar(onBack: state.step == FamilyJoinStep.joining ? null : leavePage),
          Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: body)),
        ],
      ),
    );
  }
}

String _errorText(AppLocale l10n, ApiErrorKey key) =>
    ServerFailure(exception: ServerException(type: .badRequest, messageKey: key)).toMessage(l10n);

class _CodeStep extends ConsumerWidget {
  const _CodeStep({
    required this.controller,
    required this.loading,
    required this.errorKey,
    required this.onSubmit,
    required this.onScan,
  });

  final TextEditingController controller;
  final bool loading;
  final ApiErrorKey? errorKey;
  final VoidCallback onSubmit;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return SingleChildScrollView(
      key: const ValueKey('code'),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        children: [
          Assets.images.premiumStar.image(height: 110),
          const UISpace.vert(24),
          Text(l10n.family_join_title, textAlign: TextAlign.center, style: typo.inter.largeTitle.copyWith(color: UIColorsToken.white)),
          const UISpace.vert(8),
          Text(l10n.family_join_subtitle, textAlign: TextAlign.center, style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph)),
          const UISpace.vert(28),
          TextField(
            controller: controller,
            textAlign: TextAlign.center,
            autofocus: controller.text.isEmpty,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 7,
            inputFormatters: [_CodeFormatter()],
            onSubmitted: (_) => onSubmit(),
            style: typo.inter.display.copyWith(color: UIColorsToken.textYellow, letterSpacing: 4),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'K7Q-2MX',
              hintStyle: typo.inter.display.copyWith(color: UIColorsToken.white.withValues(alpha: 0.15), letterSpacing: 4),
              filled: true,
              fillColor: UIColorsToken.bgSurface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          if (errorKey != null) ...[
            const UISpace.vert(10),
            Text(_errorText(l10n, errorKey!), textAlign: TextAlign.center, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.red)),
          ],
          const UISpace.vert(24),
          UIButton.primary(label: l10n.common_continue, fullWidth: true, isBusy: loading, onTap: loading ? null : onSubmit),
          const UISpace.vert(8),
          UIButton.textual(label: l10n.family_join_scan, fullWidth: true, onTap: loading ? null : onScan),
        ],
      ),
    );
  }
}

/// Uppercases, keeps the code alphabet, inserts the dash: "k7q2mx" → "K7Q-2MX".
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final raw = FamilyCode.normalize(newValue.text);
    final clipped = raw.length > FamilyCode.length ? raw.substring(0, FamilyCode.length) : raw;
    final text = clipped.length > 3 ? '${clipped.substring(0, 3)}-${clipped.substring(3)}' : clipped;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

class _PreviewStep extends ConsumerWidget {
  const _PreviewStep({
    required this.preview,
    required this.joining,
    required this.errorKey,
    required this.onJoin,
    required this.onEdit,
    required this.onLeaveCurrent,
    required this.onOpenHub,
  });

  final FamilyInvitePreviewModel preview;
  final bool joining;
  final ApiErrorKey? errorKey;
  final VoidCallback onJoin;
  final VoidCallback onEdit;
  final VoidCallback onLeaveCurrent;
  final VoidCallback onOpenHub;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final status = ref.watch(premiumProvider.select((s) => s.status));
    final ownPremium = ref.watch(isPremiumProvider) && status.source == PremiumSource.own;
    final owner = preview.ownerName ?? l10n.family_owner_fallback;

    Widget cta;
    switch (preview.myStatus) {
      case FamilyInviteMyStatus.memberOfThis:
      case FamilyInviteMyStatus.ownerOfThis:
        cta = UIButton.primary(label: l10n.family_open_hub, fullWidth: true, onTap: onOpenHub);
      case FamilyInviteMyStatus.inOtherFamily:
        cta = UIButton.primary(label: l10n.family_join_leave_current, fullWidth: true, onTap: onLeaveCurrent);
      case FamilyInviteMyStatus.none:
        cta = UIButton.primary(label: l10n.family_join_cta, fullWidth: true, isBusy: joining, onTap: joining ? null : onJoin);
    }

    return Column(
      key: const ValueKey('preview'),
      children: [
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(kPageHorzPadding + 8, 0, kPageHorzPadding + 8, 16),
            child: Column(
              children: [
                FamilyAvatar(seed: owner, name: preview.ownerName, avatarUrl: preview.ownerAvatarUrl, size: 66)
                    .animate()
                    .scaleXY(begin: 0.7, end: 1, duration: 400.ms, curve: Curves.easeOutBack),
                const UISpace.vert(20),
                Text(l10n.family_join_invites_you(owner), textAlign: TextAlign.center, style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph)),
                const UISpace.vert(8),
                Text(
                  preview.groupName ?? l10n.family_join_plan_name,
                  textAlign: TextAlign.center,
                  style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
                ),
                const UISpace.vert(8),
                Text(
                  l10n.family_join_members_count(preview.memberCount, 5),
                  style: typo.inter.caption.copyWith(color: UIColorsToken.textYellow),
                ),
                const UISpace.vert(24),
                if (preview.myStatus == FamilyInviteMyStatus.inOtherFamily)
                  _Warning(text: l10n.family_join_in_other_family)
                else if (preview.myStatus != FamilyInviteMyStatus.none)
                  _Warning(text: l10n.family_join_already_member)
                else if (ownPremium)
                  _Warning(text: l10n.family_join_own_premium_warning),
                const UISpace.vert(16),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(l10n.family_join_unlock, style: typo.inter.headline.copyWith(color: UIColorsToken.white)),
                ),
                const UISpace.vert(10),
                PremiumBenefitsCard(benefits: benefitsFor(PaywallContext.family)),
                if (errorKey != null) ...[
                  const UISpace.vert(12),
                  Text(_errorText(l10n, errorKey!), textAlign: TextAlign.center, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.red)),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(kPageHorzPadding, 8, kPageHorzPadding, 8),
            child: Column(
              children: [
                cta,
                UIButton.textual(label: l10n.family_join_other_code, fullWidth: true, onTap: joining ? null : onEdit),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UIColorsToken.yellow.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UIColorsToken.yellow.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: UIColorsToken.textYellow, size: 18),
          const UISpace.horz(8),
          Expanded(child: Text(text, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.white))),
        ],
      ),
    );
  }
}

class _JoinedStep extends ConsumerWidget {
  const _JoinedStep({required this.ownerName, required this.onOpen});
  final String? ownerName;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return Padding(
      key: const ValueKey('joined'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        children: [
          const Spacer(),
          UiRepeatingStarsAnimation(
            child: Assets.images.premiumStar
                .image(height: 160)
                .animate()
                .scaleXY(begin: 0.4, end: 1, duration: 900.ms, curve: Curves.elasticOut),
          ),
          const UISpace.vert(28),
          Text(
            l10n.family_joined_title(ownerName ?? l10n.family_owner_fallback),
            textAlign: TextAlign.center,
            style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
          ).animate(delay: 300.ms).fadeIn(),
          const UISpace.vert(12),
          Text(l10n.family_joined_subtitle, textAlign: TextAlign.center, style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph))
              .animate(delay: 450.ms)
              .fadeIn(),
          const Spacer(flex: 2),
          UIButton.primary(label: l10n.family_open_hub, fullWidth: true, onTap: onOpen),
        ],
      ),
    );
  }
}
