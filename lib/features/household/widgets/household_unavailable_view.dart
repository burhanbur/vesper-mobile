import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../accounts/models/account.dart';
import '../../accounts/pages/account_detail_page.dart';
import '../../transactions/widgets/add_transaction_modal.dart';
import '../data/collaboration_repository.dart';
import '../models/household.dart';
import 'create_group_sheet.dart';
import 'create_group_category_sheet.dart';
import 'group_category_mapping_sheet.dart';
import 'group_account_sharing_sheet.dart';
import 'group_switcher_sheet.dart';
import 'group_pockets_panel.dart';

/// Bank Jago-inspired tabbed financial group interface.
/// Distinct modular sections for Pocket & Saldo, Aktivitas, Anggota, and Kategori.
class HouseholdUnavailableView extends StatefulWidget {
  const HouseholdUnavailableView({super.key});

  @override
  State<HouseholdUnavailableView> createState() =>
      _HouseholdUnavailableViewState();
}

class _HouseholdUnavailableViewState extends State<HouseholdUnavailableView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  AppState? _state;
  String? _groupKey;

  // Collaboration online state
  String? _collabScope;
  int _collabToken = 0;
  int _contributionPage = 1;
  int _feedPage = 1;
  int _memberPage = 1;
  bool _collabOwner = false;
  bool _collabLoading = false;
  String? _collabError;
  Map<String, dynamic>? _collabData;
  List<Map<String, dynamic>> _collabMembers = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (!mounted) return;
    if (lifecycleState != AppLifecycleState.resumed) {
      setState(() {
        ++_collabToken;
        _collabData = null;
        _collabMembers = [];
        _collabOwner = false;
        _collabLoading = false;
        _collabError = null;
      });
    } else {
      final app = AppStateScope.of(context);
      if (app.repository != null &&
          !app.isOfflineMode &&
          app.activeHouseholdId.isNotEmpty) {
        _loadCollaboration();
      }
    }
  }

  void _changeMonth(AppState state, int delta) {
    final parts = state.householdReportPeriod.split('-');
    final date = DateTime.utc(int.parse(parts[0]), int.parse(parts[1]) + delta);
    if (date.year < 1000 || date.year > 9999) return;
    state.loadHouseholdCategoryReport(
      period:
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}',
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context);
    final reportKey = '${state.repository?.userId}:${state.activeHouseholdId}';
    if (!identical(state, _state) || reportKey != _groupKey) {
      _state = state;
      _groupKey = reportKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_state, state) && reportKey == _groupKey) {
          state.loadHouseholdCategoryReport();
        }
      });
    }

    final collabScope =
        '${state.repository?.userId}:${state.activeHouseholdId}:${state.householdReportPeriod}:${state.isOfflineMode}';
    if (_collabScope != collabScope) {
      _collabScope = collabScope;
      _collabToken++;
      _collabData = null;
      _collabMembers = [];
      _collabError = null;
      _collabLoading = false;
      _collabOwner = false;
      _contributionPage = _feedPage = _memberPage = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _collabScope == collabScope) {
          _loadCollaboration();
        }
      });
    }
  }

  Future<void> _loadCollaboration() async {
    final state = AppStateScope.of(context);
    final repo = state.repository;
    final group = state.activeHouseholdId;
    final period = state.householdReportPeriod;
    final contributionPage = _contributionPage;
    final feedPage = _feedPage;
    final memberPage = _memberPage;
    final token = ++_collabToken;
    setState(() {
      _collabLoading = true;
      _collabError = null;
      _collabData = null;
      _collabMembers = [];
      _collabOwner = false;
    });
    try {
      if (repo == null || state.isOfflineMode) {
        throw const ApiFailure('Koneksi online diperlukan.');
      }
      final service = CollaborationRepository(repo.client);
      final data = await service.read(group, period, contributionPage);
      if (!mounted || token != _collabToken) return;
      final feedData = feedPage == contributionPage
          ? data
          : await service.read(group, period, feedPage);
      if (!mounted || token != _collabToken) return;
      final members = await service.members(group, memberPage);
      if (!mounted || token != _collabToken) return;
      final role = await service.actorRole(group, repo.userId);
      if (!mounted || token != _collabToken) return;
      if (role == null) {
        throw const ApiFailure(
          'Keanggotaan tidak dapat diverifikasi. Muat ulang grup.',
          statusCode: 403,
        );
      }
      setState(() {
        _collabData = {...data, 'feed': feedData['feed']};
        _collabMembers = members;
        _collabOwner = role == 'OWNER';
      });
    } catch (error) {
      if (mounted && token == _collabToken) {
        final raw = error is ApiFailure ? error.message : '$error';
        setState(() {
          _collabError = raw.replaceFirst(
            RegExp(r'^(ApiFailure|Bad state|StateError|Exception):\s*'),
            '',
          );
        });
      }
    } finally {
      if (mounted && token == _collabToken) {
        setState(() {
          _collabLoading = false;
        });
      }
    }
  }

  Future<void> _manageMember(String user, String action) async {
    final state = AppStateScope.of(context);
    final repo = state.repository;
    final group = state.activeHouseholdId;
    final scope = _collabScope;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: dialogCtx.surface,
        title: Text(
          action == 'REMOVE' ? 'Hapus keanggotaan?' : 'Alihkan kepemilikan?',
        ),
        content: Text(
          action == 'REMOVE'
              ? 'Akses grup serta pembagian akun dan pemetaan kategori anggota akan dicabut. Data pribadi tidak dihapus. Bergabung kembali memerlukan undangan.'
              : 'Anda akan menjadi anggota biasa. Pemilik baru dapat mengelola anggota dan kategori grup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: action == 'REMOVE'
                  ? dialogCtx.expenseColor
                  : dialogCtx.brandColor,
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        _collabLoading ||
        repo == null ||
        scope != _collabScope ||
        state.isOfflineMode ||
        !identical(repo, state.repository)) {
      return;
    }
    setState(() {
      _collabLoading = true;
      _collabError = null;
    });
    try {
      await CollaborationRepository(repo.client).manage(group, user, action);
      if (!mounted ||
          scope != _collabScope ||
          !identical(repo, state.repository)) {
        return;
      }
      setState(() {
        _collabData = null;
        _collabMembers = [];
      });
      await state.refresh();
      if (!mounted ||
          scope != _collabScope ||
          !identical(repo, state.repository)) {
        return;
      }
      await _loadCollaboration();
    } catch (error) {
      if (mounted && scope == _collabScope) {
        setState(() {
          _collabError = '$error';
          _collabLoading = false;
          _collabData = null;
          _collabMembers = [];
          _collabOwner = false;
        });
      }
    }
  }

  Widget _pagination(
    String label,
    int page,
    int count,
    ValueChanged<int> select,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: context.cardDecoration(radius: 10),
            child: Text(
              '$label • Halaman $page',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: _collabLoading || page == 1
                    ? null
                    : () {
                        select(page - 1);
                        _loadCollaboration();
                      },
                icon: const Icon(Icons.chevron_left_rounded, size: 16),
                label: Text(
                  '$label sebelumnya',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  foregroundColor: context.brandColor,
                ),
              ),
              TextButton(
                onPressed: _collabLoading || count < 20
                    ? null
                    : () {
                        select(page + 1);
                        _loadCollaboration();
                      },
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  foregroundColor: context.brandColor,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$label berikutnya',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 16),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: context.cardDecoration(radius: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroPocketCard(
    AppState state,
    Household group,
    bool membersLoaded,
  ) {
    final rows = state.groupListRows(group.id);
    final sharedAccountIds = rows
        .map((r) => r['account_id']?.toString())
        .whereType<String>()
        .toSet();

    final sharedAccounts = state.accounts.where((a) {
      if (sharedAccountIds.contains(a.id)) return true;
      if (a.householdId == group.id) return true;
      if (a.isShared && (a.householdId == null || a.householdId == group.id)) {
        return true;
      }
      return false;
    }).toList();

    final totalSharedBalance = sharedAccounts
        .where((a) => a.isIncludeTotal)
        .fold<int>(0, (sum, a) => sum + a.balance);

    final totalSharedCash = sharedAccounts
        .where((a) => a.isIncludeTotal && a.isCashBankOrWallet)
        .fold<int>(0, (sum, a) => sum + a.balance);

    final totalSharedInvestment = sharedAccounts
        .where((a) => a.isIncludeTotal && a.type == AccountType.investment)
        .fold<int>(0, (sum, a) => sum + a.balance);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF06251F),
            Color(0xFF0D4437),
            Color(0xFF15624F),
          ],
          stops: [0.0, 0.52, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF06251F).withValues(alpha: 0.24),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Category tag + Account count badge
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.diversity_3_rounded,
                      size: 13,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'KANTONG BERSAMA • ${group.type.displayName.toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${sharedAccounts.length} Akun Terhubung',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Middle: Balance & Kelola button
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      totalSharedInvestment > 0
                          ? 'TOTAL KEKAYAAN BERSAMA'
                          : 'TOTAL SALDO BERSAMA',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white70,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        state.isBalanceHidden
                            ? '••••••'
                            : totalSharedBalance < 0
                            ? CurrencyFormatter.formatRupiah(
                                totalSharedBalance,
                                withSign: true,
                              )
                            : CurrencyFormatter.formatRupiah(
                                totalSharedBalance,
                              ),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: state.isOfflineMode
                    ? null
                    : () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => AppStateScope(
                          state: state,
                          child: GroupAccountSharingSheet(
                            groupId: group.id,
                          ),
                        ),
                      ),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Kelola Rekening',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (totalSharedInvestment > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'Kas',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            state.isBalanceHidden
                                ? '••••••'
                                : CurrencyFormatter.formatRupiah(totalSharedCash),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 26,
                    color: Colors.white.withValues(alpha: 0.18),
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFFA78BFA),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'Investasi',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            state.isBalanceHidden
                                ? '••••••'
                                : CurrencyFormatter.formatRupiah(
                                    totalSharedInvestment,
                                  ),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),

          // Member count indicator
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.income,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  membersLoaded
                      ? '${group.members.length} anggota tersimpan'
                      : 'Daftar anggota belum tersedia di perangkat.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Bottom: Single Invite code strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.vpn_key_rounded,
                  size: 12,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Kode:',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SelectableText(
                    group.inviteCode.isEmpty
                        ? 'Kode belum tersedia di perangkat.'
                        : group.inviteCode,
                    key: const ValueKey('household_invite_code'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: Colors.white,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                InkWell(
                  onTap: group.inviteCode.isEmpty
                      ? null
                      : () async {
                          try {
                            await Clipboard.setData(
                              ClipboardData(text: group.inviteCode),
                            );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Kode undangan disalin.'),
                              ),
                            );
                          } catch (_) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Kode tidak dapat disalin.'),
                              ),
                            );
                          }
                        },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 11, color: Colors.white),
                        SizedBox(width: 3),
                        Text(
                          'Salin',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
        color: context.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TabBar(
        controller: _tabController,
        padding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorPadding: EdgeInsets.zero,
        splashBorderRadius: BorderRadius.circular(12),
        indicator: BoxDecoration(
          color: context.brandColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: context.brandColor.withValues(alpha: 0.24),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        labelColor: context.onBrand,
        unselectedLabelColor: context.textSecondary,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        dividerColor: Colors.transparent,
        tabs: const [
          Tab(text: 'Saldo'),
          Tab(text: 'Aktivitas'),
          Tab(text: 'Anggota'),
          Tab(text: 'Kategori'),
        ],
      ),
    );
  }

  Widget _buildCategoryReportCard(AppState state) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Laporan Kategori Grup — Bulan',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: context.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.borderSubtleColor),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Bulan sebelumnya',
                  onPressed: () => _changeMonth(state, -1),
                  icon: Icon(
                    Icons.chevron_left,
                    color: context.brandColor,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: Text(
                    DateFormatter.monthPeriod(state.householdReportPeriod),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: context.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bulan berikutnya',
                  onPressed: () => _changeMonth(state, 1),
                  icon: Icon(
                    Icons.chevron_right,
                    color: context.brandColor,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          if (state.isOfflineMode) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.warningBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: context.warningColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.wifi_off_rounded,
                    color: context.warningColor,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mode offline: menampilkan data grup tersimpan.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.warningColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (state.householdReportLoading) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 10),
          if (state.householdCategoryReport case final report?) ...[
            Text(
              'Cache lokal • Diambil: ${DateFormatter.formatFull(report.fetchedAt, timeZone: state.timeZone)}',
              style: TextStyle(fontSize: 11, color: context.textMuted),
            ),
            const SizedBox(height: 6),
            if (report.categories.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Laporan server tidak memiliki kategori untuk periode ini.',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.textSecondary,
                  ),
                ),
              ),
            for (final category in report.categories)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  leading: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: category.type == 'INCOME'
                          ? context.incomeBg
                          : context.expenseBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      category.type == 'INCOME'
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      color: category.type == 'INCOME'
                          ? context.incomeColor
                          : context.expenseColor,
                      size: 14,
                    ),
                  ),
                  title: Text(
                    category.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: context.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    category.type == 'INCOME' ? 'Pemasukan' : 'Pengeluaran',
                    style: TextStyle(
                      fontSize: 11,
                      color: category.type == 'INCOME'
                          ? context.incomeColor
                          : context.expenseColor,
                    ),
                  ),
                  trailing: Text(
                    state.isBalanceHidden
                        ? 'Rp •••••'
                        : CurrencyFormatter.formatCurrency(
                            category.type == 'INCOME'
                                ? category.income
                                : category.expense,
                          ),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: category.type == 'INCOME'
                          ? context.incomeColor
                          : context.textPrimary,
                    ),
                  ),
                ),
              ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Agregat belum tersedia untuk bulan ini; bukan nominal nol.',
                style: TextStyle(fontSize: 12, color: context.textSecondary),
              ),
            ),
          ],
          if (state.householdReportError != null) ...[
            const SizedBox(height: 6),
            Text(
              'Laporan gagal dimuat: ${state.householdReportError}',
              style: TextStyle(fontSize: 12, color: context.expenseColor),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: state.householdReportLoading || state.isOfflineMode
                  ? null
                  : () => state.loadHouseholdCategoryReport(),
              icon: const Icon(Icons.refresh_rounded, size: 13),
              label: const Text(
                'Muat ulang laporan kategori',
                style: TextStyle(fontSize: 11),
              ),
              style: TextButton.styleFrom(
                foregroundColor: context.brandColor,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineAndErrorFooters(AppState state) {
    return Column(
      children: [
        if (state.dataError != null) ...[
          const SizedBox(height: 12),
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
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    state.dataError!,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.expenseColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: TextButton.icon(
            onPressed: state.loading || state.isOfflineMode
                ? null
                : state.refresh,
            icon: state.loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Muat ulang data grup'),
            style: TextButton.styleFrom(foregroundColor: context.brandColor),
          ),
        ),
      ],
    );
  }

  Widget _buildSharedAccountsSection(
    BuildContext context,
    AppState state,
    Household group,
  ) {
    final rows = state.groupListRows(group.id);
    final sharedAccountIds = rows
        .map((r) => r['account_id']?.toString())
        .whereType<String>()
        .toSet();

    final sharedAccounts = state.accounts.where((a) {
      if (sharedAccountIds.contains(a.id)) return true;
      if (a.householdId == group.id) return true;
      if (a.isShared && (a.householdId == null || a.householdId == group.id)) {
        return true;
      }
      return false;
    }).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor),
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
                  Icons.account_balance_rounded,
                  size: 18,
                  color: context.brandSoftFg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Rekening Dibagikan',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.incomeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${sharedAccounts.length} REKENING',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: context.incomeColor,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Anggota dapat melihat saldo & mencatat transaksi kas',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: state.isOfflineMode
                    ? null
                    : () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => AppStateScope(
                          state: state,
                          child: GroupAccountSharingSheet(groupId: group.id),
                        ),
                      ),
                icon: const Icon(Icons.tune_rounded, size: 14),
                label: const Text(
                  'Kelola',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: context.brandColor,
                  backgroundColor: context.surfaceVariant,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (sharedAccounts.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: context.surfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: context.borderColor.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.brandSoftBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.share_outlined,
                      size: 24,
                      color: context.brandSoftFg,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Belum Ada Rekening Dibagikan ke Grup',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bagikan rekening bank atau dompet digital Anda agar anggota grup dapat melihat saldo dan mencatat transaksi bersama layaknya Kantong Bersama Bank Jago.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: state.isOfflineMode
                        ? null
                        : () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => AppStateScope(
                              state: state,
                              child: GroupAccountSharingSheet(
                                groupId: group.id,
                              ),
                            ),
                          ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Bagikan Rekening Sekarang',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: context.brandColor,
                      foregroundColor: context.onBrand,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            for (final acc in sharedAccounts)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: context.isDark
                      ? context.surfaceVariant.withValues(alpha: 0.5)
                      : context.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.borderColor),
                  boxShadow: context.isDark
                      ? const []
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.surfaceVariant,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              acc.type == AccountType.wallet
                                  ? Icons.phone_android_rounded
                                  : acc.type == AccountType.cash
                                  ? Icons.payments_rounded
                                  : Icons.account_balance_rounded,
                              size: 18,
                              color: context.brandColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        acc.name,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: context.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.incomeBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'DIBAGIKAN',
                                        style: TextStyle(
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w800,
                                          color: context.incomeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  acc.ownerName.isNotEmpty
                                      ? 'Milik: ${acc.ownerName}'
                                      : 'Milik Anda • ${acc.institution.isNotEmpty ? acc.institution : 'Kas/Bank'}',
                                  style: TextStyle(
                                    fontSize: 11,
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
                                : CurrencyFormatter.formatRupiah(acc.balance),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.brandColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Divider(height: 1, color: context.dividerColor),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => AddTransactionModal.show(
                              context,
                              initialAccountId: acc.id,
                            ),
                            icon: const Icon(
                              Icons.add_circle_outline_rounded,
                              size: 14,
                            ),
                            label: const Text(
                              'Catat Transaksi',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: context.brandColor,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AccountDetailPage(
                                  accountId: acc.id,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.history_rounded, size: 14),
                            label: const Text(
                              'Riwayat',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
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
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: state.isOfflineMode
                  ? null
                  : () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => AppStateScope(
                        state: state,
                        child: GroupAccountSharingSheet(groupId: group.id),
                      ),
                    ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Bagikan Rekening Lain ke Grup',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.brandColor,
                side: BorderSide(color: context.brandColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPocketTab(
    BuildContext context,
    AppState state,
    Household group,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        // 1. Rekening yang Dibagikan ke Grup
        _buildSharedAccountsSection(context, state, group),
        const SizedBox(height: 12),

        // 2. Kantong Tujuan Bersama
        GroupPocketsPanel(
          key: ValueKey((
            state.netWorthSessionKey,
            group.id,
            state.isOfflineMode,
          )),
          app: state,
          groupId: group.id,
        ),
        const SizedBox(height: 12),

        // 3. Laporan Kategori Grup
        _buildCategoryReportCard(state),
        const SizedBox(height: 12),

        // 4. Status Offline & Muat Ulang Grup (Footer)
        _buildOfflineAndErrorFooters(state),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildActivityTab(AppState state, Household group) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        // Header card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: context.infoBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      size: 15,
                      color: context.infoColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Aktivitas bulanan (tanpa catatan/akun pribadi)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                  if (state.isOfflineMode)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.warningBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'OFFLINE',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: context.warningColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _collabLoading || state.isOfflineMode
                      ? null
                      : _loadCollaboration,
                  icon: const Icon(Icons.refresh_rounded, size: 13),
                  label: const Text(
                    'Muat ulang aktivitas',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    foregroundColor: context.brandColor,
                  ),
                ),
              ),
              if (_collabLoading)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: context.brandColor,
                    backgroundColor: context.brandSoftBg,
                  ),
                ),
              if (_collabError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _collabError!,
                    style: TextStyle(
                      color: context.expenseColor,
                      fontSize: 11,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              if (_collabData != null) ...[
                if ((_collabData!['feed'] as List).isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: context.surfaceVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 16,
                          color: context.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Belum ada aktivitas transaksi bulan ini.',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final row in _collabData!['feed'] as List)
                    Builder(
                      builder: (context) {
                        final feedUserId = (row['user_id'] as String?) ?? '';
                        final feedMember = group.members
                            .cast<HouseholdMember?>()
                            .firstWhere(
                              (m) => m?.id == feedUserId,
                              orElse: () => null,
                            );
                        final feedMemberName = feedUserId == state.currentUserId
                            ? 'Anda'
                            : (feedMember?.name.isNotEmpty == true
                                ? feedMember!.name
                                : '');
                        final currency = row['currency']?.toString() ?? 'IDR';
                        final formattedAmount = CurrencyFormatter.formatCurrency(
                          row['amount'],
                          currency: currency,
                        );

                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.surfaceVariant.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: context.borderSubtleColor),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: row['type'] == 'INCOME'
                                      ? context.incomeBg
                                      : context.expenseBg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  row['type'] == 'INCOME'
                                      ? Icons.arrow_downward_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 16,
                                  color: row['type'] == 'INCOME'
                                      ? context.incomeColor
                                      : context.expenseColor,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${row['category']}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: context.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${DateFormatter.timestamp(row['transacted_at'], timeZone: state.timeZone)}${feedMemberName.isNotEmpty ? ' • Oleh $feedMemberName' : ''}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${row['type'] == 'INCOME' ? '+' : '-'} $formattedAmount',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: row['type'] == 'INCOME'
                                      ? context.incomeColor
                                      : context.expenseColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                _pagination(
                  'Aktivitas',
                  _feedPage,
                  (_collabData!['feed'] as List).length,
                  (page) => _feedPage = page,
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 10),

        // Kontribusi Bulanan card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: context.brandSoftBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.pie_chart_outline_rounded,
                      size: 15,
                      color: context.brandSoftFg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Kontribusi Bulanan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                ],
              ),
              if (!state.groupCategories.any((c) => c.type == 'INCOME') ||
                  (_collabData != null &&
                      (_collabData!['contributions'] as List).isNotEmpty &&
                      (_collabData!['contributions'] as List).every((row) {
                        final raw = '${row['income'] ?? '0'}'.trim();
                        return RegExp(r'^0+(?:\.0+)?$').hasMatch(raw);
                      }))) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.infoBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: context.infoColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 15,
                            color: context.infoColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Pemasukan di akun bersama hanya masuk ke sini setelah kategori Pemasukan pribadi dipetakan ke Kategori Grup bertipe Pemasukan (transfer antar akun tidak dihitung sebagai pemasukan).',
                              style: TextStyle(
                                fontSize: 11,
                                color: context.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (state.canManageGroupCategories &&
                              !state.isOfflineMode &&
                              !state.groupCategories.any(
                                (c) => c.type == 'INCOME',
                              ))
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                foregroundColor: context.brandColor,
                              ),
                              onPressed: () => showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => AppStateScope(
                                  state: state,
                                  child: const CreateGroupCategorySheet(
                                    initialType: 'INCOME',
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.add_rounded, size: 14),
                              label: const Text(
                                'Buat Kategori Pemasukan',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              foregroundColor: context.brandColor,
                            ),
                            onPressed: () => _tabController.animateTo(3),
                            icon: const Icon(Icons.link_rounded, size: 14),
                            label: const Text(
                              'Atur Pemetaan Kategori',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (_collabData != null) ...[
                if ((_collabData!['contributions'] as List).isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: context.surfaceVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.hourglass_empty_rounded,
                          size: 16,
                          color: context.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Belum ada kontribusi pada periode ini.',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final row in _collabData!['contributions'] as List)
                    Builder(
                      builder: (context) {
                        final contribUserId = (row['user_id'] as String?) ?? '';
                        final isCurrentUser = contribUserId.isNotEmpty &&
                            contribUserId == state.currentUserId;
                        final member = group.members
                            .cast<HouseholdMember?>()
                            .firstWhere(
                              (m) => m?.id == contribUserId,
                              orElse: () => null,
                            );

                        final String memberName;
                        if (isCurrentUser) {
                          memberName = state.userName.isNotEmpty
                              ? '${state.userName} (Anda)'
                              : 'Anda';
                        } else if (member != null && member.name.isNotEmpty) {
                          memberName = member.name;
                        } else {
                          memberName = 'Anggota Grup';
                        }

                        final String initials;
                        if (isCurrentUser) {
                          initials = state.userName.isNotEmpty
                              ? state.userName[0].toUpperCase()
                              : 'A';
                        } else if (member != null &&
                            member.avatarInitials.isNotEmpty) {
                          initials = member.avatarInitials;
                        } else {
                          initials = memberName.isNotEmpty
                              ? memberName[0].toUpperCase()
                              : '?';
                        }

                        final currency = row['currency']?.toString() ?? 'IDR';
                        final incomeText = CurrencyFormatter.formatCurrency(
                          row['income'],
                          currency: currency,
                        );
                        final expenseText = CurrencyFormatter.formatCurrency(
                          row['expense'],
                          currency: currency,
                        );

                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.surfaceVariant.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: context.borderSubtleColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: isCurrentUser
                                        ? context.brandColor
                                        : context.brandSoftBg,
                                    child: Text(
                                      initials,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isCurrentUser
                                            ? context.onBrand
                                            : context.brandSoftFg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            memberName,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: context.textPrimary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (member != null &&
                                            member.roleName.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: member.role ==
                                                      MemberRole.admin
                                                  ? context.brandSoftBg
                                                  : context.surfaceVariant,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              member.roleName,
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                                color: member.role ==
                                                        MemberRole.admin
                                                    ? context.brandSoftFg
                                                    : context.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.incomeBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.arrow_downward_rounded,
                                            size: 13,
                                            color: context.incomeColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              'Masuk: $incomeText',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: context.incomeColor,
                                              ),
                                              overflow: TextOverflow.ellipsis,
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
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.expenseBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.arrow_upward_rounded,
                                            size: 13,
                                            color: context.expenseColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              'Keluar: $expenseText',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: context.expenseColor,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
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
                _pagination(
                  'Kontribusi',
                  _contributionPage,
                  (_collabData!['contributions'] as List).length,
                  (page) => _contributionPage = page,
                ),
              ] else if (!_collabLoading && _collabError == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Kontribusi anggota online belum dimuat.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildMembersTab(AppState state, Household group) {
    final owner = _collabOwner;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        // Anggota list card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.group_outlined,
                      size: 15,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Anggota (halaman ini)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (_collabLoading)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _collabLoading || state.isOfflineMode
                      ? null
                      : _loadCollaboration,
                  icon: const Icon(Icons.refresh_rounded, size: 13),
                  label: const Text(
                    'Muat ulang anggota',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    foregroundColor: context.brandColor,
                  ),
                ),
              ),
              if (_collabLoading)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: context.brandColor,
                    backgroundColor: context.brandSoftBg,
                  ),
                ),
              if (_collabError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _collabError!,
                    style: TextStyle(
                      color: context.expenseColor,
                      fontSize: 11,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              if (_collabMembers.isEmpty && !_collabLoading)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: context.surfaceVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.people_outline_rounded,
                        size: 16,
                        color: context.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Daftar anggota kolaborasi online belum dimuat.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final member in _collabMembers)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: context.surfaceVariant.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.borderSubtleColor),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: member['role'] == 'OWNER'
                            ? AppColors.gold.withValues(alpha: 0.2)
                            : context.brandSoftBg,
                        child: Text(
                          ((member['name'] as String?) ?? '').isNotEmpty
                              ? ((member['name'] as String?) ?? '')[0]
                                    .toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: member['role'] == 'OWNER'
                                ? AppColors.gold
                                : context.brandSoftFg,
                          ),
                        ),
                      ),
                      title: Text(
                        '${member['name'] ?? ''}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        member['role'] == 'OWNER'
                            ? 'Pemilik Grup'
                            : 'Anggota Kolaborasi',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.textSecondary,
                        ),
                      ),
                      trailing: member['role'] == 'OWNER'
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.gold.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '👑 Pemilik',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.gold,
                                ),
                              ),
                            )
                          : PopupMenuButton<String>(
                              enabled:
                                  !_collabLoading &&
                                  !state.isOfflineMode &&
                                  (owner ||
                                      member['user_id'] ==
                                          state.repository?.userId),
                              onSelected: (action) {
                                final targetUserId =
                                    (member['user_id'] as String?) ?? '';
                                if (targetUserId.isNotEmpty) {
                                  _manageMember(targetUserId, action);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'REMOVE',
                                  child: Text('Hapus / keluar'),
                                ),
                                if (owner)
                                  const PopupMenuItem(
                                    value: 'TRANSFER_OWNER',
                                    child: Text('Jadikan pemilik'),
                                  ),
                              ],
                            ),
                    ),
                  ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.surfaceVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: context.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pemilik harus mengalihkan kepemilikan sebelum keluar. Setiap daftar memiliki halaman sendiri; saldo tetap mencakup seluruh akun kas yang dibagikan.',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _pagination(
                'Anggota',
                _memberPage,
                _collabMembers.length,
                (page) => _memberPage = page,
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildCategoriesTab(
    BuildContext context,
    AppState state,
    Household group,
    bool categoriesLoaded,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        // Group Categories Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Kategori Grup',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                  if (state.canManageGroupCategories)
                    TextButton.icon(
                      onPressed: state.isOfflineMode
                          ? null
                          : () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => AppStateScope(
                                state: state,
                                child: const CreateGroupCategorySheet(),
                              ),
                            ),
                      icon: const Icon(Icons.add, size: 13),
                      label: const Text(
                        'Tambah',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: context.brandColor,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (!categoriesLoaded)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Daftar kategori belum tersedia di perangkat.',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.textSecondary,
                    ),
                  ),
                )
              else if (state.groupCategories.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'Tidak ada kategori pada data grup tersimpan.',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.textSecondary,
                    ),
                  ),
                )
              else ...[
                for (final category in state.groupCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      leading: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: category.type == 'INCOME'
                              ? context.incomeBg
                              : context.expenseBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          category.type == 'INCOME'
                              ? Icons.category_outlined
                              : Icons.sell_outlined,
                          color: category.type == 'INCOME'
                              ? context.incomeColor
                              : context.expenseColor,
                          size: 14,
                        ),
                      ),
                      title: Text(
                        category.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: context.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        '${category.type == 'INCOME' ? 'Pemasukan' : 'Pengeluaran'} • Ketuk untuk pemetaan kategori pribadi.',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.textSecondary,
                        ),
                      ),
                      onTap: state.isOfflineMode
                          ? null
                          : () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => AppStateScope(
                                state: state,
                                child: GroupCategoryMappingSheet(
                                  groupId: group.id,
                                  categoryId: category.id,
                                  categoryName: category.name,
                                  categoryType: category.type,
                                ),
                              ),
                            ),
                      trailing: state.canManageGroupCategories
                          ? IconButton(
                              tooltip: 'Edit kategori grup ${category.name}',
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 16,
                                color: context.textSecondary,
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: state.isOfflineMode
                                  ? null
                                  : () => showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => AppStateScope(
                                        state: state,
                                        child: CreateGroupCategorySheet(
                                          categoryId: category.id,
                                          groupId: group.id,
                                          initialName: category.name,
                                          initialType: category.type,
                                        ),
                                      ),
                                    ),
                            )
                          : null,
                    ),
                  ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 16),
        Center(
          child: TextButton.icon(
            onPressed: state.loading || state.isOfflineMode
                ? null
                : state.refresh,
            icon: state.loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Muat ulang data grup'),
            style: TextButton.styleFrom(foregroundColor: context.brandColor),
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final group = state.activeHousehold;
    final hasGroup = state.households.isNotEmpty;
    final membersLoaded =
        state.repository?.entities.containsKey('members:${group.id}') == true;
    final categoriesLoaded =
        state.repository?.entities.containsKey(
          'group_categories:${group.id}',
        ) ==
        true;

    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        title: hasGroup
            ? InkWell(
                onTap: () => GroupSwitcherSheet.show(context),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: context.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: context.isDark
                        ? Border.all(color: context.borderColor)
                        : null,
                    boxShadow: context.softCardShadow,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        group.type.emoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          group.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: context.brandColor,
                      ),
                    ],
                  ),
                ),
              )
            : const Text(
                'Grup Finansial',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
        actions: [
          if (hasGroup && state.households.length > 1)
            IconButton(
              tooltip: 'Ganti Grup',
              onPressed: () => GroupSwitcherSheet.show(context),
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
          IconButton(
            tooltip: 'Buat / Gabung Grup',
            onPressed: () => CreateOrJoinGroupSheet.show(context),
            icon: const Icon(Icons.group_add_outlined),
          ),
        ],
      ),
      body: !hasGroup
          ? ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                // Hero Onboarding Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF06251F),
                        Color(0xFF0D4437),
                        Color(0xFF15624F),
                      ],
                      stops: [0.0, 0.55, 1.0],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF06251F).withValues(alpha: 0.24),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.diversity_3_rounded,
                              size: 13,
                              color: AppColors.accent,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Kolaborasi Finansial',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Kelola Keuangan Bersama',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Bagi pengeluaran, pantau kas bersama, dan kelola keuangan terbuka.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => CreateOrJoinGroupSheet.show(
                                context,
                                initialTabIndex: 0,
                              ),
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 16,
                              ),
                              label: const Text(
                                'Buat Grup',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primaryDark,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => CreateOrJoinGroupSheet.show(
                                context,
                                initialTabIndex: 1,
                              ),
                              icon: const Icon(
                                Icons.vpn_key_outlined,
                                size: 16,
                              ),
                              label: const Text(
                                'Gabung Kode',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.45),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Server check card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: context.cardDecoration(radius: 18),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        color: state.loading
                            ? context.brandSoftFg
                            : context.brandColor,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Sudah tergabung di grup?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: state.loading || state.isOfflineMode
                            ? null
                            : state.refresh,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: context.brandSoftBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: state.loading
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                'Muat ulang data grup',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: context.brandSoftFg,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                _buildFeatureTile(
                  icon: Icons.pie_chart_rounded,
                  iconColor: context.brandColor,
                  iconBgColor: context.brandSoftBg,
                  title: 'Catat Pengeluaran Bersama',
                  description: 'Bagi beban biaya rumah tangga, kosan, atau liburan secara transparan.',
                ),
                const SizedBox(height: 8),
                _buildFeatureTile(
                  icon: Icons.account_balance_wallet_rounded,
                  iconColor: context.brandSoftFg,
                  iconBgColor: context.brandSoftBg,
                  title: 'Kas & Rekening Terintegrasi',
                  description: 'Tautkan rekening kas yang ingin dibagikan tanpa khawatir saldo pribadi tercampur.',
                ),
                const SizedBox(height: 8),
                _buildFeatureTile(
                  icon: Icons.shield_outlined,
                  iconColor: AppColors.gold,
                  iconBgColor: AppColors.gold.withValues(alpha: 0.15),
                  title: 'Privasi Terjamin',
                  description: 'Hanya transaksi kategori yang dibagikan yang terlihat oleh anggota grup.',
                ),
              ],
            )
          : Column(
              children: [
                _buildHeroPocketCard(state, group, membersLoaded),
                _buildTabBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildPocketTab(context, state, group),
                      _buildActivityTab(state, group),
                      _buildMembersTab(state, group),
                      _buildCategoriesTab(
                        context,
                        state,
                        group,
                        categoriesLoaded,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
