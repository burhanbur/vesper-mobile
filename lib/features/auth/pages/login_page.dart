import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/network/api_client.dart';
import '../../../core/security/local_data_failure.dart';
import '../../../core/utils/string_formatter.dart';
import '../data/auth_repository.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _authRepository = AuthRepository();

  // Login Controllers
  final _loginEmailController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _loginObscurePassword = true;
  bool _rememberMe = true;
  bool _isLoading = false;
  String? _loginEmailError;
  String? _loginPasswordError;

  // Register Controllers
  final _regNameController = TextEditingController();
  final _regEmailController = TextEditingController();
  final _regPasswordController = TextEditingController();
  bool _regObscurePassword = true;
  String? _regNameError;
  String? _regEmailError;
  String? _regPasswordError;

  static final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {
        _loginEmailError = null;
        _loginPasswordError = null;
        _regNameError = null;
        _regEmailError = null;
        _regPasswordError = null;
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _regNameController.dispose();
    _regEmailController.dispose();
    _regPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() => _authenticate();

  Future<void> _handleRegister() => _authenticate(register: true);

  Future<void> _authenticate({bool register = false}) async {
    if (_isLoading) return;
    final email = (register ? _regEmailController : _loginEmailController).text
        .trim();
    final password =
        (register ? _regPasswordController : _loginPasswordController).text;
    final rawName = register ? _regNameController.text.trim() : null;
    final name = rawName != null
        ? StringFormatter.capitalizeWords(rawName)
        : null;

    String? emailErr;
    String? passwordErr;
    String? nameErr;
    if (!_emailRegex.hasMatch(email)) {
      emailErr = 'Masukkan format email yang valid';
    }
    if (password.isEmpty) {
      passwordErr = 'Kata sandi wajib diisi';
    } else if (password.length > 128) {
      passwordErr = 'Kata sandi maksimal 128 karakter';
    } else if (register && password.length < 8) {
      passwordErr = 'Kata sandi minimal 8 karakter';
    }
    if (register && (name!.length < 2 || name.length > 120)) {
      nameErr = 'Nama harus 2–120 karakter';
    }

    if (emailErr != null || passwordErr != null || nameErr != null) {
      setState(() {
        if (register) {
          _regNameError = nameErr;
          _regEmailError = emailErr;
          _regPasswordError = passwordErr;
        } else {
          _loginEmailError = emailErr;
          _loginPasswordError = passwordErr;
        }
      });
      _showError(
        'Masukkan email dan kata sandi yang valid. Untuk mendaftar, nama harus 2–120 karakter dan kata sandi minimal 8 karakter.',
      );
      return;
    }
    setState(() {
      _loginEmailError = null;
      _loginPasswordError = null;
      _regNameError = null;
      _regEmailError = null;
      _regPasswordError = null;
    });
    final state = AppStateScope.of(context);
    setState(() => _isLoading = true);
    try {
      final user = await _authRepository.authenticate(
        email: email,
        password: password,
        name: name,
        rememberMe: register || _rememberMe,
      );
      if (!mounted) return;
      _loginPasswordController.clear();
      _regPasswordController.clear();
      // Open the authenticated user's local cache before loading server data.
      await state.login(userId: user.id, name: user.name, email: user.email);
    } on ApiFailure catch (error) {
      if (mounted) _showError(error.message);
    } on LocalDataFailure catch (error) {
      if (mounted) _showError(error.toString());
    } catch (_) {
      if (mounted) _showError('Sesi tidak dapat disimpan. Silakan coba lagi.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.expense,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storageError = context
        .dependOnInheritedWidgetOfExactType<AppStateScope>()
        ?.notifier
        ?.localStorageError;
    return Scaffold(
      backgroundColor: context.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              // Brand & Logo Header
              _buildBrandHeader(),
              const SizedBox(height: 24),

              if (storageError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Semantics(liveRegion: true, child: Text(storageError)),
                ),

              // Segmented Tab Bar (Masuk / Daftar)
              Container(
                decoration: BoxDecoration(
                  color: context.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                  border: context.isDark
                      ? Border.all(color: context.borderColor)
                      : null,
                ),
                padding: const EdgeInsets.all(4),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorPadding: EdgeInsets.zero,
                  splashBorderRadius: BorderRadius.circular(12),
                  indicator: BoxDecoration(
                    color: context.brandColor,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: context.isDark
                        ? null
                        : [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  labelColor: context.onBrand,
                  unselectedLabelColor: context.textSecondary,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(text: 'Masuk'),
                    Tab(text: 'Daftar'),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Tab View Content
              AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  return _tabController.index == 0
                      ? _buildLoginSection()
                      : _buildRegisterSection();
                },
              ),

              const SizedBox(height: 16),

              // Explore Onboarding / Intro link
              Center(
                child: TextButton.icon(
                  onPressed: () => AppStateScope.of(context).showOnboarding(),
                  icon: Icon(
                    Icons.auto_stories_rounded,
                    size: 16,
                    color: context.brandColor,
                  ),
                  label: Text(
                    '✦ Lihat Panduan & Pengenalan Fitur Vesper',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.brandColor,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBrandHeader() {
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(22),
            border: context.isDark
                ? Border.all(color: AppColors.accent.withValues(alpha: 0.3))
                : null,
            boxShadow: [
              BoxShadow(
                color: (context.isDark ? Colors.black : AppColors.primary)
                    .withValues(alpha: context.isDark ? 0.4 : 0.3),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset(
              AppAssets.logoBg,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                Icons.account_balance_wallet_rounded,
                size: 38,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Vesper Finance',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: context.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Personal & Household Wealth Management',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: context.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildLoginSection() {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Email Field
          _buildInputField(
            controller: _loginEmailController,
            label: 'Alamat Email',
            hint: 'nama@domain.com',
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            errorText: _loginEmailError,
            onChanged: (_) {
              if (_loginEmailError != null) {
                setState(() => _loginEmailError = null);
              }
            },
          ),
          const SizedBox(height: 14),

          // Password Field
          _buildInputField(
            controller: _loginPasswordController,
            label: 'Kata Sandi',
            hint: '••••••••',
            icon: Icons.lock_outline_rounded,
            obscureText: _loginObscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            errorText: _loginPasswordError,
            onChanged: (_) {
              if (_loginPasswordError != null) {
                setState(() => _loginPasswordError = null);
              }
            },
            onSubmitted: (_) => _handleLogin(),
            suffixIcon: IconButton(
              icon: Icon(
                _loginObscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: context.textSecondary,
                size: 20,
              ),
              onPressed: () {
                setState(() => _loginObscurePassword = !_loginObscurePassword);
              },
            ),
          ),
        const SizedBox(height: 12),

        // Remember Me & Forgot Password
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                SizedBox(
                  height: 24,
                  width: 24,
                  child: Checkbox(
                    value: _rememberMe,
                    activeColor: context.brandColor,
                    checkColor: context.onBrand,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    onChanged: (val) {
                      setState(() => _rememberMe = val ?? true);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Ingat Saya',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.textSecondary,
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: ctx.surface,
                    shape: ctx.cardShape(radius: 20),
                    title: Text(
                      'Lupa Kata Sandi?',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: ctx.textPrimary,
                      ),
                    ),
                    content: Text(
                      'Hubungi administrator server Vesper Anda atau buka halaman reset kata sandi pada portal web Vesper untuk mengatur ulang akses akun.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: ctx.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    actions: [
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Mengerti'),
                      ),
                    ],
                  ),
                );
              },
              style: TextButton.styleFrom(
                foregroundColor: context.brandColor,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Lupa kata sandi?',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Login Button
        ElevatedButton(
          onPressed: _isLoading ? null : () => _handleLogin(),
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brandColor,
            foregroundColor: context.onBrand,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: context.isDark ? 0 : 2,
          ),
          child: _isLoading
              ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(context.onBrand),
                  ),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Masuk ke Akun',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
        ),
      ],
      ),
    );
  }

  Widget _buildRegisterSection() {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInputField(
            controller: _regNameController,
            label: 'Nama Lengkap',
            hint: 'Contoh: Ahmad Rizki',
            icon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            inputFormatters: const [CapitalizeWordsInputFormatter()],
            errorText: _regNameError,
            onChanged: (_) {
              if (_regNameError != null) {
                setState(() => _regNameError = null);
              }
            },
          ),
          const SizedBox(height: 14),
          _buildInputField(
            controller: _regEmailController,
            label: 'Email',
            hint: 'ahmad@example.com',
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            errorText: _regEmailError,
            onChanged: (_) {
              if (_regEmailError != null) {
                setState(() => _regEmailError = null);
              }
            },
          ),
          const SizedBox(height: 14),
          _buildInputField(
            controller: _regPasswordController,
            label: 'Kata Sandi',
            hint: 'Minimal 8 karakter',
            icon: Icons.lock_outline_rounded,
            obscureText: _regObscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            errorText: _regPasswordError,
            onChanged: (_) {
              if (_regPasswordError != null) {
                setState(() => _regPasswordError = null);
              }
            },
            onSubmitted: (_) => _handleRegister(),
            suffixIcon: IconButton(
              icon: Icon(
                _regObscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: context.textSecondary,
                size: 20,
              ),
              onPressed: () {
                setState(() => _regObscurePassword = !_regObscurePassword);
              },
            ),
          ),
          const SizedBox(height: 20),

          ElevatedButton(
            onPressed: _isLoading ? null : _handleRegister,
            style: ElevatedButton.styleFrom(
              backgroundColor: context.brandColor,
              foregroundColor: context.onBrand,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: context.isDark ? 0 : 2,
            ),
            child: _isLoading
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(context.onBrand),
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Daftar & Mulai Kelola Keuangan',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextInputAction textInputAction = TextInputAction.next,
    Iterable<String>? autofillHints,
    List<TextInputFormatter>? inputFormatters,
    bool obscureText = false,
    String? errorText,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    Widget? suffixIcon,
  }) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          inputFormatters: inputFormatters,
          obscureText: obscureText,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          style: TextStyle(fontSize: 14, color: context.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: context.textMuted,
              fontSize: 13,
            ),
            filled: true,
            fillColor: context.surface,
            prefixIcon: Icon(
              icon,
              color: hasError ? context.expenseColor : context.textSecondary,
              size: 20,
            ),
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: hasError ? context.expenseColor : context.borderColor,
                width: hasError ? 1.4 : 1,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: hasError ? context.expenseColor : context.borderColor,
                width: hasError ? 1.4 : 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: hasError ? context.expenseColor : context.brandColor,
                width: 1.6,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              errorText,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: context.expenseColor,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
