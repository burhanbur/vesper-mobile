import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../sync/data/finance_repository.dart';
import '../data/investment_lifecycle_controller.dart';
import '../data/investment_lifecycle_repository.dart';
import '../models/investment.dart';
import '../widgets/offline_investment_trade_form.dart';

class InvestmentLifecyclePage extends StatefulWidget {
  final int initialTab;

  const InvestmentLifecyclePage({super.key, this.initialTab = 0});
  @override
  State<InvestmentLifecyclePage> createState() =>
      _InvestmentLifecyclePageState();
}

class _InvestmentLifecyclePageState extends State<InvestmentLifecyclePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late int _selectedTab;
  InvestmentLifecycleController? controller;
  String search = '';
  String? accountId;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 3);
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: _selectedTab,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging &&
          _selectedTab != _tabController.index) {
        setState(() {
          _selectedTab = _tabController.index;
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context);
    final source = state.repository;
    final user = state.currentUserId;
    if (accountId != null &&
        (source == null || !source.canTradeAccount(accountId!, 'INVESTMENT'))) {
      accountId = null;
    }
    if (source == null || user.isEmpty || source.userId != user) {
      controller?.dispose();
      controller = null;
    } else if (!identical(controller?.repository.source, source)) {
      controller?.dispose();
      controller = InvestmentLifecycleController(
        InvestmentLifecycleRepository(source),
        () =>
            mounted &&
            identical(state.repository, source) &&
            state.currentUserId == user,
        state.requestAutomaticSync,
      );
      unawaited(controller!.refresh());
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    controller?.dispose();
    super.dispose();
  }

  static String _instrumentTypeLabel(String? type) {
    switch (type) {
      case 'STOCK':
        return 'Saham';
      case 'MUTUAL_FUND':
        return 'Reksa Dana';
      case 'BOND':
        return 'Obligasi';
      case 'CRYPTO':
        return 'Kripto';
      case 'GOLD':
        return 'Emas';
      case 'OTHER':
        return 'Lainnya';
      default:
        return type ?? 'Lainnya';
    }
  }

  static String _tradeTypeLabel(String? type) {
    switch (type) {
      case 'BUY':
        return 'Beli';
      case 'SELL':
        return 'Jual';
      case 'DIVIDEND':
        return 'Dividen';
      default:
        return type ?? '';
    }
  }

  Future<void> edit({Map<String, dynamic>? instrument}) async {
    final active = controller!;
    final code = TextEditingController();
    final name = TextEditingController();
    final date = TextEditingController(
      text: DateTime.now().toUtc().toIso8601String().substring(0, 10),
    );
    final price = TextEditingController();
    String type = 'STOCK';
    String? error;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Material(
            color: ctx.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: ctx.borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            instrument == null
                                ? 'Tambah instrumen IDR'
                                : 'Harga ${instrument['code']}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: ctx.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (instrument == null) ...[
                      TextField(
                        controller: code,
                        decoration: InputDecoration(
                          labelText: 'Kode',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: name,
                        decoration: InputDecoration(
                          labelText: 'Nama',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: type,
                        dropdownColor: ctx.surface,
                        decoration: InputDecoration(
                          labelText: 'Tipe',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                        items: [
                          'STOCK',
                          'MUTUAL_FUND',
                          'BOND',
                          'CRYPTO',
                          'GOLD',
                          'OTHER',
                        ]
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(_instrumentTypeLabel(t)),
                              ),
                            )
                            .toList(),
                        onChanged: (t) => type = t!,
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: ctx.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Harga manual global untuk instrumen ini. Tanggal yang sama mengganti harga sebelumnya. Disimpan lokal sebelum dikirim.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: ctx.textMuted,
                          ),
                        ),
                      ),
                      TextField(
                        controller: date,
                        readOnly: true,
                        onTap: () async {
                          final current = DateTime.tryParse(date.text) ?? DateTime.now();
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: current,
                            firstDate: DateTime(2000),
                            lastDate: DateTime.now(),
                            helpText: 'PILIH TANGGAL HARGA',
                          );
                          if (picked != null) {
                            setDialogState(() {
                              date.text =
                                  '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Tanggal harga (YYYY-MM-DD)',
                          helperText: date.text.isNotEmpty
                              ? DateFormatter.calendarDate(date.text)
                              : null,
                          prefixIcon: Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                            color: ctx.brandColor,
                          ),
                          suffixIcon: Icon(
                            Icons.arrow_drop_down_rounded,
                            size: 24,
                            color: ctx.textSecondary,
                          ),
                          labelStyle: TextStyle(
                            color: ctx.textSecondary,
                            fontSize: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Harga IDR (maks. 8 desimal)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: ctx.textPrimary,
                              side: BorderSide(color: ctx.borderColor),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: ctx.brandColor,
                              foregroundColor: ctx.onBrand,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              try {
                                if (instrument == null) {
                                  active.saveInstrument(
                                    code.text,
                                    name.text,
                                    type,
                                  );
                                } else {
                                  active.savePrice(
                                    instrument['id'] as String,
                                    date.text,
                                    price.text,
                                  );
                                }
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Tersimpan lokal • menunggu sinkronisasi',
                                    ),
                                  ),
                                );
                              } catch (failure) {
                                setDialogState(
                                  () => error = failure.toString(),
                                );
                              }
                            },
                            child: const Text('Simpan'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      // Dialog route animations can still reference fields until the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        code.dispose();
        name.dispose();
        date.dispose();
        price.dispose();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = controller;
    final hidden = AppStateScope.of(context).isBalanceHidden;
    String money(String? value) => hidden
        ? '••••••'
        : value == null
        ? 'Belum tersedia'
        : CurrencyFormatter.formatCurrency(value);
    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        title: const Text(
          'Kelola investasi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: active == null
          ? Center(
              child: Text(
                'Silakan masuk kembali.',
                style: TextStyle(color: context.textSecondary),
              ),
            )
          : ListenableBuilder(
              listenable: active,
              builder: (context, _) {
                final repo = active.repository;
                final source = repo.source;
                InvestmentOverview? overview;
                List<Map<String, dynamic>> history = [];
                String? readError;
                try {
                  overview = repo.overview();
                  history = repo.history(accountId).reversed.toList();
                } catch (failure) {
                  readError = failure.toString();
                }
                return Column(
                  children: [
                    _buildTabBar(),
                    Expanded(
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        children: [
                          _buildTopActionCard(active),
                          if (active.loading)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: LinearProgressIndicator(
                                color: context.brandColor,
                                backgroundColor: context.surfaceVariant,
                              ),
                            ),
                          if (active.error != null)
                            _buildErrorBanner(active.error!),
                          if (readError != null)
                            _buildErrorBanner(readError),
                          if ((_selectedTab == 0 || _selectedTab == 1) &&
                              overview != null) ...[
                            const SizedBox(height: 12),
                            _buildOverviewSection(overview, money),
                          ],
                          if (_selectedTab == 0 || _selectedTab == 2) ...[
                            const SizedBox(height: 16),
                            _buildInstrumentsSection(
                              repo,
                              source,
                              money,
                              active,
                            ),
                          ],
                          if (_selectedTab == 0 || _selectedTab == 3) ...[
                            const SizedBox(height: 16),
                            _buildHistorySection(
                              history,
                              source,
                              money,
                              hidden,
                              readError,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      height: 36,
      decoration: BoxDecoration(
        color: context.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TabBar(
        controller: _tabController,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          color: context.brandColor,
          borderRadius: BorderRadius.circular(8),
          boxShadow: context.isDark
              ? null
              : [
                  BoxShadow(
                    color: context.brandColor.withValues(alpha: 0.25),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
        ),
        labelColor: context.onBrand,
        unselectedLabelColor: context.textSecondary,
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        onTap: (index) {
          setState(() => _selectedTab = index);
        },
        tabs: const [
          Tab(text: 'Semua'),
          Tab(text: 'Ringkasan'),
          Tab(text: 'Instrumen'),
          Tab(text: 'Riwayat'),
        ],
      ),
    );
  }

  Widget _buildTopActionCard(InvestmentLifecycleController active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderColor),
        boxShadow: context.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: context.incomeBg,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_rounded,
                      size: 11,
                      color: context.incomeColor,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'IDR • Aktif',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: context.incomeColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kas settlement terpisah dari holding',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: context.surface,
                  builder: (_) => const OfflineInvestmentTradeForm(
                    initialType: InvestmentTradeType.buy,
                  ),
                ),
                icon: const Icon(Icons.swap_horiz_rounded, size: 14),
                label: const Text(
                  'Beli / Jual / Dividen',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: const Text(
                  'Tambah instrumen',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.brandColor,
                  side: BorderSide(color: context.brandColor),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: active.loading ? null : active.refresh,
                icon: const Icon(Icons.cloud_sync_outlined, size: 14),
                label: const Text(
                  'Cari data server',
                  style: TextStyle(fontSize: 11),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: context.textSecondary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.expenseBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.expenseColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: context.expenseColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: context.expenseColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewSection(
    InvestmentOverview overview,
    String Function(String?) money,
  ) {
    final displayMarket = overview.marketValue ?? overview.knownMarketValue;
    final displayUnrealized = overview.unrealized ?? overview.knownUnrealized;
    final unrealizedPositive =
        displayUnrealized != null && !displayUnrealized.startsWith('-');
    final realizedPositive = !overview.realized.startsWith('-');

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderColor),
        boxShadow: context.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.pie_chart_outline_rounded,
                size: 15,
                color: context.brandColor,
              ),
              const SizedBox(width: 5),
              Text(
                'Ringkasan Portofolio',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: context.textPrimary,
                ),
              ),
              const Spacer(),
              if (displayUnrealized != null)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: unrealizedPositive
                          ? context.incomeBg
                          : context.expenseBg,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      'Laba belum terealisasi${overview.isPartial ? ' (parsial)' : ''}: ${money(displayUnrealized)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: unrealizedPositive
                            ? context.incomeColor
                            : context.expenseColor,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nilai pasar${overview.isPartial ? ' (parsial)' : ''}: ${money(displayMarket)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
              ),
              Text(
                'Dividen bersih: ${money(overview.dividends)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.incomeColor,
                ),
              ),
            ],
          ),
          if (overview.missingPrices > 0) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.warningBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${overview.missingPrices} posisi belum memiliki harga pasar',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: context.warningColor,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Modal beli: ${money(overview.contributed)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.textSecondary,
                  ),
                ),
              ),
              Text(
                'Laba jual: ${money(overview.realized)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: realizedPositive
                      ? context.incomeColor
                      : context.expenseColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Hasil jual: ${money(overview.proceeds)}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: context.textMuted,
                  ),
                ),
              ),
              Text(
                'Fee beli: ${money(overview.buyFees)}',
                style: TextStyle(
                  fontSize: 10.5,
                  color: context.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInstrumentsSection(
    InvestmentLifecycleRepository repo,
    FinanceRepository source,
    String Function(String?) money,
    InvestmentLifecycleController active,
  ) {
    final filtered = repo.instruments.where(
      (r) => '${r['code']} ${r['name']}'.toLowerCase().contains(search),
    ).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.candlestick_chart_rounded,
              size: 15,
              color: context.brandColor,
            ),
            const SizedBox(width: 5),
            Text(
              'Instrumen & Kuotasi',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: context.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '${filtered.length} instrumen',
              style: TextStyle(
                fontSize: 11,
                color: context.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: TextField(
            decoration: InputDecoration(
              labelText: 'Cari kode / nama instrumen',
              prefixIcon: const Icon(Icons.search_rounded, size: 16),
              filled: true,
              fillColor: context.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 0,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.borderColor),
              ),
            ),
            onChanged: (v) => setState(() => search = v.toLowerCase()),
          ),
        ),
        const SizedBox(height: 6),
        for (final item in filtered)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: context.borderColor),
            ),
            color: context.surface,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(
                '${item['code']} • ${item['name']}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: context.textPrimary,
                ),
              ),
              subtitle: Text(
                '${_instrumentTypeLabel(item['type'] as String?)} • ${item['pending_catalog'] == true ? 'Menunggu sinkronisasi' : 'IDR'}',
                style: TextStyle(
                  fontSize: 11,
                  color: context.textSecondary,
                ),
              ),
              trailing: TextButton(
                onPressed: () => edit(instrument: item),
                child: const Text('Harga'),
              ),
            ),
          ),
        if (source.rows('instrument_prices').isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.surfaceVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.price_check_rounded,
                      size: 15,
                      color: context.brandColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Harga Terakhir Disimpan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final quote in source.rows('instrument_prices'))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.5),
                    child: Text(
                      '${source.row('instruments', '${quote['instrument_id']}')?['code'] ?? quote['instrument_id']}: ${money(quote['close_price'] as String?)} • ${DateFormatter.calendarDate(quote['price_date'])}${quote['pending_catalog'] == true ? ' • lokal/pending' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (source.pendingInvestmentCatalog.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.warningBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: context.warningColor.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 16,
                      color: context.warningColor,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Antrean katalog • otomatis dicoba ulang saat sinkronisasi',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: context.warningColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final item in source.pendingInvestmentCatalog)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item['payload']['code'] ?? item['payload']['price_date']}: ${item['error'] ?? 'Menunggu pengiriman'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.textPrimary,
                        ),
                      ),
                      if (item['error'] != null)
                        TextButton(
                          onPressed: source.isSyncing
                              ? null
                              : () async {
                                  final discard = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      backgroundColor: ctx.surface,
                                      title: const Text(
                                        'Hentikan pengiriman katalog?',
                                      ),
                                      content: const Text(
                                        'Antrean dan nilai lokal terkait akan dihapus. Ini tidak membatalkan perubahan yang mungkin sudah diterima server. Muat ulang katalog untuk memeriksa hasilnya.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Kembali'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Hentikan'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (discard == true && mounted) {
                                    try {
                                      active.discardCatalog(
                                        item['id'] as String,
                                      );
                                    } catch (failure) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  failure.toString(),
                                                ),
                                              ),
                                            );
                                      }
                                    }
                                  }
                                },
                          child: const Text('Hentikan pengiriman lokal'),
                        ),
                    ],
                  ),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await AppStateScope.of(context)
                          .checkInvestmentRecovery();
                    } catch (_) {
                      /* Queue retains the delivery error. */
                    }
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('Sinkronkan ulang'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHistorySection(
    List<Map<String, dynamic>> history,
    FinanceRepository source,
    String Function(String?) money,
    bool hidden,
    String? readError,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.history_rounded,
              size: 16,
              color: context.brandColor,
            ),
            const SizedBox(width: 6),
            Text(
              'Riwayat investasi',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: context.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey(accountId),
          initialValue: accountId ?? '',
          isExpanded: true,
          dropdownColor: context.surface,
          decoration: InputDecoration(
            labelText: 'Filter akun',
            prefixIcon: const Icon(
              Icons.account_balance_outlined,
              size: 18,
            ),
            filled: true,
            fillColor: context.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.borderColor),
            ),
          ),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('Semua akun'),
            ),
            for (final account in source.rows('accounts').where(
              (r) => source.canTradeAccount(
                '${r['id']}',
                'INVESTMENT',
              ),
            ))
              DropdownMenuItem(
                value: account['id'] as String,
                child: Text(
                  AppStateScope.of(context).accountDisplayNameById(
                    account['id'] as String,
                    fallback: '${account['name']}',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => accountId = v == '' ? null : v),
        ),
        const SizedBox(height: 8),
        if (history.isEmpty && readError == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.borderColor),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 36,
                  color: context.textMuted.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 6),
                Text(
                  'Belum ada transaksi investasi.',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.textMuted,
                  ),
                ),
              ],
            ),
          ),
        for (final row in history)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: context.borderColor),
            ),
            color: context.surface,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: row['type'] == 'BUY'
                      ? context.incomeBg
                      : row['type'] == 'SELL'
                          ? context.expenseBg
                          : context.brandSoftBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  row['type'] == 'BUY'
                      ? Icons.add_circle_outline_rounded
                      : row['type'] == 'SELL'
                          ? Icons.remove_circle_outline_rounded
                          : Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: row['type'] == 'BUY'
                      ? context.incomeColor
                      : row['type'] == 'SELL'
                          ? context.expenseColor
                          : context.brandColor,
                ),
              ),
              title: Text(
                '${_tradeTypeLabel(row['type'] as String?)} • ${source.row('instruments', '${row['instrument_id']}')?['code'] ?? row['instrument_id']}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.textPrimary,
                ),
              ),
              subtitle: Text(
                '${source.row('accounts', '${row['account_id']}')?['name']} • ${DateFormatter.timestamp(row['transacted_at'], timeZone: AppStateScope.of(context).timeZone)}\n'
                '${hidden ? '••••••' : row['quantity']} unit × ${money(row['price_per_unit'] as String?)}\n'
                'Fee/pajak: ${money(row['fee'] as String?)} • ${row['version'] == '0' ? 'Lokal/pending' : 'Tersinkron'}\n${row['description'] ?? ''}',
                style: TextStyle(color: context.textSecondary),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          'Transaksi diterima bersifat tetap. Untuk kesalahan transaksi, periksa riwayat dan hubungi pengelola; jangan mencatat ulang transaksi dengan status belum pasti. Pemulihan perintah tersedia pada formulir transaksi.',
          style: TextStyle(
            fontSize: 11,
            color: context.textMuted,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
