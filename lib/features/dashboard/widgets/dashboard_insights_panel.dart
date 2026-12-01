import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../models/dashboard_insights.dart';

class DashboardInsightsPanel extends StatelessWidget {
  final DashboardInsights insights;
  final bool hidden;
  final VoidCallback onBills, onSpending, onBudgets;
  final VoidCallback? onValuation;
  const DashboardInsightsPanel({
    super.key,
    required this.insights,
    required this.hidden,
    required this.onBills,
    required this.onSpending,
    required this.onBudgets,
    this.onValuation,
  });

  String _money(BigInt value) =>
      hidden ? '••••••' : CurrencyFormatter.formatMinorRupiah(value);

  @override
  Widget build(BuildContext context) {
    final bills = insights.bills;
    final spending = insights.spending;
    final budgets = insights.budgets;
    final budget = budgets?.firstOrNull;
    final percent = spending?.changePercent;
    final change = percent == null
        ? null
        : '${percent.abs() ~/ BigInt.from(100)},${(percent.abs() % BigInt.from(100)).toString().padLeft(2, '0')}%';
    final comparison = spending == null
        ? ''
        : '1–${spending.comparedDays} ${DateFormatter.formatMonthShort(spending.currentStart.month)} vs '
              '1–${spending.comparedDays} ${DateFormatter.formatMonthShort(spending.previousStart.month)}';
    final billsUnavailable = bills == null || bills.needsReview;
    final isDark = context.isDark;

    Color softTint(Color c, Color light) =>
        isDark ? c.withValues(alpha: 0.16) : light;

    return Padding(
      key: const ValueKey('dashboard_insights'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sekilas',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: context.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: context.cardDecoration(radius: 22),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _InsightRow(
                    id: 'bills',
                    icon: Icons.event_note_outlined,
                    iconColor: const Color(0xFF7C3AED),
                    iconBg: softTint(
                      const Color(0xFF7C3AED),
                      const Color(0xFFEDE9FE),
                    ),
                    title: 'Tagihan 7 hari ke depan',
                    value: billsUnavailable
                        ? 'Periksa jadwal tagihan'
                        : bills.count == 0
                        ? 'Tidak ada tagihan terjadwal'
                        : '${bills.count} tagihan · ${_money(bills.total)}',
                    detail: bills == null
                        ? 'Jadwal belum selesai dimuat'
                        : bills.needsReview
                        ? 'Ada data pembayaran yang perlu diperiksa'
                        : bills.count == 0
                        ? 'Termasuk hari ini · sesuai jadwal tercatat'
                        : '${bills.nextTitle ?? 'Lihat jadwal'}${bills.estimatedCount > 0 ? ' · termasuk ${bills.estimatedCount} perkiraan' : ''}',
                    onTap: onBills,
                  ),
                  Divider(
                    height: 1,
                    indent: 66,
                    endIndent: 16,
                    color: context.dividerColor,
                  ),
                  _InsightRow(
                    id: 'spending',
                    icon: Icons.receipt_long_outlined,
                    iconColor: context.brandColor,
                    iconBg: context.brandSoftBg,
                    title: 'Laju pengeluaran',
                    value: spending == null
                        ? 'Belum dapat dibandingkan'
                        : hidden
                        ? '••••••'
                        : !spending.hasPreviousEntries
                        ? 'Belum ada pembanding'
                        : percent == null
                        ? 'Pembanding bulan lalu Rp 0'
                        : spending.current == spending.previous
                        ? 'Sama dengan bulan lalu'
                        : percent == BigInt.zero
                        ? 'Selisih kurang dari 0,01%'
                        : '$change ${percent.isNegative ? 'lebih rendah' : 'lebih tinggi'}',
                    detail: spending == null
                        ? 'Histori transaksi belum selesai dimuat'
                        : '$comparison${spending.hasPreviousEntries ? '' : '\nBelum ada pengeluaran pada rentang bulan lalu'}',
                    onTap: onSpending,
                  ),
                  Divider(
                    height: 1,
                    indent: 66,
                    endIndent: 16,
                    color: context.dividerColor,
                  ),
                  _InsightRow(
                    id: 'budgets',
                    icon: Icons.donut_large_outlined,
                    iconColor: !hidden && budget != null
                        ? AppColors.warning
                        : AppColors.income,
                    iconBg: !hidden && budget != null
                        ? softTint(AppColors.warning, AppColors.warningLight)
                        : softTint(AppColors.income, AppColors.incomeLight),
                    title: 'Budget perlu perhatian',
                    value: budgets == null
                        ? 'Belum dapat dihitung'
                        : budget == null
                        ? 'Semua budget aman'
                        : '${budget.name} · ${hidden ? '••••••' : '${budget.percent}% terpakai'}',
                    detail: budgets == null
                        ? 'Histori transaksi belum selesai dimuat'
                        : budget == null
                        ? 'Belum ada kategori mendekati batas bulanan'
                        : '${budget.remaining.isNegative ? 'Lewat' : 'Sisa'} ${_money(budget.remaining.abs())}'
                              '${budget.isEstimated ? ' · perkiraan' : ''}'
                              '${budgets.length > 1 ? ' · +${budgets.length - 1} kategori' : ''}',
                    onTap: onBudgets,
                    attention: !hidden && budget != null,
                  ),
                  if (onValuation != null) ...[
                    Divider(
                      height: 1,
                      indent: 66,
                      endIndent: 16,
                      color: context.dividerColor,
                    ),
                    _InsightRow(
                      id: 'valuation',
                      icon: Icons.insights_rounded,
                      iconColor: AppColors.info,
                      iconBg: softTint(AppColors.info, AppColors.infoLight),
                      title: 'Rincian valuasi',
                      value: 'Lihat rincian valuasi',
                      detail: 'Analisis aset, portofolio, dan liabilitas',
                      onTap: onValuation!,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 7, left: 4),
            child: Text(
              insights.provisional
                  ? 'Data lokal · ada perubahan belum tersinkron'
                  : 'Berdasarkan catatan pribadi · IDR',
              style: TextStyle(fontSize: 11, color: context.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightRow extends StatelessWidget {
  final String id, title, value, detail;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final VoidCallback onTap;
  final bool attention;
  const _InsightRow({
    required this.id,
    required this.title,
    required this.value,
    required this.detail,
    required this.icon,
    required this.onTap,
    required this.iconColor,
    required this.iconBg,
    this.attention = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('dashboard_insight_$id'),
    onTap: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTextStyles.tabular,
                    color: attention ? AppColors.warning : context.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.38,
                    fontFeatures: AppTextStyles.tabular,
                    color: context.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: context.textMuted,
            ),
          ),
        ],
      ),
    ),
  );
}
