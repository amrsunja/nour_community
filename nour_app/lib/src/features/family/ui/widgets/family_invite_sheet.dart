import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/family_invite_model.dart';
import '../../domain/family_code.dart';
import '../state_management/family_provider.dart';

/// Owner invite sheet (05 §6.3): big code with a live countdown, QR of the
/// invite URL, Share (link inside the message), Copy, New code.
abstract final class FamilyInviteSheet {
  static Future<void> show(BuildContext context, {FamilyInviteModel? initial}) {
    return UIBottomSheet.show<void>(
      context: context,
      builder: (_) => _InviteBody(initial: initial),
    );
  }
}

String formatRemaining(Duration d, AppLocale l10n) {
  if (d.isNegative) return l10n.family_invite_expired_label;
  if (d.inHours >= 1) return l10n.family_invite_valid_hours(d.inHours);
  return l10n.family_invite_valid_minutes(d.inMinutes.clamp(1, 59));
}

class _InviteBody extends HookConsumerWidget {
  const _InviteBody({this.initial});
  final FamilyInviteModel? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final presenter = ref.read(familyProvider.notifier);
    final busy = ref.watch(familyProvider.select((s) => s.busyAction == 'invite'));
    final analytics = ref.read(analyticsRepoProvider);

    final invite = useState<FamilyInviteModel?>(initial);
    final showQr = useState(false);
    final tick = useState(0);
    final toast = useRef<OverlayEntry?>(null);

    useEffect(() {
      if (invite.value == null) {
        // Deferred: effects run during build, and invite() writes provider state
        // synchronously before its first await. Writing then throws.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          presenter.invite().then((i) {
            if (context.mounted) invite.value = i;
          });
        });
      }
      final t = Timer.periodic(const Duration(seconds: 30), (_) => tick.value++);
      return t.cancel;
    }, const []);

    final inv = invite.value;
    final link = inv == null ? null : FamilyCode.link(inv.code).toString();

    Future<void> share() async {
      if (inv == null) return;
      analytics.trackFamily(AnalyticsEvents.familyInviteShared);
      await SharePlus.instance.share(ShareParams(
        text: l10n.family_invite_share_message(FamilyCode.format(inv.code), link!),
      ));
    }

    Future<void> copy() async {
      if (inv == null) return;
      await Clipboard.setData(ClipboardData(text: FamilyCode.format(inv.code)));
      analytics.trackFamily(AnalyticsEvents.familyInviteCodeCopied);
      if (!context.mounted) return;
      // The app-wide snackbar lives on the root Scaffold, under this modal
      // sheet, so it would be hidden. Show the toast in the sheet's overlay.
      if (toast.value?.mounted ?? false) toast.value!.remove();
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _CopiedToast(
          message: l10n.family_invite_copied,
          onDone: () {
            if (entry.mounted) entry.remove();
          },
        ),
      );
      toast.value = entry;
      Overlay.of(context).insert(entry);
    }

    Future<void> newCode() async {
      final i = await presenter.invite(forceNew: true);
      if (i != null && context.mounted) invite.value = i;
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.family_invite_title, style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white)),
            const UISpace.vert(6),
            Text(
              l10n.family_invite_subtitle,
              textAlign: TextAlign.center,
              style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
            ),
            const UISpace.vert(20),
            if (inv == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(color: UIColorsToken.textYellow),
              )
            else ...[
              Semantics(
                label: l10n.family_invite_code_label,
                child: Text(
                  FamilyCode.format(inv.code),
                  style: typo.inter.hero.copyWith(color: UIColorsToken.textYellow, letterSpacing: 4),
                ),
              ),
              const UISpace.vert(6),
              Text(
                formatRemaining(inv.remaining, l10n),
                key: ValueKey(tick.value),
                style: typo.inter.caption.copyWith(color: UIColorsToken.textParagraph),
              ),
              const UISpace.vert(16),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 250),
                crossFadeState: showQr.value ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                firstChild: UIButton.textual(
                  label: l10n.family_invite_show_qr,
                  onTap: () {
                    analytics.trackFamily(AnalyticsEvents.familyInviteQrShown);
                    showQr.value = true;
                  },
                ),
                secondChild: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: UIColorsToken.white, borderRadius: BorderRadius.circular(16)),
                  child: QrImageView(
                    data: link!,
                    size: 180,
                    backgroundColor: UIColorsToken.white,
                    semanticsLabel: l10n.family_invite_qr_label,
                  ),
                ),
              ),
              const UISpace.vert(20),
              UIButton.primary(
                label: l10n.family_invite_share,
                assetIcon: UIIconsToken.icons.share,
                iconAxis: UIButtonIconAxis.leading,
                fullWidth: true,
                onTap: share,
              ),
              const UISpace.vert(8),
              Row(
                children: [
                  Expanded(
                    child: UIButton.secondary(
                      label: l10n.family_invite_copy,
                      assetIcon: UIIconsToken.icons.copy,
                      fullWidth: true,
                      onTap: copy,
                    ),
                  ),
                  const UISpace.horz(8),
                  Expanded(
                    child: UIButton.secondary(
                      label: l10n.family_invite_new_code,
                      assetIcon: UIIconsToken.icons.refresh,
                      fullWidth: true,
                      isBusy: busy,
                      onTap: busy ? null : newCode,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Success toast pinned to the top of the screen, above the modal sheet.
/// Same look as the app snackbar ([UIAlert.success]); fades out on its own.
class _CopiedToast extends HookWidget {
  const _CopiedToast({required this.message, required this.onDone});
  final String message;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final fade = useAnimationController(duration: const Duration(milliseconds: 250));

    useEffect(() {
      fade.forward();
      final t = Timer(const Duration(seconds: 2), () {
        fade.reverse().whenCompleteOrCancel(onDone);
      });
      return t.cancel;
    }, const []);

    return Positioned(
      top: 0,
      left: 16,
      right: 16,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: IgnorePointer(
            child: FadeTransition(
              opacity: fade,
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  liveRegion: true,
                  child: UIAlert.success(label: message),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
