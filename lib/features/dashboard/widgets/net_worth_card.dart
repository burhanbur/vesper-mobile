import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/shell_management_scope.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../accounts/pages/accounts_page.dart';
import '../models/dashboard_balance_view.dart';

class NetWorthCard extends StatelessWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final isHidden = state.isBalanceHidden;
    final view = state.dashboardBalanceView;
    final balance = state.dashboardBalance;
    final netSavings = state.monthIncome - state.monthExpense;
    final isDeficit = netSavings < 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDark.withValues(
                alpha: isDark ? 0.5 : 0.30,
              ),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: AppColors.accent.withValues(alpha: isDark ? 0.08 : 0.10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF06241E),
                  Color(0xFF0D4437),
                  Color(0xFF156652),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                ShellManagementScope.open(context, const AccountsPage());
              },
              splashColor: Colors.white.withValues(alpha: 0.08),
              highlightColor: Colors.white.withValues(alpha: 0.04),
              child: Stack(
                children: [
                  // Soft radial emerald spotlight top-right
                  Positioned(
                    right: -40,
                    top: -45,
                    child: IgnorePointer(
                      child: Container(
                        width: 180,
                        height: 180,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.accent.withValues(alpha: 0.28),
                              AppColors.accent.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Subtle glass ring bottom-left
                  Positioned(
                    left: -35,
                    bottom: -45,
                    child: IgnorePointer(
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.08),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Content
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top bar: Balance scope selector + Eye toggle + Akun pill
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: AppColors.sageMuted,
                                        backgroundColor: Colors.white
                                            .withValues(alpha: 0.09),
                                        minimumSize: const Size(48, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _selectView(context, state),
                                      child: Wrap(
                                        spacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            view.label,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.expand_more_rounded,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    style: IconButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                    ),
                                    tooltip: isHidden
                                        ? 'Tampilkan saldo'
                                        : 'Sembunyikan saldo',
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      state.toggleHideBalance();
                                    },
                                    icon: Icon(
                                      isHidden
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      semanticLabel: isHidden
                                          ? 'Tampilkan saldo'
                                          : 'Sembunyikan saldo',
                                      color: AppColors.sageMuted,
                                      size: 19,
                                    ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    view.description,
                                    style: const TextStyle(
                                      color: AppColors.sageMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Akun',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(width: 1),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 13,
                                          color: Colors.white70,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Hero Balance Figure (Bold Fintech Focal Point)
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            isHidden
                                ? 'Rp •••••••••'
                                : CurrencyFormatter.formatRupiah(balance),
                            style: AppTextStyles.heroMoney(fontSize: 30),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Frosted Glass Cashflow Panel
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.11),
                              width: 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  // Pemasukan
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: AppColors.accent.withValues(
                                              alpha: 0.22,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.arrow_downward_rounded,
                                            color: Color(0xFF6EE7B7),
                                            size: 16,
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Pemasukan',
                                                style: TextStyle(
                                                  color: AppColors.sageMuted,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                isHidden
                                                    ? '••••••'
                                                    : CurrencyFormatter.formatRupiah(
                                                        state.monthIncome,
                                                        withSign: true,
                                                        isIncome: true,
                                                      ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTextStyles.money(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  Container(
                                    width: 1,
                                    height: 28,
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                  const SizedBox(width: 12),

                                  // Pengeluaran
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: const Color(
                                              0xFFF87171,
                                            ).withValues(alpha: 0.22),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.arrow_upward_rounded,
                                            color: Color(0xFFFCA5A5),
                                            size: 16,
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Pengeluaran',
                                                style: TextStyle(
                                                  color: AppColors.sageMuted,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                isHidden
                                                    ? '••••••'
                                                    : CurrencyFormatter.formatRupiah(
                                                        state.monthExpense,
                                                        withSign: true,
                                                        isExpense: true,
                                                      ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTextStyles.money(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                              const SizedBox(height: 9),
                              SizedBox(
                                key: const ValueKey('dashboard_month_balance'),
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 12,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isDeficit
                                                ? const Color(0xFFFCA5A5)
                                                : const Color(0xFF6EE7B7),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: Text(
                                            isDeficit
                                                ? 'Defisit Bulan ini'
                                                : 'Surplus Bulan ini',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: AppColors.sageMuted,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      isHidden
                                          ? '••••••'
                                          : CurrencyFormatter.formatRupiah(
                                              netSavings,
                                              withSign: true,
                                            ),
                                      style: AppTextStyles.money(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: isDeficit
                                            ? const Color(0xFFFCA5A5)
                                            : const Color(0xFF6EE7B7),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _selectView(BuildContext context, AppState state) async {
    final selected = await showModalBottomSheet<DashboardBalanceView>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tampilkan', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              for (final view in DashboardBalanceView.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  leading: Icon(view.icon),
                  title: Text(view.label),
                  subtitle: Text(view.description),
                  selected: view == state.dashboardBalanceView,
                  trailing: view == state.dashboardBalanceView
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : const Icon(Icons.radio_button_unchecked_rounded),
                  onTap: () => Navigator.pop(context, view),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    try {
      state.selectDashboardBalanceView(selected);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilihan belum berhasil disimpan. Silakan coba lagi.'),
        ),
      );
    }
  }
}
