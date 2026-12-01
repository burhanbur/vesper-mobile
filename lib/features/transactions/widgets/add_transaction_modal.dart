import '../../obligations/pages/obligations_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/utils/string_formatter.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/nominal_quick_keys.dart';
import '../../accounts/widgets/account_picker_sheet.dart';
import '../../categories/models/category.dart';
import '../models/transaction.dart';

class AddTransactionModal extends StatefulWidget {
  final TransactionType initialType;
  final String? initialAccountId;
  final String? initialToAccountId;
  final TransactionItem? transactionToEdit;

  const AddTransactionModal({
    super.key,
    this.initialType = TransactionType.expense,
    this.initialAccountId,
    this.initialToAccountId,
    this.transactionToEdit,
  });

  static Future<void> show(
    BuildContext context, {
    TransactionType initialType = TransactionType.expense,
    String? initialAccountId,
    String? initialToAccountId,
    TransactionItem? transactionToEdit,
  }) {
    final cached = transactionToEdit == null
        ? null
        : AppStateScope.of(context).repository
              ?.row('transactions', transactionToEdit.id);
    if (cached != null &&
        cached.containsKey('category_id') &&
        cached['category_id'] == null &&
        transactionToEdit?.type != TransactionType.transfer &&
        transactionToEdit?.transferId == null) {
      return showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Transaksi turunan tidak dapat diubah'),
          content: const SingleChildScrollView(
            child: Text(
              'Transaksi kas ini dikelola oleh modul asalnya dan tidak dapat diubah atau dihapus secara langsung.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddTransactionModal(
        initialType: initialType,
        initialAccountId: initialAccountId,
        initialToAccountId: initialToAccountId,
        transactionToEdit: transactionToEdit,
      ),
    );
  }

  @override
  State<AddTransactionModal> createState() => _AddTransactionModalState();
}

class _AddTransactionModalState extends State<AddTransactionModal> {
  late TransactionType _selectedType;
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _feeController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  String? _selectedAccountId;
  String? _selectedToAccountId;
  String _selectedCategory = 'Makanan & Minuman';
  DateTime _selectedDate = DateTime.now();
  bool _showExpenseFee = false;

  bool get _isEditing => widget.transactionToEdit != null;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final toEdit = widget.transactionToEdit;
    if (toEdit != null) {
      _selectedType = toEdit.type;
      if (toEdit.type == TransactionType.transfer) {
        if (toEdit.isIncoming) {
          _selectedAccountId = toEdit.toAccountId ?? widget.initialAccountId;
          _selectedToAccountId = toEdit.accountId;
        } else {
          _selectedAccountId = toEdit.accountId;
          _selectedToAccountId =
              toEdit.toAccountId ?? widget.initialToAccountId;
        }
      } else {
        _selectedAccountId = toEdit.accountId;
        _selectedToAccountId = toEdit.toAccountId;
      }
      _selectedCategory = toEdit.categoryName;
      _selectedDate = toEdit.date;
      _noteController.text = toEdit.note ?? '';
      _amountController.text = CurrencyFormatter.formatRupiah(toEdit.amount);
    } else {
      _selectedType = widget.initialType;
      _selectedAccountId = widget.initialAccountId;
      _selectedToAccountId = widget.initialToAccountId;
      if (_selectedType == TransactionType.income) {
        _selectedCategory = 'Gaji';
      } else if (_selectedType == TransactionType.transfer) {
        _selectedCategory = 'Transfer Antar Akun';
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onFeeChanged(String val) {
    if (RegExp(r'[,\.]\d{1,2}$').hasMatch(val)) {
      setState(() {});
      return;
    }
    final parsed = CurrencyFormatter.parseRupiah(val);
    if (parsed == 0) {
      _feeController.value = const TextEditingValue(text: '');
      setState(() {});
      return;
    }
    final formatted = CurrencyFormatter.formatRupiah(parsed);
    _feeController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    setState(() {});
  }

  void _onAmountChanged(String val) {
    if (RegExp(r'[,\.]\d{1,2}$').hasMatch(val)) {
      // Keep unsupported fractions visible; do not silently coerce them.
      return;
    }
    final parsed = CurrencyFormatter.parseRupiah(val);
    if (parsed == 0) {
      _amountController.value = const TextEditingValue(text: '');
      return;
    }
    final formatted = CurrencyFormatter.formatRupiah(parsed);
    _amountController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  Future<void> _submit() async {
    if (_isSaving) return;

    final state = AppStateScope.of(context);
    final availableIds = state.selectableAccounts.map((a) => a.id).toSet();
    if (!availableIds.contains(_selectedAccountId) ||
        (_selectedType == TransactionType.transfer &&
            !availableIds.contains(_selectedToAccountId))) {
      AppToast.showError(context, 'Pilih akun yang tersedia.');
      return;
    }

    if (RegExp(r'[,\.]\d{1,2}$').hasMatch(_amountController.text)) {
      AppToast.showError(
        context,
        'Nominal pecahan Rupiah belum didukung; masukkan Rupiah utuh.',
      );
      return;
    }
    final amount = CurrencyFormatter.parseRupiah(_amountController.text);
    if (amount <= 0) {
      AppToast.showError(context, 'Nominal harus lebih dari Rp 0');
      return;
    }

    final accountId = _selectedAccountId ?? state.selectableAccounts.first.id;
    var fee = 0;
    if (_selectedType == TransactionType.transfer) {
      final toAccountId =
          _selectedToAccountId ??
          (state.selectableAccounts.length > 1
              ? state.selectableAccounts[1].id
              : state.selectableAccounts.first.id);

      if (accountId == toAccountId) {
        AppToast.showError(
          context,
          'Akun asal dan akun tujuan transfer harus berbeda!',
        );
        return;
      }
    }
    if (!_isEditing &&
        (_selectedType == TransactionType.transfer ||
            _selectedType == TransactionType.expense) &&
        _feeController.text.trim().isNotEmpty) {
      if (RegExp(r'[,\.]\d{1,2}$').hasMatch(_feeController.text)) {
        AppToast.showError(
          context,
          'Biaya admin pecahan Rupiah belum didukung; masukkan Rupiah utuh.',
        );
        return;
      }
      fee = CurrencyFormatter.parseRupiah(_feeController.text);
    }

    if (_isEditing &&
        (_selectedType == TransactionType.transfer ||
            widget.transactionToEdit?.type == TransactionType.transfer ||
            widget.transactionToEdit?.transferId != null)) {
      if (widget.transactionToEdit?.transferId == null) {
        AppToast.showError(context, 'ID transfer tidak valid.');
        return;
      }
      final toAccountId = _selectedToAccountId;
      if (toAccountId == null || toAccountId == accountId) {
        AppToast.showError(context, 'Pilih dua akun berbeda.');
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final saved = _saveTransaction(
        amount: amount,
        accountId: accountId,
        fee: fee,
      );
      if (!saved && mounted) {
        setState(() => _isSaving = false);
      }
    } on ApiFailure catch (error) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppToast.showError(context, formatUserError(error));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppToast.showError(
          context,
          'Gagal menyimpan transaksi: ${formatUserError(e)}',
        );
      }
    }
  }

  bool _saveTransaction({
    required int amount,
    required String accountId,
    int fee = 0,
  }) {
    final state = AppStateScope.of(context);

    if (_isEditing) {
      if (_selectedType == TransactionType.transfer ||
          widget.transactionToEdit?.type == TransactionType.transfer ||
          widget.transactionToEdit?.transferId != null) {
        final transferId = widget.transactionToEdit?.transferId;
        if (transferId == null) {
          AppToast.showError(context, 'ID transfer tidak valid.');
          return false;
        }
        final toAccountId = _selectedToAccountId;
        if (toAccountId == null || toAccountId == accountId) {
          AppToast.showError(context, 'Pilih dua akun berbeda.');
          return false;
        }
        state.updateTransfer(
          transferId: transferId,
          fromAccountId: accountId,
          toAccountId: toAccountId,
          amount: amount,
          date: _selectedDate,
          note: _noteController.text.trim().isNotEmpty
              ? _noteController.text.trim()
              : null,
        );
      } else {
        state.updateTransaction(
          id: widget.transactionToEdit!.id,
          type: _selectedType,
          amount: amount,
          accountId: accountId,
          categoryName: _selectedCategory,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      }
    } else if (_selectedType == TransactionType.transfer) {
      final toAccountId =
          _selectedToAccountId ??
          (state.selectableAccounts.length > 1
              ? state.selectableAccounts[1].id
              : state.selectableAccounts.first.id);

      state.addTransaction(
        type: TransactionType.transfer,
        amount: amount,
        accountId: accountId,
        toAccountId: toAccountId,
        categoryName: 'Transfer Antar Akun',
        note: _noteController.text.trim().isNotEmpty
            ? _noteController.text.trim()
            : 'Transfer antar akun',
        date: _selectedDate,
        fee: fee,
      );
    } else {
      state.addTransaction(
        type: _selectedType,
        amount: amount,
        accountId: accountId,
        categoryName: _selectedCategory,
        note: _noteController.text.trim(),
        date: _selectedDate,
        fee: _selectedType == TransactionType.expense ? fee : 0,
      );
    }

    HapticFeedback.mediumImpact();
    final message = _isEditing
        ? (_selectedType == TransactionType.transfer
              ? 'Perubahan transfer berhasil disimpan!'
              : 'Perubahan transaksi berhasil disimpan!')
        : (state.isOfflineMode
              ? 'Transaksi tersimpan di perangkat (disinkronkan saat online)'
              : 'Transaksi berhasil disimpan!');
    Navigator.of(context).pop();
    AppToast.showSuccess(context, message);
    return true;
  }

  void _showQuickAddCategoryDialog(
    BuildContext context,
    AppState state,
    bool isIncome,
  ) {
    final textController = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (dialogCtx) => Material(
        color: dialogCtx.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(dialogCtx).viewInsets.bottom,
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
                      color: dialogCtx.borderColor,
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
                          color: isIncome
                              ? dialogCtx.incomeBg
                              : dialogCtx.expenseBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isIncome
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                          color: isIncome
                              ? dialogCtx.incomeColor
                              : dialogCtx.expenseColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          isIncome
                              ? 'Tambah Kategori Pemasukan'
                              : 'Tambah Kategori Pengeluaran',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: dialogCtx.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: dialogCtx.textSecondary,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: dialogCtx.dividerColor),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: TextField(
                    controller: textController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    style: TextStyle(color: dialogCtx.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Nama Kategori',
                      hintText: 'Nama kategori baru...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  decoration: BoxDecoration(
                    color: dialogCtx.surface,
                    border: Border(
                      top: BorderSide(color: dialogCtx.dividerColor),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            final rawName = textController.text.trim();
                            if (rawName.isNotEmpty) {
                              final name = StringFormatter.capitalizeWords(
                                rawName,
                              );
                              state.addCategory(
                                name: name,
                                type: isIncome
                                    ? CategoryType.income
                                    : CategoryType.expense,
                                icon: isIncome
                                    ? Icons.payments_rounded
                                    : Icons.shopping_cart_rounded,
                                color: isIncome
                                    ? AppColors.income
                                    : AppColors.expense,
                              );
                              setState(() => _selectedCategory = name);
                              Navigator.of(dialogCtx).pop();
                            }
                          },
                          child: const Text('Simpan'),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final selectableAccounts = state.selectableAccounts;

    _selectedAccountId ??= selectableAccounts.isNotEmpty
        ? selectableAccounts.first.id
        : null;
    if (_selectedType == TransactionType.transfer &&
        _selectedToAccountId == null) {
      _selectedToAccountId = selectableAccounts
          .where((account) => account.id != _selectedAccountId)
          .firstOrNull
          ?.id;
    }

    // PRD 4.4 Rule: Categories switch according to selected account's owner!
    final isIncome = _selectedType == TransactionType.income;
    final currentCategories =
        List<String>.of(
          state.getCategoriesForAccount(
            _selectedAccountId ?? '',
            isIncome: isIncome,
          ),
        )..sort((a, b) {
          final comparison = a.toLowerCase().compareTo(b.toLowerCase());
          return comparison != 0 ? comparison : a.compareTo(b);
        });

    if (!currentCategories.contains(_selectedCategory) &&
        currentCategories.isNotEmpty) {
      _selectedCategory = currentCategories.first;
    }

    final selectedAcc = state.getAccountById(_selectedAccountId ?? '');
    final isOtherMemberAccount =
        selectedAcc != null && selectedAcc.ownerUserId != state.currentUserId;

    final transferColor = context.isDark
        ? const Color(0xFF60A5FA)
        : AppColors.transfer;
    final transferBg = context.isDark
        ? const Color(0xFF60A5FA).withValues(alpha: 0.15)
        : AppColors.transferLight;

    return Container(
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      margin: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 12,
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top drag handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: context.borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header & Close Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _isEditing ? 'Ubah Transaksi' : 'Tambah Transaksi',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color: context.textSecondary,
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Segmented Type Selector (Pengeluaran, Pemasukan, Transfer)
                    // When editing a transfer, keep it locked to Transfer so destination picker stays intact.
                    if (!_isEditing)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: context.isDark
                              ? context.bg
                              : context.surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: context.isDark
                              ? Border.all(color: context.borderColor)
                              : null,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _buildTypeButton(
                                type: TransactionType.expense,
                                label: 'Pengeluaran',
                                activeColor: context.expenseColor,
                              ),
                            ),
                            Expanded(
                              child: _buildTypeButton(
                                type: TransactionType.income,
                                label: 'Pemasukan',
                                activeColor: context.incomeColor,
                              ),
                            ),
                            Expanded(
                              child: _buildTypeButton(
                                type: TransactionType.transfer,
                                label: 'Transfer',
                                activeColor: transferColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_selectedType == TransactionType.transfer ||
                        widget.transactionToEdit?.type ==
                            TransactionType.transfer ||
                        widget.transactionToEdit?.transferId != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: transferBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: transferColor.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 18,
                              color: transferColor,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Edit Transfer Antar Akun',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: transferColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: context.isDark
                              ? context.bg
                              : context.surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: context.isDark
                              ? Border.all(color: context.borderColor)
                              : null,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _buildTypeButton(
                                type: TransactionType.expense,
                                label: 'Pengeluaran',
                                activeColor: context.expenseColor,
                              ),
                            ),
                            Expanded(
                              child: _buildTypeButton(
                                type: TransactionType.income,
                                label: 'Pemasukan',
                                activeColor: context.incomeColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (_selectedType == TransactionType.transfer)
                      TextButton.icon(
                        icon: const Icon(Icons.handshake_outlined),
                        label: const Text(
                          'Utang ke orang? Buka Utang & Piutang',
                        ),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const ObligationsPage(),
                          ),
                        ),
                      ),
                    const SizedBox(height: 18),

                    // Nominal Input
                    Text(
                      'Nominal',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      style: AppTextStyles.money(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Rp 0',
                        prefixIcon: Icon(
                          Icons.payments_rounded,
                          color: context.brandColor,
                        ),
                      ),
                      onChanged: _onAmountChanged,
                    ),
                    NominalQuickKeys(
                      controller: _amountController,
                      mode: NominalFormatMode.rupiahWithPrefix,
                    ),

                    // Categories right below Nominal for <5s entry
                    if (_selectedType != TransactionType.transfer) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Kategori',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.textSecondary,
                            ),
                          ),
                          if (isOtherMemberAccount)
                            Text(
                              '(Kategori milik ${selectedAcc.ownerName})',
                              style: TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: context.brandSoftFg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...currentCategories.map((cat) {
                            final isSelected = _selectedCategory == cat;
                            final categoryObj = state.getCategoryByName(cat);
                            return ChoiceChip(
                              showCheckmark: false,
                              avatar: categoryObj != null
                                  ? Icon(
                                      categoryObj.icon,
                                      size: 15,
                                      color: isSelected
                                          ? context.onBrand
                                          : categoryObj.color,
                                    )
                                  : null,
                              label: Text(cat),
                              selected: isSelected,
                              selectedColor: context.brandColor,
                              backgroundColor: context.isDark
                                  ? context.surfaceVariant
                                  : context.surface,
                              side: BorderSide(
                                color: isSelected
                                    ? context.brandColor
                                    : context.borderColor,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? context.onBrand
                                    : context.textPrimary,
                              ),
                              onSelected: (val) {
                                if (val) {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _selectedCategory = cat;
                                  });
                                }
                              },
                            );
                          }),
                          ActionChip(
                            avatar: Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: context.brandColor,
                            ),
                            label: const Text('Tambah Kategori'),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.brandColor,
                            ),
                            side: BorderSide(color: context.borderColor),
                            backgroundColor: context.surfaceVariant,
                            onPressed: () => _showQuickAddCategoryDialog(
                              context,
                              state,
                              isIncome,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Akun Selector (Supporting pockets)
                    AccountSelectorTile(
                      label: _selectedType == TransactionType.transfer
                          ? 'Dari Akun Asal'
                          : 'Pilih Akun',
                      account: selectedAcc,
                      onTap: () async {
                        final picked = await AccountPickerSheet.show(
                          context,
                          title: _selectedType == TransactionType.transfer
                              ? 'Pilih Akun Asal'
                              : 'Pilih Akun',
                          selectedAccountId: _selectedAccountId,
                          accounts: selectableAccounts
                              .where(
                                (a) =>
                                    !a.isCreditCard ||
                                    _selectedType == TransactionType.expense,
                              )
                              .toList(),
                        );
                        if (mounted && picked != null) {
                          setState(() {
                            _selectedAccountId = picked.id;
                          });
                        }
                      },
                    ),

                    // If Transfer: Ke Akun Tujuan
                    if (_selectedType == TransactionType.transfer) ...[
                      const SizedBox(height: 14),
                      Builder(
                        builder: (context) {
                          final selectedToAcc = state.getAccountById(
                            _selectedToAccountId ?? '',
                          );
                          return AccountSelectorTile(
                            label: 'Ke Akun Tujuan',
                            account: selectedToAcc,
                            onTap: () async {
                              final picked = await AccountPickerSheet.show(
                                context,
                                title: 'Pilih Akun Tujuan',
                                selectedAccountId: _selectedToAccountId,
                                accounts: selectableAccounts
                                    .where((a) => a.id != _selectedAccountId)
                                    .toList(),
                              );
                              if (mounted && picked != null) {
                                setState(() {
                                  _selectedToAccountId = picked.id;
                                });
                              }
                            },
                          );
                        },
                      ),
                      if (!_isEditing) ...[
                        const SizedBox(height: 14),
                        ..._buildAdminFeeInputs(),
                      ],
                    ],

                    if (selectedAcc?.isCreditCard == true ||
                        state
                                .getAccountById(_selectedToAccountId ?? '')
                                ?.isCreditCard ==
                            true) ...[
                      Builder(
                        builder: (context) {
                          final card = _selectedType == TransactionType.transfer
                              ? state.getAccountById(_selectedToAccountId ?? '')
                              : selectedAcc;
                          if (card?.isCreditCard != true) {
                            return const SizedBox.shrink();
                          }
                          final summary = card!.creditSummary;
                          final isHidden = state.isBalanceHidden;
                          final debtStr = isHidden
                              ? '••••••'
                              : CurrencyFormatter.formatMinorRupiah(summary.debt);
                          final remainingStr = isHidden
                              ? '••••••'
                              : summary.remaining == null
                              ? 'Tidak dilacak'
                              : CurrencyFormatter.formatMinorRupiah(
                                  summary.remaining!,
                                );
                          final overpaymentStr = isHidden
                              ? '••••••'
                              : CurrencyFormatter.formatMinorRupiah(
                                  summary.overpayment,
                                );

                          return Container(
                            margin: const EdgeInsets.only(top: 10, bottom: 4),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: context.brandColor.withValues(
                                alpha: context.isDark ? 0.1 : 0.05,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: context.brandColor.withValues(
                                  alpha: context.isDark ? 0.28 : 0.2,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: context.brandColor.withValues(
                                          alpha: context.isDark ? 0.18 : 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        Icons.credit_card_rounded,
                                        size: 16,
                                        color: context.brandColor,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Info Kartu: ${card.name}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: context.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.brandColor.withValues(
                                          alpha: context.isDark ? 0.18 : 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Kartu Kredit',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: context.brandColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.surface,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: context.borderColor
                                                .withValues(
                                                  alpha: context.isDark
                                                      ? 0.9
                                                      : 0.7,
                                                ),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Utang Terpakai',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: context.textMuted,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              debtStr,
                                              style: AppTextStyles.money(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: context.expenseColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.surface,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: context.borderColor
                                                .withValues(
                                                  alpha: context.isDark
                                                      ? 0.9
                                                      : 0.7,
                                                ),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Sisa Limit',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: context.textMuted,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              remainingStr,
                                              style: AppTextStyles.money(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: context.brandColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (summary.overpayment > BigInt.zero) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.infoBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.account_balance_wallet_outlined,
                                          size: 14,
                                          color: context.infoColor,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Kelebihan Bayar: $overpaymentStr',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: context.infoColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 13,
                                      color: context.textMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Pencatatan ini tidak melakukan debet otomatis ke bank. Melebihi limit atau kelebihan bayar tidak menghalangi pencatatan.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: context.textMuted,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Tanggal & Waktu (with quick Hari ini / Kemarin pills)
                    Builder(
                      builder: (context) {
                        final nowLocal = state.timeZone.at(DateTime.now());
                        final selLocal = state.timeZone.at(_selectedDate);
                        final isToday =
                            selLocal.year == nowLocal.year &&
                            selLocal.month == nowLocal.month &&
                            selLocal.day == nowLocal.day;
                        final yesterdayLocal = nowLocal.subtract(
                          const Duration(days: 1),
                        );
                        final isYesterday =
                            selLocal.year == yesterdayLocal.year &&
                            selLocal.month == yesterdayLocal.month &&
                            selLocal.day == yesterdayLocal.day;

                        Widget dateQuickPill(
                          String label,
                          bool active,
                          DateTime targetLocal,
                        ) {
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              final updated = DateTime(
                                targetLocal.year,
                                targetLocal.month,
                                targetLocal.day,
                                selLocal.hour,
                                selLocal.minute,
                                selLocal.second,
                              );
                              setState(() {
                                _selectedDate = state.timeZone.fromCalendar(
                                  updated,
                                );
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? context.brandColor
                                    : context.surfaceVariant,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? context.onBrand
                                      : context.textSecondary,
                                ),
                              ),
                            ),
                          );
                        }

                        return SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Text(
                                'Tanggal & Waktu',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.textSecondary,
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  dateQuickPill('Hari ini', isToday, nowLocal),
                                  dateQuickPill(
                                    'Kemarin',
                                    isYesterday,
                                    yesterdayLocal,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        // Date Picker
                        Expanded(
                          flex: 3,
                          child: Semantics(
                            button: true,
                            label: 'Pilih tanggal',
                            child: InkWell(
                              key: const ValueKey('transaction_date_picker'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final calendar = state.timeZone.at(
                                  _selectedDate,
                                );
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: calendar,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) {
                                  final updatedCalendar = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    calendar.hour,
                                    calendar.minute,
                                    calendar.second,
                                  );
                                  setState(() {
                                    _selectedDate = state.timeZone.fromCalendar(
                                      updatedCalendar,
                                    );
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: context.surfaceVariant,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.calendar_today_rounded,
                                      size: 16,
                                      color: context.brandColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        DateFormatter.formatShort(
                                          state.timeZone.at(_selectedDate),
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: context.textPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Time Picker
                        Expanded(
                          flex: 2,
                          child: Semantics(
                            button: true,
                            label: 'Pilih waktu',
                            child: InkWell(
                              key: const ValueKey('transaction_time_picker'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final calendar = state.timeZone.at(
                                  _selectedDate,
                                );
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay(
                                    hour: calendar.hour,
                                    minute: calendar.minute,
                                  ),
                                );
                                if (picked != null) {
                                  final updatedCalendar = DateTime(
                                    calendar.year,
                                    calendar.month,
                                    calendar.day,
                                    picked.hour,
                                    picked.minute,
                                    calendar.second,
                                  );
                                  setState(() {
                                    _selectedDate = state.timeZone.fromCalendar(
                                      updatedCalendar,
                                    );
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: context.surfaceVariant,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.access_time_rounded,
                                      size: 16,
                                      color: context.brandColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        DateFormatter.formatTime(
                                          _selectedDate,
                                          timeZone: state.timeZone,
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: context.textPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Deskripsi
                    Text(
                      'Deskripsi (opsional)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const ValueKey('transaction_description_input'),
                      controller: _noteController,
                      style: TextStyle(color: context.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Contoh: Nasi Padang, Belanja Mingguan',
                        prefixIcon: Icon(
                          Icons.edit_note_rounded,
                          color: context.textMuted,
                        ),
                      ),
                    ),

                    // Biaya Admin (collapsible on Pengeluaran; Transfer shows it right after accounts)
                    if (!_isEditing &&
                        _selectedType == TransactionType.expense) ...[
                      const SizedBox(height: 12),
                      if (!_showExpenseFee && _feeController.text.isEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('expense_fee_toggle'),
                            style: TextButton.styleFrom(
                              foregroundColor: context.brandColor,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: context.surfaceVariant,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _showExpenseFee = true);
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(
                              'Tambah biaya admin (opsional)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                      else
                        ..._buildAdminFeeInputs(),
                    ],

                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: context.surface,
                border: Border(top: BorderSide(color: context.dividerColor)),
              ),
              child: ElevatedButton(
                key: const ValueKey('transaction_save_button'),
                onPressed: _isSaving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSaving
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.onBrand,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Menyimpan...',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: context.onBrand,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        _isEditing ? 'Simpan Perubahan' : 'Simpan Transaksi',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: context.onBrand,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeButton({
    required TransactionType type,
    required String label,
    required Color activeColor,
  }) {
    final isSelected = _selectedType == type;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedType = type;
          if (type == TransactionType.income) {
            _selectedCategory = 'Gaji';
          } else if (type == TransactionType.expense) {
            _selectedCategory = 'Makanan & Minuman';
          } else {
            _selectedCategory = 'Transfer Antar Akun';
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? (context.isDark ? context.surfaceVariant : context.surface)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isSelected && context.isDark
              ? Border.all(color: activeColor.withValues(alpha: 0.35))
              : null,
          boxShadow: isSelected && !context.isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? activeColor : context.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAdminFeeInputs() {
    return [
      Text(
        'Biaya Admin (opsional)',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: context.textSecondary,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        key: const ValueKey('transfer_fee_input'),
        controller: _feeController,
        keyboardType: TextInputType.number,
        onChanged: _onFeeChanged,
        style: TextStyle(color: context.textPrimary),
        decoration: InputDecoration(
          hintText: 'Rp 0 (jika gratis)',
          prefixIcon: Icon(
            Icons.receipt_outlined,
            size: 18,
            color: context.textSecondary,
          ),
          suffixIcon: _feeController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    size: 16,
                    color: context.textSecondary,
                  ),
                  onPressed: () => setState(() => _feeController.clear()),
                )
              : null,
          filled: true,
          fillColor: context.surfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        children: [
          for (final preset in [2500, 6500])
            ActionChip(
              visualDensity: VisualDensity.compact,
              backgroundColor: context.isDark
                  ? context.surfaceVariant
                  : context.surface,
              side: BorderSide(color: context.borderColor),
              label: Text(
                CurrencyFormatter.formatRupiah(preset),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimary,
                ),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() {
                  final text = CurrencyFormatter.formatRupiah(preset);
                  _feeController.value = TextEditingValue(
                    text: text,
                    selection: TextSelection.collapsed(offset: text.length),
                  );
                });
              },
            ),
        ],
      ),
    ];
  }
}
