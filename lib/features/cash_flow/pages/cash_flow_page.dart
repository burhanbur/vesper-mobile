import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../bills/pages/bills_page.dart';
import '../../obligations/pages/obligations_page.dart';
import '../data/cash_flow_controller.dart';
import '../data/cash_flow_repository.dart';

class CashFlowPage extends StatefulWidget {
  const CashFlowPage({super.key});
  @override
  State<CashFlowPage> createState() => _CashFlowPageState();
}

class _CashFlowPageState extends State<CashFlowPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  CashFlowController? controller;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context), source = state.repository;
    if (source == null ||
        state.currentUserId.isEmpty ||
        state.currentUserId != source.userId) {
      controller = null;
    } else if (!identical(controller?.repository.source, source)) {
      controller = CashFlowController(
        CashFlowRepository(source),
        () =>
            mounted &&
            identical(state.repository, source) &&
            state.currentUserId == source.userId,
      );
    }
  }

  Future<void> configure() async {
    final active = controller!,
        repo = active.repository,
        config = active.repository.assumptions;
    var count = config['days'] as int,
        offset = config['utc_offset_minutes'] as int;
    var estimates = config['include_estimates'] == true,
        overdue = config['include_overdue'] == true,
        receivables = config['include_receivables'] == true,
        reserves = config['reserve_goals'] == true;
    final ids = (config['account_ids'] as List)
        .cast<String>()
        .where((id) => repo.accounts.any((a) => a['id'] == id))
        .toSet();
    final mappings = Map<String, String>.from(config['debt_accounts'] as Map)
      ..removeWhere(
        (key, value) =>
            !repo.accounts.any((a) => a['id'] == value) ||
            !repo.debts.any((d) => d['id'] == key),
      );
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => Material(
          color: ctx.surface,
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
                        color: ctx.borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 16, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: ctx.brandSoftBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.tune_rounded,
                            color: ctx.brandColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Asumsi proyeksi',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: ctx.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: ctx.borderColor),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: ctx.surfaceVariant.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: ctx.borderColor),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 15,
                                  color: ctx.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Simulasi disimpan di perangkat ini saja; tidak mengubah saldo atau jadwal asli.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: ctx.textMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<int>(
                            initialValue: count,
                            dropdownColor: ctx.surface,
                            decoration: InputDecoration(
                              labelText: 'Horizon termasuk hari ini',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: [
                              for (final d in [7, 30, 60, 90])
                                DropdownMenuItem(value: d, child: Text('$d hari')),
                            ],
                            onChanged: (v) => update(() => count = v!),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            initialValue: offset,
                            dropdownColor: ctx.surface,
                            decoration: InputDecoration(
                              labelText: 'Zona hari proyeksi (tanpa DST)',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: [
                              for (final e in {
                                0: 'GMT+00:00',
                                420: 'WIB',
                                480: 'WITA',
                                540: 'WIT',
                              }.entries)
                                DropdownMenuItem(value: e.key, child: Text(e.value)),
                            ],
                            onChanged: (v) => update(() => offset = v!),
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Sertakan nominal perkiraan tagihan'),
                            value: estimates,
                            onChanged: (v) => update(() => estimates = v),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Bawa tunggakan ke hari pertama'),
                            value: overdue,
                            onChanged: (v) => update(() => overdue = v),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Asumsikan piutang dibayar sesuai jadwal',
                            ),
                            value: receivables,
                            onChanged: (v) => update(() => receivables = v),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Sisihkan alokasi goal yang terdanai'),
                            value: reserves,
                            onChanged: (v) => update(() => reserves = v),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Akun kas IDR untuk skenario ini',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ctx.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final a in repo.accounts)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${a['name']}'),
                              value: ids.contains(a['id']),
                              onChanged: (v) => update(() {
                                if (v == true) {
                                  ids.add(a['id'] as String);
                                } else {
                                  ids.remove(a['id']);
                                }
                              }),
                            ),
                          if (repo.debts.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Rekening pembayaran untuk pinjaman tanpa jadwal di Tagihan:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: ctx.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          for (final debt in repo.debts) ...[
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                '${debt['id']}:${mappings[debt['id']]}:${ids.join(',')}',
                              ),
                              initialValue: mappings[debt['id']],
                              isExpanded: true,
                              dropdownColor: ctx.surface,
                              decoration: InputDecoration(
                                labelText:
                                    '${debt['counterparty']} (${debt['kind'] == 'PAYABLE' ? 'Utang' : 'Piutang'})',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<String>(
                                  value: null,
                                  child: Text('Belum ditetapkan'),
                                ),
                                for (final a in repo.accounts)
                                  DropdownMenuItem(
                                    value: a['id'] as String,
                                    child: Text('${a['name']}'),
                                  ),
                              ],
                              onChanged: (v) => update(() {
                                if (v == null) {
                                  mappings.remove(debt['id']);
                                } else {
                                  mappings['${debt['id']}'] = v;
                                }
                              }),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                error!,
                                style: TextStyle(
                                  color: Theme.of(ctx).colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    decoration: BoxDecoration(
                      color: ctx.surface,
                      border: Border(top: BorderSide(color: ctx.borderColor)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              final ok = active.save({
                                'days': count,
                                'utc_offset_minutes': offset,
                                'include_estimates': estimates,
                                'include_overdue': overdue,
                                'include_receivables': receivables,
                                'reserve_goals': reserves,
                                'account_ids': ids.toList(),
                                'debt_accounts': mappings,
                              });
                              if (ok) {
                                Navigator.pop(ctx);
                              } else {
                                update(() => error = active.error);
                              }
                            },
                            child: const Text('Simpan asumsi'),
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
    if (mounted && identical(controller, active)) setState(() {});
  }

  Future<void> open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context), active = controller;
    if (active == null) {
      return Scaffold(
        backgroundColor: context.bg,
        appBar: AppBar(
          backgroundColor: context.bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            'Proyeksi Arus Kas',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: context.textPrimary,
            ),
          ),
        ),
        body: Center(
          child: Text(
            'Masuk untuk membuka proyeksi arus kas.',
            style: TextStyle(color: context.textSecondary),
          ),
        ),
      );
    }
    CashFlowForecast? result;
    String? error;
    try {
      result = active.repository.forecast();
    } catch (e) {
      error = e.toString();
    }
    String money(BigInt value) => state.isBalanceHidden
        ? '••••••'
        : CurrencyFormatter.formatMinorRupiah(value);
    final config = active.repository.assumptions;

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        backgroundColor: context.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Proyeksi Arus Kas',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: context.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: state.isBalanceHidden
                ? 'Tampilkan saldo'
                : 'Sembunyikan saldo',
            icon: Icon(
              state.isBalanceHidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            onPressed: () => setState(() => state.toggleHideBalance()),
          ),
          IconButton(
            tooltip: 'Sinkronkan',
            icon: const Icon(Icons.sync_rounded),
            onPressed: state.loading
                ? null
                : () async {
                    await state.refresh();
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.expenseBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: context.expenseColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: context.expenseColor,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        error,
                        style: TextStyle(
                          color: context.expenseColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (state.dataError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: context.warningColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: context.warningColor,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        state.dataError!,
                        style: TextStyle(
                          color: context.warningColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _buildTabBar(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRingkasanTab(context, config, result, money, state),
                _buildPerAkunTab(result, money),
                _buildTimelineTab(result, money),
                _buildKomitmenTab(result, money),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
        color: context.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        padding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorPadding: EdgeInsets.zero,
        splashBorderRadius: BorderRadius.circular(9),
        indicator: BoxDecoration(
          color: context.brandColor,
          borderRadius: BorderRadius.circular(9),
          boxShadow: context.isDark
              ? null
              : [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
        ),
        labelColor: context.onBrand,
        unselectedLabelColor: context.textSecondary,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        tabs: const [
          Tab(text: 'Ringkasan'),
          Tab(text: 'Per Akun'),
          Tab(text: 'Timeline'),
          Tab(text: 'Komitmen'),
        ],
      ),
    );
  }

  Widget _buildRingkasanTab(
    BuildContext context,
    Map<String, dynamic> config,
    CashFlowForecast? result,
    String Function(BigInt) money,
    AppState state,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (result != null) ...[
          _buildHeroForecastCard(result, money, state),
          const SizedBox(height: 14),
          _buildTrajectoryChart(result, money, state, config),
          const SizedBox(height: 14),
        ],
        _buildScenarioHeader(context, config),
        if (result != null && result.warnings.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildWarningsSection(result.warnings),
        ],
        const SizedBox(height: 16),
        _buildActionButtons(),
      ],
    );
  }

  Widget _buildPerAkunTab(CashFlowForecast? r, String Function(BigInt) money) {
    if (r == null) {
      return _buildEmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Data Akun Belum Tersedia',
        subtitle: 'Selesaikan sinkronisasi atau sesuaikan asumsi di tab Ringkasan untuk melihat proyeksi akun.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [_buildAccountsSection(r, money)],
    );
  }

  Widget _buildTimelineTab(CashFlowForecast? r, String Function(BigInt) money) {
    if (r == null) {
      return _buildEmptyState(
        icon: Icons.calendar_month_rounded,
        title: 'Timeline Belum Tersedia',
        subtitle: 'Selesaikan sinkronisasi atau sesuaikan asumsi di tab Ringkasan untuk melihat timeline harian.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [_buildTimelineSection(r, money)],
    );
  }

  Widget _buildKomitmenTab(CashFlowForecast? r, String Function(BigInt) money) {
    if (r == null) {
      return _buildEmptyState(
        icon: Icons.receipt_long_rounded,
        title: 'Komitmen Belum Tersedia',
        subtitle: 'Selesaikan sinkronisasi atau sesuaikan asumsi di tab Ringkasan untuk melihat komitmen mendatang.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildCommitmentsSection(r, money),
        const SizedBox(height: 16),
        _buildActionButtons(),
      ],
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.surfaceVariant,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: context.textMuted),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: context.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: context.textSecondary,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScenarioHeader(
    BuildContext context,
    Map<String, dynamic> config,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor),
        boxShadow: context.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.brandSoftBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_graph_rounded,
                  color: context.brandColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Skenario Arus Kas',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Simulasi likuiditas & komitmen mendatang',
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
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildParamChip(
                Icons.timelapse_rounded,
                '${config['days']} Hari',
                accentColor: context.brandColor,
              ),
              _buildParamChip(
                Icons.schedule_rounded,
                DateFormatter.fixedZone(config['utc_offset_minutes'] as int),
              ),
              _buildParamChip(
                Icons.calculate_outlined,
                config['include_estimates'] == true
                    ? 'Perkiraan: Ya'
                    : 'Perkiraan: Tidak',
                accentColor: config['include_estimates'] == true
                    ? context.incomeColor
                    : null,
              ),
              _buildParamChip(
                Icons.history_rounded,
                config['include_overdue'] == true
                    ? 'Tunggakan: Bawa'
                    : 'Tunggakan: Abaikan',
                accentColor: config['include_overdue'] == true
                    ? context.warningColor
                    : null,
              ),
              _buildParamChip(
                Icons.call_received_rounded,
                config['include_receivables'] == true
                    ? 'Piutang: Masuk'
                    : 'Piutang: Tidak',
                accentColor: config['include_receivables'] == true
                    ? context.infoColor
                    : null,
              ),
              _buildParamChip(
                Icons.flag_outlined,
                config['reserve_goals'] == true
                    ? 'Goal: Sisihkan'
                    : 'Goal: Bebas',
                accentColor: config['reserve_goals'] == true
                    ? context.investColor
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: configure,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Ubah asumsi proyeksi'),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.brandColor,
                side: BorderSide(color: context.brandColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Material(
            color: Colors.transparent,
            child: Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  Icons.help_outline_rounded,
                  size: 15,
                  color: context.textMuted,
                ),
                title: Text(
                  'Catatan metodologi skenario',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary,
                  ),
                ),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.surfaceVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: context.borderColor.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '• Saldo aktual sebagai pembuka; komitmen berikutnya hanya proyeksi.',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '• Pengeluaran dimodelkan mendahului pemasukan di hari yang sama untuk menjaga prinsip kehati-hatian.',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '• Alokasi goal dibekukan pada nilai pembuka agar rencana tabungan terlindungi.',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '• Pembayaran yang sudah dicatat perlu ditautkan di Tagihan & Jadwal agar tidak dihitung ganda.',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParamChip(IconData icon, String label, {Color? accentColor}) {
    final color = accentColor ?? context.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: context.surfaceVariant.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroForecastCard(
    CashFlowForecast r,
    String Function(BigInt) money,
    AppState state,
  ) {
    final totalInflow = r.days.fold(BigInt.zero, (s, d) => s + d.inflow);
    final totalOutflow = r.days.fold(BigInt.zero, (s, d) => s + d.outflow);
    final netFlow = totalInflow - totalOutflow;

    return Container(
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor),
        boxShadow: context.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status Banner at top
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: r.firstShortfall == null
                  ? context.incomeBg
                  : context.warningBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
              border: Border(
                bottom: BorderSide(
                  color: r.firstShortfall == null
                      ? context.incomeColor.withValues(alpha: 0.2)
                      : context.warningColor.withValues(alpha: 0.3),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  r.firstShortfall == null
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  size: 18,
                  color: r.firstShortfall == null
                      ? context.incomeColor
                      : context.warningColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.firstShortfall == null
                            ? 'Likuiditas Terjaga • Bebas Defisit'
                            : 'Potensi kekurangan gabungan pertama',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: r.firstShortfall == null
                              ? context.incomeColor
                              : context.warningColor,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        r.firstShortfall == null
                            ? 'Tidak ada kekurangan gabungan pada komitmen yang dimodelkan.'
                            : '${DateFormatter.calendarDate(r.firstShortfall!.date)} • ${money(r.firstShortfall!.low)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: r.firstShortfall == null
                              ? context.textSecondary
                              : context.warningColor,
                          fontWeight: r.firstShortfall == null
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Hero Numbers
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Proyeksi penutup',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              money(r.closing),
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: r.closing < BigInt.zero
                                    ? context.expenseColor
                                    : context.brandColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: r.minimum < BigInt.zero
                            ? context.expenseBg
                            : context.surfaceVariant,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: r.minimum < BigInt.zero
                              ? context.expenseColor.withValues(alpha: 0.25)
                              : context.borderColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.south_rounded,
                                size: 11,
                                color: r.minimum < BigInt.zero
                                    ? context.expenseColor
                                    : context.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Titik terendah',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: context.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              money(r.minimum),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: r.minimum < BigInt.zero
                                    ? context.expenseColor
                                    : context.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.date_range_outlined,
                      size: 13,
                      color: context.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Periode ${DateFormatter.calendarDate(r.start)} – ${DateFormatter.calendarDate(r.end)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Core Metrics Structured Card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: context.surfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.borderColor.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildMetricRow(
                        Icons.account_balance_wallet_outlined,
                        'Saldo aktual gabungan',
                        money(r.actual),
                        context.brandColor,
                      ),
                      Divider(
                        height: 14,
                        thickness: 1,
                        color: context.borderColor.withValues(alpha: 0.6),
                      ),
                      _buildMetricRow(
                        Icons.flag_outlined,
                        'Alokasi goal terdanai',
                        money(r.reserved),
                        context.investColor,
                      ),
                      Divider(
                        height: 14,
                        thickness: 1,
                        color: context.borderColor.withValues(alpha: 0.6),
                      ),
                      _buildMetricRow(
                        Icons.savings_outlined,
                        'Kas tersedia pembuka',
                        money(r.available),
                        context.incomeColor,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Inflow, Outflow, and Net 3-Tile Row with FittedBox
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.incomeBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: context.incomeColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 12,
                                  color: context.incomeColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Masuk',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: context.incomeColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(totalInflow),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: context.incomeColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.expenseBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: context.expenseColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 12,
                                  color: context.expenseColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Keluar',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: context.expenseColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(totalOutflow),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: context.expenseColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: netFlow >= BigInt.zero
                              ? context.incomeBg
                              : context.expenseBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (netFlow >= BigInt.zero
                                    ? context.incomeColor
                                    : context.expenseColor)
                                .withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  netFlow >= BigInt.zero
                                      ? Icons.trending_up_rounded
                                      : Icons.trending_down_rounded,
                                  size: 12,
                                  color: netFlow >= BigInt.zero
                                      ? context.incomeColor
                                      : context.expenseColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Net',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: netFlow >= BigInt.zero
                                        ? context.incomeColor
                                        : context.expenseColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(netFlow),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: netFlow >= BigInt.zero
                                      ? context.incomeColor
                                      : context.expenseColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 13,
                        color: context.textMuted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${r.paidExcluded} lunas & ${r.skippedExcluded} dilewati dikecualikan · ${DateFormatter.formatFull(r.assessedAt, timeZone: state.timeZone)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: context.textMuted,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatAxisCompact(double value) {
    final sign = value < 0 ? '-' : '';
    final abs = value.abs();
    if (abs >= 1000000000) {
      final s = (abs / 1000000000)
          .toStringAsFixed(1)
          .replaceAll('.0', '')
          .replaceAll('.', ',');
      return '$sign${s}M';
    }
    if (abs >= 1000000) {
      final s = (abs / 1000000)
          .toStringAsFixed(1)
          .replaceAll('.0', '')
          .replaceAll('.', ',');
      return '$sign${s}jt';
    }
    if (abs >= 1000) {
      return '$sign${(abs / 1000).toStringAsFixed(0)}rb';
    }
    return '$sign${abs.toStringAsFixed(0)}';
  }

  Widget _buildTrajectoryChart(
    CashFlowForecast r,
    String Function(BigInt) money,
    AppState state,
    Map<String, dynamic> config,
  ) {
    if (state.isBalanceHidden) {
      return Container(
        height: 150,
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.surfaceVariant.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.borderColor),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.visibility_off_outlined,
              size: 28,
              color: context.textMuted,
            ),
            const SizedBox(height: 8),
            Text(
              'Grafik Saldo Disembunyikan',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: context.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Ketuk ikon mata untuk melihat kurva tren',
              style: TextStyle(fontSize: 11, color: context.textMuted),
            ),
          ],
        ),
      );
    }

    if (r.days.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    for (var i = 0; i < r.days.length; i++) {
      spots.add(FlSpot(i.toDouble(), r.days[i].closing.toDouble() / 100.0));
    }

    double minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    double maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    if (minY == maxY) {
      minY -= 1000;
      maxY += 1000;
    }
    final yRange = maxY - minY;
    final chartMinY = minY - (yRange * 0.15);
    final chartMaxY = maxY + (yRange * 0.15);
    final isEndDeficit = r.closing < BigInt.zero;
    final hasMidPeriodDip = !isEndDeficit && r.minimum < BigInt.zero;
    final lineColor = isEndDeficit
        ? context.expenseColor
        : hasMidPeriodDip
        ? context.warningColor
        : context.brandColor;
    final currentDays = config['days'] as int? ?? r.days.length;
    final lastIndex = r.days.length - 1;
    final midIndex = lastIndex ~/ 2;
    final tickIndices = <int>{0, if (lastIndex >= 2) midIndex, lastIndex};

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 12),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor),
        boxShadow: context.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: lineColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.show_chart_rounded,
                      size: 16,
                      color: lineColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tren Proyeksi Saldo',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: context.textPrimary,
                    ),
                  ),
                ],
              ),
              if (hasMidPeriodDip)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.warningBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Sempat defisit',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: context.warningColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Quick inline horizon selector (7 | 30 | 60 | 90 Hari)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in const [7, 30, 60, 90])
                InkWell(
                  key: ValueKey('cash_flow_horizon_$d'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    final active = controller;
                    if (active == null || d == currentDays) return;
                    HapticFeedback.selectionClick();
                    active.save({...config, 'days': d});
                    setState(() {});
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: currentDays == d
                          ? context.brandColor
                          : context.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$d Hari',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: currentDays == d
                            ? context.onBrand
                            : context.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 168,
            child: LineChart(
              LineChartData(
                minY: chartMinY,
                maxY: chartMaxY,
                minX: 0,
                maxX: lastIndex.toDouble().clamp(1, double.infinity),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: ((chartMaxY - chartMinY) / 3).clamp(
                    1,
                    double.infinity,
                  ),
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: context.borderColor.withValues(alpha: 0.5),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: ((chartMaxY - chartMinY) / 3).clamp(
                        1,
                        double.infinity,
                      ),
                      getTitlesWidget: (value, meta) {
                        if (value == meta.max || value == meta.min) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Text(
                            _formatAxisCompact(value),
                            textAlign: TextAlign.right,
                            style: AppTextStyles.money(
                              fontSize: 9.5,
                              color: context.textMuted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.round();
                        if (!tickIndices.contains(idx) ||
                            idx < 0 ||
                            idx >= r.days.length) {
                          return const SizedBox.shrink();
                        }
                        final date = r.days[idx].date;
                        final label = DateFormatter.calendarDayMonth(date);
                        return Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 10,
                              color: context.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => context.isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.primaryDark,
                    tooltipRoundedRadius: 8,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.x.toInt().clamp(0, r.days.length - 1);
                        final day = r.days[idx];
                        return LineTooltipItem(
                          '${DateFormatter.calendarDate(day.date)}\n${money(day.closing)}',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                extraLinesData: chartMinY < 0 && chartMaxY > 0
                    ? ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: 0,
                            color: context.expenseColor.withValues(alpha: 0.65),
                            strokeWidth: 1.3,
                            dashArray: [4, 4],
                            label: HorizontalLineLabel(
                              show: true,
                              alignment: Alignment.topRight,
                              padding: const EdgeInsets.only(
                                right: 4,
                                bottom: 2,
                              ),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: context.expenseColor,
                              ),
                              labelResolver: (_) => 'Rp 0',
                            ),
                          ),
                        ],
                      )
                    : null,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.25,
                    color: lineColor,
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: r.days.length <= 14,
                      getDotPainter: (spot, percent, bar, index) =>
                          FlDotCirclePainter(
                            radius: 3,
                            color: spot.y < 0
                                ? context.expenseColor
                                : lineColor,
                            strokeWidth: 1.5,
                            strokeColor: context.surface,
                          ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          lineColor.withValues(alpha: 0.2),
                          lineColor.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: context.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildAccountsSection(
    CashFlowForecast r,
    String Function(BigInt) money,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 18,
              color: context.brandColor,
            ),
            const SizedBox(width: 8),
            Text(
              'Per akun — tanpa transfer otomatis',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: context.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${r.accounts.length} Akun',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final a in r.accounts)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.borderColor),
              boxShadow: context.softCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: context.brandSoftBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.account_balance_rounded,
                        size: 18,
                        color: context.brandColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        a.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: context.textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: a.firstShortfall == null
                            ? context.incomeBg
                            : context.warningBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        a.firstShortfall == null
                            ? 'Aman'
                            : 'Defisit Terdeteksi',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: a.firstShortfall == null
                              ? context.incomeColor
                              : context.warningColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.surfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Saldo Aktual',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: context.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(a.actual),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: context.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tersedia: ${money(a.available)}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: context.borderColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Proyeksi Penutup',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: context.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(a.days.last.closing),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: a.days.last.closing < BigInt.zero
                                      ? context.expenseColor
                                      : context.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Min: ${money(a.days.map((d) => d.low).reduce((x, y) => x < y ? x : y))}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (a.firstShortfall != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: context.warningBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: context.warningColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: context.warningColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Potensi kekurangan ${DateFormatter.calendarDate(a.firstShortfall!.date)}: ${money(a.firstShortfall!.low)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.warningColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  Text(
                    'Tidak ada kekurangan pada skenario akun ini.',
                    style: TextStyle(
                      fontSize: 11,
                      color: context.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTimelineSection(
    CashFlowForecast r,
    String Function(BigInt) money,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
            boxShadow: context.softCardShadow,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.brandSoftBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.calendar_month_rounded,
                  color: context.brandColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Timeline harian gabungan',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r.days.length} hari proyeksi kas gabungan (${DateFormatter.calendarDate(r.start)} – ${DateFormatter.calendarDate(r.end)})',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final d in r.days)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: d.low < BigInt.zero
                  ? context.expenseColor.withValues(
                      alpha: context.isDark ? 0.1 : 0.04,
                    )
                  : context.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: d.low < BigInt.zero
                    ? context.expenseColor.withValues(alpha: 0.35)
                    : context.borderColor,
              ),
              boxShadow: context.softCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.brandSoftBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 11,
                            color: context.brandColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            DateFormatter.calendarDate(d.date),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: context.brandColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Wrap(
                      spacing: 4,
                      children: [
                        if (d.inflow > BigInt.zero)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: context.incomeBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '+${money(d.inflow)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.incomeColor,
                              ),
                            ),
                          ),
                        if (d.outflow > BigInt.zero)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: context.expenseBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '-${money(d.outflow)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.expenseColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.surfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pembuka',
                              style: TextStyle(
                                fontSize: 10,
                                color: context.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(d.opening),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 24,
                        color: context.borderColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Penutup',
                              style: TextStyle(
                                fontSize: 10,
                                color: context.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(d.closing),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: d.closing < BigInt.zero
                                      ? context.expenseColor
                                      : context.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 24,
                        color: context.borderColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Titik Terendah',
                              style: TextStyle(
                                fontSize: 10,
                                color: context.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                money(d.low),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: d.low < BigInt.zero
                                      ? context.expenseColor
                                      : context.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (d.low < BigInt.zero) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: context.expenseBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: context.expenseColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: context.expenseColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Potensi defisit harian: titik terendah ${money(d.low)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: context.expenseColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCommitmentsSection(
    CashFlowForecast r,
    String Function(BigInt) money,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
            boxShadow: context.softCardShadow,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.brandSoftBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  color: context.brandSoftFg,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Komitmen & asumsi (${r.entries.length})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Jadwal tagihan & kewajiban mendatang',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (r.entries.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.borderColor),
            ),
            child: Center(
              child: Text(
                'Belum ada komitmen dalam horizon ini; pengeluaran yang tidak dijadwalkan belum dimodelkan.',
                style: TextStyle(fontSize: 12, color: context.textMuted),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final e in r.entries)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.borderColor),
              boxShadow: context.softCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: e.income ? context.incomeBg : context.expenseBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        e.income
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        size: 16,
                        color: e.income
                            ? context.incomeColor
                            : context.expenseColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: context.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.source,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: e.income ? context.incomeBg : context.expenseBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${e.income ? '+' : '-'}${money(e.amount)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: e.income
                              ? context.incomeColor
                              : context.expenseColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _buildParamChip(
                      Icons.event_rounded,
                      'Jatuh tempo: ${DateFormatter.calendarDate(e.dueDate)}',
                    ),
                    if (e.date != e.dueDate)
                      _buildParamChip(
                        Icons.schedule_rounded,
                        'Rencana: ${DateFormatter.calendarDate(e.date)}',
                      ),
                    if (e.assumption)
                      _buildParamChip(
                        Icons.lightbulb_outline_rounded,
                        'ASUMSI',
                        accentColor: context.warningColor,
                      ),
                    if (e.overdue)
                      _buildParamChip(
                        Icons.priority_high_rounded,
                        'TUNGGAKAN',
                        accentColor: context.expenseColor,
                      ),
                    _buildParamChip(
                      Icons.account_balance_wallet_outlined,
                      r.accounts
                          .firstWhere(
                            (a) => a.id == e.accountId,
                            orElse: () => ForecastAccount(
                              e.accountId,
                              'Akun',
                              BigInt.zero,
                              BigInt.zero,
                              const [],
                            ),
                          )
                          .name,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildWarningsSection(List<String> warnings) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.warningBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.warningColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: context.warningColor,
              ),
              const SizedBox(width: 8),
              Text(
                'Batas dan kelengkapan data',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: context.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final warning in warnings)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: context.warningColor)),
                  Expanded(
                    child: Text(
                      warning,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => open(const BillsPage()),
            icon: const Icon(Icons.calendar_month_rounded, size: 18),
            label: const Text('Buka Tagihan & Jadwal'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => open(const ObligationsPage()),
            icon: const Icon(Icons.handshake_outlined, size: 18),
            label: const Text('Buka Utang & Piutang'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
