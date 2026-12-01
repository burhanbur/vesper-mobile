import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/network/api_client.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  String? _gender;
  bool _initialized = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final state = AppStateScope.of(context);
      _nameController.text = state.userName;
      _emailController.text = state.userEmail;
      _phoneController.text = state.userPhone;
      _gender = state.userGender;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'U';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length.clamp(0, 2)).toUpperCase();
  }

  Future<void> _submit(AppState state) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await state.updateProfile(
        fullName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        gender: _gender,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.primary,
            content: Text('Profil berhasil diperbarui.'),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorMessage = e is ApiFailure ? e.message : e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        title: const Text('Edit Profil'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Avatar Preview Card
              Container(
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: BoxDecoration(
                  color: context.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: context.borderColor),
                  boxShadow: context.softCardShadow,
                ),
                child: Center(
                  child: ListenableBuilder(
                    listenable: _nameController,
                    builder: (context, _) {
                      final currentName = _nameController.text;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 44,
                            backgroundColor: AppColors.primary,
                            child: Text(
                              _getInitials(currentName),
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            currentName.trim().isEmpty ? 'Nama Anda' : currentName,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            state.userEmail,
                            style: TextStyle(
                              fontSize: 13,
                              color: context.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.brandSoftBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${state.household.type.emoji} ${state.household.name}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: context.brandSoftFg,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 20),

              if (_errorMessage != null) ...[
                Container(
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
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.expenseColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Form Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: context.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: context.borderColor),
                  boxShadow: context.softCardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informasi Akun',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Full Name
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Lengkap',
                        hintText: 'Masukkan nama lengkap Anda',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (val) {
                        final text = val?.trim() ?? '';
                        if (text.isEmpty) return 'Nama lengkap wajib diisi.';
                        if (text.length > 120) return 'Maksimal 120 karakter.';
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

                    // Email (Read-Only)
                    TextFormField(
                      controller: _emailController,
                      enabled: false,
                      decoration: InputDecoration(
                        labelText: 'Alamat Email',
                        prefixIcon: const Icon(Icons.email_outlined),
                        suffixIcon: Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: context.textMuted,
                        ),
                        helperText: 'Email terikat dengan autentikasi akun Anda.',
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Phone Number
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor Telepon (Opsional)',
                        hintText: 'Contoh: 081234567890',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (val) {
                        final text = val?.trim() ?? '';
                        if (text.isNotEmpty &&
                            !RegExp(r'^\+?[0-9 ()-]{3,32}$').hasMatch(text)) {
                          return 'Format nomor telepon tidak valid.';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    // Gender Selector
                    Text(
                      'Jenis Kelamin (Opsional)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          backgroundColor: context.surfaceVariant,
                          label: Text(
                            'Laki-laki',
                            style: TextStyle(
                              fontWeight: _gender == 'Laki-laki'
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _gender == 'Laki-laki'
                                  ? context.brandColor
                                  : context.textPrimary,
                            ),
                          ),
                          avatar: Icon(
                            Icons.male_rounded,
                            size: 18,
                            color: _gender == 'Laki-laki'
                                ? context.brandColor
                                : context.textSecondary,
                          ),
                          selected: _gender == 'Laki-laki',
                          selectedColor: context.brandSoftBg,
                          checkmarkColor: context.brandColor,
                          side: BorderSide(
                            color: _gender == 'Laki-laki'
                                ? context.brandColor
                                : context.borderColor,
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _gender = selected ? 'Laki-laki' : null;
                            });
                          },
                        ),
                        ChoiceChip(
                          backgroundColor: context.surfaceVariant,
                          label: Text(
                            'Perempuan',
                            style: TextStyle(
                              fontWeight: _gender == 'Perempuan'
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _gender == 'Perempuan'
                                  ? context.brandColor
                                  : context.textPrimary,
                            ),
                          ),
                          avatar: Icon(
                            Icons.female_rounded,
                            size: 18,
                            color: _gender == 'Perempuan'
                                ? context.brandColor
                                : context.textSecondary,
                          ),
                          selected: _gender == 'Perempuan',
                          selectedColor: context.brandSoftBg,
                          checkmarkColor: context.brandColor,
                          side: BorderSide(
                            color: _gender == 'Perempuan'
                                ? context.brandColor
                                : context.borderColor,
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _gender = selected ? 'Perempuan' : null;
                            });
                          },
                        ),
                        if (_gender != null)
                          ActionChip(
                            backgroundColor: context.surfaceVariant,
                            side: BorderSide(color: context.borderColor),
                            label: Text(
                              'Hapus Pilihan',
                              style: TextStyle(color: context.textPrimary),
                            ),
                            avatar: Icon(
                              Icons.clear_rounded,
                              size: 16,
                              color: context.textSecondary,
                            ),
                            onPressed: () {
                              setState(() {
                                _gender = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Save Button
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : () => _submit(state),
                child: _saving
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.onBrand,
                        ),
                      )
                    : const Text(
                        'Simpan Perubahan',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

