import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../app/widgets/shell_management_scope.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_bottom_sheet_scaffold.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_segmented_control.dart';
import '../../../core/widgets/app_toast.dart';
import '../../accounts/pages/accounts_page.dart';
import '../../asset_allocation/pages/asset_allocation_page.dart';
import '../../bills/pages/bills_page.dart';
import '../../cash_flow/pages/cash_flow_page.dart';
import '../../categories/pages/categories_page.dart';
import '../../emergency_funds/pages/emergency_fund_page.dart';
import '../../financial_health/pages/financial_health_page.dart';
import '../../goals/pages/goals_page.dart';
import '../../investments/pages/portfolio_page.dart';
import '../../notifications/widgets/notifications_sheet.dart';
import '../../obligations/pages/obligations_page.dart';
import '../../offline/widgets/offline_mode_sheet.dart';
import '../../reports/pages/budget_page.dart';
import '../../reports/pages/financial_export_page.dart';
import '../../reports/pages/reports_page.dart';
import '../../sync/widgets/sync_conflict_modal.dart';
import '../../sync/widgets/sync_status_sheet.dart';
import '../data/devices_repository.dart';
import '../widgets/time_zone_sheet.dart';
import 'devices_page.dart';
import 'edit_profile_page.dart';
import 'open_source_licenses_page.dart';
import 'security_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  void _openEditProfile(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const EditProfilePage()),
    );
  }

  void _openPage(BuildContext context, Widget page) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _showSyncQueueModal(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AppBottomSheetScaffold(
        title: 'Antrean Sinkronisasi',
        subtitle: state.syncQueue.isEmpty
            ? 'Semua mutasi sudah tersinkron'
            : '${state.pendingSyncCount} mutasi menunggu disinkronkan',
        maxHeightFraction: 0.78,
        contentPadding: EdgeInsets.zero,
        onClose: () => Navigator.of(ctx).pop(),
        footer: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: state.pendingSyncCount > 0 && !state.loading
                ? () async {
                    final session = state.netWorthSessionKey;
                    await state.syncPendingNow();
                    if (!ctx.mounted ||
                        !context.mounted ||
                        session != state.netWorthSessionKey) {
                      return;
                    }
                    Navigator.of(ctx).pop();
                    if (state.dataError == null &&
                        state.pendingSyncCount == 0) {
                      AppToast.showSuccess(context, state.syncFeedbackMessage);
                    } else {
                      AppToast.showWarning(context, state.syncFeedbackMessage);
                    }
                  }
                : null,
            child: const Text('Sinkronkan Semua Sekarang'),
          ),
        ),
        child: state.syncQueue.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: Center(
                  child: Text(
                    'Tidak ada mutasi yang tertunda.',
                    style: TextStyle(color: ctx.textMuted),
                  ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: state.syncQueue.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: ctx.dividerColor),
                itemBuilder: (_, index) {
                  final item = state.syncQueue[index];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      item.isSynced
                          ? Icons.check_circle_rounded
                          : Icons.pending_rounded,
                      color: item.isSynced ? ctx.incomeColor : ctx.warningColor,
                      size: 20,
                    ),
                    title: Text(
                      item.description,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ctx.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      DateFormatter.formatRelativeOrDate(
                        item.timestamp,
                        timeZone: state.timeZone,
                      ),
                      style: TextStyle(
                        fontSize: 11,
                        color: ctx.textMuted,
                      ),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: item.isSynced ? ctx.incomeBg : ctx.warningBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.isSynced ? 'Tersinkron' : 'Menunggu',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: item.isSynced
                              ? ctx.incomeColor
                              : ctx.warningColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final isDark = context.isDark;
    final incomeTint = isDark ? const Color(0xFF34D399) : AppColors.income;
    final expenseTint = isDark ? const Color(0xFFF87171) : AppColors.expense;
    final investTint = isDark ? const Color(0xFFA78BFA) : AppColors.investment;
    final warningTint = isDark ? const Color(0xFFFBBF24) : AppColors.warning;

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(title: const Text('Lainnya & Pengaturan')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. User Profile Card
              Container(
                decoration: context.cardDecoration(radius: 24),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openEditProfile(context),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [
                                  AppColors.primaryDark,
                                  AppColors.primaryLight,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.22,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                state.userName.isNotEmpty
                                    ? state.userName
                                          .split(' ')
                                          .where((e) => e.isNotEmpty)
                                          .map((e) => e[0])
                                          .take(2)
                                          .join()
                                    : 'U',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  state.userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  state.userEmail,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.brandSoftBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${state.household.type.emoji} ${state.household.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: context.brandSoftFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.edit_outlined,
                              color: context.brandColor,
                            ),
                            tooltip: 'Ubah Profil',
                            onPressed: () => _openEditProfile(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 2. Quick Access Grid (4 most-used tools)
              Row(
                children: [
                  Expanded(
                    child: _QuickShortcutTile(
                      icon: Icons.bar_chart_rounded,
                      color: context.brandColor,
                      bgColor: context.brandSoftBg,
                      label: 'Laporan',
                      onTap: () => _openPage(context, const ReportsPage()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickShortcutTile(
                      icon: Icons.savings_rounded,
                      color: incomeTint,
                      bgColor: isDark
                          ? incomeTint.withValues(alpha: 0.16)
                          : AppColors.incomeLight,
                      label: 'Budget',
                      onTap: () => _openPage(context, const BudgetPage()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickShortcutTile(
                      icon: Icons.trending_up_rounded,
                      color: investTint,
                      bgColor: isDark
                          ? investTint.withValues(alpha: 0.16)
                          : AppColors.investmentLight,
                      label: 'Investasi',
                      onTap: () => _openPage(context, const PortfolioPage()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickShortcutTile(
                      icon: Icons.event_repeat_rounded,
                      color: warningTint,
                      bgColor: isDark
                          ? warningTint.withValues(alpha: 0.16)
                          : AppColors.warningLight,
                      label: 'Tagihan',
                      onTap: () => _openPage(context, const BillsPage()),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // 3. Perencanaan & Komitmen
              const _SectionHeader(title: 'Perencanaan & Komitmen'),
              _MenuCard(
                children: [
                  _MenuTile(
                    icon: Icons.savings_rounded,
                    title: 'Budget & Perencanaan',
                    subtitle: 'Pantau batas pengeluaran bulanan & tahunan',
                    onTap: () => _openPage(context, const BudgetPage()),
                  ),
                  _MenuTile(
                    icon: Icons.flag_rounded,
                    title: 'Goal & Target',
                    subtitle: 'Target tabungan pribadi dan rumah tangga',
                    onTap: () => _openPage(context, const GoalsPage()),
                  ),
                  _MenuTile(
                    icon: Icons.health_and_safety_rounded,
                    title: 'Dana Darurat',
                    subtitle: 'Kebutuhan wajib dan cakupan dana likuid',
                    onTap: () => _openPage(context, const EmergencyFundPage()),
                  ),
                  _MenuTile(
                    icon: Icons.event_repeat_rounded,
                    title: 'Tagihan & Jadwal',
                    subtitle: 'Jatuh tempo, pengingat, dan pembayaran',
                    onTap: () => _openPage(context, const BillsPage()),
                  ),
                  _MenuTile(
                    icon: Icons.handshake_rounded,
                    title: 'Utang & Piutang',
                    subtitle: 'Pokok, cicilan, bunga, dan pelunasan',
                    onTap: () => _openPage(context, const ObligationsPage()),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 4. Analisis & Kekayaan
              const _SectionHeader(title: 'Analisis & Kekayaan'),
              _MenuCard(
                children: [
                  _MenuTile(
                    icon: Icons.bar_chart_rounded,
                    title: 'Laporan & Analisis',
                    subtitle: 'Grafik arus kas & rincian kategori',
                    onTap: () => _openPage(context, const ReportsPage()),
                  ),
                  _MenuTile(
                    icon: Icons.timeline_rounded,
                    title: 'Proyeksi Arus Kas',
                    subtitle: 'Komitmen mendatang & simulasi likuiditas',
                    onTap: () => _openPage(context, const CashFlowPage()),
                  ),
                  _MenuTile(
                    icon: Icons.monitor_heart_rounded,
                    title: 'Indikator Keuangan',
                    subtitle: 'Skor tabungan, likuiditas, dan beban utang',
                    onTap: () =>
                        _openPage(context, const FinancialHealthPage()),
                  ),
                  _MenuTile(
                    icon: Icons.pie_chart_rounded,
                    title: 'Alokasi Aset',
                    subtitle: 'Komposisi kelas aset, target, dan konsentrasi',
                    onTap: () =>
                        _openPage(context, const AssetAllocationPage()),
                  ),
                  _MenuTile(
                    icon: Icons.trending_up_rounded,
                    title: 'Portofolio Investasi',
                    subtitle: 'Saham, kripto, reksa dana, & emas',
                    onTap: () => _openPage(context, const PortfolioPage()),
                  ),
                  _MenuTile(
                    icon: Icons.file_download_rounded,
                    title: 'Ekspor & Rekonsiliasi',
                    subtitle: 'Excel, backup, dan pencocokan saldo',
                    onTap: () =>
                        _openPage(context, const FinancialExportPage()),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 5. Kelola Data
              const _SectionHeader(title: 'Kelola Data'),
              _MenuCard(
                children: [
                  _MenuTile(
                    icon: Icons.account_balance_rounded,
                    title: 'Kelola Akun & Kantong (Pockets)',
                    subtitle: 'Rekening bank, dompet, dan sub-kantong',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ShellManagementScope.open(context, const AccountsPage());
                    },
                  ),
                  _MenuTile(
                    icon: Icons.category_rounded,
                    title: 'Kelola Kategori Transaksi',
                    subtitle:
                        '${state.categories.length} kategori pemasukan & pengeluaran',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ShellManagementScope.open(
                        context,
                        const CategoriesPage(),
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 6. Pusat Sinkronisasi
              const _SectionHeader(title: 'Sinkronisasi & Data'),
              _MenuCard(
                children: [
                  if (kDebugMode)
                    SwitchListTile(
                      value: state.isOfflineMode,
                      activeThumbColor: warningTint,
                      title: Text(
                        'Simulasi Mode Offline',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'Mode uji offline — simpan lokal dan sinkronkan nanti.',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.textSecondary,
                        ),
                      ),
                      onChanged: (val) {
                        state.toggleOfflineMode();
                        if (state.isOfflineMode) {
                          OfflineModeSheet.show(context);
                        }
                      },
                    ),
                  _MenuTile(
                    icon: Icons.cloud_sync_rounded,
                    iconColor: state.pendingSyncCount > 0
                        ? warningTint
                        : context.brandColor,
                    title: 'Pusat Sinkronisasi',
                    subtitle: state.pendingSyncCount > 0
                        ? '${state.pendingSyncCount} mutasi menunggu sinkronisasi'
                        : 'Semua data tersinkron dengan server',
                    onTap: () => state.syncStatus.entries.isNotEmpty
                        ? SyncStatusSheet.show(context)
                        : _showSyncQueueModal(context, state),
                  ),
                  if (state.conflictCount > 0)
                    _MenuTile(
                      icon: Icons.sync_problem_rounded,
                      iconColor: warningTint,
                      title: 'Resolusi Konflik Data',
                      subtitle: '${state.conflictCount} konflik perlu ditinjau',
                      onTap: () => SyncConflictModal.show(context),
                    ),
                ],
              ),

              const SizedBox(height: 20),

              // 7. Akun, Preferensi & Keamanan
              const _SectionHeader(title: 'Preferensi & Keamanan'),
              _MenuCard(
                children: [
                  Padding(
                    key: const ValueKey('settings_theme_mode'),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: context.brandSoftBg,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                switch (state.themeMode) {
                                  ThemeMode.dark => Icons.dark_mode_rounded,
                                  ThemeMode.light => Icons.light_mode_rounded,
                                  ThemeMode.system =>
                                    Icons.brightness_auto_rounded,
                                },
                                color: context.brandSoftFg,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Tampilan Aplikasi',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    switch (state.themeMode) {
                                      ThemeMode.dark => 'Mode Gelap aktif',
                                      ThemeMode.light => 'Mode Terang aktif',
                                      ThemeMode.system =>
                                        'Mengikuti tema perangkat',
                                    },
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        AppSegmentedControl<ThemeMode>(
                          selectedValue: state.themeMode,
                          onChanged: state.setThemeMode,
                          options: const [
                            AppSegmentOption(
                              key: ValueKey('theme_mode_system'),
                              value: ThemeMode.system,
                              label: 'Sistem',
                            ),
                            AppSegmentOption(
                              key: ValueKey('theme_mode_light'),
                              value: ThemeMode.light,
                              label: 'Terang',
                            ),
                            AppSegmentOption(
                              key: ValueKey('theme_mode_dark'),
                              value: ThemeMode.dark,
                              label: 'Gelap',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _MenuTile(
                    key: const ValueKey('settings_time_zone'),
                    icon: Icons.schedule_rounded,
                    title: 'Zona waktu',
                    subtitle: state.timeZone.label,
                    onTap: () => TimeZoneSheet.show(context),
                  ),
                  _MenuTile(
                    icon: Icons.security_rounded,
                    title: 'Keamanan & Sesi',
                    subtitle: 'Kunci biometrik, ingat saya, & sesi aktif',
                    onTap: () => _openPage(
                      context,
                      SecurityPage(auth: state.auth, onLogout: state.logout),
                    ),
                  ),
                  _MenuTile(
                    icon: Icons.devices_rounded,
                    title: 'Perangkat Terdaftar',
                    subtitle: 'Lihat perangkat yang terhubung ke akun Anda',
                    onTap: () => _openPage(
                      context,
                      DevicesPage(
                        repository: DevicesRepository(
                          client: state.auth.client,
                        ),
                        onBeforeLoad:
                            state.isOfflineMode || state.repository == null
                            ? null
                            : () async {
                                await state.repository!.registerCurrentDevice();
                              },
                      ),
                    ),
                  ),
                  _MenuTile(
                    icon: Icons.notifications_rounded,
                    title: 'Notifikasi & Peringatan',
                    subtitle: 'Notifikasi grup & pengingat budget',
                    onTap: () => NotificationsSheet.show(context),
                  ),
                  _MenuTile(
                    icon: Icons.auto_stories_rounded,
                    title: 'Panduan Aplikasi',
                    subtitle: 'Pengenalan fitur Vesper',
                    onTap: () => state.showOnboarding(),
                  ),
                  _MenuTile(
                    icon: Icons.description_rounded,
                    title: 'Lisensi sumber terbuka',
                    subtitle: 'Daftar lisensi pustaka pihak ketiga',
                    onTap: () =>
                        _openPage(context, const OpenSourceLicensesPage()),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 8. Logout
              Container(
                decoration: BoxDecoration(
                  color: context.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: expenseTint.withValues(alpha: isDark ? 0.35 : 0.22),
                  ),
                  boxShadow: context.softCardShadow,
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: ListTile(
                    leading: Icon(
                      Icons.logout_rounded,
                      color: expenseTint,
                    ),
                    title: Text(
                      'Logout',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: expenseTint,
                      ),
                    ),
                    subtitle: Text(
                      'Akhiri sesi di perangkat ini',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.textSecondary,
                      ),
                    ),
                    onTap: () async {
                      final confirmed = await AppConfirmDialog.showDestructive(
                        context,
                        title: 'Keluar dari akun?',
                        message:
                            'Sesi akan berakhir. Data lokal tetap tersimpan di perangkat ini hingga Anda login kembali.',
                        confirmLabel: 'Logout',
                      );
                      if (!confirmed || !context.mounted) return;
                      var failed = false;
                      try {
                        await state.logout();
                      } catch (_) {
                        failed = true;
                      }
                      if (!context.mounted) return;
                      if (failed) {
                        AppToast.showWarning(
                          context,
                          'Sesi lokal dihapus. Pencabutan sesi server tidak dapat dikonfirmasi.',
                        );
                      } else {
                        AppToast.showSuccess(
                          context,
                          'Anda telah logout. Silakan login kembali.',
                        );
                      }
                    },
                  ),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 9),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: context.textSecondary,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final List<Widget> children;
  const _MenuCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: context.cardDecoration(radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Divider(height: 1, indent: 60, color: context.dividerColor),
            ],
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuTile({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tint = iconColor ?? context.brandColor;
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: context.isDark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: tint, size: 19),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: context.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: context.textSecondary),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.textMuted,
      ),
      onTap: onTap,
    );
  }
}

class _QuickShortcutTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bgColor;
  final String label;
  final VoidCallback onTap;

  const _QuickShortcutTile({
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: context.cardDecoration(radius: 18),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 19, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
