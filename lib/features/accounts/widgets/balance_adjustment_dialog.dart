import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/widgets/app_bottom_sheet_scaffold.dart';
import '../../../core/widgets/nominal_quick_keys.dart';
import '../models/balance_adjustment.dart';

class BalanceAdjustmentDialog extends StatefulWidget {
  final AppState state;
  final String accountId;
  const BalanceAdjustmentDialog({
    super.key,
    required this.state,
    required this.accountId,
  });

  static Future<void> show(
    BuildContext context, {
    required AppState state,
    required String accountId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BalanceAdjustmentDialog(
        state: state,
        accountId: accountId,
      ),
    );
  }

  @override
  State<BalanceAdjustmentDialog> createState() =>
      _BalanceAdjustmentDialogState();
}

class _BalanceAdjustmentDialogState extends State<BalanceAdjustmentDialog> {
  final controller = TextEditingController();
  String? error;
  int? initialBalance;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    initialBalance = widget.state.getAccountById(widget.accountId)?.balance;
    if (initialBalance != null) {
      if (widget.state.isBalanceHidden) {
        controller.text = initialBalance.toString();
      } else {
        controller.text = CurrencyFormatter.formatRupiah(
          initialBalance!,
          withSign: initialBalance! < 0,
        );
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onAmountChanged(String val) {
    setState(() {
      error = null;
    });

    if (widget.state.isBalanceHidden) {
      return;
    }

    final trimmed = val.trim();
    if (trimmed.isEmpty) {
      return;
    }

    // If user enters invalid characters like decimals, don't auto-format over it, let validation show the error
    if (trimmed.contains(',') ||
        trimmed.contains('e') ||
        trimmed.contains('E')) {
      return;
    }
    if (trimmed.contains('.')) {
      final withoutRp = trimmed.replaceFirst(RegExp(r'^-?Rp\s*'), '');
      if (!withoutRp.contains('.') ||
          !RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(withoutRp)) {
        if (!trimmed.startsWith('Rp') && !trimmed.startsWith('-Rp')) {
          return;
        }
      }
    }

    final isNegative = trimmed.startsWith('-');
    final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) {
      if (isNegative && controller.text != '-') {
        controller.value = const TextEditingValue(
          text: '-',
          selection: TextSelection.collapsed(offset: 1),
        );
      }
      return;
    }

    final parsed = int.tryParse(digits);
    if (parsed == null) return;

    final formattedDigits = CurrencyFormatter.formatRupiah(parsed);
    final formatted = isNegative ? '-$formattedDigits' : formattedDigits;

    if (controller.text != formatted) {
      controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  int? _parseInput(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final isNegative = trimmed.startsWith('-');
    final clean = trimmed.replaceFirst('-', '').trim();

    // Check for decimals, commas or exponential notation
    if (clean.contains(',') || clean.contains('e') || clean.contains('E')) {
      throw const ApiFailure(
        'Masukkan nominal Rupiah utuh (tanpa pecahan desimal).',
      );
    }

    if (clean.contains('.')) {
      final withoutRp = clean.replaceFirst(RegExp(r'^Rp\s*'), '');
      if (!RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(withoutRp)) {
        throw const ApiFailure(
          'Masukkan nominal Rupiah utuh (tanpa pecahan desimal).',
        );
      }
    }

    final digits = clean.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) {
      if (trimmed == '-' || trimmed == '-Rp') return null;
      throw const ApiFailure(
        'Masukkan nominal Rupiah utuh (tanpa pecahan desimal).',
      );
    }

    final rawString = isNegative ? '-$digits' : digits;
    return parseAdjustmentTarget(rawString);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        int? target;
        int? delta;
        String? validation;
        final account = widget.state.getAccountById(widget.accountId);
        if (account == null) {
          validation = 'Akun tidak ditemukan.';
        } else if (account.balance != initialBalance) {
          validation = 'Saldo berubah. Tutup dan buka kembali Ubah Saldo.';
        } else {
          try {
            target = _parseInput(controller.text);
            if (target != null) {
              delta = adjustmentDifference(account.balance, target);
            }
          } catch (e) {
            validation = formatUserError(e);
          }
        }
        return AppBottomSheetScaffold(
          title: 'Ubah Saldo',
          subtitle: account?.name,
          onClose: isSaving ? () {} : null,
          footer: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isSaving ? null : () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: target == null || delta == null || isSaving
                      ? null
                      : () {
                          setState(() {
                            isSaving = true;
                            error = null;
                          });
                          try {
                            widget.state.adjustAccountBalance(
                              widget.accountId,
                              target!,
                              expectedBalance: initialBalance,
                            );
                            HapticFeedback.mediumImpact();
                            Navigator.pop(context);
                          } catch (e) {
                            setState(() {
                              isSaving = false;
                              error = formatUserError(e);
                            });
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan'),
                ),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Saldo saat ini: ${widget.state.isBalanceHidden ? '••••••' : initialBalance == null ? '-' : CurrencyFormatter.formatRupiah(initialBalance!, withSign: initialBalance! < 0)}',
                        style: AppTextStyles.money(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Target Saldo Baru',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: controller,
                enabled: !isSaving,
                autofocus: true,
                obscureText: widget.state.isBalanceHidden,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                style: AppTextStyles.money(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.3,
                ),
                decoration: InputDecoration(
                  hintText: widget.state.isBalanceHidden ? '••••••' : 'Rp 0',
                  prefixIcon: Icon(
                    Icons.payments_rounded,
                    color: widget.state.isBalanceHidden
                        ? AppColors.textMuted
                        : AppColors.primary,
                    size: 20,
                  ),
                  errorText:
                      error ?? (controller.text.isEmpty ? null : validation),
                ),
                onChanged: _onAmountChanged,
              ),
              if (!widget.state.isBalanceHidden)
                NominalQuickKeys(
                  controller: controller,
                  mode: NominalFormatMode.rupiahWithPrefix,
                  keyPrefix: 'balance_adjust',
                  onChanged: _onAmountChanged,
                ),
              const SizedBox(height: 12),
              if (delta != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: delta == 0
                        ? AppColors.surfaceVariant
                        : delta > 0
                        ? AppColors.incomeLight
                        : AppColors.expenseLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: delta == 0
                          ? AppColors.border
                          : delta > 0
                          ? AppColors.income.withValues(alpha: 0.3)
                          : AppColors.expense.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        delta == 0
                            ? Icons.check_circle_outline_rounded
                            : delta > 0
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 16,
                        color: delta == 0
                            ? AppColors.textSecondary
                            : delta > 0
                            ? AppColors.income
                            : AppColors.expense,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          delta == 0
                              ? 'Tidak ada perubahan'
                              : '${delta > 0 ? 'Pemasukan' : 'Pengeluaran'}: ${widget.state.isBalanceHidden ? '••••••' : '${delta > 0 ? '+' : '-'}${CurrencyFormatter.formatRupiah(delta.abs())}'}',
                          style: AppTextStyles.money(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: delta == 0
                                ? AppColors.textSecondary
                                : delta > 0
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              const Text(
                'Selisih saldo dicatat sebagai transaksi penyesuaian pada akun ini.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                  height: 1.35,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
