import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../app/widgets/app_header.dart';
import '../../../app/widgets/shell_management_scope.dart';
import '../../../database/transaction_query.dart';
import '../../accounts/pages/account_detail_page.dart';
import '../../accounts/pages/accounts_page.dart';
import '../../accounts/widgets/account_card.dart';
import '../../bills/pages/bills_page.dart';
import '../../reports/pages/budget_page.dart';
import '../../transactions/widgets/transaction_item_tile.dart';
import '../widgets/dashboard_insights_panel.dart';
import '../widgets/main_menu_card.dart';
import '../widgets/net_worth_card.dart';
import '../widgets/offline_banner.dart';
import 'net_worth_assessment_page.dart';

class DashboardPage extends StatelessWidget {
  final VoidCallback onNavigateToTransactions;
  final VoidCallback onNavigateToInvestments;
  final VoidCallback onNavigateToReports;
  final VoidCallback onNavigateToHousehold;

  const DashboardPage({
    super.key,
    required this.onNavigateToTransactions,
    required this.onNavigateToInvestments,
    required this.onNavigateToReports,
    required this.onNavigateToHousehold,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final isHidden = state.isBalanceHidden;
    final accounts = state.accounts;
    final transactions = state
        .transactionPage(const TransactionQuery(limit: 5))
        .items;

    return Scaffold(
      backgroundColor: context.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: context.brandColor,
          onRefresh: () async {
            if (!state.isOfflineMode) {
              await state.syncPendingNow();
            }
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top App Header
                AppHeader(onHouseholdTap: onNavigateToHousehold),

                // Offline Mode Banner
                const OfflineBanner(),

                // Signature Luxury Hero Balance Card
                const NetWorthCard(),

                const SizedBox(height: 8),

                // Floating Clean Fintech Squircle Shortcut Dock
                MainMenuCard(
                  onNavigateToInvestments: onNavigateToInvestments,
                  onNavigateToReports: onNavigateToReports,
                ),

                // Sekilas Insights Card
                DashboardInsightsPanel(
                  insights: state.dashboardInsights,
                  hidden: isHidden,
                  onBills: () =>
                      ShellManagementScope.open(context, const BillsPage()),
                  onSpending: onNavigateToReports,
                  onBudgets: () =>
                      ShellManagementScope.open(context, const BudgetPage()),
                  onValuation: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NetWorthAssessmentPage(),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Akun & Rekening (Horizontal Wallet Carousel)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 16,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Akun & Rekening',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            ShellManagementScope.open(
                              context,
                              const AccountsPage(),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            child: Text(
                              'Lihat semua',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: context.brandSoftFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: context.cardDecoration(radius: 20),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: context.surfaceVariant,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.account_balance_wallet_outlined,
                              color: context.textMuted,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Belum ada akun',
                              style: TextStyle(
                                color: context.textSecondary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final account in accounts)
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: AccountCard(
                              key: ValueKey('dashboard_account_${account.id}'),
                              account: account,
                              onTap: () => ShellManagementScope.open(
                                context,
                                AccountDetailPage(
                                  accountId: account.id,
                                  onSettings: () =>
                                      AccountsPage.showAccountSettings(
                                        context,
                                        state.getAccountById(account.id) ??
                                            account,
                                      ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                const SizedBox(height: 12),

                // Transaksi Terbaru
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 16,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Transaksi Terbaru',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        InkWell(
                          onTap: onNavigateToTransactions,
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            child: Text(
                              'Lihat semua',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: context.brandSoftFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Transactions Borderless Elevated Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    decoration: context.cardDecoration(radius: 22),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(22),
                      clipBehavior: Clip.antiAlias,
                      child: transactions.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 28,
                                horizontal: 24,
                              ),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: context.surfaceVariant,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Icon(
                                        Icons.receipt_long_outlined,
                                        color: context.textMuted,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Belum ada transaksi',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: context.textPrimary,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Catat transaksi pertama Anda',
                                      style: TextStyle(
                                        color: context.textMuted,
                                        fontSize: 12,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: transactions.length,
                              separatorBuilder: (context, index) => Divider(
                                height: 1,
                                color: context.dividerColor,
                                indent: 64,
                                endIndent: 16,
                              ),
                              itemBuilder: (context, index) {
                                return TransactionItemTile(
                                  transaction: transactions[index],
                                  isCompact: true,
                                );
                              },
                            ),
                    ),
                  ),
                ),

                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
