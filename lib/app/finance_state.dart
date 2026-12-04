import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../core/network/api_client.dart';
import '../core/utils/budget_period.dart';
import '../core/utils/app_time_zone.dart';
import '../core/utils/transaction_period.dart';
import '../features/settings/data/time_zone_preferences_repository.dart';
import '../core/utils/currency_formatter.dart';
import '../database/local_store.dart';
import '../database/transaction_query.dart';
import '../core/security/local_data_failure.dart';
import '../features/accounts/models/account.dart';
import '../features/accounts/models/credit_card_summary.dart';
import '../features/accounts/models/balance_adjustment.dart';
import '../features/dashboard/models/dashboard_balance_view.dart';
import '../features/dashboard/models/net_worth_assessment.dart';
import '../features/dashboard/data/net_worth_repository.dart';
import '../features/dashboard/data/dashboard_insights_repository.dart';
import '../features/dashboard/models/dashboard_insights.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/categories/models/category.dart';
import '../features/household/models/category_report.dart';
import '../features/household/models/group_category.dart';
import '../features/household/models/household.dart';
import '../features/investments/models/investment.dart';
import '../features/investments/data/investment_lifecycle_repository.dart';
import '../features/obligations/data/obligations_repository.dart';
import '../features/notifications/models/notification_item.dart';
import '../features/bills/data/bills_repository.dart';
import '../features/reports/models/budget.dart';
import '../features/sync/data/finance_repository.dart';
import '../features/sync/models/sync_conflict.dart';
import '../features/sync/models/sync_status.dart';
import '../features/transactions/models/transaction.dart';

/// Integer Rupiah presentation adapter. Never parse financial amounts as double.
/// Fractional Rupiah are rejected rather than silently rounded by this UI.
int rupiah(dynamic value) {
  final text = value?.toString() ?? '0';
  final match = RegExp(r'^(-?\d+)(?:\.(\d+))?$').firstMatch(text);
  if (match == null || (match[2] ?? '').contains(RegExp('[1-9]'))) {
    throw const ApiFailure(
      'Nominal pecahan Rupiah belum didukung tampilan ini.',
    );
  }
  return int.parse(match[1]!);
}

/// Safe integer Rupiah parser that extracts the integer portion from decimal strings
/// without using floating point parsing (double).
int parseBudgetInteger(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  final match = RegExp(r'^(-?\d+)(?:\.(\d+))?$').firstMatch(text);
  if (match == null) return fallback;
  return int.tryParse(match.group(1)!) ?? fallback;
}

/// Represents the result of a budget save operation.
/// Distinguishes durable local SQLite persistence from online sync status,
/// providing honest user feedback and preventing false success claims.
class BudgetSaveResult {
  final bool isDurableLocal;
  final bool isSyncedOnline;
  final String? syncError;
  final String categoryName;
  final int allocatedAmount;

  const BudgetSaveResult({
    required this.isDurableLocal,
    required this.isSyncedOnline,
    this.syncError,
    required this.categoryName,
    required this.allocatedAmount,
  });

  /// User-facing honest feedback message:
  /// Distinguishes durable local save with pending sync from full online sync.
  String get feedbackMessage {
    if (isSyncedOnline) {
      return 'Budget untuk "$categoryName" berhasil ditetapkan ${CurrencyFormatter.formatRupiah(allocatedAmount)}/bulan!';
    }
    return 'Budget untuk "$categoryName" tersimpan di perangkat (antre sinkronisasi saat online)';
  }
}

enum AppFlowStep { splash, onboarding, auth, main }

class SyncQueueItem {
  final String id, entityType, entityId, operation, description;
  final DateTime timestamp;
  final int clientVersion;
  final bool isSynced;
  final int retryCount;
  final String? lastError;
  const SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.description,
    required this.timestamp,
    this.clientVersion = 0,
    this.isSynced = false,
    this.retryCount = 0,
    this.lastError,
  });
}

/// UI → observable state → repository → user-scoped SQLite/API.
/// The existing notifier scope is retained; no second state-management layer.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final AuthRepository auth;
  FinanceRepository? repository;
  AppState({
    bool? isAuthenticated,
    AppFlowStep? initialFlow,
    AuthRepository? auth,
    this.repository,
  }) : auth = auth ?? AuthRepository(),
       _currentFlow = initialFlow ?? AppFlowStep.auth;
  // Changes on login/logout, even when a new session belongs to the same owner.
  Object get netWorthSessionKey => (_generation, currentUserId, repository);

  Future<NetWorthAssessment> fetchNetWorthAssessment(DateTime? date) async {
    final source = repository;
    final session = netWorthSessionKey;
    if (source == null || isOfflineMode) {
      throw const ApiFailure('Penilaian membutuhkan koneksi internet.');
    }
    final data = await NetWorthRepository(source).fetch(date);
    if (_disposed || session != netWorthSessionKey) {
      throw const ApiFailure('Sesi penilaian telah berubah.');
    }
    return data;
  }

  String currentUserId = '', userName = '', userEmail = '', userPhone = '';
  String? userGender;
  final String baseCurrency = 'IDR';
  bool _authenticated = false, _offline = false, _hidden = false;
  bool loading = false;
  String? dataError;
  String? localStorageError;
  AppFlowStep _currentFlow;
  String _activeHouseholdId = '';
  bool _disposed = false;
  int _generation = 0;
  Future<void>? _refreshTask;
  String householdReportPeriod = utcReportPeriod(DateTime.now());
  String? householdReportError;
  bool householdReportLoading = false;
  int _reportGeneration = 0;
  Future<void>? _reportTask;
  final Set<Future<void>> _reportTasks = {};
  String? _reportKey;

  HouseholdCategoryReport? get householdCategoryReport => repository
      ?.cachedCategoryReport(activeHouseholdId, householdReportPeriod);

  Future<void> loadHouseholdCategoryReport({String? period}) {
    final selected = period ?? householdReportPeriod;
    validateReportPeriod(selected);
    final repo = repository;
    final groupId = activeHouseholdId;
    final key = '${repo?.userId}:$groupId:$selected';
    if (_reportTask != null && _reportKey == key) return _reportTask!;
    householdReportPeriod = selected;
    householdReportError = null;
    final token = ++_reportGeneration;
    final generation = _generation;
    bool active() =>
        !_disposed &&
        generation == _generation &&
        token == _reportGeneration &&
        identical(repository, repo) &&
        groupId == activeHouseholdId &&
        selected == householdReportPeriod;
    if (repo == null || groupId.isEmpty || _offline) {
      householdReportLoading = false;
      _notify();
      return Future.value();
    }
    householdReportLoading = true;
    _reportKey = key;
    _notify();
    final task = () async {
      try {
        await repo.fetchCategoryReport(groupId, selected, isCurrent: active);
      } catch (error) {
        if (active()) householdReportError = error.toString();
      } finally {
        if (active()) {
          householdReportLoading = false;
          _notify();
        }
      }
    }();
    _reportTask = task;
    _reportTasks.add(task);
    return task.whenComplete(() {
      _reportTasks.remove(task);
      if (identical(_reportTask, task)) {
        _reportTask = null;
        _reportKey = null;
      }
    });
  }

  final Map<String, int> _groupListTokens = {};
  final Set<String> _groupListLoading = {}, _groupListFresh = {};
  final Map<String, String> _groupListErrors = {};
  final Set<Future<bool>> _groupListTasks = {};

  String _groupListKey(String groupId, bool mappings) =>
      '${mappings ? 'group_category_mappings' : 'group_accounts'}:$groupId';

  bool groupListLoading(String groupId, {bool mappings = false}) =>
      _groupListLoading.contains(_groupListKey(groupId, mappings));
  String? groupListError(String groupId, {bool mappings = false}) =>
      _groupListErrors[_groupListKey(groupId, mappings)];
  bool groupListFresh(String groupId, {bool mappings = false}) =>
      !_offline && _groupListFresh.contains(_groupListKey(groupId, mappings));
  bool groupListCached(String groupId, {bool mappings = false}) =>
      repository?.entities.containsKey(_groupListKey(groupId, mappings)) ??
      false;
  List<Map<String, dynamic>> groupListRows(
    String groupId, {
    bool mappings = false,
  }) {
    final group = repository?.row('groups', groupId);
    if (!['OWNER', 'MEMBER'].contains(group?['role'])) {
      return [];
    }
    return _rows(_groupListKey(groupId, mappings));
  }

  /// Fetch every page before a single guarded cache replacement. These endpoints
  /// describe only the actor's relationships, never all members' relationships.
  Future<bool> loadGroupList(String groupId, {bool mappings = false}) {
    final repo = repository;
    final key = _groupListKey(groupId, mappings);
    final generation = _generation;
    final token = (_groupListTokens[key] ?? 0) + 1;
    _groupListTokens[key] = token;
    bool current() =>
        !_disposed &&
        !_offline &&
        generation == _generation &&
        identical(repository, repo) &&
        groupId == activeHouseholdId &&
        _groupListTokens[key] == token &&
        ['OWNER', 'MEMBER'].contains(repo?.row('groups', groupId)?['role']);
    _groupListFresh.remove(key);
    _groupListErrors.remove(key);
    if (repo == null || !current()) {
      _groupListLoading.remove(key);
      _notify();
      return Future.value(false);
    }
    _groupListLoading.add(key);
    _notify();
    final task = () async {
      try {
        final rows = await repo.client.list(
          '/groups/$groupId/${mappings ? 'category-mappings' : 'accounts'}',
        );
        final ids = <String>{};
        for (final row in rows) {
          final fields = mappings
              ? ['id', 'group_category_id', 'user_category_id']
              : ['id', 'account_id', 'name'];
          if (row['group_id'] != groupId ||
              fields.any(
                (field) =>
                    row[field] is! String || (row[field] as String).isEmpty,
              ) ||
              !ids.add(row['id'] as String)) {
            throw const ApiFailure(
              'Respons daftar grup tidak valid. Cache sebelumnya dipertahankan.',
            );
          }
        }
        if (!current()) return false;
        repo.atomic(
          () => repo.entities[key] = {
            for (final row in rows) row['id'] as String: row,
          },
        );
        _groupListFresh.add(key);
        return true;
      } catch (error) {
        if (current()) _groupListErrors[key] = error.toString();
        return false;
      } finally {
        if (_groupListTokens[key] == token) {
          _groupListLoading.remove(key);
          _notify();
        }
      }
    }();
    _groupListTasks.add(task);
    return task.whenComplete(() => _groupListTasks.remove(task));
  }

  void _resetGroupLists() {
    for (final key in _groupListTokens.keys.toList()) {
      _groupListTokens[key] = _groupListTokens[key]! + 1;
    }
    _groupListFresh.clear();
    _groupListLoading.clear();
    _groupListErrors.clear();
  }

  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  bool _observingLifecycle = false;
  static const retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  /// Connectivity is a trigger, never evidence that the API is reachable.
  void startAutomaticSync(Stream<bool> connectivity) {
    if (_disposed || _observingLifecycle) return;
    _observingLifecycle = true;
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = connectivity.listen(
      (available) {
        if (available) requestAutomaticSync();
      },
      onError: (Object error) {
        // Plugin errors must not disable manual sync or lifecycle triggers.
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _notify(); // Refresh OS timezone/calendar changes even while offline.
      requestAutomaticSync();
    }
  }

  Timer? _mutationDebounceTimer;

  void requestDebouncedSync([
    Duration delay = const Duration(milliseconds: 1200),
  ]) {
    if (_disposed || !_authenticated || _offline) return;
    _mutationDebounceTimer?.cancel();
    _mutationDebounceTimer = Timer(delay, () {
      _mutationDebounceTimer = null;
      requestAutomaticSync();
    });
  }

  void requestAutomaticSync() {
    _mutationDebounceTimer?.cancel();
    _mutationDebounceTimer = null;
    if (_disposed || !_authenticated || _offline || _refreshTask != null) {
      return;
    }
    _cancelRetries();
    unawaited(refresh());
  }

  void _cancelRetries() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
  }

  void _scheduleRetry(int generation, {Duration? retryAfter}) {
    if (_disposed ||
        !_authenticated ||
        _offline ||
        generation != _generation ||
        _retryAttempt >= retryDelays.length) {
      return;
    }
    _retryTimer?.cancel();
    final backoff = retryDelays[_retryAttempt++];
    final delay = retryAfter != null && retryAfter > backoff
        ? retryAfter
        : backoff;
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (!_disposed && !_offline && generation == _generation) {
        unawaited(refresh());
      }
    });
  }

  bool get isAuthenticated => _authenticated;
  AppFlowStep get currentFlow => _currentFlow;
  bool get isOfflineMode => _offline;
  bool get isBalanceHidden => _hidden;

  ThemeMode _themeMode = ThemeMode.light;
  ThemeMode get themeMode {
    final stored = repository?.state['theme_mode']?.toString();
    switch (stored) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'light':
        return ThemeMode.light;
      default:
        return _themeMode;
    }
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    final repo = repository;
    if (repo != null) {
      repo.atomic(() => repo.state['theme_mode'] = mode.name);
    }
    _notify();
  }
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setFlowStep(AppFlowStep step) {
    _currentFlow = step;
    _notify();
  }

  void showSplash() => setFlowStep(AppFlowStep.splash);
  void showOnboarding() => setFlowStep(AppFlowStep.onboarding);
  void completeOnboarding() =>
      setFlowStep(_authenticated ? AppFlowStep.main : AppFlowStep.auth);

  Future<void> bootstrap() async {
    try {
      final user = await auth.bootstrap();
      if (_disposed) return;
      if (user != null) {
        await login(userId: user.id, name: user.name, email: user.email);
      } else {
        setFlowStep(AppFlowStep.auth);
      }
    } catch (error) {
      dataError = error.toString();
      localStorageError = error is LocalDataFailure ? error.toString() : null;
      setFlowStep(AppFlowStep.auth);
    }
  }

  Future<void> login({
    String? userId,
    String? name,
    String? email,
    String? phone,
  }) async {
    if (userId == null || userId.isEmpty) {
      throw const ApiFailure('Identitas server diperlukan.');
    }
    _cancelRetries();
    localStorageError = null;
    final generation = ++_generation;
    _resetGroupLists();
    currentUserId = userId;
    userName = name ?? '';
    userEmail = email ?? '';
    userPhone = phone ?? '';
    if (repository?.userId != userId) {
      final store = await LocalStore.open(userId);
      if (_disposed || generation != _generation) {
        store.close();
        return;
      }
      repository?.store.close();
      repository = FinanceRepository(auth.client, store, userId);
    }
    final cached = repository?.row('user_profiles', userId);
    if (cached != null) {
      if (cached['full_name'] is String &&
          (cached['full_name'] as String).isNotEmpty) {
        userName = cached['full_name'] as String;
      }
      if (cached['phone_number'] is String) {
        userPhone = cached['phone_number'] as String;
      }
      if (cached['gender'] is String) {
        userGender = cached['gender'] as String;
      }
    }
    repository?.offline = _offline;
    _authenticated = true;
    _currentFlow = AppFlowStep.main;
    _notify();
    await refresh();
  }

  Future<void> logout() async {
    _cancelRetries();
    ++_generation;
    _resetGroupLists();
    _authenticated = false;
    _currentFlow = AppFlowStep.auth;
    final old = repository;
    if (old != null) old.offline = true;
    repository = null;
    currentUserId = '';
    userName = '';
    userEmail = '';
    userPhone = '';
    userGender = null;
    _activeHouseholdId = '';
    ++_reportGeneration;
    _reportKey = null;
    householdReportError = null;
    householdReportLoading = false;
    dataError = null;
    localStorageError = null;
    loading = false;
    _notify();
    // Let an in-flight request finish before closing its database.
    try {
      await auth.logout();
    } finally {
      if (old != null) {
        try {
          await _refreshTask;
          await Future.wait(_reportTasks.toList());
          await Future.wait(_groupListTasks.toList());
          await old.waitForSync();
        } finally {
          old.store.close();
        }
      }
    }
  }

  void register({
    required String name,
    required String email,
    String? phone,
    String? groupName,
  }) {
    throw const ApiFailure(
      'Daftar melalui autentikasi server terlebih dahulu.',
    );
  }

  FinanceRepository get _repo =>
      repository ?? (throw const ApiFailure('Data lokal belum siap.'));
  List<Map<String, dynamic>> _rows(String type) => repository?.rows(type) ?? [];
  Future<void> refresh({bool full = false}) {
    final active = _refreshTask;
    if (active != null) return active;
    final task = _refresh(full: full);
    _refreshTask = task;
    return task.whenComplete(() {
      if (identical(_refreshTask, task)) _refreshTask = null;
    });
  }

  Future<void> _refresh({bool full = false}) async {
    final repo = repository;
    if (repo == null || _offline || _disposed) return;
    final generation = _generation;
    bool active() => !_disposed && !_offline && generation == _generation;
    loading = true;
    dataError = null;
    _notify();
    Duration? retryAfter;
    var syncCompleted = false;
    void handleError(Object error) {
      if (active()) dataError ??= error.toString();
      if (error is ApiFailure && error.statusCode == 429) {
        retryAfter = error.retryAfter;
        throw error;
      }
    }

    Future<void> loadResource(String resource) async {
      if (!active()) return;
      try {
        await repo.refreshList(resource, '/${resource.replaceAll('_', '-')}');
      } catch (error) {
        handleError(error);
      }
      if (active()) _notify();
    }

    try {
      // Show the account snapshot before replaying a potentially long history.
      // The repository retains pending edits and command-owned balances/rows.
      for (final resource in [
        'account_types',
        'accounts',
        'categories',
        'groups',
      ]) {
        if (!full &&
            resource != 'groups' &&
            repo.rows(resource).isNotEmpty &&
            repo.cursor != '0') {
          continue;
        }
        await loadResource(resource);
      }
      if (!active()) return;
      await loadProfile();
      // A sync failure must not prevent reading unrelated server resources.
      // refreshList preserves locally queued mutations over server snapshots.
      try {
        // Dashboard reminders need a complete bill feed, including for owners
        // who have never opened the Bills page. Activation reuses its bootstrap.
        BillsRepository(repo);
        await repo.sync(
          onProgress: () {
            if (active()) _notify();
          },
        );
        syncCompleted = true;
      } catch (error) {
        handleError(error);
      }
      if (!active()) return;
      for (final resource in [
        'transactions',
        'ref_account_types',
        'ref_categories',
        'budgets',
        'notifications',
        'instruments',
      ]) {
        if (!active()) return;
        if (!full &&
            resource == 'transactions' &&
            syncCompleted &&
            repo.hasTransactionSnapshot) {
          continue;
        }
        if (!full &&
            resource == 'ref_account_types' &&
            repo.rows('ref_account_types').isNotEmpty) {
          continue;
        }
        if (!full &&
            resource == 'ref_categories' &&
            repo.rows('ref_categories').isNotEmpty) {
          continue;
        }
        await loadResource(resource);
      }
      for (final group in repo.rows('groups')) {
        if (!active()) return;
        final groupId = (group['id'] ?? group['user_id']) as String?;
        if (groupId == null || groupId.isEmpty) continue;
        try {
          await repo.refreshList(
            'members:$groupId',
            '/groups/$groupId/members',
          );
          await repo.refreshList(
            'group_categories:$groupId',
            '/groups/$groupId/categories',
          );
        } catch (error) {
          handleError(error);
        }
      }
      if (active() && activeHouseholdId.isNotEmpty) {
        final groupId = activeHouseholdId;
        await loadGroupList(groupId);
        if (active() && groupId == activeHouseholdId) {
          dataError ??= groupListError(groupId);
          await loadGroupList(groupId, mappings: true);
          if (active() && groupId == activeHouseholdId) {
            dataError ??= groupListError(groupId, mappings: true);
          }
        }
      }
      for (final budget in repo.rows('budgets')) {
        if (!active()) return;
        if (budget['deleted_at'] != null) continue;
        final now = DateTime.now().toUtc();
        final period = switch (budget['period_type']) {
          'ANNUAL' => '${now.year}',
          'DAILY' || 'WEEKLY' => now.toIso8601String().substring(0, 10),
          _ => '${now.year}-${now.month.toString().padLeft(2, '0')}',
        };
        try {
          await repo.cacheValue(
            'progress:${budget['id']}',
            () => repo.client.request(
              'GET',
              '/budgets/${budget['id']}/progress',
              query: {'period': period},
            ),
          );
          final res = repo.state['progress:${budget['id']}'];
          if (res is Map) {
            // The indexed store tracks metadata mutations too. Persist this
            // alias before publishing a rebuild that queries transaction history.
            repo.atomic(() {
              repo.state['progress:${budget['id']}:$period'] = res;
            });
          }
        } catch (error) {
          handleError(error);
        }
      }
    } catch (error) {
      if (active()) dataError = error.toString();
    } finally {
      if (generation == _generation) {
        loading = false;
        if (active()) {
          if (dataError == null) {
            _cancelRetries();
          } else {
            _scheduleRetry(generation, retryAfter: retryAfter);
          }
        }
        _notify();
      }
    }
  }

  Future<void> syncPendingNow() {
    _cancelRetries();
    final repo = repository;
    if (repo != null) {
      repo.atomic(() {
        for (final item in repo.outbox) {
          if (['rejected', 'conflict'].contains(item['status'])) {
            item['status'] = 'pending';
            item.remove('error');
          }
        }
      });
    }
    return refresh();
  }

  void _changed() {
    _notify();
    if (!_offline) requestDebouncedSync();
  }

  void toggleOfflineMode() {
    _cancelRetries();
    _offline = !_offline;
    _resetGroupLists();
    repository?.offline = _offline;
    ++_reportGeneration;
    _reportKey = null;
    householdReportLoading = false;
    _notify();
    if (!_offline) {
      unawaited(refresh());
      unawaited(loadHouseholdCategoryReport());
    }
  }

  void toggleHideBalance() {
    _hidden = !_hidden;
    _notify();
  }

  List<Map<String, dynamic>> get accountTypes => _rows('account_types');
  List<Map<String, dynamic>> get referenceAccountTypes =>
      _rows('ref_account_types');
  List<Map<String, dynamic>> get referenceCategories => _rows('ref_categories');

  static bool _boolVal(dynamic val, {bool defaultValue = true}) {
    if (val == null) return defaultValue;
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final s = val.trim().toLowerCase();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
    }
    return defaultValue;
  }

  AccountType _accountType(Map<String, dynamic> row) {
    if (row['is_credit_card'] == true) return AccountType.creditCard;
    final rawType =
        (row['type'] as String? ?? row['account_type'] as String? ?? '')
            .toLowerCase();
    if (rawType.contains('investment') ||
        rawType.contains('saham') ||
        rawType.contains('reksadana')) {
      return AccountType.investment;
    }
    if (rawType.contains('bank')) return AccountType.bank;
    if (rawType.contains('wallet') || rawType.contains('dompet')) {
      return AccountType.wallet;
    }
    if (rawType.contains('credit') ||
        rawType.contains('kredit') ||
        rawType.contains('paylater') ||
        rawType.contains('hutang') ||
        rawType.contains('loan')) {
      return AccountType.creditCard;
    }

    final types = accountTypes.where((t) => t['id'] == row['account_type_id']);
    if (types.isEmpty) {
      final typeId = (row['account_type_id'] as String? ?? '').toLowerCase();
      if (typeId.contains('investment') ||
          typeId.contains('saham') ||
          typeId.contains('reksadana')) {
        return AccountType.investment;
      }
      if (typeId.contains('bank')) return AccountType.bank;
      if (typeId.contains('wallet') || typeId.contains('dompet')) {
        return AccountType.wallet;
      }
      if (typeId.contains('credit') ||
          typeId.contains('kredit') ||
          typeId.contains('paylater') ||
          typeId.contains('hutang') ||
          typeId.contains('loan')) {
        return AccountType.creditCard;
      }
      return AccountType.cash;
    }
    final typeRow = types.first;
    if (typeRow['category'] == 'INVESTMENT') {
      return AccountType.investment;
    }
    if (typeRow['category'] == 'LIABILITY') {
      return AccountType.creditCard;
    }
    final name = (typeRow['name'] as String? ?? '').toLowerCase().replaceAll(
      RegExp(r'[\s_-]'),
      '',
    );
    if (name.contains('bank')) return AccountType.bank;
    if (name.contains('wallet') || name.contains('dompet')) {
      return AccountType.wallet;
    }
    if (name.contains('kredit') ||
        name.contains('credit') ||
        name.contains('paylater') ||
        name.contains('hutang') ||
        name.contains('loan')) {
      return AccountType.creditCard;
    }
    return AccountType.cash;
  }

  List<Account> get accounts {
    final memberLookup =
        <String, ({String name, String groupId, String groupName})>{};
    final sharedAccountMap =
        <String, ({String groupId, String groupName})>{};

    for (final h in households) {
      for (final m in h.members) {
        if (m.id.isNotEmpty && !memberLookup.containsKey(m.id)) {
          memberLookup[m.id] = (name: m.name, groupId: h.id, groupName: h.name);
        }
      }
      for (final r in _rows('group_accounts:${h.id}')) {
        final accId = (r['account_id'] as String?) ?? (r['id'] as String?);
        if (accId != null && accId.isNotEmpty) {
          sharedAccountMap[accId] = (groupId: h.id, groupName: h.name);
        }
      }
    }

    return _rows('accounts')
        .map(
          (r) {
            final ownerUserId = (r['user_id'] as String?) ?? '';
            final isMine = ownerUserId.isEmpty ||
                (currentUserId.isNotEmpty && ownerUserId == currentUserId);

            final String? householdId;
            final String? groupName;
            final bool isShared;
            final String ownerName;

            if (!isMine) {
              isShared = true;
              final sharedInfo = sharedAccountMap[r['id']];
              final memberInfo = memberLookup[ownerUserId];
              householdId = sharedInfo?.groupId ??
                  memberInfo?.groupId ??
                  (activeHouseholdId.isNotEmpty ? activeHouseholdId : null);
              groupName = sharedInfo?.groupName ??
                  memberInfo?.groupName ??
                  (householdId != null && activeHousehold.id == householdId
                      ? activeHousehold.name
                      : null);
              ownerName = memberInfo?.name.isNotEmpty == true
                  ? memberInfo!.name
                  : 'Anggota Grup';
            } else {
              ownerName = userName;
              final sharedInfo = sharedAccountMap[r['id']];
              if (sharedInfo != null) {
                isShared = true;
                householdId = sharedInfo.groupId;
                groupName = sharedInfo.groupName;
              } else {
                isShared = false;
                householdId = null;
                groupName = null;
              }
            }

            return Account(
              id: r['id'],
              name: r['name'],
              type: _accountType(r),
              balance: rupiah(r['balance']),
              exactBalance: '${r['balance']}',
              accountTypeId: r['account_type_id'] as String?,
              isCreditCard: r['is_credit_card'] == true,
              creditLimit: r['credit_limit'] as String?,
              assetClass: r['asset_class'] as String?,
              accountNumber: (r['description'] as String?) ?? '',
              institution: r['is_credit_card'] == true
                  ? 'Kartu Kredit'
                  : accountTypes
                            .where((t) => t['id'] == r['account_type_id'])
                            .map((t) => t['name']?.toString())
                            .whereType<String>()
                            .firstOrNull ??
                        (r['account_type_id'] is String
                            ? r['account_type_id'] as String
                            : ''),
              parentAccountId: r['parent_account_id'],
              isIncludeTotal: _boolVal(r['is_include_total'], defaultValue: true),
              isVisible: r['is_visible'] ?? true,
              sequenceOrder: int.parse('${r['sequence_order'] ?? 0}'),
              currency: r['currency'] ?? 'IDR',
              ownerUserId: ownerUserId,
              ownerName: ownerName,
              isShared: isShared,
              householdId: householdId,
              groupName: groupName,
            );
          },
        )
        .toList();
  }
  List<Account> get rootAccounts {
    final allIds = accounts.map((a) => a.id).toSet();
    return accounts
        .where(
          (a) =>
              (a.parentAccountId == null || !allIds.contains(a.parentAccountId)) &&
              a.isVisible,
        )
        .toList();
  }
  List<Account> getChildrenForAccount(String id) =>
      accounts.where((a) => a.parentAccountId == id && a.isVisible).toList();
  List<Account> get selectableAccounts {
    final parents = accounts
        .map((a) => a.parentAccountId)
        .whereType<String>()
        .toSet();
    return accounts
        .where((a) => a.isVisible && !parents.contains(a.id))
        .toList();
  }

  Account? getAccountById(String id) =>
      accounts.where((a) => a.id == id).firstOrNull;

  /// Formats account name as `Parent - Nama Account` when it belongs to a parent.
  String accountDisplayName(Account account) {
    final parentId = account.parentAccountId;
    if (parentId == null || parentId == account.id) return account.name;
    final parent = getAccountById(parentId);
    if (parent == null || parent.name.trim().isEmpty) return account.name;
    return '${parent.name} - ${account.name}';
  }

  /// Resolves and formats an account by ID as `Parent - Nama Account` when applicable.
  String accountDisplayNameById(String? accountId, {String fallback = ''}) {
    if (accountId == null || accountId.isEmpty) return fallback;
    final row = _repo.row('accounts', accountId);
    if (row != null) {
      final name = '${row['name'] ?? ''}'.trim();
      if (name.isEmpty) return fallback;
      final parentId = row['parent_account_id'] as String?;
      if (parentId == null || parentId.isEmpty || parentId == accountId) {
        return name;
      }
      final parent = _repo.row('accounts', parentId);
      final parentName = '${parent?['name'] ?? ''}'.trim();
      return parentName.isEmpty ? name : '$parentName - $name';
    }
    final account = getAccountById(accountId);
    if (account != null) return accountDisplayName(account);
    return fallback;
  }

  Future<void> updateAccountIncludeTotal({
    required String accountId,
    required bool isIncludeTotal,
  }) async {
    final hasChildren = getChildrenForAccount(accountId).isNotEmpty;
    if (hasChildren && isIncludeTotal) {
      throw const ApiFailure(
        'Akun dengan kantong terhubung tidak dapat disertakan dalam total untuk mencegah perhitungan ganda.',
      );
    }
    _repo.mutate('accounts', 'UPDATE', {
      'is_include_total': isIncludeTotal,
    }, id: accountId);
    _changed();
  }

  Future<void> updateAccount({
    required String accountId,
    String? name,
    String? accountTypeId,
    bool? isCreditCard,
    bool? isIncludeTotal,
    String? assetClass,
  }) async {
    final payload = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) {
      payload['name'] = name.trim();
    }
    if (accountTypeId != null && accountTypeId.isNotEmpty) {
      payload['account_type_id'] = accountTypeId;
    }
    if (isCreditCard != null) {
      payload['is_credit_card'] = isCreditCard;
      if (!isCreditCard) payload['credit_limit'] = null;
      if (isCreditCard) payload['asset_class'] = null;
    }
    if (assetClass != null && isCreditCard != true) {
      payload['asset_class'] = assetClass == 'CASH' ? null : assetClass;
    }
    if (isIncludeTotal != null) {
      if (isIncludeTotal && getChildrenForAccount(accountId).isNotEmpty) {
        throw const ApiFailure(
          'Akun induk dengan kantong tidak dapat masuk total.',
        );
      }
      payload['is_include_total'] = isIncludeTotal;
    }
    if (payload.isNotEmpty) {
      _repo.mutate('accounts', 'UPDATE', payload, id: accountId);
      _changed();
    }
  }

  void deleteAccount(String accountId) {
    _repo.mutate('accounts', 'DELETE', null, id: accountId);
    _changed();
  }

  String _ensureAdjustmentCategoryId(FinanceRepository repo, String type) {
    final defaultName = type == 'INCOME' ? 'Lainnya' : 'Lain-lain';
    final identities =
        repo.state.putIfAbsent(
              'adjustment_category_ids',
              () => <String, dynamic>{},
            )
            as Map;
    String? categoryId = identities[type] as String?;
    bool valid(Map<String, dynamic>? row) =>
        row != null &&
        row['user_id'] == currentUserId &&
        row['type'] == type &&
        row['deleted_at'] == null;
    if (!valid(
      categoryId == null ? null : repo.row('categories', categoryId),
    )) {
      final matches =
          repo
              .rows('categories')
              .where((row) => valid(row) && row['name'] == defaultName)
              .toList()
            ..sort(
              (a, b) => (a['id'] as String).compareTo(b['id'] as String),
            );
      categoryId = matches.isEmpty
          ? repo.mutate('categories', 'CREATE', {
              'name': defaultName,
              'type': type,
            })
          : matches.first['id'] as String;
      identities[type] = categoryId;
    }
    if (repo.outbox.any(
      (item) =>
          item['entity_type'] == 'categories' &&
          item['entity_id'] == categoryId &&
          item['status'] != 'pending',
    )) {
      throw const ApiFailure(
        'Selesaikan konflik kategori bawaan terlebih dahulu.',
      );
    }
    return categoryId!;
  }

  void addAccount({
    required String name,
    required AccountType type,
    required int initialBalance,
    required String accountNumber,
    required String institution,
    bool isShared = false,
    String? householdId,
    String? parentAccountId,
    String? accountTypeId,
    bool isCreditCard = false,
    String? creditLimit,
    String? assetClass,
  }) {
    if (isShared || householdId != null) {
      throw const ApiFailure(
        'Bagikan akun ke grup dapat dilakukan setelah akun tersinkronisasi.',
      );
    }
    if (isCreditCard && initialBalance != 0) {
      throw const ApiFailure(
        'Saldo awal kartu kredit dimulai dari Rp 0; catat tagihan sebagai transaksi.',
      );
    }
    if (accountTypeId == null) {
      throw const ApiFailure('Pilih jenis akun dari server.');
    }
    final cleanDescription = accountNumber.trim().isEmpty
        ? null
        : accountNumber.trim();
    _repo.atomic(() {
      final newAccountId = _repo.mutate(
        'accounts',
        'CREATE',
        {
          'name': name.trim(),
          if (isCreditCard) 'is_credit_card': true,
          if (isCreditCard) 'credit_limit': creditLimit,
          if (!isCreditCard && assetClass != null && assetClass != 'CASH')
            'asset_class': assetClass,
          'account_type_id': accountTypeId,
          'parent_account_id': parentAccountId,
          'currency': 'IDR',
          'icon': null,
          'description': cleanDescription,
          'is_visible': true,
          'is_include_total': true,
          'sequence_order': '${accounts.length}',
        },
        local: {'balance': '0.00'},
      );
      if (parentAccountId != null) {
        final parent = getAccountById(parentAccountId);
        if (parent != null && parent.isIncludeTotal) {
          _repo.mutate('accounts', 'UPDATE', {
            'is_include_total': false,
          }, id: parentAccountId);
        }
      }
      if (initialBalance != 0) {
        final txType = initialBalance > 0 ? 'INCOME' : 'EXPENSE';
        final categoryId = _ensureAdjustmentCategoryId(_repo, txType);
        _repo.mutate(
          'transactions',
          'CREATE',
          {
            'account_id': newAccountId,
            'category_id': categoryId,
            'type': txType,
            'amount': '${initialBalance.abs()}.00',
            'transacted_at': DateTime.fromMillisecondsSinceEpoch(
              DateTime.now().millisecondsSinceEpoch,
              isUtc: true,
            ).toIso8601String(),
            'description': 'Saldo awal',
          },
          local: {'created_by': currentUserId},
          balanceDelta: {newAccountId: initialBalance},
        );
      }
    });
    _changed();
  }

  Future<void> updateCreditCardLimit(String accountId, String? limit) async {
    if (!_repo.isCreditCard(accountId)) {
      throw const ApiFailure('Akun bukan kartu kredit eksplisit.');
    }
    _repo.mutate('accounts', 'UPDATE', {'credit_limit': limit}, id: accountId);
    _changed();
  }

  Future<void> updateAccountSharing({
    required String accountId,
    required bool isShared,
    String? householdId,
  }) async {
    final current = getAccountById(accountId);
    if (current?.isShared == isShared &&
        (!isShared || current?.householdId == householdId)) {
      return;
    }
    if (isShared && current?.isCreditCard == true) {
      throw const ApiFailure('Kartu kredit tidak dapat dibagikan ke grup.');
    }
    if (householdId == null) {
      throw const ApiFailure('Pilih grup terlebih dahulu.');
    }
    await _repo.writeOnline(
      isShared ? 'POST' : 'DELETE',
      '/groups/$householdId/accounts',
      {'account_id': accountId},
    );
    await refresh();
  }

  List<Category> get categories => _rows('categories')
      .map((r) {
        final isIncome = r['type'] == 'INCOME';
        final name = '${r['name'] ?? ''}';
        return Category(
          id: r['id'],
          name: name,
          type: isIncome ? CategoryType.income : CategoryType.expense,
          icon: Category.iconFromKey(
            r['icon'] as String?,
            fallbackName: name,
            isIncome: isIncome,
          ),
          color: Category.colorFromHex(
            r['color'] as String?,
            fallback: isIncome
                ? const Color(0xFF137548)
                : const Color(0xFF0D9488),
          ),
          userId: r['user_id'],
        );
      })
      .toList();
  List<Category> get expenseCategories =>
      categories.where((c) => c.type == CategoryType.expense).toList();
  List<Category> get incomeCategories =>
      categories.where((c) => c.type == CategoryType.income).toList();
  Category? getCategoryByName(String name) => categories
      .where((c) => c.name.toLowerCase() == name.toLowerCase())
      .firstOrNull;
  List<String> getCategoriesForAccount(String id, {required bool isIncome}) {
    final account = getAccountById(id);
    if (account == null) return [];
    final owner = account.ownerUserId;
    return categories
        .where(
          (c) =>
              c.userId == owner &&
              c.type == (isIncome ? CategoryType.income : CategoryType.expense),
        )
        .map((c) => c.name)
        .toList();
  }

  void addCategory({
    required String name,
    required CategoryType type,
    required IconData icon,
    required Color color,
  }) {
    final iconKey = Category.iconKey(icon);
    _repo.mutate('categories', 'CREATE', {
      'name': name.trim(),
      'type': type == CategoryType.income ? 'INCOME' : 'EXPENSE',
      'icon': ?iconKey,
      'color': Category.colorToHex(color),
    });
    _changed();
  }

  void updateCategory({
    required String id,
    String? name,
    IconData? icon,
    Color? color,
  }) {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name.trim();
    if (icon != null) {
      final iconKey = Category.iconKey(icon);
      if (iconKey != null) payload['icon'] = iconKey;
    }
    if (color != null) payload['color'] = Category.colorToHex(color);
    if (payload.isEmpty) {
      throw const ApiFailure('Minimal satu kolom perubahan wajib diisi.');
    }
    _repo.mutate('categories', 'UPDATE', payload, id: id);
    _changed();
  }

  bool deleteCategory(String id) {
    _repo.mutate('categories', 'DELETE', null, id: id);
    _changed();
    return true;
  }

  List<TransactionItem> get transactions =>
      _transactionItems(_rows('transactions'));

  int get localDataRevision => repository?.store.revision ?? 0;
  String get localDataScope => repository?.userId ?? '';

  List<TransactionItem> _transactionItems(List<Map<String, dynamic>> records) {
    final categoryNames = <String, String>{
      for (final c in _rows('categories'))
        if (c['id'] is String) c['id'] as String: (c['name'] as String?) ?? '',
    };
    final pendingByEntityId = <String, Map>{};
    final pendingTransfers = <String, Map>{};
    for (final entry in _repo.outbox) {
      if (entry is! Map) continue;
      final entityId = entry['entity_id']?.toString();
      if (entityId == null) continue;
      pendingByEntityId.putIfAbsent(entityId, () => entry);
      if (entry['entity_type'] == 'transfers') {
        pendingTransfers.putIfAbsent(entityId, () => entry);
      }
    }
    List<Map<String, dynamic>>? allTxRows;
    return records.map((r) {
      final transferId = r['transfer_id'] as String?;
      final pending =
          pendingByEntityId['${r['id']}'] ??
          (transferId != null ? pendingTransfers[transferId] : null);
      final amount = rupiah(r['amount']);
      String? toAccountId;
      if (r['type'] == 'TRANSFER' || transferId != null) {
        if (transferId != null) {
          final tRow = _repo.row('transfers', transferId);
          final pendingTransfer = pendingTransfers[transferId];
          final payload = pendingTransfer?['payload'] as Map?;
          final fromAcc =
              tRow?['from_account_id'] ?? payload?['from_account_id'];
          final toAcc = tRow?['to_account_id'] ?? payload?['to_account_id'];
          if (fromAcc != null && toAcc != null) {
            toAccountId = r['account_id'] == fromAcc ? toAcc : fromAcc;
          } else {
            var pair = records
                .where(
                  (other) =>
                      other['id'] != r['id'] &&
                      other['transfer_id'] == transferId,
                )
                .firstOrNull;
            if (pair == null) {
              allTxRows ??= _repo.rows('transactions');
              pair = allTxRows!
                  .where(
                    (other) =>
                        other['id'] != r['id'] &&
                        other['transfer_id'] == transferId,
                  )
                  .firstOrNull;
            }
            if (pair != null) {
              toAccountId = pair['account_id'] as String?;
            }
          }
        }
      }
      final catId = r['category_id'] as String?;
      return TransactionItem(
        id: r['id'],
        type: switch (r['type']) {
          'INCOME' => TransactionType.income,
          'TRANSFER' => TransactionType.transfer,
          'INVESTMENT_BUY' => TransactionType.investmentBuy,
          'INVESTMENT_SELL' => TransactionType.investmentSell,
          _ => TransactionType.expense,
        },
        amount: amount.abs(),
        ledgerAmount: amount,
        accountId: r['account_id'],
        toAccountId: toAccountId,
        categoryId: catId,
        categoryName:
            (catId != null ? categoryNames[catId] : null) ??
            (r['type'] == 'TRANSFER' ? 'Transfer Antar Akun' : ''),
        note: r['description'],
        date: DateTime.parse(r['transacted_at']),
        householdId: '',
        transferId: transferId,
        version: int.tryParse('${r['version']}') ?? 1,
        createdByUserId: r['created_by'] ?? '',
        createdByName: r['created_by'] == currentUserId ? userName : '',
        syncStatus: pending == null
            ? SyncStatus.synced
            : pending['status'] == 'pending'
            ? SyncStatus.pending
            : SyncStatus.failed,
      );
    }).toList()..sort((a, b) {
      final dateOrder = b.date.compareTo(a.date);
      return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
    });
  }

  /// A parent account does not include its pockets' independent ledgers.
  List<TransactionItem> transactionsForAccount(String id) =>
      transactionPage(TransactionQuery(accountId: id)).items;

  ({List<TransactionItem> items, TransactionCursor? next}) transactionPage(
    TransactionQuery query,
  ) {
    if (repository == null) return (items: <TransactionItem>[], next: null);
    final page = _repo.transactionPage(query);
    return (items: _transactionItems(page.rows), next: page.next);
  }

  List<TransactionItem> transactionsInPeriod(DateTime start, DateTime end) {
    final result = <TransactionItem>[];
    TransactionCursor? cursor;
    do {
      final page = transactionPage(
        TransactionQuery(start: start, end: end, after: cursor),
      );
      result.addAll(page.items);
      cursor = page.next;
    } while (cursor != null);
    return result;
  }

  ({int income, int expense}) periodSummary(
    DateTime start,
    DateTime end, {
    String? accountId,
  }) {
    if (repository == null) return (income: 0, expense: 0);
    if (repository!.store.isIndexed) {
      final summary = _repo.store.transactionSummary(
        start,
        end,
        accountId: accountId,
      );
      return (
        income: rupiah(summary.income),
        expense: rupiah(summary.expense),
      );
    }
    var income = 0;
    var expense = 0;
    for (final tx in transactionsInPeriod(start, end)) {
      if (accountId != null && tx.accountId != accountId) continue;
      if (tx.type == TransactionType.income) {
        income += tx.amount;
      } else if (tx.type == TransactionType.expense) {
        expense += tx.amount;
      }
    }
    return (income: income, expense: expense);
  }

  String _ensureAdminFeeCategoryId(String ownerUserId) {
    final repo = _repo;
    bool valid(Map<String, dynamic> row) =>
        row['deleted_at'] == null &&
        row['user_id'] == ownerUserId &&
        row['type'] == 'EXPENSE';
    final matches =
        repo
            .rows('categories')
            .where(
              (row) =>
                  valid(row) &&
                  '${row['name'] ?? ''}'.trim().toLowerCase() == 'admin',
            )
            .toList()
          ..sort((a, b) {
            final aExact = '${a['name'] ?? ''}'.trim() == 'Admin' ? 0 : 1;
            final bExact = '${b['name'] ?? ''}'.trim() == 'Admin' ? 0 : 1;
            if (aExact != bExact) return aExact.compareTo(bExact);
            return (a['id'] as String).compareTo(b['id'] as String);
          });
    if (matches.isNotEmpty) {
      return matches.first['id'] as String;
    }
    return repo.mutate('categories', 'CREATE', {
      'name': 'Admin',
      'type': 'EXPENSE',
      'icon': 'receipt_long',
      'color': '#64748B',
    });
  }

  void addTransaction({
    required TransactionType type,
    required int amount,
    required String accountId,
    String? toAccountId,
    required String categoryName,
    String? note,
    required DateTime date,
    int fee = 0,
    bool isDebt = false,
    bool isReceivable = false,
  }) {
    if (type == TransactionType.transfer && !isDebt && !isReceivable) {
      if (fee < 0) {
        throw const ApiFailure('Biaya admin tidak boleh negatif.');
      }
      _repo.atomic(() {
        _repo.createTransfer(
          fromAccountId: accountId,
          toAccountId: toAccountId ?? '',
          amount: amount,
          date: date,
          description: note,
        );
        if (fee > 0) {
          final fromAccount = _repo.row('accounts', accountId);
          final ownerId = '${fromAccount?['user_id'] ?? currentUserId}';
          final feeCategoryId = _ensureAdminFeeCategoryId(ownerId);
          final trimmedNote = note?.trim() ?? '';
          final feeDescription =
              trimmedNote.isNotEmpty && trimmedNote != 'Transfer antar akun'
              ? 'Biaya admin: $trimmedNote'
              : 'Biaya admin transfer';
          _repo.mutate(
            'transactions',
            'CREATE',
            {
              'account_id': accountId,
              'category_id': feeCategoryId,
              'type': 'EXPENSE',
              'amount': '$fee.00',
              'transacted_at': DateTime.fromMillisecondsSinceEpoch(
                date.millisecondsSinceEpoch,
                isUtc: true,
              ).toIso8601String(),
              'description': feeDescription,
            },
            local: {'created_by': currentUserId},
            balanceDelta: {accountId: -fee},
          );
        }
      });
      _changed();
      return;
    }
    if (type != TransactionType.income && type != TransactionType.expense ||
        isDebt ||
        isReceivable) {
      throw const ApiFailure(
        'Transfer, utang, dan piutang belum mendukung antrean offline.',
      );
    }
    if (type == TransactionType.expense && fee < 0) {
      throw const ApiFailure('Biaya admin tidak boleh negatif.');
    }
    final account = _repo.row('accounts', accountId);
    final category = categories
        .where(
          (c) =>
              c.name == categoryName &&
              c.userId == account?['user_id'] &&
              c.type ==
                  (type == TransactionType.income
                      ? CategoryType.income
                      : CategoryType.expense),
        )
        .firstOrNull;
    if (account == null || category == null || amount <= 0) {
      throw const ApiFailure('Pilih akun, kategori, dan nominal yang valid.');
    }
    final transactedAt = DateTime.fromMillisecondsSinceEpoch(
      date.millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();
    final trimmedNote = note?.trim() ?? '';
    // One durable SQLite commit contains the mutation(s), outbox, and optimistic cash balance.
    _repo.atomic(() {
      _repo.mutate(
        'transactions',
        'CREATE',
        {
          'account_id': accountId,
          'category_id': category.id,
          'type': type == TransactionType.income ? 'INCOME' : 'EXPENSE',
          'amount': '$amount.00',
          'transacted_at': transactedAt,
          'description': trimmedNote.isEmpty ? null : note,
        },
        local: {'created_by': currentUserId},
        balanceDelta: {
          accountId: type == TransactionType.income ? amount : -amount,
        },
      );
      if (type == TransactionType.expense && fee > 0) {
        final ownerId = '${account['user_id'] ?? currentUserId}';
        final feeCategoryId = _ensureAdminFeeCategoryId(ownerId);
        final feeDescription = trimmedNote.isNotEmpty
            ? 'Biaya admin: $trimmedNote'
            : (categoryName.trim().isNotEmpty
                  ? 'Biaya admin: ${categoryName.trim()}'
                  : 'Biaya admin');
        _repo.mutate(
          'transactions',
          'CREATE',
          {
            'account_id': accountId,
            'category_id': feeCategoryId,
            'type': 'EXPENSE',
            'amount': '$fee.00',
            'transacted_at': transactedAt,
            'description': feeDescription,
          },
          local: {'created_by': currentUserId},
          balanceDelta: {accountId: -fee},
        );
      }
    });
    _changed();
  }

  void updateTransaction({
    required String id,
    required TransactionType type,
    required int amount,
    required String accountId,
    required String categoryName,
    String? note,
    required DateTime date,
  }) {
    if (type != TransactionType.income && type != TransactionType.expense) {
      throw const ApiFailure(
        'Hanya transaksi pemasukan dan pengeluaran yang dapat diubah.',
      );
    }
    final existingRow = _repo.row('transactions', id);
    if (existingRow == null || existingRow['deleted_at'] != null) {
      throw const ApiFailure('Transaksi tidak ditemukan.');
    }
    if (existingRow['transfer_id'] != null ||
        existingRow['type'] == 'TRANSFER') {
      throw const ApiFailure(
        'Transaksi transfer hanya dapat dikelola melalui modul transfer.',
      );
    }
    final targetAccount = _repo.row('accounts', accountId);
    final category = categories
        .where(
          (c) =>
              c.name == categoryName &&
              c.userId == targetAccount?['user_id'] &&
              c.type ==
                  (type == TransactionType.income
                      ? CategoryType.income
                      : CategoryType.expense),
        )
        .firstOrNull;
    if (targetAccount == null || category == null || amount <= 0) {
      throw const ApiFailure('Pilih akun, kategori, dan nominal yang valid.');
    }

    // Calculate reverse balance impact of old transaction and apply new transaction
    final oldAccountId = existingRow['account_id'] as String;
    final oldType = existingRow['type'] as String;
    final oldAmount = rupiah(existingRow['amount']).abs();
    final oldDelta = oldType == 'INCOME' ? oldAmount : -oldAmount;
    final newDelta = type == TransactionType.income ? amount : -amount;

    final Map<String, int> deltas = {};
    if (oldAccountId == accountId) {
      final netDelta = newDelta - oldDelta;
      if (netDelta != 0) {
        deltas[accountId] = netDelta;
      }
    } else {
      // Revert old account balance, apply to new account
      deltas[oldAccountId] = -oldDelta;
      deltas[accountId] = newDelta;
    }

    _repo.mutate(
      'transactions',
      'UPDATE',
      {
        'account_id': accountId,
        'category_id': category.id,
        'type': type == TransactionType.income ? 'INCOME' : 'EXPENSE',
        'amount': '$amount.00',
        'transacted_at': DateTime.fromMillisecondsSinceEpoch(
          date.millisecondsSinceEpoch,
          isUtc: true,
        ).toIso8601String(),
        'description': note?.trim().isEmpty == true ? null : note?.trim(),
      },
      id: id,
      local: {'updated_by': currentUserId},
      balanceDelta: deltas,
    );
    _changed();
  }

  bool deleteTransaction(String id) {
    final existingRow = _repo.row('transactions', id);
    if (existingRow == null || existingRow['deleted_at'] != null) {
      throw const ApiFailure('Transaksi tidak ditemukan.');
    }
    if (existingRow['transfer_id'] != null ||
        existingRow['type'] == 'TRANSFER') {
      final transferId = existingRow['transfer_id'] as String?;
      if (transferId != null) {
        return deleteTransfer(transferId);
      }
      throw const ApiFailure(
        'Transaksi transfer tidak dapat dihapus langsung.',
      );
    }
    final accountId = existingRow['account_id'] as String;
    final type = existingRow['type'] as String;
    final amount = rupiah(existingRow['amount']).abs();

    // Reverting: if it was INCOME, removing it decreases balance. If EXPENSE, increases balance.
    final reverseDelta = type == 'INCOME' ? -amount : amount;

    _repo.mutate(
      'transactions',
      'DELETE',
      null,
      id: id,
      balanceDelta: {accountId: reverseDelta},
    );
    _changed();
    return true;
  }

  bool deleteTransfer(String transferId) {
    _repo.deleteTransfer(transferId);
    _changed();
    return true;
  }

  void updateTransfer({
    required String transferId,
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    String? note,
  }) {
    _repo.updateTransfer(
      transferId: transferId,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      amount: amount,
      date: date,
      description: note,
    );
    _changed();
  }

  /// Returns false for an unchanged local balance; never sends a balance update.
  bool adjustAccountBalance(
    String accountId,
    int target, {
    int? expectedBalance,
    String description = 'Penyesuaian saldo',
  }) {
    if (description.trim().isEmpty || description.length > 5000) {
      throw const ApiFailure('Catatan penyesuaian tidak valid.');
    }
    final repo = _repo;
    final account = repo.row('accounts', accountId);
    if (account == null || account['deleted_at'] != null) {
      throw const ApiFailure('Akun tidak ditemukan.');
    }
    if (account['user_id'] != currentUserId || repo.userId != currentUserId) {
      throw const ApiFailure('Hanya pemilik akun dapat menyesuaikan saldo.');
    }
    final current = rupiah(account['balance']);
    if (expectedBalance != null && current != expectedBalance) {
      throw const ApiFailure(
        'Saldo berubah. Periksa saldo dan buka kembali Ubah Saldo.',
      );
    }
    final delta = adjustmentDifference(current, target);
    if (delta == 0) return false;
    if (loading || repo.isSyncing) {
      throw const ApiFailure(
        'Sinkronisasi sedang berjalan. Coba kembali setelah selesai.',
      );
    }
    // Ordinary pending deltas are already included in the local balance. Do not
    // post another adjustment while an account edit or failed ledger is unresolved.
    if (repo.outbox.any((item) {
      final payload = item['payload'] as Map?;
      final deltas = item['balance_delta'] as Map?;
      if (item['entity_type'] == 'accounts' && item['entity_id'] == accountId) {
        return true;
      }
      final touchesAccount =
          deltas?.containsKey(accountId) == true ||
          payload?['account_id'] == accountId ||
          payload?['to_account_id'] == accountId;
      return touchesAccount &&
          (item['status'] != 'pending' || deltas?[accountId] is! int);
    })) {
      throw const ApiFailure(
        'Sinkronkan atau selesaikan konflik akun/transaksi terlebih dahulu.',
      );
    }
    final type = delta > 0 ? 'INCOME' : 'EXPENSE';
    repo.atomic(() {
      final categoryId = _ensureAdjustmentCategoryId(repo, type);
      repo.mutate(
        'transactions',
        'CREATE',
        {
          'account_id': accountId,
          'category_id': categoryId,
          'type': type,
          'amount': '${delta.abs()}.00',
          // The API requires exactly millisecond precision, not microseconds.
          'transacted_at': DateTime.fromMillisecondsSinceEpoch(
            DateTime.now().millisecondsSinceEpoch,
            isUtc: true,
          ).toIso8601String(),
          'description': description,
        },
        local: {'created_by': currentUserId},
        balanceDelta: {accountId: delta},
      );
    });
    _changed();
    return true;
  }

  List<Household> get households {
    final accRows = _rows('accounts');
    return _rows('groups')
        .map(
          (r) {
            final groupId = (r['id'] as String?) ?? '';
            final sharedAccIds = _rows('group_accounts:$groupId')
                .map(
                  (g) =>
                      (g['account_id'] as String?) ?? (g['id'] as String?),
                )
                .whereType<String>()
                .toSet();

            final memberRows = _rows('members:$groupId');
            final memberUserIds = memberRows
                .map((m) => (m['user_id'] as String?) ?? (m['id'] as String?))
                .whereType<String>()
                .toSet();

            var sharedBal = 0;
            for (final acc in accRows) {
              final accId = acc['id'] as String?;
              final accHouseholdId = acc['household_id'] as String?;
              final accUserId = acc['user_id'] as String?;
              final isOtherMemberAcc = accUserId != null &&
                  accUserId.isNotEmpty &&
                  (currentUserId.isEmpty || accUserId != currentUserId) &&
                  memberUserIds.contains(accUserId);

              if (accId != null &&
                  (sharedAccIds.contains(accId) ||
                      accHouseholdId == groupId ||
                      isOtherMemberAcc) &&
                  _boolVal(acc['is_include_total'], defaultValue: true)) {
                sharedBal += rupiah(acc['balance']);
              }
            }

            return Household(
              id: groupId,
              name: (r['name'] as String?) ?? '',
              type: GroupType.other,
              inviteCode: (r['code'] as String?) ?? '',
              sharedBalance: sharedBal,
              members: _rows('members:$groupId').map((m) {
                final name = (m['name'] as String?) ?? '';
                final initials = name.isNotEmpty
                    ? name
                          .split(' ')
                          .where((s) => s.isNotEmpty)
                          .take(2)
                          .map((s) => s[0])
                          .join()
                          .toUpperCase()
                    : '?';
                return HouseholdMember(
                  id: (m['user_id'] as String?) ?? (m['id'] as String?) ?? '',
                  name: name,
                  roleName: m['role'] == 'OWNER' ? 'Owner' : 'Anggota',
                  role: m['role'] == 'OWNER'
                      ? MemberRole.admin
                      : MemberRole.member,
                  avatarInitials: initials.isEmpty ? '?' : initials,
                  email: (m['email'] as String?) ?? '',
                );
              }).toList(),
            );
          },
        )
        .toList();
  }
  String get activeHouseholdId => activeHousehold.id;
  Household get activeHousehold =>
      households.where((h) => h.id == _activeHouseholdId).firstOrNull ??
      households.firstOrNull ??
      const Household(
        id: '',
        name: 'Belum ada grup',
        type: GroupType.other,
        inviteCode: '',
        members: [],
        sharedBalance: 0,
      );
  Household get household => activeHousehold;
  void switchHousehold(String id) {
    _resetGroupLists();
    _activeHouseholdId = id;
    unawaited(loadGroupList(id));
    unawaited(loadGroupList(id, mappings: true));
    unawaited(loadHouseholdCategoryReport());
    _notify();
  }

  Future<void> createHousehold({
    required String name,
    required GroupType type,
    String? description,
  }) async {
    final result = await _repo.writeOnline('POST', '/groups', {
      'name': name.trim(),
    });
    _repo.atomic(() {
      final groups = Map<String, dynamic>.from(
        (_repo.entities['groups'] as Map?) ?? const {},
      );
      groups[result['id'] as String] = result;
      _repo.entities['groups'] = groups;
    });
    _activeHouseholdId = result['id'];
    await refresh();
  }

  Future<void> joinHousehold({String? groupId, required String code}) async {
    final invitation = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{12}$').hasMatch(invitation)) {
      throw const ApiFailure(
        'Kode undangan harus 12 karakter alfanumerik (contoh: ABCD1234EFGH).',
      );
    }
    final id = groupId?.trim();
    if (id != null && id.isNotEmpty) {
      if (!RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(id)) {
        throw const ApiFailure('Format ID grup tidak valid.');
      }
    }
    final path = (id != null && id.isNotEmpty)
        ? '/groups/$id/join'
        : '/groups/join';
    final repo = _repo;
    final generation = _generation;
    final result = await repo.writeOnline('POST', path, {'code': invitation});
    if (_disposed ||
        generation != _generation ||
        !identical(repository, repo)) {
      return;
    }
    repo.atomic(() {
      final groups = Map<String, dynamic>.from(
        (repo.entities['groups'] as Map?) ?? const {},
      );
      groups[result['id'] as String] = result;
      repo.entities['groups'] = groups;
    });
    _activeHouseholdId = result['id'];
    _notify();
    await refresh();
  }

  bool get canManageGroupCategories =>
      repository?.row('groups', activeHouseholdId)?['role'] == 'OWNER';

  Future<void> createGroupCategory({
    required String name,
    required String type,
  }) => _saveGroupCategory(name: name, type: type);

  Future<void> updateGroupCategory({
    required String categoryId,
    required String groupId,
    required String name,
    required String type,
  }) => _saveGroupCategory(
    name: name,
    type: type,
    categoryId: categoryId,
    expectedGroupId: groupId,
  );

  Future<void> _saveGroupCategory({
    required String name,
    required String type,
    String? categoryId,
    String? expectedGroupId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed.runes.length > 120 ||
        !['INCOME', 'EXPENSE'].contains(type)) {
      throw const ApiFailure(
        'Masukkan nama kategori 1–120 karakter dan tipe yang valid.',
      );
    }
    if (!canManageGroupCategories) {
      throw const ApiFailure(
        'Hanya pemilik grup yang dapat menambah kategori.',
      );
    }
    final repo = _repo;
    final groupId = activeHouseholdId;
    if (expectedGroupId != null && expectedGroupId != groupId) {
      throw const ApiFailure(
        'Grup aktif berubah. Buka kembali formulir kategori.',
      );
    }
    if (categoryId != null &&
        repo.row('group_categories:$groupId', categoryId) == null) {
      throw const ApiFailure(
        'Kategori grup tidak ditemukan. Muat ulang daftar kategori.',
      );
    }
    final generation = _generation;
    final result = await repo.writeOnline(
      categoryId == null ? 'POST' : 'PATCH',
      '/groups/$groupId/categories',
      {'group_category_id': ?categoryId, 'name': trimmed, 'type': type},
    );
    if (_disposed ||
        generation != _generation ||
        !identical(repository, repo)) {
      return;
    }
    if (result is! Map ||
        result['id'] is! String ||
        (categoryId != null && result['id'] != categoryId) ||
        result['group_id'] != groupId ||
        result['name'] is! String ||
        !['INCOME', 'EXPENSE'].contains(result['type'])) {
      throw const ApiFailure(
        'Respons kategori grup tidak valid. Muat ulang sebelum mencoba lagi.',
      );
    }
    repo.atomic(() {
      final table = Map<String, dynamic>.from(
        (repo.entities['group_categories:$groupId'] as Map?) ?? const {},
      );
      table[result['id'] as String] = Map<String, dynamic>.from(result);
      repo.entities['group_categories:$groupId'] = table;
      repo.entities.remove('household_category_reports:$groupId');
    });
    _notify();
    if (groupId == activeHouseholdId) await loadHouseholdCategoryReport();
  }

  Future<void> deleteGroupCategory({
    required String groupId,
    required String categoryId,
  }) async {
    final repo = _repo;
    if (groupId != activeHouseholdId ||
        !canManageGroupCategories ||
        repo.row('group_categories:$groupId', categoryId) == null) {
      throw const ApiFailure(
        'Hanya pemilik dapat menghapus kategori pada grup aktif.',
      );
    }
    final generation = _generation;
    await repo.writeOnline('DELETE', '/groups/$groupId/categories', {
      'group_category_id': categoryId,
    });
    if (_disposed ||
        generation != _generation ||
        !identical(repository, repo)) {
      return;
    }
    repo.atomic(() {
      final table = Map<String, dynamic>.from(
        (repo.entities['group_categories:$groupId'] as Map?) ?? const {},
      );
      table.remove(categoryId);
      repo.entities['group_categories:$groupId'] = table;
      repo.entities.remove('household_category_reports:$groupId');
      repo.entities.remove(_groupListKey(groupId, true));
    });
    final key = _groupListKey(groupId, true);
    _groupListTokens[key] = (_groupListTokens[key] ?? 0) + 1;
    _groupListFresh.remove(key);
    _notify();
    if (groupId == activeHouseholdId) {
      await loadGroupList(groupId, mappings: true);
      await loadHouseholdCategoryReport();
    }
  }

  Future<void> mapGroupCategory({
    required String groupId,
    required String groupCategoryId,
    required String personalCategoryId,
    bool remove = false,
  }) async {
    final repo = _repo;
    final group = repo.row('groups', groupId);
    final category = repo.row('group_categories:$groupId', groupCategoryId);
    final personal = repo.row('categories', personalCategoryId);
    if (groupId != activeHouseholdId ||
        group == null ||
        !['OWNER', 'MEMBER'].contains(group['role']) ||
        category == null ||
        personal == null ||
        personal['user_id'] != repo.userId ||
        personal['deleted_at'] != null ||
        personal['type'] != category['type']) {
      throw const ApiFailure(
        'Pilih kategori milik Anda dengan tipe yang sama pada grup aktif.',
      );
    }
    if (repo.outbox.any(
      (item) =>
          item['entity_type'] == 'categories' &&
          item['entity_id'] == personalCategoryId,
    )) {
      throw const ApiFailure(
        'Sinkronkan kategori pribadi sebelum melakukan pemetaan.',
      );
    }
    final generation = _generation;
    await repo.writeOnline(
      remove ? 'DELETE' : 'POST',
      '/groups/$groupId/categories/$groupCategoryId/mapping',
      {'user_category_id': personalCategoryId},
    );
    if (_disposed ||
        generation != _generation ||
        !identical(repository, repo)) {
      return;
    }
    await _reloadGroupListAfterMutation(repo, groupId, mappings: true);
  }

  Future<void> shareGroupAccount({
    required String groupId,
    required String accountId,
    bool remove = false,
  }) async {
    final repo = _repo;
    final group = repo.row('groups', groupId);
    final account = repo.row('accounts', accountId);
    if (!remove && account?['is_credit_card'] == true) {
      throw const ApiFailure('Kartu kredit tidak dapat dibagikan ke grup.');
    }
    if (groupId != activeHouseholdId ||
        group == null ||
        !['OWNER', 'MEMBER'].contains(group['role']) ||
        account == null ||
        account['user_id'] != repo.userId ||
        account['deleted_at'] != null) {
      throw const ApiFailure('Pilih akun milik Anda pada grup aktif.');
    }
    if (repo.outbox.any(
      (item) =>
          (item['entity_type'] == 'accounts' &&
              item['entity_id'] == accountId) ||
          (item['entity_type'] == 'account_types' &&
              item['entity_id'] == account['account_type_id']),
    )) {
      throw const ApiFailure(
        'Sinkronkan akun dan tipe akunnya sebelum mengubah pembagian.',
      );
    }
    final generation = _generation;
    await repo.writeOnline(
      remove ? 'DELETE' : 'POST',
      '/groups/$groupId/accounts',
      {'account_id': accountId},
    );
    if (_disposed ||
        generation != _generation ||
        !identical(repository, repo)) {
      return;
    }
    await _reloadGroupListAfterMutation(repo, groupId);
  }

  Future<void> _reloadGroupListAfterMutation(
    FinanceRepository repo,
    String groupId, {
    bool mappings = false,
  }) async {
    final key = _groupListKey(groupId, mappings);
    _groupListTokens[key] = (_groupListTokens[key] ?? 0) + 1;
    _groupListFresh.remove(key);
    repo.atomic(() {
      repo.entities.remove(key);
      repo.entities.remove('household_category_reports:$groupId');
    });
    _notify();
    if (!await loadGroupList(groupId, mappings: mappings)) {
      throw const ApiFailure(
        'Permintaan perubahan diterima server, tetapi status terbaru belum dapat diverifikasi. Muat ulang daftar sebelum mencoba lagi.',
      );
    }
    if (groupId == activeHouseholdId) await loadHouseholdCategoryReport();
  }

  bool joinHouseholdWithCode(String code) => throw const ApiFailure(
    'Backend memerlukan ID grup dan kode undangan 12 karakter.',
  );
  void updateHouseholdName(String name) =>
      throw const ApiFailure('API perubahan grup belum tersedia.');
  void updateActiveHousehold({
    String? name,
    GroupType? type,
    String? description,
  }) => throw const ApiFailure('API perubahan grup belum tersedia.');
  void addMemberToHousehold({
    required String householdId,
    required String name,
    required String email,
    required MemberRole role,
    required String roleName,
  }) => throw const ApiFailure(
    'Gunakan undangan grup; API tambah anggota langsung belum tersedia.',
  );
  void deleteOrLeaveHousehold(String id) =>
      throw const ApiFailure('API keluar/hapus grup belum tersedia.');
  // No account-scoped group snapshot is integrated yet. Never render zeros as facts.
  bool get householdFinancialDataAvailable => false;
  List<TransactionItem> get activeHouseholdTransactions => [];
  int get activeHouseholdTotalExpense => 0;
  Map<String, int> get activeHouseholdExpenseByMember => {};
  List<MemberExpenseContribution> get activeHouseholdContributions => [];
  List<GroupCategory> get groupCategories =>
      _rows('group_categories:${activeHousehold.id}')
          .map(
            (r) => GroupCategory(
              id: (r['id'] as String?) ?? '',
              groupId: (r['group_id'] as String?) ?? activeHousehold.id,
              name: (r['name'] as String?) ?? '',
              type: (r['type'] as String?) ?? '',
              mappedUserCategories: [],
              totalAggregatedAmount: 0,
            ),
          )
          .toList();

  (Object, int)? _budgetCacheVersion;
  final Map<String, List<BudgetItem>> _periodBudgetCache = {};
  final Map<int, List<BudgetItem>> _annualBudgetCache = {};
  final Map<String, Future<void>> _inFlightBudgetProgress = {};
  final Map<String, (DateTime, int)> _budgetProgressFetchedAt = {};
  static const _budgetProgressTtl = Duration(seconds: 30);

  void _ensureBudgetCacheValid() {
    final version = (netWorthSessionKey, localDataRevision);
    if (_budgetCacheVersion != version) {
      _budgetCacheVersion = version;
      _periodBudgetCache.clear();
      _annualBudgetCache.clear();
    }
  }

  List<BudgetItem> get budgets {
    final now = DateTime.now().toUtc();
    final defaultMonthlyPeriod =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    return budgetsForPeriod(period: defaultMonthlyPeriod);
  }

  List<BudgetItem> budgetsForPeriod({
    required String period,
    String? periodType,
  }) {
    _ensureBudgetCacheValid();
    final memoKey = '$period:${periodType ?? '*'}';
    final cachedList = _periodBudgetCache[memoKey];
    if (cachedList != null) return cachedList;

    final budgetRows = _rows('budgets').where((r) {
      if (r['deleted_at'] != null) return false;
      if (periodType != null && r['period_type'] != periodType) {
        return false;
      }
      return true;
    }).toList();
    if (budgetRows.isEmpty) {
      _periodBudgetCache[memoKey] = const [];
      return const [];
    }

    // Precompute category names once instead of per-budget.
    final categoryNames = <String, String>{
      for (final c in _rows('categories'))
        if (c['id'] is String) c['id'] as String: (c['name'] as String?) ?? '',
    };

    // Lazy single-pass raw expense index — only populated if an uncached budget
    // needs a local estimate (avoids rebuilding full TransactionItem list).
    Map<String, List<({DateTime date, int amount})>>? expenseByCategory;
    Map<String, List<({DateTime date, int amount})>> loadExpenses() {
      if (expenseByCategory != null) return expenseByCategory!;
      final map = <String, List<({DateTime date, int amount})>>{};
      for (final tx in _rows('transactions')) {
        if (tx['deleted_at'] != null || tx['type'] != 'EXPENSE') continue;
        final catId = tx['category_id'] as String?;
        final rawDate = tx['transacted_at'] as String?;
        if (catId == null || rawDate == null) continue;
        final date = DateTime.tryParse(rawDate);
        if (date == null) continue;
        map
            .putIfAbsent(catId, () => [])
            .add((date: date, amount: rupiah(tx['amount']).abs()));
      }
      expenseByCategory = map;
      return map;
    }

    final result = budgetRows
        .map((r) {
          final cacheKey = 'progress:${r['id']}:$period';
          final fallbackKey = 'progress:${r['id']}';
          final periodProgress = repository?.state[cacheKey] as Map?;
          final fallbackProgress = repository?.state[fallbackKey] as Map?;
          final cachedProgress = periodProgress ?? fallbackProgress;

          final parsedAnchor = DateTime.parse("${r['anchor_date']}T00:00:00Z");
          final anchorDate = parsedAnchor.isUtc
              ? parsedAnchor
              : DateTime.utc(
                  parsedAnchor.year,
                  parsedAnchor.month,
                  parsedAnchor.day,
                );
          final pType = r['period_type'] as String;
          BudgetPeriodRange? range;
          try {
            range = budgetPeriodRange(anchorDate, pType, period);
          } catch (_) {
            // period might be for a different periodType
          }

          final catId = r['category_id'] as String;
          final categoryName = categoryNames[catId] ?? '';

          if (cachedProgress != null &&
              (periodProgress != null ||
                  cachedProgress == fallbackProgress ||
                  cachedProgress['period'] == null ||
                  cachedProgress['period'] == period)) {
            return BudgetItem(
              id: r['id'],
              categoryId: catId,
              categoryName: categoryName,
              icon: r['icon'] ?? 'category',
              allocatedAmount: parseBudgetInteger(
                cachedProgress['allowance'] ?? r['current_amount'],
              ),
              spentAmount: parseBudgetInteger(cachedProgress['total_amount']),
              periodType: pType,
              anchorDate: anchorDate,
              period: period,
              periodRange: range,
              rawAllowance: cachedProgress['allowance']?.toString(),
              rawSpent: cachedProgress['total_amount']?.toString(),
              periodDays:
                  cachedProgress['period_days'] as int? ??
                  (range?.daysInPeriod ?? 0),
              isLocalEstimate: false,
            );
          }

          // Offline or un-cached: calculate local estimate from raw expenses in O(1) category lookup.
          int localSpent = 0;
          if (range != null) {
            final entries = loadExpenses()[catId];
            if (entries != null) {
              for (final entry in entries) {
                if (range.contains(entry.date)) {
                  localSpent += entry.amount;
                }
              }
            }
          }

          final isFutureBudget =
              range != null &&
              (anchorDate.isAfter(range.end) ||
                  anchorDate.isAtSameMomentAs(range.end));
          final currentAmountInt = isFutureBudget
              ? 0
              : parseBudgetInteger(r['current_amount']);
          return BudgetItem(
            id: r['id'],
            categoryId: catId,
            categoryName: categoryName,
            icon: r['icon'] ?? 'category',
            allocatedAmount: currentAmountInt,
            spentAmount: localSpent,
            periodType: pType,
            anchorDate: anchorDate,
            period: period,
            periodRange: range,
            rawAllowance: '$currentAmountInt.00',
            rawSpent: '$localSpent.00',
            periodDays: range?.daysInPeriod ?? 0,
            isLocalEstimate: true,
          );
        })
        .where((item) => item.allocatedAmount > 0)
        .toList(growable: false);
    _periodBudgetCache[memoKey] = result;
    return result;
  }

  /// Annual budgets for [year], falling back to 12x monthly budgets with a
  /// single-pass raw expense sum (avoids O(B * T * C) rebuild lag).
  List<BudgetItem> annualBudgetsForYear(int year) {
    _ensureBudgetCacheValid();
    final cachedAnnual = _annualBudgetCache[year];
    if (cachedAnnual != null) return cachedAnnual;

    final annualPeriodKey = '$year';
    final explicitAnnual = budgetsForPeriod(
      period: annualPeriodKey,
      periodType: 'ANNUAL',
    );
    if (explicitAnnual.isNotEmpty) {
      _annualBudgetCache[year] = explicitAnnual;
      return explicitAnnual;
    }

    final monthly = budgets;
    if (monthly.isEmpty) {
      _annualBudgetCache[year] = const [];
      return const [];
    }

    final yearSpentByCategory = <String, int>{};
    for (final tx in _rows('transactions')) {
      if (tx['deleted_at'] != null || tx['type'] != 'EXPENSE') continue;
      final catId = tx['category_id'] as String?;
      final rawDate = tx['transacted_at'] as String?;
      if (catId == null || rawDate == null) continue;
      final parsed = DateTime.tryParse(rawDate);
      if (parsed == null || parsed.toUtc().year != year) continue;
      yearSpentByCategory[catId] =
          (yearSpentByCategory[catId] ?? 0) + rupiah(tx['amount']).abs();
    }

    final result = monthly.map((b) {
      final actualYearSpent = yearSpentByCategory[b.categoryId] ?? 0;
      final annualAllocated = b.allocatedAmount * 12;
      return b.copyWith(
        period: annualPeriodKey,
        allocatedAmount: annualAllocated,
        spentAmount: actualYearSpent,
        periodType: 'ANNUAL',
        rawAllowance: '$annualAllocated.00',
        rawSpent: '$actualYearSpent.00',
        periodDays: 365,
      );
    }).toList(growable: false);
    _annualBudgetCache[year] = result;
    return result;
  }

  Future<void> loadBudgetProgressForPeriod(
    String period, {
    String? periodType,
    bool force = false,
  }) {
    final repo = repository;
    if (repo == null || _offline || repo.offline) return Future.value();
    final fetchKey = '${repo.userId}:$period:${periodType ?? '*'}';
    final revisionAtStart = localDataRevision;
    if (!force) {
      final active = _inFlightBudgetProgress[fetchKey];
      if (active != null) return active;
      final last = _budgetProgressFetchedAt[fetchKey];
      if (last != null &&
          last.$2 == revisionAtStart &&
          DateTime.now().difference(last.$1) < _budgetProgressTtl) {
        return Future.value();
      }
    }

    final targets = repo
        .rows('budgets')
        .where(
          (b) =>
              b['deleted_at'] == null &&
              (periodType == null || b['period_type'] == periodType),
        )
        .toList();
    if (targets.isEmpty) {
      _budgetProgressFetchedAt[fetchKey] = (DateTime.now(), revisionAtStart);
      return Future.value();
    }

    final task = () async {
      final updates = <String, dynamic>{};
      await Future.wait(
        targets.map((budget) async {
          try {
            final value = await repo.client.request(
              'GET',
              '/budgets/${budget['id']}/progress',
              query: {'period': period},
            );
            updates['progress:${budget['id']}:$period'] = value;
          } catch (_) {
            // Fall back gracefully to local transactions.
          }
        }),
      );

      if (_disposed || !identical(repository, repo)) return;
      final changed = <String, dynamic>{};
      updates.forEach((key, value) {
        if (jsonEncode(repo.state[key]) != jsonEncode(value)) {
          changed[key] = value;
        }
      });
      if (changed.isEmpty) {
        _budgetProgressFetchedAt[fetchKey] = (DateTime.now(), localDataRevision);
        return;
      }
      repo.atomic(() {
        changed.forEach((key, value) {
          repo.state[key] = value;
        });
      });
      _budgetProgressFetchedAt[fetchKey] = (DateTime.now(), localDataRevision);
      notifyListeners();
    }();
    _inFlightBudgetProgress[fetchKey] = task;
    return task.whenComplete(() {
      if (identical(_inFlightBudgetProgress[fetchKey], task)) {
        _inFlightBudgetProgress.remove(fetchKey);
      }
    });
  }

  int get totalBudgetAllocated =>
      budgets.fold(0, (sum, b) => sum + b.allocatedAmount);
  int get totalBudgetSpent => budgets.fold(0, (sum, b) => sum + b.spentAmount);

  Future<BudgetSaveResult> setCategoryBudget({
    required String categoryName,
    required int allocatedAmount,
    String periodType = 'MONTHLY',
    String? anchorDate,
  }) async {
    final category = getCategoryByName(categoryName);
    if (category == null) throw const ApiFailure('Kategori tidak ditemukan.');
    if (allocatedAmount <= 0) {
      throw const ApiFailure('Nominal budget harus lebih dari Rp 0.');
    }

    final existing = budgets
        .where((b) => b.categoryId == category.id && b.periodType == periodType)
        .firstOrNull;
    final budgetId = existing?.id ?? const Uuid().v4();
    final now = DateTime.now().toUtc();
    final effectiveAnchor =
        anchorDate ??
        existing?.anchorDate.toIso8601String().substring(0, 10) ??
        now.toIso8601String().substring(0, 10);

    // 1. Durable local save first (must succeed)
    _repo.saveBudgetLocal(
      id: budgetId,
      categoryId: category.id,
      allocatedAmount: allocatedAmount,
      periodType: periodType,
      anchorDate: effectiveAnchor,
    );
    _notify();

    // 2. Distinguishable sync feedback: Attempt online sync if not offline
    bool isSyncedOnline = false;
    String? syncError;

    if (!_repo.offline) {
      try {
        await _repo.writeOnline(
          existing == null ? 'POST' : 'PATCH',
          existing == null ? '/budgets' : '/budgets/$budgetId',
          {
            'amount': '$allocatedAmount.00',
            if (existing == null) ...{
              'category_id': category.id,
              'anchor_date': effectiveAnchor,
              'period_type': periodType,
            },
          },
        );
        isSyncedOnline = true;
        _repo.markBudgetSynced(budgetId);
        try {
          await refresh();
        } catch (_) {}
      } catch (e) {
        // Pending sync is distinguishable from local save failure;
        // offline or remote errors do not invalidate durable local storage.
        syncError = e.toString();
      }
    }

    return BudgetSaveResult(
      isDurableLocal: true,
      isSyncedOnline: isSyncedOnline,
      syncError: syncError,
      categoryName: categoryName,
      allocatedAmount: allocatedAmount,
    );
  }

  Future<bool> deleteCategoryBudget(String budgetId) async {
    final existing = _repo.row('budgets', budgetId);
    if (existing == null || existing['deleted_at'] != null) {
      return false;
    }

    _repo.deleteBudgetLocal(budgetId);
    _notify();

    var isSyncedOnline = false;
    if (!_repo.offline) {
      try {
        await _repo.writeOnline('DELETE', '/budgets/$budgetId', const {});
        _repo.markBudgetSynced(budgetId);
        isSyncedOnline = true;
        try {
          await refresh();
        } catch (_) {}
      } on ApiFailure catch (e) {
        if (e.statusCode == 404) {
          _repo.markBudgetSynced(budgetId);
          isSyncedOnline = true;
        }
      } catch (_) {
        // Keep pending_delete locally for future sync.
      }
    }
    return isSyncedOnline;
  }

  // No fabricated holdings. Portfolio integration requires account-scoped snapshots.
  List<InvestmentAsset> get investments => [];

  void retryInvestmentTrade(String queueId) {
    _repo.retryInvestmentTrade(queueId);
    _notify();
    requestDebouncedSync();
  }

  Future<void> requestInvestmentCancellation(String queueId) async {
    final repo = _repo;
    repo.requestInvestmentCancellation(queueId);
    _notify();
    try {
      await repo.sync(
        onProgress: () {
          if (repository == repo) _notify();
        },
      );
    } finally {
      if (repository == repo) _notify();
    }
  }

  Future<void> checkInvestmentRecovery() async {
    final repo = _repo;
    try {
      await repo.sync(
        onProgress: () {
          if (repository == repo) _notify();
        },
      );
    } finally {
      if (repository == repo) _notify();
    }
  }

  void recordInvestmentTrade({
    required String accountId,
    required String instrumentId,
    required InvestmentTradeType tradeType,
    required String quantity,
    required String pricePerUnit,
    required String fee,
    required String cashAccountId,
    String? note,
  }) {
    _repo.createInvestmentTrade(
      accountId: accountId,
      cashAccountId: cashAccountId,
      instrumentId: instrumentId,
      type: tradeType.name.toUpperCase(),
      quantity: quantity,
      pricePerUnit: pricePerUnit,
      fee: fee,
      at: DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      ),
      description: note,
    );
    _notify();
    requestDebouncedSync();
  }

  void updateInstrumentPrice(String assetId, double newPrice) =>
      throw const ApiFailure(
        'Instrumen server diperlukan untuk memperbarui harga.',
      );
  List<AppNotificationItem> get notifications => [
    ..._rows('notifications').map(
      (r) => AppNotificationItem(
        id: r['id'],
        type: NotificationType.values.byName(r['type']),
        title: r['title'],
        body: r['body'],
        createdAt: DateTime.parse(r['created_at']),
        isRead: r['is_read'],
      ),
    ),
    if (repository != null)
      ...BillsRepository(repository!, activate: false).reminders(),
  ];
  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;
  Future<void> markNotificationsAsRead() async {
    final hasUnreadServer = notifications.any(
      (n) => !n.isRead && !n.id.startsWith('bill:'),
    );
    if (repository != null) {
      BillsRepository(repository!, activate: false).markRemindersRead();
      if (hasUnreadServer) {
        _repo.atomic(() {
          final table = _repo.entities['notifications'];
          if (table is Map) {
            for (final entry in table.values) {
              if (entry is Map && entry['is_read'] != true) {
                entry['is_read'] = true;
              }
            }
          }
        });
      }
    }
    _notify();
    if (!hasUnreadServer || repository == null || isOfflineMode) return;
    try {
      await _repo.writeOnline('POST', '/notifications/read-all', {});
      await refresh();
    } catch (_) {
      // Offline or unreachable server: keep optimistic local read state without crashing UI.
    }
  }

  List<SyncQueueItem> get syncQueue => (repository?.outbox ?? [])
      .map(
        (e) => SyncQueueItem(
          id: e['id'],
          entityType: e['entity_type'],
          entityId: e['entity_id'],
          operation: e['operation'],
          description: '${e['operation']} ${e['entity_type']}',
          timestamp: DateTime.parse(e['created_at']),
          clientVersion: int.parse('${e['client_version']}'),
          retryCount: e['attempts'],
          lastError: e['error'],
        ),
      )
      .toList();
  int get pendingSyncCount => syncQueue.length;
  SyncStatusSummary get syncStatus => SyncStatusSummary([
    for (final row in repository?.outbox ?? const [])
      SyncStatusEntry.fromRow(row as Map),
  ]);

  String get syncFeedbackMessage {
    if (dataError != null) {
      return 'Gagal memuat: $dataError';
    }
    final status = syncStatus;
    if (status.reviewCount > 0) {
      return '${status.reviewCount} perubahan perlu diperiksa. Lihat rincian sinkronisasi.';
    }
    if (status.waitingCount > 0) {
      return '${status.waitingCount} perubahan masih menunggu konfirmasi server.';
    }
    if (pendingSyncCount > 0) {
      return '$pendingSyncCount perubahan masih menunggu dikirim.';
    }
    return 'Data berhasil diperbarui.';
  }

  static String _conflictEntityLabel(dynamic rawType) {
    switch ('$rawType') {
      case 'transactions':
        return 'Transaksi';
      case 'accounts':
        return 'Akun';
      case 'categories':
        return 'Kategori';
      case 'goals':
        return 'Target';
      case 'budgets':
        return 'Budget';
      case 'bills':
      case 'bill_schedules':
        return 'Tagihan';
      case 'obligations':
        return 'Utang & Piutang';
      default:
        return 'Data';
    }
  }

  static String _formatConflictData(dynamic raw) {
    if (raw is! Map) return raw == null ? '-' : '$raw';
    final parts = <String>[];
    final name = raw['name']?.toString().trim();
    if (name != null && name.isNotEmpty) parts.add('Nama: $name');
    final title = raw['title']?.toString().trim();
    if (title != null && title.isNotEmpty) parts.add('Judul: $title');
    final amount = raw['amount']?.toString().trim();
    if (amount != null && amount.isNotEmpty) {
      parts.add('Nominal: ${CurrencyFormatter.formatCurrency(amount)}');
    }
    final balance = raw['balance']?.toString().trim();
    if (balance != null && balance.isNotEmpty) {
      parts.add('Saldo: ${CurrencyFormatter.formatCurrency(balance)}');
    }
    final desc = raw['description']?.toString().trim();
    if (desc != null && desc.isNotEmpty) parts.add('Catatan: $desc');
    if (parts.isEmpty) return 'Perubahan tersimpan';
    return parts.join('\n');
  }

  List<SyncConflictItem> get conflicts => (repository?.outbox ?? [])
      .where((e) => e['status'] == 'conflict')
      .map((e) {
        final payload = e['payload'];
        final serverData = e['server_data'];
        final label = _conflictEntityLabel(e['entity_type']);
        final displayName =
            (payload is Map ? payload['name'] ?? payload['description'] ?? payload['title'] : null)
                ?.toString()
                .trim();
        final serverName =
            (serverData is Map ? serverData['name'] ?? serverData['description'] ?? serverData['title'] : null)
                ?.toString()
                .trim();
        final entityName = (displayName != null && displayName.isNotEmpty)
            ? displayName
            : (serverName != null && serverName.isNotEmpty)
            ? serverName
            : label;
        return SyncConflictItem(
          id: e['id'],
          entityType: e['entity_type'],
          entityName: entityName,
          fieldName: label,
          localValue: _formatConflictData(payload),
          serverValue: _formatConflictData(serverData),
          localVersion: int.tryParse('${e['client_version']}') ?? 0,
          serverVersion:
              int.tryParse('${serverData is Map ? serverData['version'] ?? 0 : 0}') ?? 0,
          conflictTimestamp: DateTime.parse(e['created_at']),
        );
      })
      .toList();
  int get conflictCount => conflicts.length;
  void resolveConflictUseMine(String id) {
    _repo.resolve(id, useMine: true);
    _changed();
  }

  void resolveConflictUseServer(String id) {
    _repo.resolve(id, useMine: false);
    _changed();
  }

  void retryOutboxEntry(SyncStatusEntry entry) {
    if (entry.id.isEmpty) return;
    _repo.atomic(() {
      final item = _repo.outbox.firstWhere(
        (e) => e['id'] == entry.id,
        orElse: () => null,
      );
      if (item != null) {
        if (item['payload'] is Map) {
          final payload = Map<String, dynamic>.from(item['payload'] as Map);
          if (payload['transacted_at'] != null) {
            final parsed = DateTime.tryParse('${payload['transacted_at']}');
            if (parsed != null) {
              payload['transacted_at'] = DateTime.fromMillisecondsSinceEpoch(
                parsed.millisecondsSinceEpoch,
                isUtc: true,
              ).toIso8601String();
              item['payload'] = payload;
            }
          }
        }
        item['status'] = 'pending';
        item.remove('error');
      }
    });
    _changed();
    requestAutomaticSync();
  }

  void discardOutboxEntry(SyncStatusEntry entry) {
    if (entry.id.isEmpty) return;
    if (!_repo.discardOutboxEntry(entry.id)) return;
    _changed();
    unawaited(refresh());
  }

  Future<void> loadProfile() async {
    if (!_authenticated || currentUserId.isEmpty) return;
    final repo = repository;
    if (repo != null) {
      final cached = repo.row('user_profiles', currentUserId);
      if (cached != null) {
        var changed = false;
        if (cached['full_name'] is String &&
            (cached['full_name'] as String).isNotEmpty &&
            cached['full_name'] != userName) {
          userName = cached['full_name'] as String;
          changed = true;
        }
        if (cached['phone_number'] is String &&
            cached['phone_number'] != userPhone) {
          userPhone = cached['phone_number'] as String;
          changed = true;
        }
        if (cached['gender'] is String && cached['gender'] != userGender) {
          userGender = cached['gender'] as String;
          changed = true;
        }
        if (changed) _notify();
      }
    }
    if (_offline) return;
    try {
      final data = await auth.client.request('GET', '/me');
      if (data is Map && !_disposed) {
        final fullName = data['full_name'] as String?;
        final phone = data['phone_number'] as String?;
        final gender = data['gender'] as String?;
        var changed = false;
        if (fullName != null &&
            fullName.isNotEmpty &&
            fullName != userName) {
          userName = fullName;
          changed = true;
        }
        if (phone != null && phone != userPhone) {
          userPhone = phone;
          changed = true;
        }
        if (gender != null && gender != userGender) {
          userGender = gender;
          changed = true;
        }
        if (repo != null) {
          repo.saveProfileLocally(
            currentUserId,
            Map<String, dynamic>.from(data),
          );
        }
        if (changed) _notify();
      }
    } catch (_) {
      // Non-blocking background fetch
    }
  }

  Future<void> updateProfile({
    required String fullName,
    String? phoneNumber,
    String? gender,
  }) async {
    final cleanName = fullName.trim();
    if (cleanName.isEmpty) {
      throw const ApiFailure('Nama lengkap tidak boleh kosong.');
    }
    if (cleanName.length > 120) {
      throw const ApiFailure('Nama lengkap maksimal 120 karakter.');
    }
    final cleanPhone = phoneNumber?.trim();
    if (cleanPhone != null && cleanPhone.isNotEmpty) {
      if (!RegExp(r'^\+?[0-9 ()-]{3,32}$').hasMatch(cleanPhone)) {
        throw const ApiFailure('Format nomor telepon tidak valid.');
      }
    }
    if (gender != null && !['Laki-laki', 'Perempuan'].contains(gender)) {
      throw const ApiFailure('Pilihan jenis kelamin tidak valid.');
    }

    final payload = <String, dynamic>{
      'full_name': cleanName,
      'phone_number':
          cleanPhone == null || cleanPhone.isEmpty ? null : cleanPhone,
      'gender': gender,
    };

    userName = cleanName;
    userPhone = cleanPhone ?? '';
    userGender = gender;
    _notify();

    // Keep session cached user name in sync
    final session = auth.client.session;
    if (session != null && session['user'] is Map) {
      final user = Map<String, dynamic>.from(session['user'] as Map);
      user['name'] = cleanName;
      await auth.client.saveSession({...session, 'user': user});
    }

    final repo = repository;
    if (!_offline) {
      try {
        final res = await auth.client.request('PATCH', '/me', body: payload);
        if (repo != null && res is Map) {
          repo.saveProfileLocally(
            currentUserId,
            Map<String, dynamic>.from(res),
          );
        }
        _notify();
        return;
      } catch (error) {
        if (error is ApiFailure &&
            error.statusCode != null &&
            error.statusCode! >= 400 &&
            error.statusCode! < 500) {
          rethrow;
        }
      }
    }

    if (repo != null) {
      repo.mutate('user_profiles', 'UPDATE', payload, id: currentUserId);
      _changed();
    }
  }

  int get totalLiquidCash => accounts
      .where(
        (a) =>
            a.isIncludeTotal &&
            a.isCashBankOrWallet &&
            !(repository?.isMappedObligationAccount(a.id) ?? false),
      )
      .fold(0, (sum, a) => sum + a.balance);
  int get totalInvestmentValue {
    final fromHoldings = investments.fold(
      0,
      (sum, a) => sum + a.totalCurrentValue,
    );
    if (fromHoldings > 0) return fromHoldings;
    return accounts
        .where((a) => a.isIncludeTotal && a.type == AccountType.investment)
        .fold(0, (sum, a) => sum + a.balance);
  }

  int get totalDebt {
    final repo = repository;
    if (repo == null || !repo.hasObligationModel) {
      return accounts
          .where((a) => a.isIncludeTotal && a.type == AccountType.creditCard)
          .fold(0, (sum, a) => sum + (a.balance < 0 ? -a.balance : 0));
    }
    var minor = BigInt.zero;
    for (final account in repo.rows('accounts')) {
      if (account['user_id'] != repo.userId ||
          account['deleted_at'] != null ||
          account['currency'] != 'IDR' ||
          account['is_include_total'] == false ||
          repo.isMappedObligationAccount('${account['id']}') ||
          repo
              .rows('accounts')
              .any(
                (r) =>
                    r['parent_account_id'] == account['id'] &&
                    r['deleted_at'] == null,
              )) {
        continue;
      }
      final balance = obligationMinor('${account['balance']}', signed: true);
      if (balance.isNegative) minor -= balance;
    }
    for (final debt in ObligationsRepository(
      repo,
    ).records.where((r) => r['kind'] == 'PAYABLE')) {
      final linked = debt['linked_account_id'] as String?;
      if (linked != null &&
          repo.row('accounts', linked)?['is_include_total'] == false) {
        continue;
      }
      minor += obligationMinor('${debt['outstanding']}');
    }
    return (minor ~/ BigInt.from(100)).toInt();
  }

  int get totalNetWorth {
    final repo = repository;
    if (repo == null || !repo.hasObligationModel) {
      final credit = accounts
          .where((a) => a.isCreditCard && a.isIncludeTotal && a.balance > 0)
          .fold<int>(0, (sum, a) => sum + a.balance);
      return totalLiquidCash + totalInvestmentValue + credit - totalDebt;
    }
    var minor = BigInt.zero;
    for (final account in repo.rows('accounts')) {
      final id = account['id'] as String;
      if (account['user_id'] != repo.userId ||
          account['deleted_at'] != null ||
          account['currency'] != 'IDR' ||
          account['is_include_total'] == false ||
          repo.isMappedObligationAccount(id) ||
          repo
              .rows('accounts')
              .any(
                (r) => r['parent_account_id'] == id && r['deleted_at'] == null,
              )) {
        continue;
      }
      minor += obligationMinor('${account['balance']}', signed: true);
    }
    for (final debt in ObligationsRepository(repo).records) {
      final linkedId = debt['linked_account_id'] as String?;
      if (linkedId != null &&
          repo.row('accounts', linkedId)?['is_include_total'] == false) {
        continue;
      }
      final amount = obligationMinor('${debt['outstanding']}');
      minor += debt['kind'] == 'PAYABLE' ? -amount : amount;
    }
    try {
      final value = InvestmentLifecycleRepository(repo).overview().marketValue;
      if (value != null) minor += obligationMinor(value);
    } catch (_) {
      /* Dashboard remains explicitly labelled a partial local estimate. */
    }
    return (minor ~/ BigInt.from(100)).toInt(); // Whole-Rupiah display only.
  }

  // Filtered account summaries use the same signed balances as the main total.
  ({int debt, int netWorth}) accountDebtAndNetWorth(
    List<Account> selected, {
    required bool includeUnlinkedLoans,
  }) {
    final selectedById = {for (final account in selected) account.id: account};
    final repo = repository;
    var debt = BigInt.zero;
    var netWorth = BigInt.zero;
    for (final account in selected) {
      if (!account.isIncludeTotal ||
          account.currency != 'IDR' ||
          selected.any((child) => child.parentAccountId == account.id) ||
          (repo?.isMappedObligationAccount(account.id) ?? false)) {
        continue;
      }
      final balance = accountMinor(
        account.exactBalance ?? '${account.balance}.00',
      );
      netWorth += balance;
      if (balance.isNegative) debt -= balance;
    }
    if (repo != null && repo.hasObligationModel) {
      for (final loan in ObligationsRepository(repo).records) {
        final linked = loan['linked_account_id'] as String?;
        if (linked == null
            ? !includeUnlinkedLoans
            : selectedById[linked]?.isIncludeTotal != true) {
          continue;
        }
        final amount = obligationMinor(loan['outstanding'] as String);
        if (loan['kind'] == 'PAYABLE') {
          debt += amount;
          netWorth -= amount;
        } else {
          netWorth += amount;
        }
      }
    }
    return (
      debt: (debt ~/ BigInt.from(100)).toInt(),
      netWorth: (netWorth ~/ BigInt.from(100)).toInt(),
    );
  }

  void obligationSaved() {
    _notify();
    requestDebouncedSync();
  }

  void goalsSaved() {
    _notify();
    requestDebouncedSync();
  }

  void emergencyPlanSaved() {
    _notify();
    requestDebouncedSync();
  }

  void billsSaved() {
    _notify();
    requestDebouncedSync();
  }

  DashboardBalanceView get dashboardBalanceView {
    final saved = repository?.state['dashboard_balance_view'];
    return DashboardBalanceView.values.firstWhere(
      (view) => view.name == saved,
      orElse: () => DashboardBalanceView.netWorth,
    );
  }

  DashboardInsights get dashboardInsights {
    final source = repository;
    if (source == null || source.userId != currentUserId) {
      return const DashboardInsights();
    }
    return DashboardInsightsRepository(source).read(timeZone: timeZone);
  }

  AppTimeZone get timeZone {
    final source = repository;
    return source == null || source.userId != currentUserId
        ? AppTimeZone.device
        : TimeZonePreferencesRepository(source).selected;
  }

  void setTimeZone(AppTimeZone zone) {
    final source = repository;
    if (source == null || source.userId != currentUserId) {
      throw const ApiFailure('Sesi telah berubah.');
    }
    TimeZonePreferencesRepository(source).save(zone);
    _notify();
  }

  int get dashboardBalance => switch (dashboardBalanceView) {
    DashboardBalanceView.netWorth => totalNetWorth,
    DashboardBalanceView.cash => totalLiquidCash,
    DashboardBalanceView.investments => totalInvestmentValue,
    DashboardBalanceView.debt => totalDebt,
  };

  void selectDashboardBalanceView(DashboardBalanceView view) {
    final repo = repository;
    if (repo == null || view == dashboardBalanceView) return;
    repo.atomic(() => repo.state['dashboard_balance_view'] = view.name);
    _notify();
  }

  int get totalBankBalance => accounts
      .where((a) => a.isIncludeTotal && a.type == AccountType.bank)
      .fold(0, (sum, a) => sum + a.balance);
  int get totalWalletBalance => accounts
      .where((a) => a.isIncludeTotal && a.type == AccountType.wallet)
      .fold(0, (sum, a) => sum + a.balance);
  int get totalCashBalance => accounts
      .where((a) => a.isIncludeTotal && a.type == AccountType.cash)
      .fold(0, (sum, a) => sum + a.balance);
  bool _thisMonth(DateTime date) {
    final now = timeZone.at(DateTime.now());
    final local = timeZone.at(date);
    return local.year == now.year && local.month == now.month;
  }

  int get monthIncome => repository == null
      ? 0
      : repository!.store.isIndexed
      ? rupiah(_monthSummary.income)
      : transactions
            .where(
              (t) => t.type == TransactionType.income && _thisMonth(t.date),
            )
            .fold(0, (sum, t) => sum + t.amount);
  int get monthExpense => repository == null
      ? 0
      : repository!.store.isIndexed
      ? rupiah(_monthSummary.expense)
      : transactions
            .where(
              (t) => t.type == TransactionType.expense && _thisMonth(t.date),
            )
            .fold(0, (sum, t) => sum + t.amount);
  int get monthNetSavings => monthIncome - monthExpense;

  TransactionSummary get _monthSummary {
    final period = TransactionPeriod(
      timeZone.at(DateTime.now()),
      timeZone: timeZone,
    );
    return _repo.store.transactionSummary(period.start, period.end);
  }

  double get monthGrowthPercentage {
    final savings = monthNetSavings;
    final startNetWorth = totalNetWorth - savings;
    if (startNetWorth == 0) {
      if (totalNetWorth > 0) return 100.0;
      if (totalNetWorth < 0) return -100.0;
      return 0.0;
    }
    return (savings / startNetWorth.abs()) * 100.0;
  }

  List<double> get monthNetWorthTrend {
    final now = timeZone.at(DateTime.now());
    final startVal = (totalNetWorth - monthNetSavings).toDouble();
    if (repository?.store.isIndexed == true && timeZone == AppTimeZone.device) {
      final daily = _monthSummary.dailyNet;
      final points = <double>[startVal];
      var running = startVal;
      for (var day = 1; day <= now.day; day++) {
        if (daily.containsKey(day)) {
          running += rupiah(daily[day]).toDouble();
          points.add(running);
        }
      }
      if (points.last != totalNetWorth.toDouble()) {
        points.add(totalNetWorth.toDouble());
      }
      return points;
    }
    final period = TransactionPeriod(now, timeZone: timeZone);
    final monthTx = transactionsInPeriod(period.start, period.end)
      ..sort((a, b) => a.date.compareTo(b.date));

    if (monthTx.isEmpty) {
      return [startVal, totalNetWorth.toDouble()];
    }

    final dailyDeltas = <int, double>{};
    for (final t in monthTx) {
      final day = timeZone.at(t.date).day;
      final delta = t.type == TransactionType.income
          ? t.amount.toDouble()
          : t.type == TransactionType.expense
          ? -t.amount.toDouble()
          : 0.0;
      dailyDeltas[day] = (dailyDeltas[day] ?? 0.0) + delta;
    }

    final points = <double>[startVal];
    var running = startVal;
    for (var day = 1; day <= now.day; day++) {
      if (dailyDeltas.containsKey(day)) {
        running += dailyDeltas[day]!;
        points.add(running);
      }
    }
    if (points.last != totalNetWorth.toDouble()) {
      points.add(totalNetWorth.toDouble());
    }
    return points;
  }

  @override
  void dispose() {
    _disposed = true;
    _mutationDebounceTimer?.cancel();
    _mutationDebounceTimer = null;
    _cancelRetries();
    if (_observingLifecycle) WidgetsBinding.instance.removeObserver(this);
    unawaited(_connectivitySubscription?.cancel());
    ++_generation;
    final repo = repository;
    if (repo != null) {
      repo.offline = true;
      unawaited(() async {
        try {
          await _refreshTask;
          await Future.wait(_reportTasks.toList());
          await repo.waitForSync();
        } finally {
          repo.store.close();
        }
      }());
    }
    super.dispose();
  }
}

class AppStateScope extends InheritedNotifier<AppState> {
  const AppStateScope({
    super.key,
    required AppState state,
    required super.child,
  }) : super(notifier: state);
  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStateScope>();
    assert(scope != null, 'No AppStateScope found in context');
    return scope!.notifier!;
  }
}
