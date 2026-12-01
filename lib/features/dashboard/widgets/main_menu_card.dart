import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme_ext.dart';
import '../../../app/widgets/shell_management_scope.dart';
import '../../accounts/pages/accounts_page.dart';
import '../../bills/pages/bills_page.dart';
import '../../financial_health/pages/financial_health_page.dart';
import '../../goals/pages/goals_page.dart';
import '../../obligations/pages/obligations_page.dart';
import '../../reports/pages/budget_page.dart';

/// Clean Modern Fintech floating squircle shortcut dock (no bulky outer card).
class MainMenuCard extends StatelessWidget {
  final VoidCallback onNavigateToInvestments;
  final VoidCallback onNavigateToReports;

  const MainMenuCard({
    super.key,
    required this.onNavigateToInvestments,
    required this.onNavigateToReports,
  });

  Widget _buildMenuItem({
    required BuildContext context,
    required String label,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    final isDark = context.isDark;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: context.surface,
                  borderRadius: BorderRadius.circular(17),
                  border: isDark
                      ? Border.all(color: context.borderColor)
                      : null,
                  boxShadow: context.softCardShadow,
                ),
                child: Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: isDark ? 0.18 : 0.11),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      icon,
                      color: isDark
                          ? Color.lerp(iconColor, Colors.white, 0.25)
                          : iconColor,
                      size: 19,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Budget',
                  icon: Icons.pie_chart_outline_rounded,
                  iconColor: const Color(0xFF0B6E4F),
                  onTap: () =>
                      ShellManagementScope.open(context, const BudgetPage()),
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Goals',
                  icon: Icons.track_changes_rounded,
                  iconColor: const Color(0xFF0284C7),
                  onTap: () =>
                      ShellManagementScope.open(context, const GoalsPage()),
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Akun',
                  icon: Icons.account_balance_rounded,
                  iconColor: context.brandColor,
                  onTap: () =>
                      ShellManagementScope.open(context, const AccountsPage()),
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Investasi',
                  icon: Icons.trending_up_rounded,
                  iconColor: const Color(0xFF6D28D9),
                  onTap: onNavigateToInvestments,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Utang',
                  icon: Icons.handshake_outlined,
                  iconColor: const Color(0xFFC92A2A),
                  onTap: () => ShellManagementScope.open(
                    context,
                    const ObligationsPage(),
                  ),
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Finansial',
                  icon: Icons.monitor_heart_outlined,
                  iconColor: const Color(0xFF0D7A4B),
                  onTap: () => ShellManagementScope.open(
                    context,
                    const FinancialHealthPage(),
                  ),
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Laporan',
                  icon: Icons.bar_chart_rounded,
                  iconColor: context.isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF334155),
                  onTap: onNavigateToReports,
                ),
              ),
              Expanded(
                child: _buildMenuItem(
                  context: context,
                  label: 'Tagihan',
                  icon: Icons.event_repeat_rounded,
                  iconColor: const Color(0xFFB45309),
                  onTap: () =>
                      ShellManagementScope.open(context, const BillsPage()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
