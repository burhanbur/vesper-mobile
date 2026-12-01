import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/app_bottom_sheet_scaffold.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import 'sync_conflict_modal.dart';

class SyncStatusSheet {
  static (String, Color, Color) _statusBadge(String raw) {
    switch (raw.toLowerCase()) {
      case 'pending':
        return ('Menunggu', AppColors.warningLight, AppColors.warning);
      case 'acknowledged':
        return ('Menunggu konfirmasi', AppColors.infoLight, AppColors.info);
      case 'rejected':
        return ('Ditolak', AppColors.expenseLight, AppColors.expense);
      case 'conflict':
        return ('Konflik', AppColors.warningLight, AppColors.warning);
      case 'needs_review':
        return ('Perlu ditinjau', AppColors.warningLight, AppColors.warning);
      default:
        return (raw, AppColors.surfaceVariant, AppColors.textSecondary);
    }
  }

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final state = AppStateScope.of(sheetContext);
      final entries = state.syncStatus.entries;
      return AppBottomSheetScaffold(
        title: 'Pusat Sinkronisasi',
        subtitle: entries.isEmpty
            ? 'Semua data tersinkron dengan server'
            : '${entries.length} perubahan perlu perhatian',
        maxHeightFraction: 0.82,
        contentPadding: EdgeInsets.zero,
        onClose: () => Navigator.pop(sheetContext),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (entries.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.incomeLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.income,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Semua perubahan sudah tersinkron.',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              for (final entry in entries)
                Builder(
                  builder: (_) {
                    final (label, bg, fg) = _statusBadge(entry.status);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.title,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            entry.message,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if ((entry.isRejected || entry.needsReview) &&
                              entry.id.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      side: BorderSide(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                    ),
                                    onPressed: () {
                                      state.retryOutboxEntry(entry);
                                    },
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Coba lagi',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  if (entry.canDiscard)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.expense,
                                        side: BorderSide(
                                          color: AppColors.expense.withValues(
                                            alpha: 0.5,
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                      ),
                                      onPressed: () async {
                                        final confirmed =
                                            await AppConfirmDialog.showDestructive(
                                              sheetContext,
                                              title: 'Buang perubahan lokal?',
                                              message:
                                                  'Perubahan "${entry.title}" yang belum tersinkron akan dihapus permanen dari perangkat ini.',
                                              confirmLabel: 'Buang',
                                            );
                                        if (confirmed) {
                                          state.discardOutboxEntry(entry);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Buang perubahan lokal',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              if (state.conflicts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      SyncConflictModal.show(context);
                    },
                    icon: const Icon(Icons.sync_problem_rounded, size: 18),
                    label: const Text('Tinjau konflik'),
                  ),
                ),
              const SizedBox(height: 6),
              const Text(
                'Perubahan yang belum selesai tetap tersimpan aman di perangkat. Mengambil data terbaru tidak otomatis menghapus perubahan yang ditolak atau konflik.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
