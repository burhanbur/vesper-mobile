import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_hero_card.dart';
import '../models/net_worth_assessment.dart';

/// Owner-scoped read assessment, never a replacement for unsynced local balances.
class NetWorthAssessmentPage extends StatefulWidget {
  const NetWorthAssessmentPage({super.key});

  @override
  State<NetWorthAssessmentPage> createState() => _NetWorthAssessmentPageState();
}

class _NetWorthAssessmentPageState extends State<NetWorthAssessmentPage> {
  NetWorthAssessment? _data;
  String? _error;
  bool _loading = false;
  DateTime? _date;
  Object? _session;
  int _request = 0;
  bool _didInitialAutoLoad = false;

  bool _canAutoLoad(AppState state) =>
      !state.isOfflineMode &&
      state.repository != null &&
      !state.repository!.offline;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context);
    final session = state.netWorthSessionKey;
    if (_session != session) {
      final isFirstMount = !_didInitialAutoLoad;
      _didInitialAutoLoad = true;
      _session = session;
      ++_request;
      _data = null;
      _error = null;
      _loading = false;
      _date = null;
      if (isFirstMount && _canAutoLoad(state)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _session != state.netWorthSessionKey) return;
          if (_canAutoLoad(state) && !_loading && _data == null) {
            _load();
          }
        });
      }
    }
  }

  Future<void> _load() async {
    final state = AppStateScope.of(context);
    final session = state.netWorthSessionKey;
    final request = ++_request;
    bool active() =>
        mounted && request == _request && session == state.netWorthSessionKey;
    setState(() {
      _loading = true;
      _data = null;
      _error = null;
    });
    try {
      final data = await state.fetchNetWorthAssessment(_date);
      if (active()) setState(() => _data = data);
    } catch (_) {
      if (active()) {
        setState(
          () => _error =
              'Penilaian belum tersedia. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (active()) setState(() => _loading = false);
    }
  }

  static String _formatMissingComponent(String raw) {
    switch (raw) {
      case 'attribution_unavailable':
        return 'Atribusi kontribusi & pasar';
      case 'obligations_unavailable':
        return 'Data pinjaman';
      case 'holdings_unavailable':
        return 'Valuasi investasi';
      default:
        return raw.replaceAll('_', ' ');
    }
  }

  static BigInt _parseCents(String? raw) {
    if (raw == null) return BigInt.zero;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return BigInt.zero;
    final isNegative = trimmed.startsWith('-');
    final clean = isNegative ? trimmed.substring(1) : trimmed;
    final parts = clean.split('.');
    final intPart = BigInt.tryParse(parts[0]) ?? BigInt.zero;
    var decPart = BigInt.zero;
    if (parts.length > 1) {
      final decStr = parts[1].padRight(2, '0').substring(0, 2);
      decPart = BigInt.tryParse(decStr) ?? BigInt.zero;
    }
    final total = intPart * BigInt.from(100) + decPart;
    return isNegative ? -total : total;
  }

  static double _calculateRatio(BigInt part, BigInt total) {
    if (total <= BigInt.zero || part <= BigInt.zero) return 0.0;
    if (part >= total) return 1.0;
    final scaled = (part * BigInt.from(10000)) ~/ total;
    return (scaled.toInt() / 10000.0).clamp(0.0, 1.0);
  }

  static String _formatPriceSource(String? raw) {
    if (raw == null || raw.isEmpty) return 'sumber belum tersedia';
    switch (raw.toUpperCase()) {
      case 'MANUAL':
        return 'Manual';
      case 'MARKET':
        return 'Pasar';
      default:
        return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final data = _data;
    String money(String key) => state.isBalanceHidden
        ? '••••••'
        : data?.amounts[key] == null
        ? 'Belum tersedia'
        : CurrencyFormatter.formatCurrency(data!.amounts[key]);

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        title: const Text(
          'Valuasi Kekayaan Pribadi',
          style: TextStyle(fontWeight: FontWeight.w700),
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
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Date Selector & Action Controls Bar
            Container(
              padding: const EdgeInsets.all(10),
              decoration: context.cardDecoration(radius: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            backgroundColor: context.surfaceVariant,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          onPressed: _loading
                              ? null
                              : () async {
                                  final session = state.netWorthSessionKey;
                                  final now = DateTime.now().toUtc();
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate:
                                        _date ??
                                        DateTime(now.year, now.month, now.day),
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(
                                      now.year,
                                      now.month,
                                      now.day,
                                    ),
                                  );
                                  if (picked != null &&
                                      mounted &&
                                      session == state.netWorthSessionKey) {
                                    setState(() {
                                      _date = DateTime.utc(
                                        picked.year,
                                        picked.month,
                                        picked.day,
                                      );
                                      _data = null;
                                      _error = null;
                                    });
                                    if (_canAutoLoad(state)) {
                                      _load();
                                    }
                                  }
                                },
                          icon: Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: context.brandColor,
                          ),
                          label: Text(
                            _date == null
                                ? 'Tanggal acuan: terbaru'
                                : 'Acuan: ${DateFormatter.formatShort(_date!)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: context.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          backgroundColor: context.brandColor,
                          foregroundColor: context.onBrand,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh_rounded, size: 15),
                        label: const Text(
                          'Muat penilaian',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_date != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _loading
                              ? null
                              : () {
                                  setState(() {
                                    _date = null;
                                    _data = null;
                                    _error = null;
                                  });
                                  if (_canAutoLoad(state)) {
                                    _load();
                                  }
                                },
                          icon: const Icon(Icons.replay_rounded, size: 13),
                          label: const Text(
                            'Gunakan tanggal terbaru',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 13.5,
                      color: context.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Data server milik Anda saja (bukan total household). Perubahan lokal yang belum tersinkron belum masuk.',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              ),

            if (_error != null)
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.expenseBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: context.expenseColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: context.expenseColor,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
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

            if (data != null) ...[
              if (data.unavailable)
                Container(
                  margin: const EdgeInsets.only(top: 14),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: context.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: context.borderColor),
                    boxShadow: context.isDark
                        ? const []
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.history_toggle_off_rounded,
                            size: 22,
                            color: context.warningColor,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Riwayat Belum Tersedia',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: context.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Waktu respons: ${DateFormatter.timestamp(data.observedAt, timeZone: AppStateScope.of(context).timeZone)} (bukan bukti historis)',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Histori belum tersedia untuk tanggal ini karena data saldo historis belum tercatat.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                // Hero Valuation Card with Visual Asset vs Liability Ratio Bar
                _buildHeroValuationCard(context, data, money),

                const SizedBox(height: 14),

                // Visual Donut Chart: Alokasi Komposisi Aset
                if (!state.isBalanceHidden) ...[
                  _buildDonutAllocationCard(data, money),
                  const SizedBox(height: 14),
                ],

                // Rincian Komponen Posisi & Progress Bars Card
                _buildPositionDetailsCard(data, money),

                const SizedBox(height: 14),

                // Daftar Kepemilikan (Holdings) Cards
                if (data.holdings.isNotEmpty) ...[
                  _buildHoldingsSection(context, state, data),
                  const SizedBox(height: 14),
                ],

                // Informasi Audit & Observasi Card
                _buildAuditObservationCard(context, data),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeroValuationCard(
    BuildContext context,
    NetWorthAssessment data,
    String Function(String) money,
  ) {
    final totalAssetsCents = _parseCents(data.amounts['known_assets']);
    final liabBalanceCents = _parseCents(
      data.amounts['known_balance_liabilities'],
    );
    final obligCents = _parseCents(data.amounts['obligation_liabilities']);
    final totalLiabCents = liabBalanceCents + obligCents;

    final posAssets = totalAssetsCents > BigInt.zero
        ? totalAssetsCents
        : BigInt.zero;
    final posLiab = totalLiabCents > BigInt.zero ? totalLiabCents : BigInt.zero;
    final combined = posAssets + posLiab;

    final assetRatio = combined > BigInt.zero
        ? _calculateRatio(posAssets, combined)
        : 1.0;
    final liabRatio = combined > BigInt.zero
        ? _calculateRatio(posLiab, combined)
        : 0.0;

    final heroAmountText = data.complete
        ? money('net_worth')
        : money('known_net_worth');

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppHeroCard(
        padding: const EdgeInsets.all(20),
        borderRadius: 26,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_rounded,
                      size: 15,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      data.complete
                          ? 'Kekayaan Bersih Tercatat'
                          : 'Subtotal Teridentifikasi',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: data.complete
                        ? AppColors.accent.withValues(alpha: 0.22)
                        : AppColors.gold.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (data.complete ? AppColors.accent : AppColors.gold)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    data.complete ? 'Lengkap' : 'Parsial',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: data.complete
                          ? const Color(0xFF6EE7B7)
                          : const Color(0xFFFEF08A),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                heroAmountText,
                style: AppTextStyles.heroMoney(fontSize: 30),
              ),
            ),
            const SizedBox(height: 16),

            // Visual Split Ratio Bar: Aset vs Kewajiban
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF34D399),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Aset ${(assetRatio * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF87171),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Kewajiban ${(liabRatio * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    if (assetRatio > 0)
                      Expanded(
                        flex: (assetRatio * 1000).toInt().clamp(1, 1000),
                        child: Container(color: const Color(0xFF34D399)),
                      ),
                    if (liabRatio > 0)
                      Expanded(
                        flex: (liabRatio * 1000).toInt().clamp(1, 1000),
                        child: Container(color: const Color(0xFFF87171)),
                      ),
                  ],
                ),
              ),
            ),

            if (data.amounts['obligation_liabilities'] != null ||
                data.amounts['receivables_value'] != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  children: [
                    if (data.amounts['obligation_liabilities'] != null)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sisa Utang',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              money('obligation_liabilities'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.money(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFFCA5A5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (data.amounts['obligation_liabilities'] != null &&
                        data.amounts['receivables_value'] != null)
                      Container(
                        width: 1,
                        height: 28,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    if (data.amounts['receivables_value'] != null)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sisa Piutang',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              money('receivables_value'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.money(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF6EE7B7),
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
        ),
      ),
    );
  }

  Widget _buildDonutAllocationCard(
    NetWorthAssessment data,
    String Function(String) money,
  ) {
    final cashCents = _parseCents(data.amounts['cash_balance']);
    final invCashCents = _parseCents(data.amounts['investment_cash_balance']);
    final holdingsCents = _parseCents(data.amounts['holdings_value']);
    final recvCents = _parseCents(data.amounts['receivables_value']);

    final totalAssetsCents =
        (cashCents > BigInt.zero ? cashCents : BigInt.zero) +
        (invCashCents > BigInt.zero ? invCashCents : BigInt.zero) +
        (holdingsCents > BigInt.zero ? holdingsCents : BigInt.zero) +
        (recvCents > BigInt.zero ? recvCents : BigInt.zero);

    final segments = <_AllocationSegment>[];
    if (totalAssetsCents > BigInt.zero) {
      if (cashCents > BigInt.zero) {
        segments.add(
          _AllocationSegment(
            label: 'Kas & Tabungan',
            color: context.isDark
                ? const Color(0xFF2DD4BF)
                : const Color(0xFF0D9488),
            percentage: _calculateRatio(cashCents, totalAssetsCents) * 100,
            formattedAmount: money('cash_balance'),
          ),
        );
      }
      if (invCashCents > BigInt.zero) {
        segments.add(
          _AllocationSegment(
            label: 'Kas Investasi',
            color: context.isDark
                ? const Color(0xFF60A5FA)
                : const Color(0xFF2563EB),
            percentage: _calculateRatio(invCashCents, totalAssetsCents) * 100,
            formattedAmount: money('investment_cash_balance'),
          ),
        );
      }
      if (holdingsCents > BigInt.zero) {
        segments.add(
          _AllocationSegment(
            label: 'Holdings Efek',
            color: context.investColor,
            percentage: _calculateRatio(holdingsCents, totalAssetsCents) * 100,
            formattedAmount: money('holdings_value'),
          ),
        );
      }
      if (recvCents > BigInt.zero) {
        segments.add(
          _AllocationSegment(
            label: 'Piutang',
            color: context.isDark
                ? const Color(0xFFFBBF24)
                : const Color(0xFFD97706),
            percentage: _calculateRatio(recvCents, totalAssetsCents) * 100,
            formattedAmount: money('receivables_value'),
          ),
        );
      }
    }

    return _DonutAllocationWidget(
      segments: segments,
      centerTitle: 'Komposisi Aset',
      centerValue: data.complete ? 'Lengkap' : 'Teridentifikasi',
    );
  }

  Widget _buildPositionDetailsCard(
    NetWorthAssessment data,
    String Function(String) money,
  ) {
    final knownAssetsCents = _parseCents(data.amounts['known_assets']);
    final cashCents = _parseCents(data.amounts['cash_balance']);
    final invCashCents = _parseCents(data.amounts['investment_cash_balance']);
    final holdingsCents = _parseCents(data.amounts['holdings_value']);
    final recvCents = _parseCents(data.amounts['receivables_value']);

    final liabBalanceCents = _parseCents(
      data.amounts['known_balance_liabilities'],
    );
    final obligCents = _parseCents(data.amounts['obligation_liabilities']);
    final totalLiabCents = liabBalanceCents + obligCents;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Rincian Posisi & Alokasi',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.incomeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Aset diketahui: ${money('known_assets')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.incomeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: context.cardDecoration(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Asset Components with Visual Bars
              _buildComponentBarItem(
                icon: Icons.account_balance_wallet_rounded,
                iconColor: context.isDark
                    ? const Color(0xFF2DD4BF)
                    : const Color(0xFF0D9488),
                iconBg: context.isDark
                    ? const Color(0xFF2DD4BF).withValues(alpha: 0.15)
                    : const Color(0xFFE6FFFA),
                title: 'Kas & Tabungan',
                amountText: money('cash_balance'),
                description: 'Saldo kas tunai & rekening bank utama',
                ratio: _calculateRatio(cashCents, knownAssetsCents),
              ),
              Divider(height: 22, color: context.dividerColor),

              _buildComponentBarItem(
                icon: Icons.swap_horizontal_circle_rounded,
                iconColor: context.isDark
                    ? const Color(0xFF60A5FA)
                    : const Color(0xFF2563EB),
                iconBg: context.isDark
                    ? const Color(0xFF60A5FA).withValues(alpha: 0.15)
                    : const Color(0xFFEFF6FF),
                title: 'Kas Akun Investasi',
                amountText: money('investment_cash_balance'),
                description: 'Kas mengendap pada rekening sekuritas (RDN)',
                ratio: _calculateRatio(invCashCents, knownAssetsCents),
              ),
              Divider(height: 22, color: context.dividerColor),

              _buildComponentBarItem(
                icon: Icons.trending_up_rounded,
                iconColor: context.investColor,
                iconBg: context.investBg,
                title: 'Nilai Holdings',
                amountText: money('holdings_value'),
                description: 'Valuasi pasar instrumen efek & investasi',
                ratio: _calculateRatio(holdingsCents, knownAssetsCents),
              ),

              if (data.amounts['receivables_value'] != null) ...[
                Divider(height: 22, color: context.dividerColor),
                _buildComponentBarItem(
                  icon: Icons.call_received_rounded,
                  iconColor: context.isDark
                      ? const Color(0xFFFBBF24)
                      : const Color(0xFFD97706),
                  iconBg: context.warningBg,
                  title: 'Sisa Piutang',
                  amountText: money('receivables_value'),
                  description: 'Hak penerimaan dana dari pihak luar',
                  ratio: _calculateRatio(recvCents, knownAssetsCents),
                ),
              ],

              const SizedBox(height: 16),
              Divider(height: 1, color: context.dividerColor),
              const SizedBox(height: 14),

              // Liabilities Components
              Text(
                'Kewajiban & Pengurang Saldo',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: context.textPrimary,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 12),

              _buildComponentBarItem(
                icon: Icons.credit_card_off_rounded,
                iconColor: context.expenseColor,
                iconBg: context.expenseBg,
                title: 'Saldo Negatif',
                amountText: money('known_balance_liabilities'),
                description: 'Cerukan atau saldo negatif pada rekening',
                ratio: _calculateRatio(
                  liabBalanceCents,
                  totalLiabCents > BigInt.zero ? totalLiabCents : BigInt.one,
                ),
              ),

              if (data.amounts['obligation_liabilities'] != null) ...[
                Divider(height: 22, color: context.dividerColor),
                _buildComponentBarItem(
                  icon: Icons.money_off_rounded,
                  iconColor: context.isDark
                      ? const Color(0xFFFB923C)
                      : const Color(0xFFEA580C),
                  iconBg: context.isDark
                      ? const Color(0xFFFB923C).withValues(alpha: 0.15)
                      : const Color(0xFFFFEDD5),
                  title: 'Sisa Utang',
                  amountText: money('obligation_liabilities'),
                  description:
                      'Pinjaman & kewajiban cicilan yang masih berjalan',
                  ratio: _calculateRatio(
                    obligCents,
                    totalLiabCents > BigInt.zero ? totalLiabCents : BigInt.one,
                  ),
                ),
              ],

              if (!data.complete) ...[
                const SizedBox(height: 12),
                Text(
                  'Sebagian posisi belum memiliki harga pasar dan tidak dihitung nol.',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildComponentBarItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String amountText,
    required String description,
    required double ratio,
  }) {
    final pctText = '${(ratio * 100).toStringAsFixed(1)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: iconColor, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountText,
                  style: AppTextStyles.money(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  pctText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: iconColor,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 4.5,
            backgroundColor: context.surfaceVariant,
            valueColor: AlwaysStoppedAnimation<Color>(iconColor),
          ),
        ),
      ],
    );
  }

  Widget _buildHoldingsSection(
    BuildContext context,
    AppState state,
    NetWorthAssessment data,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Daftar Kepemilikan (Holdings)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: context.textPrimary,
                letterSpacing: -0.2,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: context.surfaceVariant,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${data.holdings.length} Instrumen',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final row in data.holdings)
          Builder(
            builder: (_) {
              final inst = state.repository?.row(
                'instruments',
                row.instrumentId,
              );
              final code = inst?['code']?.toString().trim() ?? '';
              final name = inst?['name']?.toString().trim() ?? '';
              final primaryLabel = code.isNotEmpty
                  ? code
                  : name.isNotEmpty
                  ? name
                  : row.instrumentId;
              final secondaryLabel =
                  code.isNotEmpty && name.isNotEmpty && name != code
                  ? name
                  : null;
              final priceDateText = row.priceDate != null
                  ? DateFormatter.calendarDate(row.priceDate)
                  : 'belum tersedia';
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: context.borderColor),
                ),
                color: context.surface,
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: context.investBg,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              Icons.candlestick_chart_rounded,
                              color: context.investColor,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  primaryLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: context.textPrimary,
                                  ),
                                ),
                                if (secondaryLabel != null)
                                  Text(
                                    secondaryLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: context.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            state.isBalanceHidden
                                ? '••••••'
                                : row.marketValue != null
                                ? CurrencyFormatter.formatCurrency(
                                    row.marketValue,
                                  )
                                : 'Tidak dinilai',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: context.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Harga: $priceDateText · ${row.stale == true ? 'USANG' : row.unavailableReason ?? 'tersedia'} · ${_formatPriceSource(row.priceSource)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: row.stale == true
                              ? context.expenseColor
                              : context.textMuted,
                          fontWeight: row.stale == true
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildAuditObservationCard(
    BuildContext context,
    NetWorthAssessment data,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.fact_check_outlined,
                size: 16,
                color: context.brandColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tanggal penilaian: ${DateFormatter.calendarDate(data.snapshotDate)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            data.unavailable
                ? 'Waktu respons: ${DateFormatter.timestamp(data.observedAt, timeZone: AppStateScope.of(context).timeZone)} (bukan bukti historis)'
                : 'Waktu observasi: ${DateFormatter.timestamp(data.observedAt, timeZone: AppStateScope.of(context).timeZone)}',
            style: TextStyle(
              fontSize: 11.5,
              color: context.textSecondary,
            ),
          ),
          if (!data.unavailable) ...[
            const SizedBox(height: 3),
            Text(
              data.isHistoricalObservation
                  ? 'Observasi historis pertama yang tersimpan.'
                  : 'Observasi saldo tercatat saat ini.',
              style: TextStyle(
                fontSize: 11,
                color: context.textMuted,
              ),
            ),
          ],
          if (!data.complete) ...[
            const SizedBox(height: 4),
            Text(
              'Observasi ini masih parsial karena sebagian komponen belum tersedia.',
              style: TextStyle(
                fontSize: 11,
                color: context.warningColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Material(
            color: Colors.transparent,
            child: Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
              ),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 4),
                dense: true,
                iconColor: context.textSecondary,
                collapsedIconColor: context.textSecondary,
                title: Text(
                  'Detail cakupan penilaian',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary,
                  ),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Komponen belum tersedia: ${data.missingComponents.isEmpty ? 'Tidak ada' : data.missingComponents.map(_formatMissingComponent).join(', ')}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Akun dikecualikan: ${data.excludedAccountCount}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.textMuted,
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
}

class _AllocationSegment {
  final String label;
  final Color color;
  final double percentage;
  final String formattedAmount;

  const _AllocationSegment({
    required this.label,
    required this.color,
    required this.percentage,
    required this.formattedAmount,
  });
}

class _DonutAllocationWidget extends StatefulWidget {
  final List<_AllocationSegment> segments;
  final String centerTitle;
  final String centerValue;

  const _DonutAllocationWidget({
    required this.segments,
    required this.centerTitle,
    required this.centerValue,
  });

  @override
  State<_DonutAllocationWidget> createState() => _DonutAllocationWidgetState();
}

class _DonutAllocationWidgetState extends State<_DonutAllocationWidget> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final sections = <PieChartSectionData>[];
    if (widget.segments.isEmpty) {
      sections.add(
        PieChartSectionData(
          value: 100,
          color: context.borderColor,
          radius: 24,
          showTitle: false,
        ),
      );
    } else {
      for (var i = 0; i < widget.segments.length; i++) {
        final seg = widget.segments[i];
        final isTouched = i == _touchedIndex;
        sections.add(
          PieChartSectionData(
            value: seg.percentage.clamp(0.01, 100.0),
            color: seg.color,
            radius: isTouched ? 30 : 24,
            showTitle: false,
          ),
        );
      }
    }

    final activeSegment =
        _touchedIndex >= 0 && _touchedIndex < widget.segments.length
        ? widget.segments[_touchedIndex]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Alokasi Komposisi Aset',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: context.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: context.cardDecoration(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 184,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sections: sections,
                        centerSpaceRadius: 56,
                        sectionsSpace: 3,
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) {
                            setState(() {
                              if (!event.isInterestedForInteractions ||
                                  response == null ||
                                  response.touchedSection == null) {
                                _touchedIndex = -1;
                                return;
                              }
                              _touchedIndex =
                                  response.touchedSection!.touchedSectionIndex;
                            });
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 64),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            activeSegment?.label ?? widget.centerTitle,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: context.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            activeSegment != null
                                ? '${activeSegment.percentage.toStringAsFixed(1)}%'
                                : widget.centerValue,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.money(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                          ),
                          if (activeSegment != null) ...[
                            const SizedBox(height: 1),
                            Text(
                              activeSegment.formattedAmount,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.money(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < widget.segments.length; i++)
                    GestureDetector(
                      onTap: () => setState(
                        () => _touchedIndex = _touchedIndex == i ? -1 : i,
                      ),
                      child: _buildLegendPill(
                        widget.segments[i],
                        isSelected: i == _touchedIndex,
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

  Widget _buildLegendPill(_AllocationSegment seg, {required bool isSelected}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected
            ? seg.color.withValues(alpha: context.isDark ? 0.22 : 0.15)
            : context.surfaceVariant.withValues(
                alpha: context.isDark ? 0.85 : 0.6,
              ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected
              ? seg.color
              : context.borderColor.withValues(
                  alpha: context.isDark ? 0.85 : 0.6,
                ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: seg.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            '${seg.label} (${seg.percentage.toStringAsFixed(1)}%)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? seg.color : context.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
