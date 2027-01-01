import 'package:flutter/material.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../domain/dua_wall_report_reason.dart';
import 'dua_wall_widgets.dart';

/// Bottom sheets of the Dua Wall (no Figma frame: built on the design-system
/// [UIBottomSheet] like the other confirmation sheets of the app).
abstract final class DuaWallSheets {
  /// Delete confirmation. Resolves `true` to delete.
  static Future<bool> confirmDelete(BuildContext context) async {
    final l10n = AppLocale.of(context);
    return _confirm(
      context,
      title: l10n.dua_wall_delete_confirm_title,
      desc: l10n.dua_wall_delete_confirm_desc,
      cta: l10n.dua_wall_delete,
      destructive: true,
    );
  }

  /// "You already shared today's dua" (1 per local day). `true` → My duas.
  static Future<bool> alreadyPosted(BuildContext context) {
    final l10n = AppLocale.of(context);
    return _confirm(
      context,
      title: l10n.dua_wall_daily_limit_title,
      desc: l10n.dua_wall_daily_limit_desc,
      cta: l10n.dua_wall_my_duas,
    );
  }

  /// Report reason picker. Resolves with the chosen reason, or null.
  static Future<DuaWallReportReason?> report(BuildContext context) {
    final l10n = AppLocale.of(context);
    String label(DuaWallReportReason r) => switch (r) {
      DuaWallReportReason.inappropriate => l10n.dua_wall_report_reason_inappropriate,
      DuaWallReportReason.offensive => l10n.dua_wall_report_reason_offensive,
      DuaWallReportReason.spam => l10n.dua_wall_report_reason_spam,
      DuaWallReportReason.other => l10n.dua_wall_report_reason_other,
    };
    return UIBottomSheet.show<DuaWallReportReason>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.dua_wall_report_title, textAlign: TextAlign.center, style: ctx.duaTypo.title),
              const SizedBox(height: 8),
              Text(l10n.dua_wall_report_desc, textAlign: TextAlign.center, style: ctx.duaTypo.bodySmall),
              const SizedBox(height: 16),
              for (final r in DuaWallReportReason.values) ...[
                DuaWallTonalButton(
                  label: label(r),
                  tone: DuaWallButtonTone.neutral,
                  onTap: () => Navigator.of(ctx).pop(r),
                ),
                const SizedBox(height: 8),
              ],
              UIButton.textual(label: l10n.common_cancel, fullWidth: true, onTap: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      ),
    );
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String desc,
    required String cta,
    bool destructive = false,
  }) async {
    final l10n = AppLocale.of(context);
    final res = await UIBottomSheet.show<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, textAlign: TextAlign.center, style: ctx.duaTypo.title.copyWith(fontSize: 20)),
              const SizedBox(height: 8),
              Text(desc, textAlign: TextAlign.center, style: ctx.duaTypo.body),
              const SizedBox(height: 24),
              if (destructive)
                DuaWallTonalButton(label: cta, tone: DuaWallButtonTone.red, onTap: () => Navigator.of(ctx).pop(true))
              else
                UIButton.primary(label: cta, fullWidth: true, onTap: () => Navigator.of(ctx).pop(true)),
              const SizedBox(height: 4),
              UIButton.textual(label: l10n.common_cancel, fullWidth: true, onTap: () => Navigator.of(ctx).pop(false)),
            ],
          ),
        ),
      ),
    );
    return res ?? false;
  }
}
