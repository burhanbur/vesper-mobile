import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../utils/date_formatter.dart';
import '../utils/transaction_period.dart';
import 'app_bottom_sheet_scaffold.dart';

class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.period,
    required this.onChanged,
  });

  final TransactionPeriod period;
  final ValueChanged<TransactionPeriod> onChanged;

  Future<void> _openMonthYearPicker(BuildContext context) async {
    HapticFeedback.selectionClick();
    final now = period.timeZone.at(DateTime.now());
    var pickedYear = period.month.year;

    final selected = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) => AppBottomSheetScaffold(
          title: 'Pilih Periode',
          subtitle: 'Lompat cepat ke bulan & tahun tertentu',
          trailingActions: [
            TextButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                Navigator.of(ctx).pop(DateTime(now.year, now.month));
              },
              child: const Text('Bulan ini'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Tahun sebelumnya',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setModalState(() => pickedYear--);
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      '$pickedYear',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tahun berikutnya',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setModalState(() => pickedYear++);
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 12,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.4,
                ),
                itemBuilder: (context, index) {
                  final monthNum = index + 1;
                  final isSelected =
                      pickedYear == period.month.year &&
                      monthNum == period.month.month;
                  final isCurrent =
                      pickedYear == now.year && monthNum == now.month;
                  return Material(
                    color: isSelected
                        ? AppColors.primary
                        : (isCurrent
                              ? AppColors.accentLight
                              : AppColors.surfaceVariant),
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(ctx).pop(DateTime(pickedYear, monthNum));
                      },
                      child: Center(
                        child: Text(
                          DateFormatter.formatMonthShort(monthNum),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected || isCurrent
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : (isCurrent
                                      ? AppColors.primary
                                      : AppColors.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    if (selected != null) {
      onChanged(TransactionPeriod(selected, timeZone: period.timeZone));
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'Bulan sebelumnya',
        onPressed: () {
          HapticFeedback.selectionClick();
          onChanged(period.shift(-1));
        },
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Center(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('month_selector_picker'),
              onTap: () => _openMonthYearPicker(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 17,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        DateFormatter.formatMonthYear(period.month),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Bulan berikutnya',
        onPressed: () {
          HapticFeedback.selectionClick();
          onChanged(period.shift(1));
        },
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}
