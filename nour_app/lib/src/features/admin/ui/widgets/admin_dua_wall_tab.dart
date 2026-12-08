import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/widgets/snackbar_provider.dart';
import 'package:nour/src/features/dua_wall/data/dua_wall_repo.dart';
import 'package:nour/src/features/dua_wall/data/models/dua_wall_admin_item_model.dart';
import 'package:nour/src/features/dua_wall/domain/dua_wall_report_reason.dart';
import 'package:nour/src/features/dua_wall/ui/widgets/dua_wall_widgets.dart';

enum _DuaWallSection { underReview, reported, removed }

/// Admin: reported duas (Devis AD202610-12 "Signalements et vérification").
/// Shows text, author, number and reasons of reports; the admin restores the
/// dua on the wall or removes it. Every decision is logged server-side
/// (dua_wall_moderation_log). The RPCs re-check is_admin().
class AdminDuaWallTab extends HookConsumerWidget {
  const AdminDuaWallTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final theme = UITheme.of(context);
    final repo = ref.read(duaWallRepoProvider);
    final snackbar = ref.read(snackbarProvider);
    final section = useState(_DuaWallSection.underReview);
    final items = useState<List<DuaWallAdminItemModel>?>(null);
    final failed = useState(false);
    final busy = useState<String?>(null);

    String statusOf(_DuaWallSection s) => switch (s) {
      _DuaWallSection.underReview => 'under_review',
      _DuaWallSection.reported => 'published',
      _DuaWallSection.removed => 'removed',
    };

    Future<void> load() async {
      failed.value = false;
      items.value = null;
      final res = await repo.adminReports(status: statusOf(section.value));
      if (!context.mounted) return;
      res.when((list) => items.value = list, (_) => failed.value = true);
    }

    useEffect(() {
      load();
      return null;
    }, [section.value]);

    Future<void> decide(DuaWallAdminItemModel item, {required bool restore}) async {
      busy.value = item.id;
      final res = await repo.adminDecide(item.id, restore: restore);
      if (!context.mounted) return;
      busy.value = null;
      res.when((_) {
        snackbar.showSuccess(restore ? l10n.admin_dua_wall_restored : l10n.admin_dua_wall_removed);
        items.value = [...?items.value]..removeWhere((d) => d.id == item.id);
      }, (f) => snackbar.showError(f.toMessage(l10n)));
    }

    String reason(DuaWallReportReason r) => switch (r) {
      DuaWallReportReason.inappropriate => l10n.dua_wall_report_reason_inappropriate,
      DuaWallReportReason.offensive => l10n.dua_wall_report_reason_offensive,
      DuaWallReportReason.spam => l10n.dua_wall_report_reason_spam,
      DuaWallReportReason.other => l10n.dua_wall_report_reason_other,
    };

    final list = items.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UITabs<_DuaWallSection>(
          selected: section.value,
          trackColor: UIColorsToken.bgSurface,
          padding: const EdgeInsets.all(4),
          borderRadius: 10,
          items: [
            UITabItem(value: _DuaWallSection.underReview, label: l10n.admin_dua_wall_section_review),
            UITabItem(value: _DuaWallSection.reported, label: l10n.admin_dua_wall_section_reported),
            UITabItem(value: _DuaWallSection.removed, label: l10n.admin_dua_wall_section_removed),
          ],
          onChanged: (v) => section.value = v,
        ),
        const SizedBox(height: 12),
        if (failed.value)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Text(
                  l10n.error_api_dua_wall_load_failed,
                  textAlign: TextAlign.center,
                  style: theme.typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
                ),
                UIButton.textual(label: l10n.common_retry, onTap: load),
              ],
            ),
          )
        else if (list == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: UIColorsToken.textYellow)),
          )
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              l10n.admin_dua_wall_empty,
              textAlign: TextAlign.center,
              style: theme.typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
            ),
          )
        else
          for (final item in list) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.authorName ?? '—'}${item.isAnonymous ? ' · ${l10n.dua_wall_anonymous}' : ''}'
                          ' · ${item.language.toUpperCase()} · ${DuaWallFormat.shortDate(item.createdAt, l10n)}',
                          style: theme.typo.inter.caption.copyWith(color: UIColorsToken.textParagraph),
                        ),
                      ),
                      Text(
                        l10n.admin_dua_wall_reports_count(item.reportCount),
                        style: theme.typo.inter.caption.copyWith(color: UIColorsToken.red),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(item.body, style: theme.typo.inter.body.copyWith(color: UIColorsToken.white)),
                  const SizedBox(height: 8),
                  for (final r in item.reports)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• ${reason(r.reason)}${r.details == null ? '' : ' — ${r.details}'}'
                        '${r.resolved ? ' (${l10n.admin_dua_wall_resolved})' : ''}',
                        style: theme.typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                      ),
                    ),
                  if (section.value != _DuaWallSection.removed) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: UIButton.secondary(
                            label: l10n.admin_dua_wall_restore,
                            fullWidth: true,
                            isBusy: busy.value == item.id,
                            onTap: busy.value == null ? () => decide(item, restore: true) : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: UIButton.secondary(
                            label: l10n.admin_dua_wall_remove,
                            fullWidth: true,
                            contentColor: UIColorsToken.red,
                            isBusy: busy.value == item.id,
                            onTap: busy.value == null ? () => decide(item, restore: false) : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}
