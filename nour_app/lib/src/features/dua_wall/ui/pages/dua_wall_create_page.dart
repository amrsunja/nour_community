import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/providers/widgets/snackbar_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import '../../data/models/dua_wall_my_dua_model.dart';
import '../../domain/dua_wall_prefix.dart';
import '../../domain/dua_wall_report_reason.dart';
import '../state_management/dua_wall_create_provider.dart';
import '../state_management/dua_wall_feed_provider.dart';
import '../state_management/dua_wall_mine_provider.dart';
import '../widgets/dua_wall_widgets.dart';

/// "Create a dua" (Figma 2516:46957). With [editing], the same screen edits
/// one of my duas and pops with the saved version.
@RoutePage()
class DuaWallCreatePage extends HookConsumerWidget {
  const DuaWallCreatePage({super.key, this.editing});

  final DuaWallMyDuaModel? editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final provider = duaWallCreateProvider(editing);
    final state = ref.watch(provider);
    final presenter = ref.read(provider.notifier);
    final typo = context.duaTypo;
    final prefix = state.prefix;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    // Fade-in of the locked "May Allah" when the user starts typing.
    final reveal = useAnimationController(
      duration: const Duration(milliseconds: 450),
      initialValue: prefix != null && prefix.isIn(state.text) ? 1 : 0,
    );
    final controller = useMemoized(
      () => _LockedPrefixController(text: editing?.body ?? '', prefix: prefix, reveal: reveal),
    );
    useEffect(() => controller.dispose, [controller]);
    final formatters = useMemoized(
      () => <TextInputFormatter>[
        if (prefix != null)
          DuaWallPrefixFormatter(
            prefix,
            onInserted: () {
              HapticFeedback.selectionClick();
              if (reduceMotion) {
                reveal.value = 1;
              } else {
                reveal.forward(from: 0);
              }
            },
          ),
        const _CodePointLimitFormatter(DuaWallRules.maxLength),
      ],
      [prefix, reduceMotion],
    );

    final profileName = ref.watch(profileProvider.select((s) => s.profile?.name));
    final firstName = (profileName ?? '').trim().split(RegExp(r'\s+')).first;

    Future<void> submit() async {
      FocusScope.of(context).unfocus();
      final saved = await presenter.submit();
      if (saved == null || !context.mounted) return;
      if (ref.exists(duaWallMineProvider)) {
        editing != null
            ? ref.read(duaWallMineProvider.notifier).replace(saved)
            : ref.read(duaWallMineProvider.notifier).load();
      }
      if (editing != null) {
        await context.router.maybePop(saved);
        return;
      }
      if (ref.exists(duaWallFeedProvider)) ref.read(duaWallFeedProvider.notifier).markPostedToday();
      nav.toDuaWallShared(dua: saved);
    }

    final overLimit = state.length > DuaWallRules.maxLength;

    return Scaffold(
      backgroundColor: UIColorsToken.bgPrimary,
      body: SafeArea(
        bottom: false,
        child: UIBackButtonOverlay(
          onBack: () => context.router.maybePop(),
          start: 16,
          top: 10,
          child: Padding(
            // Figma: Post button 24 px above the screen bottom (more only when
            // the system inset is larger, e.g. Android 3-button navigation).
            padding: EdgeInsets.fromLTRB(16, 10, 16, math.max(24, MediaQuery.paddingOf(context).bottom)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DuaWallHeader(
                        title: editing == null ? l10n.dua_wall_create_title : l10n.dua_wall_edit_title,
                      ),
                      const SizedBox(height: 32),
                      Text(l10n.dua_wall_create_label, style: typo.headline),
                      const SizedBox(height: 12),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 383),
                          child: Container(
                            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 12, 16),
                            decoration: BoxDecoration(color: DuaWallColors.bgLow, borderRadius: BorderRadius.circular(8)),
                            child: TextField(
                              controller: controller,
                              onChanged: presenter.setText,
                              expands: true,
                              maxLines: null,
                              minLines: null,
                              textAlign: TextAlign.center,
                              textAlignVertical: TextAlignVertical.top,
                              keyboardType: TextInputType.multiline,
                              // The user continues the "May Allah…" sentence.
                              textCapitalization: prefix != null ? TextCapitalization.none : TextCapitalization.sentences,
                              cursorColor: UIColorsToken.yellow,
                              inputFormatters: formatters,
                              style: typo.bodyLarge,
                              decoration: InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                hintText: '${(prefix ?? DuaWallPrefix(l10n.dua_wall_prefix)).words}...',
                                hintStyle: typo.bodyLarge.copyWith(color: DuaWallColors.whiteLow),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          '${state.length}/${DuaWallRules.maxLength}',
                          style: typo.bodySmall.copyWith(color: overLimit ? UIColorsToken.red : DuaWallColors.whiteLow),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(l10n.dua_wall_post_as, style: typo.headline),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _PostAsOption(
                              icon: Assets.icons.duaWallEyeOff,
                              label: l10n.dua_wall_anonymous,
                              selected: state.isAnonymous,
                              onTap: () => presenter.setAnonymous(true),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _PostAsOption(
                              icon: Assets.icons.duaWallUser,
                              label: firstName.isEmpty ? l10n.dua_wall_post_as_profile : firstName,
                              selected: !state.isAnonymous,
                              onTap: () => presenter.setAnonymous(false),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                DuaWallPrimaryButton(
                  label: editing == null ? l10n.dua_wall_post : l10n.common_save,
                  isBusy: state.isSubmitting,
                  // Always bright like Figma; an invalid text explains why on tap.
                  onTap: state.isSubmitting
                      ? null
                      : () {
                          if (state.canSubmit) {
                            submit();
                          } else {
                            ref.read(snackbarProvider).showInfo(l10n.error_api_dua_invalid_length);
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Anonymous" / first-name choice. Selected = solid #C59F54, black text.
class _PostAsOption extends StatelessWidget {
  const _PostAsOption({required this.icon, required this.label, required this.selected, required this.onTap});

  final String icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? UIColorsToken.black : UIColorsToken.white;
    return Semantics(
      button: true,
      selected: selected,
      child: UITap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          decoration: BoxDecoration(
            color: selected ? UIColorsToken.yellow : DuaWallColors.bgLow,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UIIconsToken.toIcon(icon, color: selected ? UIColorsToken.black : UIColorsToken.textYellow, size: 20),
              const SizedBox(height: 10),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.duaTypo.title.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints the locked prefix in gold with a fade-in, and keeps the cursor and
/// the selection out of it (so it can't be selected, cut or typed over).
class _LockedPrefixController extends TextEditingController {
  _LockedPrefixController({super.text, required this.prefix, required this.reveal}) {
    reveal.addListener(notifyListeners);
  }

  final DuaWallPrefix? prefix;
  final Animation<double> reveal;

  @override
  set value(TextEditingValue newValue) {
    final p = prefix;
    if (p != null && p.isIn(newValue.text)) {
      newValue = newValue.copyWith(selection: p.clampSelection(newValue.selection));
    }
    super.value = newValue;
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final p = prefix;
    if (p == null || !p.isIn(text)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final t = Curves.easeOut.transform(reveal.value);
    final rest = text.substring(p.length);
    final children = <TextSpan>[
      TextSpan(
        text: p.lead,
        style: TextStyle(color: UIColorsToken.textYellow.withValues(alpha: t)),
      ),
    ];
    final c = value.composing;
    final s = c.start - p.length, e = c.end - p.length;
    if (withComposing && c.isValid && !c.isCollapsed && s >= 0 && e <= rest.length) {
      children.addAll([
        TextSpan(text: rest.substring(0, s)),
        TextSpan(
          text: rest.substring(s, e),
          style: const TextStyle(decoration: TextDecoration.underline),
        ),
        TextSpan(text: rest.substring(e)),
      ]);
    } else {
      children.add(TextSpan(text: rest));
    }
    return TextSpan(style: style, children: children);
  }

  @override
  void dispose() {
    reveal.removeListener(notifyListeners);
    super.dispose();
  }
}

/// Limits the text to [max] Unicode code points, like Postgres `char_length`.
class _CodePointLimitFormatter extends TextInputFormatter {
  const _CodePointLimitFormatter(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.runes.length <= max) return newValue;
    // Keep leading whitespace out of the count, as the server trims.
    if (newValue.text.trim().runes.length <= max) return newValue;
    return oldValue;
  }
}
