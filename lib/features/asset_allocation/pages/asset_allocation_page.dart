import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/currency_formatter.dart';
import '../data/asset_allocation_repository.dart';
import '../data/asset_allocation_controller.dart';

class AssetAllocationPage extends StatefulWidget {
  const AssetAllocationPage({super.key});
  @override
  State<AssetAllocationPage> createState() => _AssetAllocationPageState();
}

class _AssetAllocationPageState extends State<AssetAllocationPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  AssetAllocationController? controller;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context), source = state.repository;
    if (source == null ||
        state.currentUserId.isEmpty ||
        state.currentUserId != source.userId) {
      controller?.dispose();
      controller = null;
    } else if (!identical(controller?.repository.source, source)) {
      controller?.dispose();
      controller = AssetAllocationController(
        AssetAllocationRepository(source),
        () =>
            mounted &&
            identical(state.repository, source) &&
            state.currentUserId == source.userId,
      )..addListener(changed);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    controller?.dispose();
    super.dispose();
  }

  IconData _classIcon(String? assetClass) {
    switch (assetClass) {
      case 'CASH':
        return Icons.account_balance_wallet_rounded;
      case 'RECEIVABLE':
        return Icons.handshake_rounded;
      case 'STOCK':
        return Icons.trending_up_rounded;
      case 'MUTUAL_FUND':
        return Icons.pie_chart_rounded;
      case 'CRYPTO':
        return Icons.currency_bitcoin_rounded;
      case 'BOND':
        return Icons.account_balance_rounded;
      case 'GOLD':
        return Icons.monetization_on_rounded;
      case 'OTHER':
        return Icons.category_rounded;
      default:
        return Icons.help_rounded;
    }
  }

  Color _classColor(String? assetClass) {
    switch (assetClass) {
      case 'CASH':
        return AppColors.primary;
      case 'RECEIVABLE':
        return const Color(0xFF0891B2);
      case 'STOCK':
        return const Color(0xFF2563EB);
      case 'MUTUAL_FUND':
        return const Color(0xFF7C3AED);
      case 'CRYPTO':
        return const Color(0xFFEA580C);
      case 'BOND':
        return const Color(0xFF0D9488);
      case 'GOLD':
        return const Color(0xFFD97706);
      case 'OTHER':
        return const Color(0xFF64748B);
      default:
        return AppColors.textMuted;
    }
  }

  Future<void> configure() async {
    final active = controller!, saved = active.repository.targets;
    final fields = {
      for (final kind in allocationClasses)
        kind: TextEditingController(text: saved?[kind] ?? '0.00'),
    };
    String? error;
    try {
      final route = ModalBottomSheetRoute<void>(
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 8),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Target alokasi pribadi',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Builder(
                              builder: (_) {
                                var totalBp = BigInt.zero;
                                var hasInvalid = false;
                                for (final kind in allocationClasses) {
                                  final raw = fields[kind]!.text
                                      .trim()
                                      .replaceAll(',', '.');
                                  if (raw.isEmpty) continue;
                                  final match = RegExp(
                                    r'^(\d+)(?:\.(\d{0,2}))?$',
                                  ).firstMatch(raw);
                                  if (match == null) {
                                    hasInvalid = true;
                                  } else {
                                    final whole = BigInt.parse(match.group(1)!);
                                    final frac = BigInt.parse(
                                      (match.group(2) ?? '').padRight(2, '0'),
                                    );
                                    totalBp += whole * BigInt.from(100) + frac;
                                  }
                                }
                                final exact =
                                    !hasInvalid &&
                                    totalBp == BigInt.from(10000);
                                final whole = totalBp ~/ BigInt.from(100);
                                final frac = (totalBp % BigInt.from(100))
                                    .toString()
                                    .padLeft(2, '0');
                                final tone = exact
                                    ? AppColors.income
                                    : (hasInvalid ||
                                          totalBp > BigInt.from(10000))
                                    ? AppColors.expense
                                    : AppColors.warning;
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 14),
                                  decoration: BoxDecoration(
                                    color: tone.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: tone.withValues(alpha: 0.28),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        exact
                                            ? Icons.check_circle_rounded
                                            : Icons.pie_chart_rounded,
                                        size: 18,
                                        color: tone,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Total target: $whole.$frac% / 100%',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: tone,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        exact ? 'Pas' : 'Harus tepat 100%',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: tone,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            for (final kind in allocationClasses)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: TextField(
                                  controller: fields[kind],
                                  onChanged: (_) => update(() {}),
                                  keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: '${allocationLabels[kind]} (%)',
                                    labelStyle: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: AppColors.primary,
                                        width: 1.5,
                                      ),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  error!,
                                  style: TextStyle(
                                    color: Theme.of(ctx).colorScheme.error,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Batal'),
                            ),
                          ),
                          if (saved != null) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                if (active.saveTargets(null)) {
                                  Navigator.pop(ctx);
                                } else {
                                  update(() => error = active.error);
                                }
                              },
                              child: const Text(
                                'Hapus target',
                                style: TextStyle(color: AppColors.expense),
                              ),
                            ),
                          ],
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                if (active.saveTargets({
                                  for (final e in fields.entries) e.key: e.value.text.trim(),
                                })) {
                                  Navigator.pop(ctx);
                                } else {
                                  update(() => error = active.error);
                                }
                              },
                              child: const Text('Simpan target'),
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
      await Navigator.of(context).push(route);
      await route.completed;
    } finally {
      for (final field in fields.values) {
        field.dispose();
      }
    }
    if (mounted && identical(controller, active)) setState(() {});
  }

  Future<void> _configureAccountClasses() async {
    final active = controller;
    if (active == null) return;
    final state = AppStateScope.of(context);
    final repo = state.repository;
    final parentIds = state.accounts
        .map((a) => a.parentAccountId)
        .whereType<String>()
        .toSet();
    final eligibleAccounts = state.accounts.where((a) {
      if (!a.isVisible || !a.isIncludeTotal || a.isCreditCard) return false;
      if (parentIds.contains(a.id)) return false;
      if (a.ownerUserId.isNotEmpty &&
          state.currentUserId.isNotEmpty &&
          a.ownerUserId != state.currentUserId) {
        return false;
      }
      if (repo != null && repo.isMappedObligationAccount(a.id)) return false;
      return true;
    }).toList();

    final selections = <String, String>{
      for (final a in eligibleAccounts)
        a.id: allocationClasses.contains(a.effectiveAssetClass)
            ? a.effectiveAssetClass
            : 'CASH',
    };
    var saving = false;

    final savedAny = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Atur kelas aset akun',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Pilih kelas aset untuk setiap akun Anda.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: saving ? null : () => Navigator.pop(ctx),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: eligibleAccounts.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Belum ada akun pribadi aktif yang masuk total alokasi aset.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                            itemCount: eligibleAccounts.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final acc = eligibleAccounts[index];
                              final currentVal = selections[acc.id] ?? 'CASH';
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant.withValues(
                                    alpha: 0.45,
                                  ),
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
                                            state.accountDisplayName(acc),
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textPrimary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          state.isBalanceHidden
                                              ? '••••••'
                                              : CurrencyFormatter.formatRupiah(
                                                  acc.balance,
                                                ),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<String>(
                                      key: ValueKey(
                                        'allocation_account_class_${acc.id}',
                                      ),
                                      initialValue: currentVal,
                                      isDense: true,
                                      decoration: InputDecoration(
                                        filled: true,
                                        fillColor: Colors.white,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          borderSide: const BorderSide(
                                            color: AppColors.border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          borderSide: const BorderSide(
                                            color: AppColors.border,
                                          ),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                      ),
                                      items: [
                                        for (final kind in allocationClasses)
                                          DropdownMenuItem<String>(
                                            value: kind,
                                            child: Row(
                                              children: [
                                                Icon(
                                                  _classIcon(kind),
                                                  size: 16,
                                                  color: _classColor(kind),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  allocationLabels[kind] ??
                                                      kind,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                      onChanged: saving
                                          ? null
                                          : (val) {
                                              if (val != null) {
                                                setModalState(
                                                  () =>
                                                      selections[acc.id] = val,
                                                );
                                              }
                                            },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: saving || eligibleAccounts.isEmpty
                                ? null
                                : () async {
                                    setModalState(() => saving = true);
                                    var changedCount = 0;
                                    try {
                                      for (final acc in eligibleAccounts) {
                                        final picked =
                                            selections[acc.id] ?? 'CASH';
                                        if (picked != acc.effectiveAssetClass) {
                                          await state.updateAccount(
                                            accountId: acc.id,
                                            assetClass: picked,
                                          );
                                          changedCount++;
                                        }
                                      }
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx, changedCount > 0);
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        setModalState(() => saving = false);
                                      }
                                    }
                                  },
                            child: Text(
                              saving ? 'Menyimpan…' : 'Simpan kelas',
                            ),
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

    if (savedAny == true && mounted && identical(controller, active)) {
      if (state.isOfflineMode) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Kelas aset akun disimpan lokal. Sinkronkan saat online untuk memperbarui Alokasi Aset.',
            ),
          ),
        );
      } else {
        try {
          await state.syncPendingNow();
        } catch (_) {}
        if (mounted && identical(controller, active)) {
          await active.refresh();
        }
      }
    }
  }

  Widget bar(String? percent, bool hidden, [Color? color]) {
    if (hidden || percent == null) return const SizedBox.shrink();
    final weight = allocationMinor(percent).toInt();
    final activeColor = color ?? AppColors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Row(
          children: [
            if (weight > 0)
              Expanded(
                flex: weight,
                child: Container(height: 8, color: activeColor),
              ),
            if (weight < 10000)
              Expanded(
                flex: 10000 - weight,
                child: Container(height: 8, color: AppColors.surfaceVariant),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        unselectedLabelColor: AppColors.textSecondary,
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
        tabs: const [
          Tab(text: 'Ringkasan'),
          Tab(text: 'Kelas Aset'),
          Tab(text: 'Instrumen'),
        ],
      ),
    );
  }

  Widget _buildMetricTile(
    IconData icon,
    String label,
    String value,
    Color color, {
    bool onHero = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: onHero
            ? Colors.white.withValues(alpha: 0.14)
            : AppColors.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: onHero ? Colors.white70 : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: onHero ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortfolioHeroCard(
    AllocationSnapshot data,
    AssetAllocationController active,
    AssetAllocationRepository repo,
    AppState state,
    bool hidden,
    String Function(dynamic) money,
  ) {
    final complete = data.complete;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppColors.primaryGradientStart,
            AppColors.primaryGradientEnd,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  active.cached || repo.source.offline
                      ? 'Cache snapshot server — dapat usang'
                      : 'Snapshot server — bukan saldo lokal langsung',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: complete
                      ? const Color(0xFF34D399).withValues(alpha: 0.2)
                      : AppColors.warning.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  complete
                      ? 'Valuasi lengkap'
                      : 'parsial; persentase dan deviasi ditahan',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: complete
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFFFDE68A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            complete ? 'Total Aset Positif' : 'Subtotal Aset Tervaluasi',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              state.isBalanceHidden
                  ? '••••••'
                  : money(
                      complete
                          ? data.json['total_assets']
                          : data.json['known_assets'],
                    ),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Per ${DateFormatter.calendarDate(data.json['snapshot_date'])} • ${DateFormatter.timestamp(data.json['observed_at'], timeZone: state.timeZone)}',
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          const Divider(height: 20, color: Colors.white24),
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  Icons.check_circle_rounded,
                  'Subtotal Aset',
                  money(data.json['known_assets']),
                  const Color(0xFF6EE7B7),
                  onHero: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  Icons.remove_circle_rounded,
                  'Liabilitas Luar',
                  money(data.json['excluded_liabilities']),
                  const Color(0xFFFCA5A5),
                  onHero: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  Icons.visibility_off_rounded,
                  'Dikecualikan',
                  '${data.json['excluded_account_count']} akun',
                  Colors.white70,
                  onHero: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiSegmentBar(
    AllocationSnapshot data,
    bool hidden,
    String Function(dynamic, [String]) percent,
  ) {
    if (hidden) {
      return Container(
        height: 12,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    final segments = <Widget>[];
    int totalFlex = 0;

    for (final row in data.classes) {
      final weightStr = row['weight_percent'] as String?;
      if (weightStr != null) {
        final weight = allocationMinor(weightStr).toInt();
        if (weight > 0) {
          totalFlex += weight;
          segments.add(
            Expanded(
              flex: weight,
              child: Container(
                height: 12,
                color: _classColor(row['asset_class'] as String?),
              ),
            ),
          );
        }
      }
    }

    if (totalFlex < 10000) {
      segments.add(
        Expanded(
          flex: 10000 - totalFlex,
          child: Container(height: 12, color: AppColors.surfaceVariant),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Row(children: segments),
    );
  }

  Widget _buildDistributionOverviewCard(
    AllocationSnapshot data,
    AssetAllocationRepository repo,
    Map<String, String>? targets,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    final activeClasses = data.classes
        .where(
          (c) =>
              c['weight_percent'] != null &&
              allocationMinor(c['weight_percent'] as String) > BigInt.zero,
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 4,
            children: [
              const Text(
                'Distribusi Kelas Aset',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              InkWell(
                onTap: () {
                  _tabController.animateTo(1);
                },
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'Lihat Semua',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accentDark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!hidden && activeClasses.isNotEmpty) ...[
                SizedBox(
                  height: 170,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 44,
                          sections: [
                            for (final c in activeClasses)
                              PieChartSectionData(
                                value:
                                    allocationMinor(
                                      c['weight_percent'] as String,
                                    ).toDouble() /
                                    100.0,
                                color: _classColor(c['asset_class'] as String?),
                                radius: 34,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                      IgnorePointer(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${activeClasses.length}',
                              style: AppTextStyles.money(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Text(
                              'kelas aset',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ] else ...[
                _buildMultiSegmentBar(data, hidden, percent),
                const SizedBox(height: 14),
              ],
              if (activeClasses.isEmpty)
                const Text(
                  'Belum ada alokasi aset yang terdeteksi.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                )
              else
                Column(
                  children: [
                    for (final c in activeClasses)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: _classColor(
                                      c['asset_class'] as String?,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    allocationLabels[c['asset_class']] ??
                                        (c['asset_class'] as String),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  percent(c['weight_percent']),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            if (targets?[c['asset_class']] != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 18,
                                  top: 2,
                                ),
                                child: Text(
                                  'deviasi: ${percent(repo.deviation(data, c['asset_class'] as String), ' poin persentase')}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConcentrationSummaryCard(
    AllocationSnapshot data,
    List<Map<String, dynamic>> positiveInstruments,
    String Function(dynamic, [String]) percent,
  ) {
    final hasConcentration = data.complete && positiveInstruments.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Konsentrasi instrumen',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasConcentration) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Instrumen terbesar: ${positiveInstruments.first['code'] ?? positiveInstruments.first['instrument_id']} • ${percent(positiveInstruments.first['weight_percent'])} dari aset positif.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Gabungan hingga 3 instrumen terbesar: ${percent(data.topThreeWeight)}.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Peringkat konsentrasi belum tersedia atau belum ada instrumen bernilai positif.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons(AssetAllocationController active) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          onPressed: active.loading ? null : active.refresh,
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(active.loading ? 'Memuat…' : 'Perbarui dari server'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          onPressed: _configureAccountClasses,
          icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
          label: const Text('Atur kelas akun'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          onPressed: configure,
          icon: const Icon(Icons.tune, size: 18),
          label: const Text('Atur target alokasi'),
        ),
      ],
    );
  }

  Widget _buildMethodologyCard(AllocationSnapshot data) {
    final hasStale =
        (data.json['warnings'] as List).contains('stale_prices_provisional') ||
        data.instruments.any((i) => i['stale'] == true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasStale)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.25),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: AppColors.warning,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ada harga sebelum hari penilaian (USANG); nilai bersifat sementara.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: const Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            title: const Text(
              'Cara perhitungan alokasi aset',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            children: [
              const Text(
                '• Menghitung aset positif IDR dari akun aktif milik sendiri yang masuk total (termasuk kas investasi).\n'
                '• Utang/liabilitas ditampilkan terpisah dan tidak mengurangi pembagi bobot.\n'
                '• Deviasi = bobot aktual − target pribadi (dalam poin persentase).',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              if (!data.complete) ...[
                const SizedBox(height: 6),
                const Text(
                  '• Sebagian aset belum memiliki valuasi lengkap sehingga bobot & deviasi ditahan.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.warning,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRingkasanTab(
    AllocationSnapshot data,
    AssetAllocationController active,
    AssetAllocationRepository repo,
    AppState state,
    Map<String, String>? targets,
    List<Map<String, dynamic>> positiveInstruments,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildPortfolioHeroCard(data, active, repo, state, hidden, money),
        const SizedBox(height: 12),
        _buildActionButtons(active),
        const SizedBox(height: 14),
        _buildDistributionOverviewCard(
          data,
          repo,
          targets,
          hidden,
          money,
          percent,
        ),
        const SizedBox(height: 14),
        _buildConcentrationSummaryCard(data, positiveInstruments, percent),
        const SizedBox(height: 16),
        _buildMethodologyCard(data),
      ],
    );
  }

  Widget _buildDeviationBadge(String deviationStr) {
    final trimmed = deviationStr.trim();
    final negative = trimmed.startsWith('-');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    final absMinor = BigInt.tryParse(digits) ?? BigInt.zero;
    final devMinor = negative ? -absMinor : absMinor;
    final isOver = devMinor > BigInt.zero;
    final isUnder = devMinor < BigInt.zero;

    // Semantic colors: On target = green, Overweight = info/blue (not profit!), Underweight = amber
    final badgeColor = isOver
        ? AppColors.info
        : isUnder
        ? AppColors.warning
        : AppColors.income;
    final label = isOver
        ? 'Di atas target'
        : isUnder
        ? 'Di bawah target'
        : 'Sesuai target';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: badgeColor,
        ),
      ),
    );
  }

  Widget _buildClassCard(
    Map<String, dynamic> row,
    AllocationSnapshot data,
    AssetAllocationRepository repo,
    Map<String, String>? targets,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    final assetClass = row['asset_class'] as String;
    final color = _classColor(assetClass);
    final icon = _classIcon(assetClass);
    final hasTarget = targets?[assetClass] != null;
    final deviation = hasTarget ? repo.deviation(data, assetClass) : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.015),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${allocationLabels[assetClass]}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  percent(row['weight_percent']),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${money(row['market_value'])} • ${percent(row['weight_percent'])}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (row['market_value'] == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Subtotal diketahui: ${money(row['known_amount'])}; ${row['unavailable_count']} komponen belum dinilai.',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          bar(row['weight_percent'] as String?, hidden, color),
          if (hasTarget) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Target: ${percent(targets![assetClass])}; deviasi: ${percent(deviation, ' poin persentase')}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (deviation != null && !hidden) ...[
                    const SizedBox(width: 6),
                    _buildDeviationBadge(deviation),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKelasAsetTab(
    AllocationSnapshot data,
    AssetAllocationRepository repo,
    Map<String, String>? targets,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Per kelas aset',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Bandingkan realisasi aset dengan target pribadi',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              onPressed: configure,
              icon: const Icon(Icons.tune, size: 16),
              label: const Text(
                'Atur target alokasi',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (targets == null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: const Text(
              'Belum ada target alokasi. Ketuk "Atur target alokasi" untuk menambahkan.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final row in data.classes)
          _buildClassCard(row, data, repo, targets, hidden, money, percent),
      ],
    );
  }

  Widget _buildInstrumentCard(
    Map<String, dynamic> row,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    final assetClass = row['asset_class'] as String?;
    final color = _classColor(assetClass);
    final isStale = row['stale'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.015),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${row['code'] ?? row['instrument_id']} • ${row['name'] ?? 'Nama belum tersedia'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (isStale) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'USANG',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.warning,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  allocationLabels[assetClass] ??
                      assetClass ??
                      'Belum terklasifikasi',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${row['account_count']} akun',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${money(row['market_value'])} • ${percent(row['weight_percent'])}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          if (row['market_value'] == null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Subtotal diketahui: ${money(row['known_amount'])}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'Jumlah unit: ${hidden ? '••••••' : row['quantity']}',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Harga per ${row['price_date'] ?? 'belum tersedia'} • sumber ${row['price_source'] ?? 'belum tersedia'}${isStale ? ' • USANG' : ''}',
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          if (row['unavailable_reasons'] != null)
            for (final reason in row['unavailable_reasons'] as List)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningLight,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Belum dapat dinilai: ${reason.toString().replaceAll('_', ' ')}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.warning,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildInstrumenTab(
    AllocationSnapshot data,
    List<Map<String, dynamic>> positiveInstruments,
    bool hidden,
    String Function(dynamic) money,
    String Function(dynamic, [String]) percent,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildConcentrationSummaryCard(data, positiveInstruments, percent),
        const SizedBox(height: 14),
        Row(
          children: [
            const Text(
              'Daftar instrumen',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${data.instruments.length} Instrumen',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final row in data.instruments)
          _buildInstrumentCard(row, hidden, money, percent),
      ],
    );
  }

  Widget _buildEmptyState(
    AssetAllocationController active,
    AssetAllocationRepository repo,
    Map<String, String>? targets,
    bool hidden,
    String Function(dynamic, [String]) percent,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.pie_chart_outline_rounded,
                  color: AppColors.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Belum Ada Penilaian Tersimpan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Belum ada penilaian tersimpan. Perbarui saat online untuk melihat alokasi; target tetap dapat diatur offline.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                    ),
                    onPressed: active.loading ? null : active.refresh,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(
                      active.loading ? 'Memuat…' : 'Perbarui dari server',
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                    ),
                    onPressed: configure,
                    icon: const Icon(Icons.tune, size: 18),
                    label: const Text('Atur target alokasi'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (targets == null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: const Center(
              child: Text(
                'Belum ada target. Masukkan persentase pilihan sendiri untuk membandingkan deviasi.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        if (targets != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Target tersimpan; deviasi menunggu penilaian lengkap.',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                for (final e in targets.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          allocationLabels[e.key] ?? e.key,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          percent(e.value),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context), active = controller;
    if (active == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Alokasi Aset',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: const Center(
          child: Text(
            'Masuk untuk membuka alokasi aset.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    final data = active.snapshot,
        repo = active.repository,
        hidden = state.isBalanceHidden;

    String money(dynamic value) {
      if (value == null) return 'Belum tersedia';
      if (hidden) return '••••••';
      return CurrencyFormatter.formatCurrency(value);
    }

    String percent(dynamic value, [String unit = '%']) => value == null
        ? 'Belum tersedia'
        : hidden
        ? '••••••'
        : '$value$unit';
    final targets = repo.targets;
    final positiveInstruments = data?.rankedInstruments ?? [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Alokasi Aset',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: hidden ? 'Tampilkan nominal' : 'Sembunyikan nominal',
            icon: Icon(
              hidden
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: state.toggleHideBalance,
          ),
          IconButton(
            tooltip: 'Atur target alokasi',
            icon: const Icon(Icons.tune_rounded, color: AppColors.textPrimary),
            onPressed: configure,
          ),
          IconButton(
            tooltip: 'Perbarui dari server',
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: active.loading ? null : active.refresh,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (active.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.expenseLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.expense.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  active.error!,
                  style: const TextStyle(
                    color: AppColors.expense,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          if (repo.source.outbox.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.3),
                  ),
                ),
                child: const Text(
                  'Ada perubahan lokal yang belum tersinkron; tampilan memakai data server/cache terakhir.',
                  style: TextStyle(
                    color: AppColors.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          if (repo.source.isSyncing)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  'Sinkronisasi berjalan. Perbarui penilaian setelah selesai.',
                  style: TextStyle(
                    color: AppColors.info,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          if (data == null)
            Expanded(
              child: _buildEmptyState(active, repo, targets, hidden, percent),
            )
          else ...[
            _buildTabBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildRingkasanTab(
                    data,
                    active,
                    repo,
                    state,
                    targets,
                    positiveInstruments,
                    hidden,
                    money,
                    percent,
                  ),
                  _buildKelasAsetTab(
                    data,
                    repo,
                    targets,
                    hidden,
                    money,
                    percent,
                  ),
                  _buildInstrumenTab(
                    data,
                    positiveInstruments,
                    hidden,
                    money,
                    percent,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
