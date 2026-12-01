import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/dashboard/pages/dashboard_page.dart';
import '../../features/household/widgets/household_unavailable_view.dart';
import '../../features/investments/pages/portfolio_page.dart';

import '../../features/reports/pages/reports_page.dart';
import '../../features/settings/pages/settings_page.dart';
import '../../features/transactions/models/transaction.dart';
import '../../features/transactions/pages/transactions_page.dart';
import '../../features/transactions/widgets/add_transaction_modal.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme_ext.dart';
import 'shell_management_scope.dart';
import 'app_lock_gate.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  final _managementNavigatorKey = GlobalKey<NavigatorState>();
  bool _managementOpen = false;

  void _openManagementPage(Widget page) {
    setState(() => _managementOpen = true);
    _managementNavigatorKey.currentState!
        .push<void>(MaterialPageRoute<void>(builder: (_) => page))
        .then((_) {
          if (mounted) {
            setState(() {
              _managementOpen = _managementNavigatorKey.currentState!.canPop();
            });
          }
        });
  }

  void _onTabSelected(int index) {
    _managementNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _managementOpen = false;
      _currentIndex = index;
    });
  }

  void _showQuickActionSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: 28,
        ),
        decoration: BoxDecoration(
          color: ctx.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: ctx.borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Aksi Cepat',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: ctx.textPrimary,
              ),
            ),
            const SizedBox(height: 16),

            // 4 Quick Action items
            _buildActionItem(
              ctx,
              icon: Icons.remove_circle_outline_rounded,
              color: ctx.expenseColor,
              bgColor: ctx.expenseBg,
              title: 'Catat Pengeluaran',
              subtitle: 'Makan, belanja, tagihan & kebutuhan harian',
              onTap: () {
                Navigator.of(ctx).pop();
                AddTransactionModal.show(
                  context,
                  initialType: TransactionType.expense,
                );
              },
            ),
            const SizedBox(height: 10),
            _buildActionItem(
              ctx,
              icon: Icons.add_circle_outline_rounded,
              color: ctx.incomeColor,
              bgColor: ctx.incomeBg,
              title: 'Catat Pemasukan',
              subtitle: 'Gaji, bonus, side income & dividen',
              onTap: () {
                Navigator.of(ctx).pop();
                AddTransactionModal.show(
                  context,
                  initialType: TransactionType.income,
                );
              },
            ),
            const SizedBox(height: 10),
            _buildActionItem(
              ctx,
              icon: Icons.swap_horiz_rounded,
              color: ctx.infoColor,
              bgColor: ctx.infoBg,
              title: 'Transfer / Bayar kartu kredit',
              subtitle: 'Pindah uang atau bayar tagihan kartu dari rekening',
              onTap: () {
                Navigator.of(ctx).pop();
                AddTransactionModal.show(
                  context,
                  initialType: TransactionType.transfer,
                );
              },
            ),
            const SizedBox(height: 10),
            _buildActionItem(
              ctx,
              icon: Icons.trending_up_rounded,
              color: ctx.investColor,
              bgColor: ctx.investBg,
              title: 'Lihat Portofolio',
              subtitle: 'Portofolio, transaksi, dividen & harga manual',
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const PortfolioPage(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionItem(
    BuildContext ctx, {
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final isDark = ctx.isDark;
    return Material(
      color: ctx.surfaceVariant,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isDark ? color.withValues(alpha: 0.18) : bgColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: isDark
                      ? Color.lerp(color, Colors.white, 0.22)
                      : color,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ctx.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ctx.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: ctx.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(
        onNavigateToTransactions: () => _onTabSelected(1),
        onNavigateToInvestments: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => const PortfolioPage(),
            ),
          );
        },
        onNavigateToReports: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (context) => const ReportsPage()),
          );
        },
        onNavigateToHousehold: () => _onTabSelected(2),
      ),
      const TransactionsPage(),
      const HouseholdUnavailableView(),
      const SettingsPage(),
    ];

    return Scaffold(
      backgroundColor: context.bg,
      body: Stack(
        children: [
          Offstage(
            offstage: _managementOpen,
            child: ShellManagementScope(
              openPage: _openManagementPage,
              child: IndexedStack(index: _currentIndex, children: pages),
            ),
          ),
          Offstage(
            offstage: !_managementOpen,
            child: NavigatorPopHandler<Object?>(
              enabled: _managementOpen,
              onPopWithResult: (_) {
                if (AppLockScope.maybeOf(context)?.blocksContent ?? false) {
                  return;
                }
                _managementNavigatorKey.currentState!.pop();
              },
              child: ShellManagementScope(
                openPage: _openManagementPage,
                child: Navigator(
                  key: _managementNavigatorKey,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Container(
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(28),
              border: context.isDark
                  ? Border.all(color: context.borderColor)
                  : null,
              boxShadow: context.isDark
                  ? const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ]
                  : const [
                      BoxShadow(
                        color: Color(0x140F172A),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                      BoxShadow(
                        color: Color(0x080F172A),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // Tab 1: Beranda
                    _buildNavButton(
                      index: 0,
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_filled,
                      label: 'Beranda',
                    ),

                    // Tab 2: Transaksi
                    _buildNavButton(
                      index: 1,
                      icon: Icons.receipt_outlined,
                      activeIcon: Icons.receipt_rounded,
                      label: 'Transaksi',
                    ),

                    // Center Sleek Squircle Gradient FAB (+)
                    Semantics(
                      label: 'Aksi cepat',
                      button: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF0C4A3C),
                                AppColors.accent,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: const ValueKey('shell_quick_action'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                AddTransactionModal.show(context);
                              },
                              onLongPress: () {
                                HapticFeedback.mediumImpact();
                                _showQuickActionSheet(context);
                              },
                              child: const SizedBox(
                                width: 50,
                                height: 50,
                                child: Center(
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Tab 3: Grup
                    _buildNavButton(
                      index: 2,
                      icon: Icons.groups_outlined,
                      activeIcon: Icons.groups_rounded,
                      label: 'Grup',
                    ),

                    // Tab 4: Lainnya
                    _buildNavButton(
                      index: 3,
                      icon: Icons.grid_view_outlined,
                      activeIcon: Icons.grid_view_rounded,
                      label: 'Lainnya',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavButton({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isSelected = _currentIndex == index;
    final activeColor = context.brandColor;
    final inactiveColor = context.textMuted;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              _onTabSelected(index);
            },
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: isSelected ? 42 : 32,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? context.brandSoftBg
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isSelected ? activeIcon : icon,
                      color: isSelected ? activeColor : inactiveColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? activeColor : inactiveColor,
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
}
