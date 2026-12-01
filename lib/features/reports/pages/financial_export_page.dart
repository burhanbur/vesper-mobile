import 'package:flutter/material.dart';

import 'dart:convert';
import 'dart:typed_data';

import '../../../app/app_state.dart';
import '../../../core/utils/app_time_zone.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../data/export_file.dart';
import '../data/financial_export_controller.dart';
import '../data/financial_export_repository.dart';

class FinancialExportPage extends StatefulWidget {
  const FinancialExportPage({super.key});
  @override
  State<FinancialExportPage> createState() => _FinancialExportPageState();
}

class _FinancialExportPageState extends State<FinancialExportPage> {
  FinancialExportController? controller;
  String? accountId, reconciliationId, error, message;
  String currency = 'IDR';
  late DateTime start, end;
  AppTimeZone? rangeZone;
  String? rangeZoneRules;
  final statement = TextEditingController();
  final reference = TextEditingController();
  FinancialExport? result;
  BalanceReconciliation? comparison;
  bool saving = false;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    start = DateTime.utc(now.year, now.month, 1);
    end = DateTime.utc(now.year, now.month, now.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context);
    if (rangeZone == null) {
      end = state.timeZone.calendarDate(DateTime.now());
      start = DateTime.utc(end.year, end.month, 1);
    }
    final rules = state.timeZone == AppTimeZone.device
        ? '${DateTime.now().timeZoneName}:${DateTime.now().timeZoneOffset.inMinutes}'
        : state.timeZone.name;
    if (rangeZone != state.timeZone || rangeZoneRules != rules) {
      rangeZone = state.timeZone;
      rangeZoneRules = rules;
      result = null;
      message = null;
    }
    final source = state.repository;
    if (source == null || source.userId != state.currentUserId) {
      controller?.dispose();
      controller = null;
      result = null;
      comparison = null;
    } else if (!identical(controller?.repository.source, source)) {
      controller?.dispose();
      controller = FinancialExportController(
        state,
        FinancialExportRepository(source),
      );
      accountId = null;
      reconciliationId = null;
      result = null;
      comparison = null;
      statement.clear();
      reference.clear();
      error = null;
      message = null;
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    statement.dispose();
    reference.dispose();
    super.dispose();
  }

  String date(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  void perform(VoidCallback action) {
    try {
      controller!.requireCurrent();
      action();
      setState(() => error = null);
    } catch (failure) {
      setState(() => error = failure.toString());
    }
  }

  Future<void> pickDate(bool first) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: first ? start : end,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        start = DateTime.utc(picked.year, picked.month, picked.day);
      } else {
        end = DateTime.utc(picked.year, picked.month, picked.day);
      }
      result = null;
      message = null;
    });
  }

  Future<void> saveExport({bool backup = false}) async {
    final active = controller;
    final export = result;
    if (active == null || (!backup && export == null) || saving) return;
    setState(() {
      saving = true;
      error = null;
      message = null;
    });
    try {
      active.requireCurrent();
      final bytes = backup
          ? await active.repository.backup(
              timeZone: AppStateScope.of(context).timeZone,
              currency: currency,
            )
          : Uint8List.fromList(utf8.encode(export!.xls));
      active.requireCurrent();
      final name = backup
          ? 'money_android_tmp_backup(${DateTime.now().millisecondsSinceEpoch}).mmbak'
          : '${date(start)}_${date(end)}.xls';
      final path = await saveFinancialFile(
        name,
        bytes,
        backup ? 'application/octet-stream' : 'application/vnd.ms-excel',
      );
      if (mounted && active.isCurrent) {
        setState(
          () => message = path == null
              ? 'Penyimpanan dibatalkan.'
              : 'Berkas disimpan: $path',
        );
      }
    } catch (failure) {
      if (mounted && active.isCurrent) {
        setState(() => error = failure.toString());
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> confirm() async {
    final active = controller!;
    final preview = comparison;
    if (preview == null || preview.difference == BigInt.zero) return;
    final isSurplus = preview.difference > BigInt.zero;
    final diffFormatted =
        CurrencyFormatter.formatMinorRupiah(preview.difference.abs());
    final recordedFormatted =
        CurrencyFormatter.formatMinorRupiah(preview.recorded);
    final statementFormatted =
        CurrencyFormatter.formatMinorRupiah(preview.statement);

    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: ctx.surface,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSurplus ? ctx.incomeBg : ctx.expenseBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isSurplus
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                color: isSurplus ? ctx.incomeColor : ctx.expenseColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Catat penyesuaian saldo?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: ctx.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ctx.surfaceVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ctx.borderColor),
              ),
              child: Column(
                children: [
                  _dialogRow(ctx, 'Saldo tercatat', recordedFormatted),
                  const SizedBox(height: 6),
                  _dialogRow(ctx, 'Saldo rekening koran', statementFormatted),
                  Divider(height: 16, color: ctx.dividerColor),
                  _dialogRow(
                    ctx,
                    isSurplus ? 'Selisih pemasukan' : 'Selisih pengeluaran',
                    '${isSurplus ? '+' : '-'}$diffFormatted',
                    isHighlight: true,
                    highlightColor: isSurplus
                        ? ctx.incomeColor
                        : ctx.expenseColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Referensi: ${preview.reference}',
              style: TextStyle(
                fontSize: 12,
                color: ctx.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Selisih dicatat sebagai transaksi pemasukan/pengeluaran baru hari ini '
              'dan memengaruhi laporan. Riwayat lama tetap ada. '
              'Pastikan tidak ada transaksi bank yang belum dicatat.',
              style: TextStyle(
                fontSize: 11.5,
                color: ctx.textMuted,
                height: 1.35,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.brandColor,
              foregroundColor: ctx.onBrand,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Catat penyesuaian'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted || !identical(controller, active)) return;
    final saved = active.confirm(preview);
    if (!mounted) return;
    setState(() {
      error = active.error;
      if (saved) {
        comparison = null;
        result = null;
        message = 'Penyesuaian tersimpan lokal dan masuk antrean sinkronisasi.';
      }
    });
  }

  String normalizeStatementAmount(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';
    final isNegative = text.startsWith('-');
    final withoutSign = text.replaceFirst('-', '').trim();
    final clean = withoutSign.replaceFirst(RegExp(r'^Rp\s*'), '');

    if (clean.contains(',')) {
      final parts = clean.split(',');
      final whole = parts[0].replaceAll('.', '');
      final fraction = parts.length > 1 ? parts[1] : '';
      final result = fraction.isEmpty ? whole : '$whole.$fraction';
      return isNegative ? '-$result' : result;
    }

    if (clean.contains('.')) {
      if (RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(clean)) {
        final whole = clean.replaceAll('.', '');
        return isNegative ? '-$whole' : whole;
      }
      final lastDot = clean.lastIndexOf('.');
      final beforeLastDot = clean.substring(0, lastDot);
      final afterLastDot = clean.substring(lastDot + 1);
      if (afterLastDot.length <= 2 && RegExp(r'^\d+$').hasMatch(afterLastDot)) {
        final whole = beforeLastDot.replaceAll('.', '');
        return '${isNegative ? '-' : ''}$whole.$afterLastDot';
      }
      final whole = clean.replaceAll('.', '');
      return isNegative ? '-$whole' : whole;
    }

    return isNegative ? '-$clean' : clean;
  }

  void _onStatementChanged(String val) {
    setState(() => comparison = null);

    final trimmed = val.trim();
    if (trimmed.isEmpty) return;

    if (trimmed.contains(',') ||
        trimmed.contains('e') ||
        trimmed.contains('E')) {
      return;
    }
    if (trimmed.contains('.')) {
      final withoutSign =
          trimmed.replaceFirst('-', '').replaceFirst(RegExp(r'^Rp\s*'), '');
      if (!RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(withoutSign)) {
        return;
      }
    }

    final isNegative = trimmed.startsWith('-');
    final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) {
      if (isNegative && statement.text != '-') {
        statement.value = const TextEditingValue(
          text: '-',
          selection: TextSelection.collapsed(offset: 1),
        );
      }
      return;
    }

    final parsed = BigInt.tryParse(digits);
    if (parsed == null) return;

    final rawDigits = parsed.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < rawDigits.length; i++) {
      if (i > 0 && (rawDigits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(rawDigits[i]);
    }

    final formatted = (isNegative ? '-' : '') + buffer.toString();
    if (statement.text != formatted) {
      statement.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  static Widget _dialogRow(
    BuildContext context,
    String label,
    String value, {
    bool isHighlight = false,
    Color? highlightColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w500,
            color: isHighlight ? context.textPrimary : context.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isHighlight ? 14 : 12,
            fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
            color: highlightColor ?? context.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _summaryRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    bool isBold = false,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: context.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: context.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 13 : 12,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? context.textPrimary,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final active = controller;
    if (active == null || !active.isCurrent) {
      return Scaffold(
        backgroundColor: context.bg,
        appBar: AppBar(
          backgroundColor: context.bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            'Ekspor & Rekonsiliasi',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: context.textPrimary,
            ),
          ),
        ),
        body: Center(
          child: Text(
            'Masuk dan tunggu data lokal tersedia.',
            style: TextStyle(color: context.textSecondary),
          ),
        ),
      );
    }
    final repo = active.repository;
    final currencies = {
      'IDR',
      ...repo.accounts.map((a) => '${a['currency']}'),
    }.toList()..sort();
    final accounts = repo.leafAccounts
        .where((a) => a['currency'] == currency)
        .toList();
    final selectedAccount = accounts.any((a) => a['id'] == accountId)
        ? accountId
        : null;
    final cash = repo.reconciliationAccounts;
    final selectedCash = cash.any((a) => a['id'] == reconciliationId)
        ? reconciliationId
        : null;
    final hidden = state.isBalanceHidden;

    Widget buildSegmentedTab(int index, IconData icon, String label) {
      final activeTab = _selectedTab == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _selectedTab = index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: activeTab ? context.brandColor : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: activeTab ? context.onBrand : context.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: activeTab
                          ? context.onBrand
                          : context.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        backgroundColor: context.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Ekspor & Rekonsiliasi',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: context.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: hidden ? 'Tampilkan nominal' : 'Sembunyikan nominal',
            icon: Icon(
              hidden
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: context.textPrimary,
            ),
            onPressed: state.toggleHideBalance,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: context.surfaceVariant,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.borderColor),
            ),
            child: Row(
              children: [
                buildSegmentedTab(
                  0,
                  Icons.table_chart_rounded,
                  'Ekspor & Backup',
                ),
                buildSegmentedTab(1, Icons.balance_rounded, 'Rekonsiliasi'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_selectedTab == 0)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.borderColor),
                boxShadow: context.softCardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          Icons.table_chart_rounded,
                          size: 20,
                          color: context.brandColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Ekspor data',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.textPrimary,
                            side: BorderSide(color: context.borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: saving ? null : () => pickDate(true),
                          icon: Icon(
                            Icons.calendar_today_rounded,
                            size: 15,
                            color: context.brandColor,
                          ),
                          label: Text(
                            'Dari ${DateFormatter.formatShort(start)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.textPrimary,
                            side: BorderSide(color: context.borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: saving ? null : () => pickDate(false),
                          icon: Icon(
                            Icons.calendar_today_rounded,
                            size: 15,
                            color: context.brandColor,
                          ),
                          label: Text(
                            'Sampai ${DateFormatter.formatShort(end)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('currency:$currency'),
                    initialValue: currency,
                    dropdownColor: context.surface,
                    decoration: InputDecoration(
                      labelText: 'Mata uang',
                      labelStyle: TextStyle(
                        color: context.textSecondary,
                        fontSize: 13,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.brandColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    items: [
                      for (final code in currencies)
                        DropdownMenuItem(value: code, child: Text(code)),
                    ],
                    onChanged: saving
                        ? null
                        : (v) => setState(() {
                            currency = v!;
                            accountId = null;
                            result = null;
                            message = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: saving ? null : () => saveExport(backup: true),
                    icon: const Icon(Icons.backup_rounded, size: 18),
                    label: Text('Simpan backup $currency (.mmbak)'),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey('export-account:$selectedAccount:$currency'),
                    initialValue: selectedAccount,
                    isExpanded: true,
                    dropdownColor: context.surface,
                    decoration: InputDecoration(
                      labelText: 'Akun ekspor',
                      labelStyle: TextStyle(
                        color: context.textSecondary,
                        fontSize: 13,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.brandColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Semua akun milik sendiri'),
                      ),
                      for (final a in accounts)
                        DropdownMenuItem(
                          value: a['id'] as String,
                          child: Text('${a['name']}'),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (v) => setState(() {
                            accountId = v;
                            result = null;
                            message = null;
                          }),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: context.brandColor,
                      foregroundColor: context.onBrand,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: saving
                        ? null
                        : () => perform(() {
                            if (end.isBefore(start)) {
                              throw StateError(
                                'Tanggal akhir harus setelah tanggal awal.',
                              );
                            }
                            result = repo.exportCalendar(
                              startDate: start,
                              endDate: end,
                              timeZone: state.timeZone,
                              currency: currency,
                              accountId: selectedAccount,
                            );
                            message = null;
                          }),
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text(
                      'Siapkan Excel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (result case final export?) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.surfaceVariant.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: context.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${export.excelRowCount} baris • ${export.currency}\n'
                            'Uang masuk: ${hidden ? '••••••' : CurrencyFormatter.formatCurrency(financialDecimal(export.credits), currency: export.currency)}\n'
                            'Uang keluar: ${hidden ? '••••••' : CurrencyFormatter.formatCurrency(financialDecimal(export.debits), currency: export.currency)}\n'
                            'Selisih: ${hidden ? '••••••' : CurrencyFormatter.formatCurrency(financialDecimal(export.credits - export.debits), currency: export.currency)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              color: context.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: context.brandColor,
                                  foregroundColor: context.onBrand,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: saving ? null : () => saveExport(),
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  saving ? 'Menyimpan…' : 'Simpan Excel',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            // Section 2: Rekonsiliasi Saldo Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.borderColor),
                boxShadow: context.softCardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          Icons.balance_rounded,
                          size: 20,
                          color: context.brandColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Rekonsiliasi saldo saat ini',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Cocokkan catatan aplikasi dengan mutasi bank',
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
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey('cash:$selectedCash'),
                    initialValue: selectedCash,
                    isExpanded: true,
                    dropdownColor: context.surface,
                    hint: Text(
                      'Pilih rekening kas / bank',
                      style: TextStyle(fontSize: 13, color: context.textMuted),
                    ),
                    decoration: InputDecoration(
                      labelText: 'Akun rekonsiliasi',
                      labelStyle: TextStyle(
                        color: context.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      prefixIcon: Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 20,
                        color: context.brandColor,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.brandColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    items: [
                      for (final a in cash)
                        DropdownMenuItem(
                          value: a['id'] as String,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${a['name']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: context.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: context.surfaceVariant,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  hidden
                                      ? '••••••'
                                      : CurrencyFormatter.formatCurrency(
                                          a['balance'],
                                          currency: '${a['currency'] ?? 'IDR'}',
                                        ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: context.brandColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      reconciliationId = v;
                      comparison = null;
                      message = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: statement,
                    decoration: InputDecoration(
                      labelText: 'Saldo rekening koran',
                      hintText: '0',
                      prefixText: 'Rp ',
                      prefixStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: context.textPrimary,
                      ),
                      prefixIcon: Icon(
                        Icons.receipt_long_rounded,
                        size: 20,
                        color: context.brandColor,
                      ),
                      helperText:
                          'Saldo riil saat ini (mendukung minus jika overdraft)',
                      helperMaxLines: 2,
                      helperStyle: TextStyle(
                        fontSize: 11,
                        color: context.textMuted,
                      ),
                      labelStyle: TextStyle(
                        color: context.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.brandColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    onChanged: _onStatementChanged,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: reference,
                    maxLength: 500,
                    decoration: InputDecoration(
                      labelText: 'Referensi rekening koran / alasan',
                      hintText: 'Contoh: Rekening koran per 10 Nov 2026',
                      prefixIcon: Icon(
                        Icons.description_outlined,
                        size: 20,
                        color: context.textSecondary,
                      ),
                      helperText:
                          'Wajib diisi sebagai catatan audit rekonsiliasi',
                      helperStyle: TextStyle(
                        fontSize: 11,
                        color: context.textMuted,
                      ),
                      labelStyle: TextStyle(
                        color: context.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.brandColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (_) => setState(() => comparison = null),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.brandColor,
                      side: BorderSide(
                        color: context.brandColor,
                        width: 1.2,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => perform(() {
                      comparison = repo.compare(
                        selectedCash ?? '',
                        normalizeStatementAmount(statement.text),
                        reference.text,
                      );
                      message = null;
                    }),
                    icon: Icon(
                      Icons.compare_arrows_rounded,
                      size: 18,
                      color: context.brandColor,
                    ),
                    label: const Text(
                      'Bandingkan saldo',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (comparison case final preview?) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: preview.difference == BigInt.zero
                            ? context.incomeBg
                            : context.surfaceVariant.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: preview.difference == BigInt.zero
                              ? context.incomeColor.withValues(alpha: 0.3)
                              : context.borderColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: preview.difference == BigInt.zero
                                      ? context.incomeColor
                                      : (preview.difference > BigInt.zero
                                            ? context.brandColor
                                            : context.expenseColor),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  preview.difference == BigInt.zero
                                      ? Icons.check_rounded
                                      : (preview.difference > BigInt.zero
                                            ? Icons.add_rounded
                                            : Icons.remove_rounded),
                                  size: 14,
                                  color: context.onBrand,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  preview.difference == BigInt.zero
                                      ? 'Saldo Cocok & Sesuai'
                                      : (preview.difference > BigInt.zero
                                            ? 'Selisih Lebih (Surplus)'
                                            : 'Selisih Kurang (Defisit)'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: preview.difference == BigInt.zero
                                        ? context.incomeColor
                                        : context.textPrimary,
                                  ),
                                ),
                              ),
                              if (preview.difference == BigInt.zero)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.incomeColor.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Cocok',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: context.incomeColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: context.borderColor.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                            child: Column(
                              children: [
                                _summaryRow(
                                  icon: Icons.account_balance_wallet_rounded,
                                  label: 'Saldo Tercatat di Aplikasi',
                                  value: hidden
                                      ? '••••••'
                                      : CurrencyFormatter.formatMinorRupiah(
                                          preview.recorded,
                                        ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Divider(
                                    height: 1,
                                    color: context.dividerColor,
                                  ),
                                ),
                                _summaryRow(
                                  icon: Icons.receipt_long_rounded,
                                  label: 'Saldo Rekening Koran Bank',
                                  value: hidden
                                      ? '••••••'
                                      : CurrencyFormatter.formatMinorRupiah(
                                          preview.statement,
                                        ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Divider(
                                    height: 1,
                                    color: context.dividerColor,
                                  ),
                                ),
                                _summaryRow(
                                  icon: Icons.difference_rounded,
                                  label: 'Selisih Penyesuaian',
                                  value: hidden
                                      ? '••••••'
                                      : preview.difference == BigInt.zero
                                      ? 'Rp 0'
                                      : '${preview.difference > BigInt.zero ? '+' : '-'}${CurrencyFormatter.formatMinorRupiah(preview.difference.abs())}',
                                  valueColor: preview.difference == BigInt.zero
                                      ? context.incomeColor
                                      : (preview.difference > BigInt.zero
                                            ? context.incomeColor
                                            : context.expenseColor),
                                  isBold: true,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (preview.difference == BigInt.zero)
                            Text(
                              'Saldo lokal Anda sudah identik dengan rekening koran. Tidak ada transaksi penyesuaian yang perlu dibuat.',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.textMuted,
                                height: 1.35,
                              ),
                            )
                          else ...[
                            Text(
                              preview.difference > BigInt.zero
                                  ? 'Saldo rekening koran lebih tinggi. Menyetujui akan mencatat transaksi pemasukan penyesuaian baru.'
                                  : 'Saldo rekening koran lebih rendah. Menyetujui akan mencatat transaksi pengeluaran penyesuaian baru.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.textMuted,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: context.brandColor,
                                foregroundColor: context.onBrand,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.tune_rounded, size: 18),
                              onPressed: confirm,
                              label: const Text(
                                'Tinjau penyesuaian',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (error != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.expenseBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.expenseColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 16,
                    color: context.expenseColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: context.expenseColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (message != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.incomeBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.incomeColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: context.incomeColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SelectableText(
                      message!,
                      style: TextStyle(
                        color: context.incomeColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Material(
            color: context.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: context.textSecondary,
              ),
              title: Text(
                'Catatan ekspor & rekonsiliasi',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimary,
                ),
              ),
              children: [
                Text(
                  '• Ekspor hanya mencakup akun milik sendiri (termasuk mutasi lokal pending) mengikuti zona waktu di Pengaturan.\n'
                  '• Backup .mmbak menyimpan seluruh riwayat mata uang terpilih tanpa filter tanggal (detail investasi & pinjaman tidak dipulihkan di Money Manager).\n'
                  '• Rekonsiliasi membandingkan saldo kas IDR saat ini dengan rekening koran dan mencatat selisih sebagai transaksi penyesuaian baru.',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
