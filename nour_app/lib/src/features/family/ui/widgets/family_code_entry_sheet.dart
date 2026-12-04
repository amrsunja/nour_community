import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../domain/family_code.dart';
import '../../domain/pending_family_invite.dart';

/// "I have a family invite code" before any session exists (onboarding).
/// Validates locally and stores a [PendingFamilyInvite] — no network call.
/// Resolves `true` when a valid code was saved.
abstract final class FamilyCodeEntrySheet {
  static Future<bool> show(BuildContext context) async {
    final res = await UIBottomSheet.show<bool>(context: context, builder: (_) => const _Body());
    return res ?? false;
  }
}

class _Body extends HookConsumerWidget {
  const _Body();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final controller = useTextEditingController();
    final invalid = useState(false);

    Future<void> save() async {
      final code = FamilyCode.parse(controller.text);
      if (code == null) {
        invalid.value = true;
        return;
      }
      await ref.read(pendingFamilyInviteProvider).save(code);
      if (context.mounted) Navigator.of(context).pop(true);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 8, 24, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.family_have_code, style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white)),
          const UISpace.vert(8),
          Text(
            l10n.family_have_code_desc,
            textAlign: TextAlign.center,
            style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
          ),
          const UISpace.vert(20),
          TextField(
            controller: controller,
            autofocus: true,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            maxLength: 7,
            inputFormatters: [
              TextInputFormatter.withFunction((_, v) {
                final raw = FamilyCode.normalize(v.text);
                final c = raw.length > 6 ? raw.substring(0, 6) : raw;
                final t = c.length > 3 ? '${c.substring(0, 3)}-${c.substring(3)}' : c;
                return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
              }),
            ],
            onChanged: (_) => invalid.value = false,
            onSubmitted: (_) => save(),
            style: typo.inter.largeTitle.copyWith(color: UIColorsToken.textYellow, letterSpacing: 4),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'K7Q-2MX',
              errorText: invalid.value ? l10n.error_api_invite_invalid : null,
              filled: true,
              fillColor: UIColorsToken.bgSurface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const UISpace.vert(16),
          UIButton.primary(label: l10n.common_continue, fullWidth: true, onTap: save),
        ],
      ),
    );
  }
}
