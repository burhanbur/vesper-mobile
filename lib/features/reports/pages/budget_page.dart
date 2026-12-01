import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/utils/budget_period.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_segmented_control.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/nominal_quick_keys.dart';
import '../../../core/utils/date_formatter.dart';
import '../models/budget.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  int _selectedPeriodTab = 0; // 0: Bulanan, 1: Tahunan

  late DateTime _selectedMonth;
  late int _currentYear;
  bool _didFetchInitial = false;

  String get _monthlyPeriodKey => formatPeriodKey(
    DateTime.utc(_selectedMonth.year, _selectedMonth.month, 1),
    'MONTHLY',
  );

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    // This is a budget calendar month, not device-local midnight. Converting
    // local midnight to UTC can request the previous month in WIB/WITA/WIT.
    _selectedMonth = DateTime.utc(now.year, now.month);
    _currentYear = now.year;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didFetchInitial) {
      _didFetchInitial = true;
      _fetchProgress();
    }
  }

  void _fetchProgress({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = AppStateScope.of(context);
      if (_selectedPeriodTab == 0) {
        final periodKey = _monthlyPeriodKey;
        state.loadBudgetProgressForPeriod(
          periodKey,
          periodType: 'MONTHLY',
          force: force,
        );
      } else {
        final periodKey = '$_currentYear';
        state.loadBudgetProgressForPeriod(
          periodKey,
          periodType: 'ANNUAL',
          force: force,
        );
      }
    });
  }

  IconData _getCategoryIcon(String iconName) {
    switch (iconName) {
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'shopping_cart':
        return Icons.shopping_bag_outlined;
      case 'favorite':
        return Icons.favorite_outline_rounded;
      case 'directions_car':
        return Icons.directions_car_outlined;
      case 'receipt':
        return Icons.receipt_long_outlined;
      case 'movie':
        return Icons.movie_outlined;
      default:
        return Icons.category_outlined;
    }
  }

  void _showAddBudgetModal(BuildContext context, {BudgetItem? existingItem}) {
    final isEditing = existingItem != null;
    final amountController = TextEditingController(
      text: isEditing
          ? CurrencyFormatter.formatNumber(existingItem.allocatedAmount)
          : '',
    );
    final state = AppStateScope.of(context);
    final availableCategories = state.expenseCategories
        .map((c) => c.name)
        .toList();
    if (isEditing && !availableCategories.contains(existingItem.categoryName)) {
      availableCategories.insert(0, existingItem.categoryName);
    }
    String? selectedCategory = isEditing
        ? existingItem.categoryName
        : (availableCategories.isNotEmpty ? availableCategories.first : null);

    final isYearly = _selectedPeriodTab == 1;
    final targetPeriodLabel = isYearly
        ? 'Tahun $_currentYear'
        : DateFormatter.formatMonthYear(_selectedMonth);

    bool isSaving = false;
    String? errorMessage;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing
                              ? 'Ubah Budget Kategori'
                              : 'Tetapkan Budget Kategori',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Periode: $targetPeriodLabel',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.expenseLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.expense),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.expense,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.expense,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                isEditing ? 'Kategori' : 'Pilih Kategori',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedCategory,
                    isExpanded: true,
                    items: availableCategories
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (isSaving || isEditing)
                        ? null
                        : (val) {
                            if (val != null) {
                              setModalState(() {
                                selectedCategory = val;
                                errorMessage = null;
                              });
                            }
                          },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isYearly
                    ? 'Jumlah Alokasi Budget (Rp / Tahun)'
                    : 'Jumlah Alokasi Budget (Rp / Bulan)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                inputFormatters: const [CurrencyTextInputFormatter()],
                autofocus: true,
                enabled: !isSaving,
                onChanged: (_) {
                  if (errorMessage != null) {
                    setModalState(() => errorMessage = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Contoh: 1.500.000',
                  prefixText: 'Rp ',
                  prefixStyle: const TextStyle(fontWeight: FontWeight.w700),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              NominalQuickKeys(
                controller: amountController,
                mode: NominalFormatMode.groupedNumber,
                keyPrefix: 'budget_amount',
                onChanged: (_) {
                  if (errorMessage != null) {
                    setModalState(() => errorMessage = null);
                  }
                },
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final text = amountController.text.trim();
                        final amount = CurrencyFormatter.parseRupiah(text);
                        if (selectedCategory == null) {
                          setModalState(() {
                            errorMessage = 'Pilih kategori terlebih dahulu.';
                          });
                          return;
                        }
                        if (amount <= 0) {
                          setModalState(() {
                            errorMessage =
                                'Jumlah alokasi budget harus lebih dari Rp 0.';
                          });
                          return;
                        }

                        setModalState(() {
                          isSaving = true;
                          errorMessage = null;
                        });

                        final targetPeriodType = isYearly
                            ? 'ANNUAL'
                            : 'MONTHLY';
                        final targetAnchor = isYearly
                            ? '$_currentYear-01-01'
                            : '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-01';

                        try {
                          final result = await state.setCategoryBudget(
                            categoryName: selectedCategory!,
                            allocatedAmount: amount,
                            periodType: targetPeriodType,
                            anchorDate: targetAnchor,
                          );

                          if (!modalCtx.mounted) return;
                          HapticFeedback.mediumImpact();
                          Navigator.of(ctx).pop();

                          _fetchProgress(force: true);

                          if (!context.mounted) return;
                          if (result.isSyncedOnline) {
                            AppToast.showSuccess(
                              context,
                              result.feedbackMessage,
                            );
                          } else {
                            AppToast.showInfo(context, result.feedbackMessage);
                          }
                        } catch (e) {
                          if (!modalCtx.mounted) return;
                          setModalState(() {
                            isSaving = false;
                            errorMessage = formatUserError(e);
                          });
                        }
                      },
                child: isSaving
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Menyimpan...'),
                        ],
                      )
                    : const Text('Simpan Budget'),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(amountController.dispose);
  }

  void _showBudgetActionsSheet(BuildContext context, BudgetItem item) {
    final state = AppStateScope.of(context);
    final isYearly = _selectedPeriodTab == 1;
    final expectedType = isYearly ? 'ANNUAL' : 'MONTHLY';
    final canDelete =
        state.repository?.rows('budgets').any(
          (b) =>
              b['id'] == item.id &&
              b['deleted_at'] == null &&
              b['period_type'] == expectedType,
        ) ??
        false;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                item.categoryName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                state.isBalanceHidden
                    ? 'Alokasi: ••••••'
                    : 'Alokasi: ${CurrencyFormatter.formatRupiah(item.allocatedAmount)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                title: Text(
                  canDelete ? 'Ubah Nominal Budget' : 'Tetapkan Budget Tahunan',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Sesuaikan batas alokasi untuk kategori ini',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _showAddBudgetModal(context, existingItem: item);
                },
              ),
              if (canDelete) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.expenseLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.expense,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Hapus Budget',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.expense,
                    ),
                  ),
                  subtitle: const Text(
                    'Hapus batas anggaran kategori ini',
                    style: TextStyle(fontSize: 12),
                  ),
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    final confirmed = await AppConfirmDialog.showDestructive(
                      context,
                      title: 'Hapus Budget?',
                      message:
                          'Hapus budget kategori "${item.categoryName}"?',
                      confirmLabel: 'Hapus',
                    );
                    if (!confirmed || !context.mounted) return;
                    await state.deleteCategoryBudget(item.id);
                    _fetchProgress(force: true);
                    if (!context.mounted) return;
                    AppToast.showInfo(
                      context,
                      'Budget "${item.categoryName}" dihapus.',
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final isHidden = state.isBalanceHidden;
    final isYearly = _selectedPeriodTab == 1;

    final List<BudgetItem> displayedBudgets;
    final int totalAllocated;
    final int totalSpent;

    if (isYearly) {
      displayedBudgets = state.annualBudgetsForYear(_currentYear);
      totalAllocated = displayedBudgets.fold(
        0,
        (sum, b) => sum + b.allocatedAmount,
      );
      totalSpent = displayedBudgets.fold(0, (sum, b) => sum + b.spentAmount);
    } else {
      final monthlyPeriodKey = _monthlyPeriodKey;
      displayedBudgets = state.budgetsForPeriod(
        period: monthlyPeriodKey,
        periodType: 'MONTHLY',
      );
      totalAllocated = displayedBudgets.fold(
        0,
        (sum, b) => sum + b.allocatedAmount,
      );
      totalSpent = displayedBudgets.fold(0, (sum, b) => sum + b.spentAmount);
    }

    final totalRemaining = totalAllocated - totalSpent;
    final isOverBudget = totalSpent > totalAllocated;
    final totalProgressPct = totalAllocated > 0
        ? (totalSpent / totalAllocated).clamp(0.0, 1.0)
        : (totalSpent > 0 ? 1.0 : 0.0);
    final remainingPct = totalAllocated > 0
        ? (isOverBudget
              ? 0.0
              : ((totalAllocated - totalSpent) / totalAllocated) * 100)
        : 0.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Budget & Perencanaan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.primary),
            onPressed: () => _showAddBudgetModal(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Segmented Toggle: Bulanan vs Tahunan
              AppSegmentedControl<int>(
                selectedValue: _selectedPeriodTab,
                borderRadius: 16,
                onChanged: (tab) {
                  setState(() => _selectedPeriodTab = tab);
                  _fetchProgress();
                },
                options: const [
                  AppSegmentOption(value: 0, label: 'Bulanan'),
                  AppSegmentOption(value: 1, label: 'Tahunan'),
                ],
              ),

              const SizedBox(height: 16),

              // Period Navigator: < Bulan Tahun > or < Tahun >
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 22),
                    color: AppColors.textSecondary,
                    onPressed: () {
                      setState(() {
                        if (isYearly) {
                          _currentYear--;
                        } else {
                          _selectedMonth = DateTime.utc(
                            _selectedMonth.year,
                            _selectedMonth.month - 1,
                          );
                        }
                      });
                      _fetchProgress();
                    },
                  ),
                  Text(
                    isYearly
                        ? 'Tahun $_currentYear'
                        : DateFormatter.formatMonthYear(_selectedMonth),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 22),
                    color: AppColors.textSecondary,
                    onPressed: () {
                      setState(() {
                        if (isYearly) {
                          _currentYear++;
                        } else {
                          _selectedMonth = DateTime.utc(
                            _selectedMonth.year,
                            _selectedMonth.month + 1,
                          );
                        }
                      });
                      _fetchProgress();
                    },
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Hero Total Budget Card (contoh-2.png)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isYearly
                                ? 'Total Budget Tahunan (12 Bulan)'
                                : 'Total Budget Bulanan',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (totalAllocated > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: !isOverBudget
                                  ? AppColors.incomeLight
                                  : AppColors.expenseLight,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              !isOverBudget ? '✅ On Track' : '⚠️ Over Budget',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: !isOverBudget
                                    ? AppColors.income
                                    : AppColors.expense,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isHidden
                          ? '••••••'
                          : CurrencyFormatter.formatRupiah(totalAllocated),
                      style: AppTextStyles.money(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: totalProgressPct,
                        minHeight: 10,
                        backgroundColor: AppColors.surfaceVariant,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isOverBudget || totalProgressPct > 0.85
                              ? AppColors.expense
                              : AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isHidden
                                ? (isOverBudget
                                      ? 'Terlampaui: ••••••'
                                      : (isYearly
                                            ? 'Sisa Tahun Ini: ••••••'
                                            : 'Tersisa: ••••••'))
                                : (isOverBudget
                                      ? 'Terlampaui: ${CurrencyFormatter.formatRupiah(totalSpent - totalAllocated)}'
                                      : (isYearly
                                            ? 'Sisa Tahun Ini: ${CurrencyFormatter.formatCompact(totalRemaining)} (${remainingPct.toStringAsFixed(0)}%)'
                                            : 'Tersisa: ${CurrencyFormatter.formatRupiah(totalRemaining)} (${remainingPct.toStringAsFixed(0)}%)')),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isOverBudget
                                  ? AppColors.expense
                                  : (totalAllocated == 0
                                        ? AppColors.textMuted
                                        : AppColors.accentDark),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isHidden
                              ? (isYearly ? 'YTD: ••••••' : 'Terpakai: ••••••')
                              : (isYearly
                                    ? 'YTD: ${CurrencyFormatter.formatCompact(totalSpent)}'
                                    : 'Terpakai: ${CurrencyFormatter.formatCompact(totalSpent)}'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Category Budget List Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isYearly
                          ? 'Budget Tahunan per Kategori'
                          : 'Budget per Kategori',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${displayedBudgets.length} Kategori',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Category Budget Items (contoh-2.png)
              if (displayedBudgets.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 44,
                        color: AppColors.textMuted.withValues(alpha: 0.6),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isYearly
                            ? 'Belum ada budget untuk tahun $_currentYear'
                            : 'Belum ada budget untuk ${DateFormatter.formatMonthYear(_selectedMonth)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Tetapkan batasan pengeluaran kategori agar keuanganmu tetap terkontrol.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => _showAddBudgetModal(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Tetapkan Budget'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Column(
                  children: [
                    for (var index = 0; index < displayedBudgets.length; index++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: index == displayedBudgets.length - 1 ? 0 : 12,
                        ),
                        child: Builder(
                          builder: (context) {
                            final item = displayedBudgets[index];

                            final allocated = item.allocatedAmount;
                            final spent = item.spentAmount;
                            final progress = allocated > 0
                                ? (spent / allocated).clamp(0.0, 1.0)
                                : (spent > 0 ? 1.0 : 0.0);
                            final pct = allocated > 0
                                ? ((spent / allocated) * 100).toInt()
                                : (spent > 0 ? 100 : 0);

                            // Warning logic
                            final isExceeded = spent > allocated;
                            final isWarning =
                                allocated > 0 && (spent / allocated) >= 0.75;

                            Color statusColor = AppColors.primary;
                            if (isExceeded) {
                              statusColor = AppColors.expense;
                            } else if (isWarning) {
                              statusColor = AppColors.warning;
                            }

                            return Material(
                              color: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: const BorderSide(color: AppColors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    _showBudgetActionsSheet(context, item),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                alpha: 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              _getCategoryIcon(item.icon),
                                              color: statusColor,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.categoryName,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        AppColors.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  isHidden
                                                      ? '•••••• / ••••••'
                                                      : (isYearly
                                                            ? 'YTD: ${CurrencyFormatter.formatCompact(spent)} / Thn: ${CurrencyFormatter.formatCompact(allocated)}'
                                                            : '${CurrencyFormatter.formatRupiah(spent)} / ${CurrencyFormatter.formatRupiah(allocated)}'),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                alpha: 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              isExceeded && allocated > 0
                                                  ? '$pct%'
                                                  : (allocated == 0 && spent > 0
                                                        ? '>100%'
                                                        : '$pct%'),
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: statusColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.more_vert_rounded,
                                            size: 18,
                                            color: AppColors.textMuted,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(
                                          value: progress,
                                          minHeight: 8,
                                          backgroundColor:
                                              AppColors.surfaceVariant,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                statusColor,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),

              const SizedBox(height: 20),

              // Annual Goal Card when Yearly tab is active
              if (isYearly) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.accentLight.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.flag_rounded,
                            color: AppColors.accentDark,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Ringkasan Budget Tahunan $_currentYear',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isHidden
                            ? 'Total alokasi budget tahunan yang direncanakan: ••••••. Terpakai aktual: ••••••.'
                            : 'Total alokasi budget tahunan yang direncanakan: ${CurrencyFormatter.formatRupiah(totalAllocated)}. Terpakai aktual: ${CurrencyFormatter.formatRupiah(totalSpent)}.',
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Button "+ Tambah Budget"
              OutlinedButton.icon(
                onPressed: () => _showAddBudgetModal(context),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Tetapkan Budget Baru'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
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
