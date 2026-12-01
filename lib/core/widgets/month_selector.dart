import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme_ext.dart';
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
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: sheetCtx.textPrimary,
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
                itemBuilder: (gridCtx, index) {
                  final monthNum = index + 1;
                  final isSelected =
                      pickedYear == period.month.year &&
                      monthNum == period.month.month;
                  final isCurrent =
                      pickedYear == now.year && monthNum == now.month;
                  return Material(
                    color: isSelected
                        ? gridCtx.brandColor
                        : (isCurrent
                              ? gridCtx.brandSoftBg
                              : gridCtx.surfaceVariant),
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
                                      ? gridCtx.brandSoftFg
                                      : gridCtx.textPrimary),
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
        icon: Icon(Icons.chevron_left_rounded, color: context.textSecondary),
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
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 17,
                      color: context.brandColor,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        DateFormatter.formatMonthYear(period.month),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: context.textSecondary,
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
        icon: Icon(Icons.chevron_right_rounded, color: context.textSecondary),
      ),
    ],
  );
}
