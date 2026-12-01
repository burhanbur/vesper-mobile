import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/string_formatter.dart';
import '../../../core/widgets/app_toast.dart';
import '../models/household.dart';

class CreateOrJoinGroupSheet extends StatefulWidget {
  final int initialTabIndex;

  const CreateOrJoinGroupSheet({super.key, this.initialTabIndex = 0});

  static Future<void> show(BuildContext context, {int initialTabIndex = 0}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) =>
          CreateOrJoinGroupSheet(initialTabIndex: initialTabIndex),
    );
  }

  @override
  State<CreateOrJoinGroupSheet> createState() => _CreateOrJoinGroupSheetState();
}

class _CreateOrJoinGroupSheetState extends State<CreateOrJoinGroupSheet> {
  late int _activeTab;
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _codeController = TextEditingController();
  bool _joining = false;
  String? _errorMessage;
  GroupType _selectedType = GroupType.roommates;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTabIndex;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleCreate(AppState state) async {
    final rawName = _nameController.text.trim();
    if (rawName.isEmpty) {
      setState(
        () => _errorMessage = 'Silakan masukkan nama grup terlebih dahulu',
      );
      AppToast.showError(context, 'Silakan masukkan nama grup terlebih dahulu');
      return;
    }

    final name = StringFormatter.capitalizeWords(rawName);
    setState(() => _errorMessage = null);

    try {
      await state.createHousehold(
        name: name,
        type: _selectedType,
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
      );
    } catch (error) {
      if (mounted) {
        final message = error.toString();
        setState(() => _errorMessage = message);
        AppToast.showError(context, message);
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    AppToast.showSuccess(context, 'Grup "$name" berhasil dibuat & diaktifkan!');
  }

  Future<void> _handleJoin(AppState state) async {
    if (_joining) return;
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _errorMessage = 'Masukkan kode undangan grup');
      AppToast.showError(context, 'Masukkan kode undangan grup');
      return;
    }

    if (!RegExp(r'^[A-Z0-9]{12}$').hasMatch(code)) {
      setState(
        () => _errorMessage = 'Kode undangan harus 12 karakter alfanumerik (contoh: ABCD1234EFGH)',
      );
      AppToast.showError(
        context,
        'Kode undangan harus 12 karakter alfanumerik (contoh: ABCD1234EFGH)',
      );
      return;
    }

    setState(() {
      _joining = true;
      _errorMessage = null;
    });
    try {
      await state.joinHousehold(code: code);
    } catch (error) {
      if (mounted) {
        final message = error.toString();
        setState(() => _errorMessage = message);
        AppToast.showError(context, message);
      }
      return;
    } finally {
      if (mounted) setState(() => _joining = false);
    }
    if (mounted) {
      Navigator.of(context).pop();
      AppToast.showSuccess(
        context,
        'Berhasil bergabung ke grup dengan kode $code!',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: context.borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Tab Selector: Buat Grup vs Gabung via Kode
            Container(
              decoration: BoxDecoration(
                color: context.surfaceVariant,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _activeTab = 0;
                        _errorMessage = null;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _activeTab == 0
                              ? context.surface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: _activeTab == 0 && context.isDark
                              ? Border.all(color: context.borderColor)
                              : null,
                          boxShadow: _activeTab == 0 && !context.isDark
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
                            '+ Buat Grup Baru',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _activeTab == 0
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _activeTab == 0
                                  ? context.textPrimary
                                  : context.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _activeTab = 1;
                        _errorMessage = null;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _activeTab == 1
                              ? context.surface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: _activeTab == 1 && context.isDark
                              ? Border.all(color: context.borderColor)
                              : null,
                          boxShadow: _activeTab == 1 && !context.isDark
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
                            '🔑 Gabung via Kode',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _activeTab == 1
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _activeTab == 1
                                  ? context.textPrimary
                                  : context.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            if (_activeTab == 0) ...[
              // FORM: BUAT GRUP
              Text(
                'Nama Grup Finansial',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                inputFormatters: const [CapitalizeWordsInputFormatter()],
                style: TextStyle(color: context.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Misal: Kosan Senopati, Trip Bali, Kas Usaha',
                  prefixIcon: Icon(
                    Icons.groups_rounded,
                    color: context.brandColor,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: context.brandColor,
                      width: 1.5,
                    ),
                  ),
                  filled: true,
                  fillColor: context.surfaceVariant.withValues(
                    alpha: context.isDark ? 0.8 : 0.5,
                  ),
                ),
              ),

              const SizedBox(height: 16),
              Text(
                'Tipe Grup',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 8),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: GroupType.values.map((type) {
                  final isSelected = _selectedType == type;
                  return InkWell(
                    onTap: () => setState(() => _selectedType = type),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.brandSoftBg
                            : context.surfaceVariant,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? context.brandColor
                              : context.isDark
                              ? context.borderColor
                              : Colors.transparent,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            type.emoji,
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            type.displayName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? context.brandSoftFg
                                  : context.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),
              Text(
                'Deskripsi / Catatan (Opsional)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _descController,
                maxLines: 2,
                style: TextStyle(color: context.textPrimary),
                decoration: InputDecoration(
                  hintText:
                      'Misal: Patungan sewa, listrik, dan kas darurat bulanan',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: context.brandColor,
                      width: 1.5,
                    ),
                  ),
                  filled: true,
                  fillColor: context.surfaceVariant.withValues(
                    alpha: context.isDark ? 0.8 : 0.5,
                  ),
                ),
              ),

              const SizedBox(height: 20),
              _buildErrorBanner(),
              ElevatedButton(
                onPressed: () => _handleCreate(state),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  'Buat & Aktifkan Grup',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.onBrand,
                  ),
                ),
              ),
            ] else ...[
              Text(
                'Kode Undangan Grup',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(color: context.textPrimary),
                decoration: InputDecoration(
                  hintText: '12 karakter, contoh: ABCD1234EFGH',
                  prefixIcon: Icon(
                    Icons.vpn_key_rounded,
                    color: context.brandColor,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: context.brandColor,
                      width: 1.5,
                    ),
                  ),
                  filled: true,
                  fillColor: context.surfaceVariant.withValues(
                    alpha: context.isDark ? 0.8 : 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Minta pengelola atau pembuat grup untuk membagikan kode undangan yang tertera di halaman detail grup.',
                style: TextStyle(fontSize: 12, color: context.textMuted),
              ),

              const SizedBox(height: 20),
              _buildErrorBanner(),
              ElevatedButton(
                onPressed: _joining ? null : () => _handleJoin(state),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _joining
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: context.onBrand,
                        ),
                      )
                    : Text(
                        'Gabung ke Grup Sekarang',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.onBrand,
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    if (_errorMessage == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.expenseBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.expenseColor.withValues(alpha: 0.35)),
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
              _errorMessage!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.expenseColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
