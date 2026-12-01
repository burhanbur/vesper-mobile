import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/string_formatter.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_toast.dart';
import '../models/category.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _showAddEditCategoryModal({Category? existing}) {
    final state = AppStateScope.of(context);
    final nameController = TextEditingController(text: existing?.name ?? '');
    CategoryType selectedType =
        existing?.type ??
        (_tabController.index == 0
            ? CategoryType.expense
            : CategoryType.income);
    IconData selectedIcon = existing?.icon ?? Category.availableIcons.first;
    Color selectedColor = existing?.color ?? Category.availableColors.first;
    String? nameError;

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                left: 20,
                right: 20,
                top: 20,
              ),
              decoration: BoxDecoration(
                color: context.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Handle Bar
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: context.borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Title
                    Text(
                      existing != null
                          ? 'Edit Kategori'
                          : 'Tambah Kategori Baru',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      existing != null
                          ? 'Perbarui nama, ikon, atau warna kategori.'
                          : 'Buat kategori khusus untuk memudahkan klasifikasi mutasi keuangan.',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Type Toggle (only if new)
                    if (existing == null) ...[
                      Container(
                        decoration: BoxDecoration(
                          color: context.isDark
                              ? context.bg
                              : context.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: context.isDark
                              ? Border.all(color: context.borderColor)
                              : null,
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setModalState(
                                  () => selectedType = CategoryType.expense,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selectedType == CategoryType.expense
                                        ? (context.isDark
                                              ? context.surfaceVariant
                                              : context.surface)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border:
                                        selectedType == CategoryType.expense &&
                                            context.isDark
                                        ? Border.all(
                                            color: context.expenseColor
                                                .withValues(alpha: 0.35),
                                          )
                                        : null,
                                    boxShadow:
                                        selectedType == CategoryType.expense &&
                                            !context.isDark
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.05,
                                              ),
                                              blurRadius: 4,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Pengeluaran',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            selectedType == CategoryType.expense
                                            ? context.expenseColor
                                            : context.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setModalState(
                                  () => selectedType = CategoryType.income,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selectedType == CategoryType.income
                                        ? (context.isDark
                                              ? context.surfaceVariant
                                              : context.surface)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border:
                                        selectedType == CategoryType.income &&
                                            context.isDark
                                        ? Border.all(
                                            color: context.incomeColor
                                                .withValues(alpha: 0.35),
                                          )
                                        : null,
                                    boxShadow:
                                        selectedType == CategoryType.income &&
                                            !context.isDark
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.05,
                                              ),
                                              blurRadius: 4,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Pemasukan',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            selectedType == CategoryType.income
                                            ? context.incomeColor
                                            : context.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Preview Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: selectedColor.withValues(
                          alpha: context.isDark ? 0.16 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selectedColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: selectedColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              selectedIcon,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nameController.text.trim().isEmpty
                                      ? 'Nama Kategori'
                                      : nameController.text.trim(),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: context.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  selectedType == CategoryType.expense
                                      ? 'Tipe Pengeluaran'
                                      : 'Tipe Pemasukan',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: selectedColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Name Input
                    TextField(
                      controller: nameController,
                      autofocus: existing == null,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: const [CapitalizeWordsInputFormatter()],
                      onChanged: (_) => setModalState(() => nameError = null),
                      style: TextStyle(color: context.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Nama Kategori',
                        hintText: 'Contoh: Kopi & Cafe, Langganan Streaming',
                        errorText: nameError,
                        filled: true,
                        fillColor: context.surfaceVariant,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Color Picker
                    Text(
                      'Pilih Warna',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: Category.availableColors.map((c) {
                        final isSel = selectedColor == c;
                        return GestureDetector(
                          onTap: () => setModalState(() => selectedColor = c),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: isSel
                                  ? Border.all(color: Colors.white, width: 3)
                                  : null,
                              boxShadow: isSel
                                  ? [
                                      BoxShadow(
                                        color: c.withValues(alpha: 0.6),
                                        blurRadius: 8,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: isSel
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Icon Picker
                    Text(
                      'Pilih Ikon',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 164,
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: GridView.builder(
                          itemCount: Category.availableIcons.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 6,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                              ),
                          itemBuilder: (context, i) {
                            final icon = Category.availableIcons[i];
                            final isSel = selectedIcon == icon;
                            return Material(
                              color: isSel
                                  ? selectedColor
                                  : context.surfaceVariant,
                              borderRadius: BorderRadius.circular(12),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setModalState(() => selectedIcon = icon);
                                },
                                child: Icon(
                                  icon,
                                  size: 20,
                                  color: isSel
                                      ? Colors.white
                                      : context.textPrimary,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Save Button
                    ElevatedButton(
                      onPressed: () {
                        final rawName = nameController.text.trim();
                        if (rawName.isEmpty) {
                          setModalState(
                            () => nameError = 'Nama kategori wajib diisi.',
                          );
                          return;
                        }
                        final name = StringFormatter.capitalizeWords(rawName);
                        HapticFeedback.mediumImpact();

                        if (existing != null) {
                          state.updateCategory(
                            id: existing.id,
                            name: name,
                            icon: selectedIcon,
                            color: selectedColor,
                          );
                        } else {
                          state.addCategory(
                            name: name,
                            type: selectedType,
                            icon: selectedIcon,
                            color: selectedColor,
                          );
                        }

                        Navigator.of(ctx).pop();
                        AppToast.showSuccess(
                          context,
                          existing != null
                              ? 'Kategori "$name" berhasil diperbarui!'
                              : 'Kategori "$name" berhasil ditambahkan!',
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.brandColor,
                        foregroundColor: context.onBrand,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        existing != null
                            ? 'Simpan Perubahan'
                            : 'Tambah Kategori',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleDeleteCategory(Category cat, AppState state) async {
    if (cat.isDefault) {
      AppToast.showWarning(
        context,
        'Kategori bawaan sistem tidak dapat dihapus.',
      );
      return;
    }

    final confirmed = await AppConfirmDialog.showDestructive(
      context,
      title: 'Hapus "${cat.name}"?',
      message:
          'Kategori ini akan dihapus dari daftar pilihan. Transaksi lama dengan kategori ini tetap tersimpan.',
      confirmLabel: 'Hapus',
    );
    if (!confirmed || !mounted) return;
    HapticFeedback.heavyImpact();
    final deleted = state.deleteCategory(cat.id);
    if (deleted && mounted) {
      AppToast.showSuccess(
        context,
        'Kategori "${cat.name}" berhasil dihapus.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final expenseList = state.expenseCategories.where((c) {
      return _searchQuery.isEmpty ||
          c.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    final incomeList = state.incomeCategories.where((c) {
      return _searchQuery.isEmpty ||
          c.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        title: const Text(
          'Kelola Kategori',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: false,
        backgroundColor: context.surface,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Tambah Kategori',
            icon: Icon(
              Icons.add_circle_outline_rounded,
              color: context.brandColor,
              size: 26,
            ),
            onPressed: () => _showAddEditCategoryModal(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: context.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TabBar(
              controller: _tabController,
              padding: const EdgeInsets.all(4),
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: EdgeInsets.zero,
              splashBorderRadius: BorderRadius.circular(10),
              indicator: BoxDecoration(
                color: context.brandColor,
                borderRadius: BorderRadius.circular(10),
                boxShadow: context.isDark
                    ? const []
                    : [
                        BoxShadow(
                          color: context.brandColor.withValues(alpha: 0.2),
                          blurRadius: 4,
                        ),
                      ],
              ),
              labelColor: context.onBrand,
              unselectedLabelColor: context.textSecondary,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: 'Pengeluaran (${state.expenseCategories.length})'),
                Tab(text: 'Pemasukan (${state.incomeCategories.length})'),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Search Field
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              style: TextStyle(color: context.textPrimary),
              decoration: InputDecoration(
                hintText: 'Cari kategori...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: context.textMuted,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.clear_rounded,
                          size: 18,
                          color: context.textSecondary,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: context.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.borderColor),
                ),
              ),
            ),
          ),

          // TabBarView
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildCategoryList(expenseList, state, isExpense: true),
                _buildCategoryList(incomeList, state, isExpense: false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryList(
    List<Category> list,
    AppState state, {
    required bool isExpense,
  }) {
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.category_outlined,
              size: 48,
              color: context.textMuted.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Tidak ada kategori yang cocok'
                  : 'Belum ada kategori',
              style: TextStyle(
                fontSize: 14,
                color: context.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final cat = list[index];
        return Material(
          color: context.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: context.borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: cat.isDefault
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    _showAddEditCategoryModal(existing: cat);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  // Icon
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: cat.color.withValues(
                        alpha: context.isDark ? 0.18 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 22),
                  ),
                  const SizedBox(width: 14),

                  // Name and badge
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cat.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: cat.isDefault
                                    ? context.surfaceVariant
                                    : context.brandSoftBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                cat.isDefault ? 'Bawaan Sistem' : 'Kustom',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: cat.isDefault
                                      ? context.textSecondary
                                      : context.brandSoftFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Actions
                  if (cat.isDefault)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: context.textMuted,
                      ),
                    )
                  else ...[
                    IconButton(
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: context.textSecondary,
                      ),
                      tooltip: 'Edit Kategori',
                      onPressed: () => _showAddEditCategoryModal(existing: cat),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: context.expenseColor,
                      ),
                      tooltip: 'Hapus Kategori',
                      onPressed: () => _handleDeleteCategory(cat, state),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
