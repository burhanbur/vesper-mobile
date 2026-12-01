import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:cryptography/dart.dart';

import '../../../core/device/device_info_service.dart';
import '../../../core/network/api_client.dart';
import '../../../database/local_store.dart';
import '../../../database/transaction_query.dart';
import '../../accounts/models/credit_card_summary.dart';
import '../../household/models/category_report.dart';
import '../../investments/models/investment_history.dart';
import '../../investments/models/investment_trade_command.dart';

/// Raw contracts stay lossless (decimal/version strings) in the durable cache.
class FinanceRepository {
  final ApiClient client;
  final LocalStore store;
  final String userId;
  late Map<String, dynamic> state;
  Future<void>? _syncing;
  bool? _compactPullSupported;
  bool offline = false;
  FinanceRepository(this.client, this.store, this.userId) {
    state = store.read();
  }

  Map<String, dynamic> get entities =>
      state['entities'] as Map<String, dynamic>;
  List<dynamic> get outbox => state['outbox'] as List<dynamic>;
  List<Map<String, dynamic>> rows(String type) =>
      ((entities[type] as Map?)?.values ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  Map<String, dynamic>? row(String type, String id) {
    final value = (entities[type] as Map?)?[id];
    return value == null ? null : Map<String, dynamic>.from(value as Map);
  }

  void saveProfileLocally(String userId, Map<String, dynamic> data) {
    atomic(() {
      _put('user_profiles', userId, data);
    });
  }

  TransactionPage transactionPage(TransactionQuery query) {
    if (store.isIndexed) return store.transactionPage(query);
    final search = query.search.trim().toLowerCase();
    final filtered =
        rows('transactions').where((record) {
          if (record['deleted_at'] != null) return false;
          final date = DateTime.parse(record['transacted_at'] as String);
          if (query.start != null && date.isBefore(query.start!)) return false;
          if (query.end != null && !date.isBefore(query.end!)) return false;
          if (query.accountId != null &&
              record['account_id'] != query.accountId) {
            return false;
          }
          if (query.type != null && record['type'] != query.type) return false;
          if (query.categoryId != null &&
              record['category_id'] != query.categoryId) {
            return false;
          }
          if (search.isNotEmpty) {
            final category =
                row('categories', '${record['category_id']}')?['name'] ?? '';
            final categoryName = category == '' && record['type'] == 'TRANSFER'
                ? 'Transfer Antar Akun'
                : '$category';
            final actor = record['created_by'] == query.actorId
                ? query.actorName
                : '';
            if (!'${record['description'] ?? ''}'.toLowerCase().contains(
                  search,
                ) &&
                !categoryName.toLowerCase().contains(search) &&
                !actor.toLowerCase().contains(search)) {
              return false;
            }
          }
          if (query.after != null) {
            final stamp = int.parse(query.after!.microseconds);
            if (date.microsecondsSinceEpoch > stamp ||
                (date.microsecondsSinceEpoch == stamp &&
                    (record['id'] as String).compareTo(query.after!.id) <= 0)) {
              return false;
            }
          }
          return true;
        }).toList()..sort((a, b) {
          final comparison = DateTime.parse(b['transacted_at'] as String)
              .compareTo(DateTime.parse(a['transacted_at'] as String));
          return comparison == 0
              ? (a['id'] as String).compareTo(b['id'] as String)
              : comparison;
        });
    final visible = filtered.take(query.limit.clamp(1, 100)).toList();
    return TransactionPage(
      visible,
      filtered.length > visible.length
          ? TransactionCursor(
              '${DateTime.parse(visible.last['transacted_at'] as String).microsecondsSinceEpoch}',
              visible.last['id'] as String,
            )
          : null,
    );
  }

  void _save() => store.write(state);
  void _put(String type, String id, dynamic payload) {
    if (type == 'accounts' && payload is Map) {
      final previous = row(type, id);
      payload = <String, dynamic>{
        if (previous?.containsKey('is_credit_card') ?? false)
          'is_credit_card': previous!['is_credit_card'],
        if (previous?.containsKey('credit_limit') ?? false)
          'credit_limit': previous!['credit_limit'],
        if (previous?.containsKey('asset_class') ?? false)
          'asset_class': previous!['asset_class'],
        ...payload,
      };
    }
    if (store.isIndexed) {
      if (!entities.containsKey(type)) entities[type] = <String, dynamic>{};
      final table = entities[type] as Map<String, dynamic>;
      if (payload == null) {
        table.remove(id);
      } else {
        table[id] = payload;
      }
      return;
    }
    // Cached maps can have narrower runtime value types before JSON reload.
    // Normalize the write boundary rather than requiring a reload to mutate.
    final table = Map<String, dynamic>.from(
      (entities[type] as Map?) ?? const <String, dynamic>{},
    );
    if (payload == null) {
      table.remove(id);
    } else {
      table[id] = payload;
    }
    entities[type] = table;
  }

  /// Roll back the in-memory snapshot as well if the atomic SQLite commit fails.
  bool _inAtomic = false;
  void atomic(void Function() action) {
    if (_inAtomic) {
      action();
      return;
    }
    if (store.isIndexed) {
      _inAtomic = true;
      try {
        store.atomicState(action);
      } finally {
        _inAtomic = false;
      }
      return;
    }
    final previous = jsonEncode(state);
    _inAtomic = true;
    try {
      action();
      _save();
    } catch (_) {
      state = Map<String, dynamic>.from(jsonDecode(previous) as Map);
      rethrow;
    } finally {
      _inAtomic = false;
    }
  }

  bool get isSyncing => _syncing != null;

  bool get hasTransactionSnapshot {
    final coverage = state['transaction_snapshot_coverage'];
    return coverage is Map &&
        coverage['schema'] == 1 &&
        coverage['user_id'] == userId &&
        coverage['complete'] == true &&
        entities['transactions'] is Map;
  }

  bool get supportsInvestmentTradeCommands => true;

  bool isCreditCard(String id) =>
      row('accounts', id)?['is_credit_card'] == true;

  bool _sharedAccount(String id) =>
      rows('account_groups')
          .any((r) => r['account_id'] == id && r['deleted_at'] == null) ||
      rows('accounts').any(
        (r) =>
            r['id'] == id && (r['is_shared'] == true || r['group_id'] != null),
      );

  bool get hasUnresolvedInvestmentTrade => outbox.any(_isTrade);
  bool _isObligation(dynamic item) =>
      item['entity_type'] == 'obligation_commands';
  bool _isRecordCommand(dynamic item) =>
      _isObligation(item) || item['entity_type'] == 'bill_commands';
  bool get hasObligationModel {
    final coverage = state['obligation_history_coverage'];
    return coverage is Map &&
        coverage['schema'] == 1 &&
        coverage['user_id'] == userId;
  }

  bool get hasCompleteObligationHistory {
    final coverage = state['obligation_history_coverage'];
    return coverage is Map &&
        coverage['schema'] == 1 &&
        coverage['user_id'] == userId &&
        coverage['complete'] == true &&
        coverage['cursor'] == state['cursor'];
  }

  bool isMappedObligationAccount(String id) => rows('obligations').any(
    (r) =>
        r['user_id'] == userId &&
        r['deleted_at'] == null &&
        r['linked_account_id'] == id,
  );

  void requireObligationReady() {
    if (!hasCompleteObligationHistory ||
        isSyncing ||
        outbox.any((e) => _isTrade(e) || _isRecordCommand(e))) {
      throw const ApiFailure(
        'Selesaikan sinkronisasi awal dan rekonsiliasi perintah keuangan sebelumnya.',
      );
    }
  }

  void commitObligationCommand(
    String id,
    Map<String, dynamic> payload,
    Map<String, Map<String, dynamic>?> changes, {
    String entityType = 'obligation_commands',
  }) {
    requireObligationReady();
    atomic(() {
      outbox.add({
        'id': const Uuid().v4(),
        'entity_id': id,
        'entity_type': entityType,
        'operation': 'CREATE',
        'client_version': '0',
        'payload': payload,
        'status': 'pending',
        'attempts': 0,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'required_snapshots': changes.keys.toList(),
      });
      for (final entry in changes.entries) {
        final split = entry.key.indexOf(':');
        _put(
          entry.key.substring(0, split),
          entry.key.substring(split + 1),
          entry.value,
        );
      }
    });
  }

  void commitBillCommand(
    String id,
    Map<String, dynamic> payload,
    Map<String, Map<String, dynamic>?> changes,
  ) {
    if (state['bill_history_coverage'] is! Map ||
        state['bill_history_coverage']['complete'] != true) {
      throw const ApiFailure(
        'Sinkronkan riwayat tagihan sebelum mencatat pembayaran.',
      );
    }
    commitObligationCommand(id, payload, changes, entityType: 'bill_commands');
  }

  void retryBillCommand(
    String queueId, {
    bool cancel = false,
    bool useServer = false,
  }) {
    if (isSyncing) throw const ApiFailure('Tunggu sinkronisasi selesai.');
    final item = outbox
        .where((e) => e['id'] == queueId && e['entity_type'] == 'bill_commands')
        .firstOrNull;
    if (item == null ||
        !['pending', 'rejected', 'conflict'].contains(item['status'])) {
      throw const ApiFailure('Perintah tidak tersedia.');
    }
    atomic(() {
      if (useServer) {
        final server = item['server_data'];
        if (server is! Map ||
            server['user_id'] != userId ||
            !(item['required_snapshots'] as List).contains(
              'bill_occurrences:${server['id']}',
            )) {
          throw const ApiFailure(
            'Kejadian server belum tersedia. Coba ulang atau ajukan pembatalan.',
          );
        }
        item['status'] = 'acknowledged';
        state['cursor'] = '0';
        state.remove('investment_command_snapshots');
      } else {
        if (cancel) item['cancellation_requested'] = true;
        item['status'] = 'pending';
        item.remove('error');
      }
    });
  }

  void retryObligationCommand(String queueId, {bool cancel = false}) {
    if (isSyncing) throw const ApiFailure('Tunggu sinkronisasi selesai.');
    final item = outbox
        .where((e) => e['id'] == queueId && _isObligation(e))
        .firstOrNull;
    if (item == null ||
        !['pending', 'rejected', 'conflict'].contains(item['status'])) {
      throw const ApiFailure('Perintah tidak tersedia.');
    }
    atomic(() {
      if (cancel) item['cancellation_requested'] = true;
      item['status'] = 'pending';
      item.remove('error');
    });
  }

  List<Map<String, dynamic>> get pendingInvestmentCatalog =>
      (state['investment_catalog_queue'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  String saveInstrumentLocal({
    required String code,
    required String name,
    required String type,
  }) {
    if (!RegExp(r'^[A-Z0-9][A-Z0-9._-]{0,119}$').hasMatch(code) ||
        name.trim().isEmpty ||
        name.trim().length > 255 ||
        ![
          'STOCK',
          'MUTUAL_FUND',
          'CRYPTO',
          'BOND',
          'GOLD',
          'OTHER',
        ].contains(type)) {
      throw const ApiFailure('Kode, nama, atau jenis instrumen tidak valid.');
    }
    if (rows('instruments').any((r) => r['code'] == code)) {
      throw const ApiFailure('Kode instrumen sudah tersedia.');
    }
    final id = const Uuid().v4();
    final payload = {
      'id': id,
      'code': code,
      'name': name.trim(),
      'type': type,
      'currency': 'IDR',
    };
    atomic(() {
      _put('instruments', id, {...payload, 'pending_catalog': true});
      state['investment_catalog_queue'] = [
        ...pendingInvestmentCatalog,
        {'id': id, 'path': '/instruments', 'payload': payload},
      ];
    });
    return id;
  }

  void saveInvestmentPriceLocal(
    String instrumentId,
    String date,
    String price,
  ) {
    final at = DateTime.tryParse('${date}T00:00:00Z');
    final match = RegExp(r'^(0|[1-9]\d{0,11})(\.\d{1,8})?$').firstMatch(price);
    if (row('instruments', instrumentId)?['currency'] != 'IDR' ||
        row('instruments', instrumentId)?['deleted_at'] != null ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        at == null ||
        at.year < 1 ||
        at.toIso8601String().substring(0, 10) != date ||
        date.compareTo(
              DateTime.now().toUtc().toIso8601String().substring(0, 10),
            ) >
            0 ||
        match == null ||
        match.end != price.length ||
        !RegExp('[1-9]').hasMatch(price)) {
      throw const ApiFailure(
        'Instrumen, tanggal harga, atau harga tidak valid.',
      );
    }
    if (pendingInvestmentCatalog.any(
      (r) =>
          r['path'] == '/instrument-prices' &&
          r['payload']['instrument_id'] == instrumentId &&
          r['payload']['price_date'] == date,
    )) {
      throw const ApiFailure('Harga tanggal ini masih menunggu sinkronisasi.');
    }
    final id = const Uuid().v4();
    final payload = {
      'instrument_id': instrumentId,
      'price_date': date,
      'close_price': price,
      'source': 'MANUAL',
    };
    atomic(() {
      _put('instrument_prices', '$instrumentId:$date', {
        ...payload,
        'id': id,
        'pending_catalog': true,
      });
      state['investment_catalog_queue'] = [
        ...pendingInvestmentCatalog,
        {'id': id, 'path': '/instrument-prices', 'payload': payload},
      ];
    });
  }

  /// Stops local catalog delivery only; an earlier response may have been lost.
  /// Re-fetch the global catalog afterwards rather than claiming a server undo.
  void discardInvestmentCatalog(String queueId) {
    if (isSyncing) {
      throw const ApiFailure('Tunggu hingga sinkronisasi selesai.');
    }
    final item = pendingInvestmentCatalog
        .where((r) => r['id'] == queueId)
        .firstOrNull;
    if (item == null) return;
    final instrument = item['path'] == '/instruments';
    final removed = pendingInvestmentCatalog
        .where(
          (r) =>
              r['id'] == queueId ||
              (instrument && r['payload']['instrument_id'] == queueId),
        )
        .toList();
    atomic(() {
      for (final entry in removed) {
        if (entry['path'] == '/instruments') {
          _put('instruments', entry['id'] as String, null);
        } else {
          final p = entry['payload'] as Map;
          // Removing a speculative quote makes its value unavailable until refresh.
          _put(
            'instrument_prices',
            '${p['instrument_id']}:${p['price_date']}',
            null,
          );
        }
      }
      state['investment_catalog_queue'] = pendingInvestmentCatalog
          .where((r) => !removed.any((entry) => entry['id'] == r['id']))
          .toList();
    });
  }

  Future<void> syncInvestmentCatalog() async {
    for (final item in pendingInvestmentCatalog) {
      await requireOnline();
      try {
        final payload = Map<String, dynamic>.from(item['payload'] as Map);
        final result = Map<String, dynamic>.from(
          await client.request('POST', item['path'] as String, body: payload)
              as Map,
        );
        if ((item['path'] == '/instruments' && result['id'] != item['id']) ||
            (item['path'] == '/instrument-prices' &&
                (result['instrument_id'] != payload['instrument_id'] ||
                    result['price_date'] != payload['price_date']))) {
          throw const ApiFailure('Identitas respons katalog tidak valid.');
        }
        atomic(() {
          final instrument = item['path'] == '/instruments';
          _put(
            instrument ? 'instruments' : 'instrument_prices',
            instrument
                ? item['id'] as String
                : '${payload['instrument_id']}:${payload['price_date']}',
            result,
          );
          state['investment_catalog_queue'] = pendingInvestmentCatalog
              .where((r) => r['id'] != item['id'])
              .toList();
        });
      } catch (error) {
        atomic(() {
          state['investment_catalog_queue'] = pendingInvestmentCatalog
              .map(
                (r) => r['id'] == item['id']
                    ? {...r, 'error': error.toString()}
                    : r,
              )
              .toList();
        });
        rethrow; // Preserve ordering: prices may depend on a new instrument.
      }
    }
  }

  Map<String, dynamic> _tradeWire(Map item) => {
    for (final key in [
      'entity_type',
      'entity_id',
      'operation',
      'client_version',
      'payload',
    ])
      key: item[key],
  };

  String _tradeFingerprint(Map item) {
    dynamic canonical(dynamic value) {
      if (value is Map) {
        final keys = value.keys.cast<String>().toList()..sort();
        return {for (final key in keys) key: canonical(value[key])};
      }
      if (value is List) return value.map(canonical).toList();
      return value;
    }

    return const DartSha256()
        .hashSync(utf8.encode(jsonEncode(canonical(_tradeWire(item)))))
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  void requestInvestmentCancellation(String queueId) {
    if (isSyncing || offline) {
      throw const ApiFailure('Tunggu sinkronisasi dan sambungkan internet.');
    }
    final matches = outbox.where((e) => e['id'] == queueId && _isTrade(e));
    if (matches.length != 1 ||
        !['rejected', 'conflict'].contains(matches.single['status'])) {
      throw const ApiFailure('Hanya perintah yang ditolak dapat diajukan.');
    }
    atomic(() {
      matches.single['recovery_requested'] = true;
    });
  }

  Map _validateRecovery(Map item, dynamic value) {
    final p = item['payload'] as Map;
    if (value is! Map ||
        value['user_id'] != userId ||
        value['trade_id'] != item['entity_id'] ||
        value['linked_transaction_id'] != p['linked_transaction_id'] ||
        value['command_sha256'] != _tradeFingerprint(item) ||
        !['PENDING', 'CANCELLED', 'DENIED'].contains(value['status']) ||
        DateTime.tryParse('${value['requested_at']}') == null ||
        (value['status'] != 'PENDING' &&
            DateTime.tryParse('${value['reviewed_at']}') == null)) {
      throw const ApiFailure('Identitas keputusan pemulihan tidak valid.');
    }
    return value;
  }

  Future<void> _pollInvestmentRecoveries(String deviceId) async {
    for (final item
        in outbox
            .where((e) => _isTrade(e) && e['recovery_requested'] == true)
            .toList()) {
      dynamic response;
      try {
        response = await client.request(
          'GET',
          '/sync/investment-recoveries/${item['entity_id']}',
        );
      } on ApiFailure catch (error) {
        if (error.statusCode != 404) rethrow;
        try {
          response = await client.request(
            'POST',
            '/sync/investment-recoveries',
            body: {
              'device_id': deviceId,
              'command': _tradeWire(item as Map),
              'command_sha256': _tradeFingerprint(item),
            },
          );
        } on ApiFailure catch (rejection) {
          // A definitive refusal (for example an already-applied command) must
          // still allow explicit unchanged retry. Never undo optimistic money.
          if ([403, 404, 409, 422].contains(rejection.statusCode) &&
              item['status'] != 'cancellation_approved') {
            atomic(() {
              item.remove('recovery_requested');
            });
          }
          rethrow;
        }
      }
      final receipt = _validateRecovery(item as Map, response);
      atomic(() {
        item['recovery_receipt'] = Map<String, dynamic>.from(receipt);
        if (receipt['status'] == 'CANCELLED') {
          item['status'] = 'cancellation_approved';
          state['cursor'] = '0';
          state.remove('investment_command_snapshots');
        }
      });
    }
  }

  /// Read-only support references, never a financial export or a recovery
  /// authorization. Status/retry counters are excluded from the fingerprint.
  Map<String, String> investmentRecoveryReference(String queueId) {
    final matches = outbox.where((e) => e['id'] == queueId && _isTrade(e));
    if (matches.length != 1) {
      throw const ApiFailure('Perintah investasi tidak ditemukan.');
    }
    final item = matches.single as Map;
    final payload = item['payload'] as Map;
    dynamic canonical(dynamic value) {
      if (value is Map) {
        final keys = value.keys.cast<String>().toList()..sort();
        return <String, dynamic>{
          for (final key in keys) key: canonical(value[key]),
        };
      }
      if (value is List) return value.map(canonical).toList();
      return value;
    }

    final command = <String, dynamic>{
      for (final key in [
        'id',
        'entity_type',
        'entity_id',
        'operation',
        'client_version',
        'payload',
      ])
        key: item[key],
    };
    final fingerprint = const DartSha256().hashSync(
      utf8.encode(jsonEncode(canonical(command))),
    );
    return Map<String, String>.unmodifiable({
      'schema': 'vesper.investment-recovery-reference.v1',
      'user_id': userId,
      'command_id': queueId,
      'trade_id': '${item['entity_id']}',
      'status': '${item['status']}',
      for (final key in [
        'linked_transaction_id',
        'account_id',
        'cash_account_id',
        'instrument_id',
      ])
        if (payload[key] is String) key: payload[key] as String,
      'command_sha256': fingerprint.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join(),
      'wire_command_sha256': _tradeFingerprint(item),
    });
  }

  /// Recovery only retries the original immutable command. Server idempotency
  /// decides whether it committed; neither local rollback nor rebasing is safe.
  void retryInvestmentTrade(String queueId) {
    if (isSyncing) {
      throw const ApiFailure('Tunggu hingga sinkronisasi selesai.');
    }
    final matches = outbox.where((e) => e['id'] == queueId && _isTrade(e));
    if (matches.length != 1 ||
        (matches.single['recovery_requested'] == true &&
            (matches.single['recovery_receipt'] as Map?)?['status'] !=
                'DENIED') ||
        !['rejected', 'conflict'].contains(matches.single['status'])) {
      throw const ApiFailure('Perintah investasi tidak dapat dicoba ulang.');
    }
    atomic(() {
      final item = matches.single as Map;
      item.remove('recovery_requested');
      item['status'] = 'pending';
      item.remove('error');
      item.remove('server_data');
    });
  }

  bool _isTrade(dynamic item) =>
      item['entity_type'] == 'investment_transactions';

  bool _tradeTouches(String type, String id) => outbox.any((item) {
    if (_isRecordCommand(item)) {
      if (type == 'bill_schedules' && item['payload']['bill_id'] == id) {
        return true;
      }
      if (type == 'transactions' && item['payload']['record_id'] == id) {
        return true;
      }
      final keys = item['required_snapshots'] as List;
      if (keys.contains('$type:$id')) return true;
      if (type == 'account_types') {
        return keys
            .whereType<String>()
            .where((k) => k.startsWith('accounts:'))
            .any(
              (k) => row('accounts', k.substring(9))?['account_type_id'] == id,
            );
      }
      if (type == 'categories') {
        return [
          row(
            'bill_schedules',
            '${item['payload']['bill_id']}',
          )?['category_id'],
          item['payload']['interest_category_id'],
          item['payload']['fee_category_id'],
        ].contains(id);
      }
      return false;
    }
    if (!_isTrade(item)) return false;
    final p = item['payload'] as Map;
    return (type == 'accounts' &&
            [p['account_id'], p['cash_account_id']].contains(id)) ||
        (type == 'instruments' && p['instrument_id'] == id) ||
        (type == 'account_types' &&
            [p['account_id'], p['cash_account_id']].any(
              (accountId) =>
                  row('accounts', '$accountId')?['account_type_id'] == id,
            )) ||
        (type == 'transactions' && p['linked_transaction_id'] == id) ||
        (type == 'investment_transactions' && item['entity_id'] == id);
  });

  /// Returns true when [id] is a parent container account with at least one
  /// active (non-deleted) child account.
  bool hasChildAccounts(String id) => rows('accounts').any(
    (a) => a['parent_account_id'] == id && a['deleted_at'] == null,
  );

  /// Only actor-owned cached leaf accounts are safe for offline authorization.
  bool canTradeAccount(String id, String category) {
    final account = row('accounts', id);
    final type = row('account_types', '${account?['account_type_id']}');
    return account != null &&
        account['user_id'] == userId &&
        account['deleted_at'] == null &&
        account['is_visible'] != false &&
        account['currency'] == 'IDR' &&
        type != null &&
        type['user_id'] == userId &&
        type['deleted_at'] == null &&
        type['category'] == category &&
        !isCreditCard(id) &&
        !isMappedObligationAccount(id) &&
        !hasChildAccounts(id);
  }

  InvestmentTradeCommand previewInvestmentTrade({
    required String accountId,
    required String cashAccountId,
    required String instrumentId,
    required String type,
    required String quantity,
    required String pricePerUnit,
    required DateTime at,
    String fee = '0',
    String? description,
  }) {
    final instrument = row('instruments', instrumentId);
    if (!canTradeAccount(accountId, 'INVESTMENT') ||
        !canTradeAccount(cashAccountId, 'CASH') ||
        instrument == null ||
        instrument['deleted_at'] != null ||
        instrument['currency'] != 'IDR' ||
        instrument['pending_catalog'] == true ||
        isSyncing ||
        outbox.any(_isRecordCommand) ||
        outbox.any((e) {
          final p = e['payload'] as Map?;
          return _isTrade(e) ||
              (e['entity_type'] == 'instruments' &&
                  e['entity_id'] == instrumentId) ||
              (e['entity_type'] == 'account_types' &&
                  [
                    row('accounts', accountId)?['account_type_id'],
                    row('accounts', cashAccountId)?['account_type_id'],
                  ].contains(e['entity_id'])) ||
              [accountId, cashAccountId].contains(e['entity_id']) ||
              [accountId, cashAccountId].contains(p?['account_id']) ||
              [accountId, cashAccountId].contains(p?['from_account_id']) ||
              [accountId, cashAccountId].contains(p?['to_account_id']);
        })) {
      throw const ApiFailure(
        'Sinkronkan perubahan sebelumnya dan pilih akun IDR milik sendiri yang aktif.',
      );
    }
    return InvestmentTradeCommand.prepare(
      history: investmentHistory(accountId),
      accountId: accountId,
      cashAccountId: cashAccountId,
      instrumentId: instrumentId,
      cashBalance: '${row('accounts', cashAccountId)!['balance']}',
      type: type,
      quantity: quantity,
      pricePerUnit: pricePerUnit,
      fee: fee,
      at: at,
      description: description,
    );
  }

  String createInvestmentTrade({
    required String accountId,
    required String cashAccountId,
    required String instrumentId,
    required String type,
    required String quantity,
    required String pricePerUnit,
    required DateTime at,
    String fee = '0',
    String? description,
  }) {
    final command = previewInvestmentTrade(
      accountId: accountId,
      cashAccountId: cashAccountId,
      instrumentId: instrumentId,
      type: type,
      quantity: quantity,
      pricePerUnit: pricePerUnit,
      at: at,
      fee: fee,
      description: description,
    );
    atomic(() {
      final envelope = command.toPushItem();
      outbox.add({
        ...envelope,
        'id': const Uuid().v4(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'attempts': 0,
        'status': 'pending',
      });
      _put('investment_transactions', command.id, {
        ...envelope['payload'] as Map,
        'id': command.id,
        'created_by': userId,
        'version': '0',
      });
      _put('transactions', command.linkedTransactionId, {
        'id': command.linkedTransactionId,
        'account_id': cashAccountId,
        'type': type == 'BUY' ? 'EXPENSE' : 'INCOME',
        'amount': command.settlement.amount,
        'category_id': null,
        'investment_transaction_id': command.id,
        'transacted_at': command.transactedAt,
        'description': command.description,
        'created_by': userId,
        'version': '0',
      });
      _put('accounts', cashAccountId, {
        ...row('accounts', cashAccountId)!,
        'balance': command.cashBalanceAfter,
      });
    });
    return command.id;
  }

  void _stageTradeChange(String type, String id, dynamic payload) {
    final snapshots = state.putIfAbsent(
      'investment_command_snapshots',
      () => <String, dynamic>{},
    ) as Map;
    snapshots['$type:$id'] = {'type': type, 'id': id, 'payload': payload};
  }

  void _finishTrades() {
    final snapshots = state['investment_command_snapshots'] as Map?;
    for (final item
        in outbox
            .where((e) => _isTrade(e) && e['status'] == 'cancellation_approved')
            .toList()) {
      final receipt = _validateRecovery(item as Map, item['recovery_receipt']);
      if (receipt['status'] != 'CANCELLED') {
        throw const ApiFailure('Pembatalan belum disetujui.');
      }
      final p = item['payload'] as Map;
      final cashKey = 'accounts:${p['cash_account_id']}';
      final accountKey = 'accounts:${p['account_id']}';
      final tradeKey = 'investment_transactions:${item['entity_id']}';
      final legKey = 'transactions:${p['linked_transaction_id']}';
      if (snapshots == null ||
          ![
            cashKey,
            accountKey,
            tradeKey,
            legKey,
          ].every(snapshots.containsKey)) {
        throw const ApiFailure(
          'Rekonsiliasi pembatalan belum lengkap; antrean tetap disimpan.',
        );
      }
      for (final key in [cashKey, accountKey]) {
        final payload = snapshots[key]['payload'];
        if (payload is! Map ||
            payload['user_id'] != userId ||
            payload['deleted_at'] != null ||
            payload['id'] != snapshots[key]['id'] ||
            payload['balance'] is! String ||
            !RegExp(r'^-?\d+\.\d{2}$').hasMatch(payload['balance'] as String)) {
          throw const ApiFailure('Saldo otoritatif pembatalan tidak tersedia.');
        }
      }
      if (snapshots[tradeKey]['payload'] != null ||
          snapshots[legKey]['payload'] != null) {
        throw const ApiFailure(
          'Transaksi masih ada di server; pembatalan tidak diterapkan.',
        );
      }
      for (final key in [cashKey, accountKey, tradeKey, legKey]) {
        final snapshot = snapshots.remove(key) as Map;
        _put(
          snapshot['type'] as String,
          snapshot['id'] as String,
          _reconcileBalance(
            snapshot['type'] as String,
            snapshot['id'] as String,
            snapshot['payload'],
          ),
        );
      }
      final decisions = state.putIfAbsent(
        'investment_recovery_receipts',
        () => <String, dynamic>{},
      ) as Map;
      decisions[item['entity_id']] = Map<String, dynamic>.from(receipt);
      outbox.remove(item);
    }
    for (final item
        in outbox
            .where((e) => _isRecordCommand(e) && e['status'] == 'acknowledged')
            .toList()) {
      final keys = (item['required_snapshots'] as List).cast<String>();
      if (snapshots == null || !keys.every(snapshots.containsKey)) continue;
      for (final key in snapshots.keys.toList()) {
        final snapshot = snapshots.remove(key) as Map;
        _put(
          snapshot['type'] as String,
          snapshot['id'] as String,
          snapshot['payload'],
        );
      }
      outbox.remove(item);
    }
    for (final item
        in outbox
            .where((e) => _isTrade(e) && e['status'] == 'acknowledged')
            .toList()) {
      final p = item['payload'] as Map;
      final keys = [
        'accounts:${p['cash_account_id']}',
        'transactions:${p['linked_transaction_id']}',
        'investment_transactions:${item['entity_id']}',
      ];
      if (snapshots == null || !keys.every(snapshots.containsKey)) continue;
      // Commit all derived authoritative rows together, never page by page.
      for (final key in snapshots.keys.toList()) {
        final snapshot = snapshots.remove(key) as Map;
        _put(
          snapshot['type'] as String,
          snapshot['id'] as String,
          snapshot['payload'],
        );
      }
      outbox.remove(item);
    }
  }

  bool get hasCompleteInvestmentHistory {
    final coverage = state['investment_history_coverage'];
    return coverage is Map &&
        coverage['schema'] == 1 &&
        coverage['user_id'] == userId &&
        coverage['complete'] == true &&
        coverage['cursor'] == state['cursor'];
  }

  /// Coverage is a completed feed checkpoint, not proof of current online access.
  /// Write authorization must still be revalidated by the command path/server.
  InvestmentHistory investmentHistory(String accountId) {
    final account = row('accounts', accountId);
    final type = account == null
        ? null
        : row('account_types', account['account_type_id'] as String? ?? '');
    if (!hasCompleteInvestmentHistory ||
        account == null ||
        account['user_id'] != userId ||
        account['deleted_at'] != null ||
        type?['category'] != 'INVESTMENT' ||
        type?['deleted_at'] != null ||
        outbox.any(
          (e) =>
              (e['entity_type'] == 'accounts' && e['entity_id'] == accountId),
        )) {
      throw const ApiFailure(
        'Histori investasi belum siap atau akun tidak tersedia.',
      );
    }
    return InvestmentHistory.fromCompleteRows(
      accountId: accountId,
      rows: rows('investment_transactions')
          .where((r) => r['account_id'] == accountId),
    );
  }

  Future<void> waitForSync() async {
    await _syncing;
  }

  String get cursor => (state['cursor'] as String?) ?? '0';

  String? accountRemovalProblem(String id) =>
      _accountUseProblem(id, includeDeleted: false);

  String? accountClassificationProblem(String id) {
    final problem = _accountUseProblem(id, includeDeleted: true);
    if (problem != null) return problem;
    if (row('accounts', id)?['parent_account_id'] != null ||
        _sharedAccount(id)) {
      return 'Jenis akun hanya bisa dikoreksi untuk akun pribadi tanpa kantong atau sharing.';
    }
    return null;
  }

  String? _accountUseProblem(String id, {required bool includeDeleted}) {
    final account = row('accounts', id);
    if (account == null || account['user_id'] != userId) {
      return 'Hanya pemilik akun yang dapat mengubah atau menghapus akun.';
    }
    if (isMappedObligationAccount(id)) {
      return 'Akun terhubung ke utang/piutang. Kelola pinjamannya melalui menu Utang & Piutang.';
    }
    if (rows('accounts')
        .any((a) => a['parent_account_id'] == id && a['deleted_at'] == null)) {
      return 'Pindahkan atau hapus kantong di dalam akun ini terlebih dahulu.';
    }
    if (accountMinor(account['balance'] as String) != BigInt.zero) {
      return 'Saldo harus kosong. Koreksi transaksi yang salah terlebih dahulu.';
    }
    if (rows('transactions').any(
      (r) =>
          r['account_id'] == id && (includeDeleted || r['deleted_at'] == null),
    )) {
      return includeDeleted
          ? 'Jenis akun tidak bisa diganti setelah ada riwayat transaksi. Nama dan limit tetap bisa diedit.'
          : 'Akun masih memiliki transaksi. Koreksi atau hapus transaksi yang salah terlebih dahulu.';
    }
    if (rows('investment_transactions')
        .any((r) => r['account_id'] == id || r['cash_account_id'] == id)) {
      return 'Akun memiliki riwayat investasi dan tidak bisa dihapus atau diganti jenisnya.';
    }
    if (outbox.any((entry) {
      if (entry['entity_type'] == 'accounts') return false;
      final payload = entry['payload'] as Map?;
      final before = entry['before'] as Map?;
      return [
        payload?['account_id'],
        before?['account_id'],
        payload?['from_account_id'],
        payload?['to_account_id'],
        payload?['cash_account_id'],
      ].contains(id);
    })) {
      return 'Selesaikan sinkronisasi koreksi transaksi terlebih dahulu, lalu coba lagi.';
    }
    if (outbox.any(
      (e) =>
          e['entity_type'] == 'accounts' &&
          e['entity_id'] == id &&
          e['operation'] == 'CREATE' &&
          (e['attempts'] as int? ?? 0) > 0,
    )) {
      return 'Selesaikan sinkronisasi akun terlebih dahulu, lalu coba lagi.';
    }
    return null;
  }

  String mutate(
    String type,
    String operation,
    Map<String, dynamic>? payload, {
    String? id,
    Map<String, dynamic>? local,
    Map<String, int> balanceDelta = const {},
  }) {
    final entityId = id ?? const Uuid().v4();
    final old = row(type, entityId);
    if (type == 'accounts' && operation == 'DELETE') {
      final problem = accountRemovalProblem(entityId);
      if (problem != null) throw ApiFailure(problem);
    }
    if (type == 'accounts' && operation != 'DELETE') {
      final next = <String, dynamic>{...?old, ...?payload};
      if (old != null &&
          payload?.containsKey('is_credit_card') == true &&
          payload!['is_credit_card'] != (old['is_credit_card'] == true)) {
        final problem = accountClassificationProblem(entityId);
        if (problem != null) throw ApiFailure(problem);
      }
      if (isCreditCard('${next['parent_account_id']}')) {
        throw const ApiFailure(
          'Kartu kredit tidak dapat menjadi induk kantong.',
        );
      }
      if (next['is_credit_card'] == true) {
        final accountType = row('account_types', '${next['account_type_id']}');
        final limit = next['credit_limit'];
        if (accountType?['category'] != 'CASH' ||
            (next['currency'] ?? 'IDR') != 'IDR' ||
            (next['user_id'] ?? userId) != userId ||
            next['parent_account_id'] != null ||
            _sharedAccount(entityId) ||
            next['is_shared'] == true ||
            next['group_id'] != null ||
            rows('accounts').any((a) => a['parent_account_id'] == entityId)) {
          throw const ApiFailure(
            'Kartu harus akun CASH pribadi, IDR, tanpa kantong.',
          );
        }
        if (limit != null &&
            (limit is! String || accountMinor(limit) <= BigInt.zero)) {
          throw const ApiFailure('Limit harus positif atau tidak dilacak.');
        }
        if (operation == 'CREATE' && local?['balance'] != '0.00') {
          throw const ApiFailure('Kartu baru harus bersaldo nol.');
        }
      }
    }
    if (type == 'transactions') {
      final accountId = '${payload?['account_id'] ?? old?['account_id']}';
      if (isCreditCard(accountId) &&
          operation != 'DELETE' &&
          (payload?['type'] ?? old?['type']) != 'EXPENSE') {
        throw const ApiFailure(
          'Gunakan pengeluaran atau transfer masuk untuk kartu.',
        );
      }
    }
    if ([
          'obligations',
          'bill_occurrences',
          'obligation_events',
          'obligation_commands',
        ].contains(type) ||
        (type == 'transactions' && old?['is_obligation_settlement'] == true) ||
        (type == 'accounts' &&
            (isMappedObligationAccount(entityId) ||
                isMappedObligationAccount(
                  '${payload?['parent_account_id']}',
                ))) ||
        (type == 'transactions' &&
            [
              old?['account_id'],
              payload?['account_id'],
            ].whereType<String>().any(isMappedObligationAccount))) {
      throw const ApiFailure(
        'Gunakan modul Utang / Piutang untuk penyelesaian ini.',
      );
    }
    if (_tradeTouches(type, entityId) ||
        (type == 'transactions' &&
            [payload?['account_id'], old?['account_id']].any(
              (accountId) =>
                  accountId != null && _tradeTouches('accounts', '$accountId'),
            ))) {
      throw const ApiFailure('Perintah investasi masih menunggu rekonsiliasi.');
    }
    // Settlement DTOs deliberately expose no private investment relation.
    // Like the backend, treat category-null server ledger rows as derived.
    if (type == 'transactions' &&
        old != null &&
        old.containsKey('category_id') &&
        old['category_id'] == null) {
      throw const ApiFailure(
        'Transaksi turunan tidak dapat diubah atau dihapus secara langsung.',
      );
    }
    if (type == 'investment_transactions' ||
        (type == 'transactions' &&
            (payload?['linked_transaction_id'] != null ||
                old?['investment_transaction_id'] != null ||
                payload?['type'] == 'INVESTMENT_BUY' ||
                payload?['type'] == 'INVESTMENT_SELL'))) {
      throw const ApiFailure(
        'Sinkronisasi transaksi investasi belum tersedia.',
      );
    }
    if (type == 'transactions' &&
        (payload?['type'] == 'TRANSFER' ||
            old?['type'] == 'TRANSFER' ||
            old?['transfer_id'] != null)) {
      throw const ApiFailure('Gunakan perintah transfer atomik.');
    }
    final existingOutboxIndex = outbox.indexWhere(
      (e) => e['entity_type'] == type && e['entity_id'] == entityId,
    );
    if (existingOutboxIndex != -1) {
      final existing = outbox[existingOutboxIndex] as Map;
      if (operation == 'DELETE') {
        if (existing['operation'] == 'CREATE') {
          // The entity was created locally and never saved/accepted on server.
          // Deleting drops the uncommitted/rejected CREATE mutation, deletes local record,
          // and applies balanceDelta (reverting local balance changes).
          atomic(() {
            outbox.removeAt(existingOutboxIndex);
            _put(type, entityId, null);
            for (final entry in balanceDelta.entries) {
              final account = row('accounts', entry.key);
              if (account != null) {
                final parts = (account['balance'] as String).split('.');
                if (parts.length > 1 && int.parse(parts[1]) != 0) {
                  throw const ApiFailure(
                    'Saldo pecahan Rupiah belum didukung.',
                  );
                }
                _put('accounts', entry.key, {
                  ...account,
                  'balance':
                      '${BigInt.parse(parts[0]) + BigInt.from(entry.value)}.00',
                });
              }
            }
          });
          return entityId;
        } else if (existing['operation'] == 'UPDATE') {
          // Replace pending/rejected UPDATE with a DELETE mutation.
          atomic(() {
            outbox.removeAt(existingOutboxIndex);
            outbox.add({
              'id': const Uuid().v4(),
              'entity_type': type,
              'entity_id': entityId,
              'operation': 'DELETE',
              'payload': null,
              'client_version':
                  existing['client_version'] ?? old?['version'] ?? '0',
              'created_at': DateTime.now().toUtc().toIso8601String(),
              'attempts': 0,
              'status': 'pending',
              'balance_delta': balanceDelta,
              'before': old,
            });
            _put(type, entityId, null);
            for (final entry in balanceDelta.entries) {
              final account = row('accounts', entry.key);
              if (account != null) {
                final parts = (account['balance'] as String).split('.');
                if (parts.length > 1 && int.parse(parts[1]) != 0) {
                  throw const ApiFailure(
                    'Saldo pecahan Rupiah belum didukung.',
                  );
                }
                _put('accounts', entry.key, {
                  ...account,
                  'balance':
                      '${BigInt.parse(parts[0]) + BigInt.from(entry.value)}.00',
                });
              }
            }
          });
          return entityId;
        }
      }
      throw const ApiFailure(
        'Sinkronkan perubahan sebelumnya terlebih dahulu.',
      );
    }
    if (operation != 'CREATE' && old == null) {
      throw const ApiFailure('Data tidak ditemukan.');
    }
    atomic(() {
      outbox.add({
        'id': const Uuid().v4(),
        'entity_type': type,
        'entity_id': entityId,
        'operation': operation,
        'payload': payload,
        'client_version': operation == 'CREATE' ? '0' : old!['version'],
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'attempts': 0,
        'status': 'pending',
        'balance_delta': balanceDelta,
        'before': old,
      });
      _put(
        type,
        entityId,
        operation == 'DELETE'
            ? null
            : {
                ...?old,
                ...?payload,
                ...?local,
                'id': entityId,
                'user_id': old?['user_id'] ?? userId,
                'version': old?['version'] ?? '0',
              },
      );
      for (final entry in balanceDelta.entries) {
        final account = row('accounts', entry.key)!;
        final parts = (account['balance'] as String).split('.');
        if (parts.length > 1 && int.parse(parts[1]) != 0) {
          throw const ApiFailure('Saldo pecahan Rupiah belum didukung.');
        }
        _put('accounts', entry.key, {
          ...account,
          'balance': '${BigInt.parse(parts[0]) + BigInt.from(entry.value)}.00',
        });
      }
    });
    return entityId;
  }

  /// Persist the push-only command and both optimistic ledgers in one commit.
  /// The presentation layer supports whole Rupiah within JS's safe integer range.
  String createTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    String? description,
  }) {
    const max = 9007199254740991;
    final from = row('accounts', fromAccountId);
    final to = row('accounts', toAccountId);
    final note = description?.trim();
    if (isMappedObligationAccount(fromAccountId) ||
        isMappedObligationAccount(toAccountId)) {
      throw const ApiFailure(
        'Akun terikat pinjaman; gunakan modul Utang / Piutang.',
      );
    }
    if (_tradeTouches('accounts', fromAccountId) ||
        _tradeTouches('accounts', toAccountId) ||
        fromAccountId == toAccountId ||
        from == null ||
        to == null ||
        amount <= 0 ||
        amount > max ||
        (note?.length ?? 0) > 5000) {
      throw const ApiFailure('Pilih dua akun berbeda dan nominal yang valid.');
    }
    if (isCreditCard(fromAccountId)) {
      throw const ApiFailure('Kartu kredit bukan sumber dana transfer.');
    }
    if (isCreditCard(toAccountId)) {
      final sourceType = row('account_types', '${from['account_type_id']}');
      if (from['user_id'] != userId ||
          to['user_id'] != userId ||
          sourceType?['category'] != 'CASH' ||
          _sharedAccount(fromAccountId) ||
          _sharedAccount(toAccountId) ||
          rows('accounts').any(
            (a) =>
                a['parent_account_id'] == fromAccountId ||
                a['parent_account_id'] == toAccountId,
          )) {
        throw const ApiFailure(
          'Pilih sumber bank pribadi milik pemilik kartu.',
        );
      }
    }
    final balances = <String, String>{};
    for (final account in [from, to]) {
      if (account['deleted_at'] != null || account['currency'] != 'IDR') {
        throw const ApiFailure('Transfer membutuhkan dua akun IDR aktif.');
      }
      final text = '${account['balance']}';
      if (!RegExp(r'^-?\d+(?:\.00)?$').hasMatch(text)) {
        throw const ApiFailure('Saldo pecahan Rupiah belum didukung.');
      }
      final balance =
          BigInt.parse(text.split('.').first) +
          BigInt.from(account == from ? -amount : amount);
      if (balance.abs() > BigInt.from(max)) {
        throw const ApiFailure('Saldo melampaui batas presisi aman.');
      }
      balances[account['id'] as String] = '$balance.00';
    }
    final id = const Uuid().v4();
    final fromId = const Uuid().v4();
    final toId = const Uuid().v4();
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      date.millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();
    final payload = <String, dynamic>{
      'from_account_id': fromAccountId,
      'to_account_id': toAccountId,
      'from_transaction_id': fromId,
      'to_transaction_id': toId,
      'amount': '$amount.00',
      'transacted_at': timestamp,
      'description': note == null || note.isEmpty ? null : note,
    };
    atomic(() {
      mutate('transfers', 'CREATE', payload, id: id);
      for (final leg in [
        (fromId, fromAccountId, '-$amount.00'),
        (toId, toAccountId, '$amount.00'),
      ]) {
        _put('transactions', leg.$1, {
          'id': leg.$1,
          'account_id': leg.$2,
          'amount': leg.$3,
          'type': 'TRANSFER',
          'category_id': null,
          'transfer_id': id,
          'transacted_at': timestamp,
          'description': payload['description'],
          'created_by': userId,
          'version': '0',
        });
      }
      for (final account in [from, to]) {
        _put('accounts', account['id'] as String, {
          ...account,
          'balance': balances[account['id']],
        });
      }
    });
    return id;
  }

  int _parseRupiah(dynamic value) {
    final text = value?.toString() ?? '0';
    if (text.isEmpty) return 0;
    if (!RegExp(r'^-?\d+(?:\.00)?$').hasMatch(text)) {
      throw const ApiFailure('Saldo pecahan Rupiah belum didukung.');
    }
    return int.parse(text.split('.').first);
  }

  void deleteTransfer(String transferId) {
    const max = 9007199254740991;
    final transfer = row('transfers', transferId);
    final outboxIndex = outbox.indexWhere(
      (e) => e['entity_type'] == 'transfers' && e['entity_id'] == transferId,
    );
    final existingOutbox =
        outboxIndex != -1 ? (outbox[outboxIndex] as Map) : null;
    final legs = rows(
      'transactions',
    ).where((r) => r['transfer_id'] == transferId).toList();
    final existingPayload = existingOutbox?['payload'] as Map?;

    final fromAccountId =
        transfer?['from_account_id'] ??
        existingPayload?['from_account_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) < 0).firstOrNull?['account_id'];
    final toAccountId =
        transfer?['to_account_id'] ??
        existingPayload?['to_account_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) > 0).firstOrNull?['account_id'];

    if (fromAccountId == null || toAccountId == null) {
      throw const ApiFailure('Transfer tidak ditemukan.');
    }

    if (_tradeTouches('accounts', fromAccountId) ||
        _tradeTouches('accounts', toAccountId)) {
      throw const ApiFailure(
        'Transaksi akun sedang dalam proses sinkronisasi investasi.',
      );
    }

    final rawAmount =
        transfer?['amount'] ??
        existingPayload?['amount'] ??
        legs.firstOrNull?['amount'];
    if (rawAmount == null) {
      throw const ApiFailure('Data transfer tidak lengkap.');
    }
    final amount = _parseRupiah(rawAmount).abs();

    final from = row('accounts', fromAccountId);
    final to = row('accounts', toAccountId);
    if (from == null || to == null) {
      throw const ApiFailure('Akun transfer tidak ditemukan.');
    }

    final balances = <String, String>{};
    for (final account in [from, to]) {
      final text = '${account['balance']}';
      if (!RegExp(r'^-?\d+(?:\.00)?$').hasMatch(text)) {
        throw const ApiFailure('Saldo pecahan Rupiah belum didukung.');
      }
      final balance =
          BigInt.parse(text.split('.').first) +
          BigInt.from(account == from ? amount : -amount);
      if (balance.abs() > BigInt.from(max)) {
        throw const ApiFailure('Saldo melampaui batas presisi aman.');
      }
      balances[account['id'] as String] = '$balance.00';
    }

    final fromId =
        transfer?['from_transaction_id'] ??
        existingPayload?['from_transaction_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) < 0).firstOrNull?['id'];
    final toId =
        transfer?['to_transaction_id'] ??
        existingPayload?['to_transaction_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) > 0).firstOrNull?['id'];

    final oldVersion =
        transfer?['version'] ??
        legs.firstOrNull?['version'] ??
        '0';

    atomic(() {
      if (existingOutbox != null) {
        if (existingOutbox['operation'] == 'CREATE') {
          outbox.removeAt(outboxIndex);
          _put('transfers', transferId, null);
        } else {
          outbox.removeAt(outboxIndex);
          outbox.add({
            'id': const Uuid().v4(),
            'entity_type': 'transfers',
            'entity_id': transferId,
            'operation': 'DELETE',
            'payload': {
              'from_account_id': fromAccountId,
              'to_account_id': toAccountId,
            },
            'client_version':
                existingOutbox['client_version'] ?? oldVersion,
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'attempts': 0,
            'status': 'pending',
            'balance_delta': {fromAccountId: amount, toAccountId: -amount},
            'before': transfer,
          });
          _put('transfers', transferId, null);
        }
      } else {
        outbox.add({
          'id': const Uuid().v4(),
          'entity_type': 'transfers',
          'entity_id': transferId,
          'operation': 'DELETE',
          'payload': {
            'from_account_id': fromAccountId,
            'to_account_id': toAccountId,
          },
          'client_version': oldVersion,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'attempts': 0,
          'status': 'pending',
          'balance_delta': {fromAccountId: amount, toAccountId: -amount},
          'before': transfer,
        });
        _put('transfers', transferId, null);
      }

      if (fromId != null) _put('transactions', fromId as String, null);
      if (toId != null) _put('transactions', toId as String, null);
      for (final leg in legs) {
        _put('transactions', leg['id'] as String, null);
      }

      for (final account in [from, to]) {
        _put('accounts', account['id'] as String, {
          ...account,
          'balance': balances[account['id']],
        });
      }
    });
  }

  void updateTransfer({
    required String transferId,
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    String? description,
  }) {
    const max = 9007199254740991;
    final transfer = row('transfers', transferId);
    final outboxIndex = outbox.indexWhere(
      (e) => e['entity_type'] == 'transfers' && e['entity_id'] == transferId,
    );
    final existingOutbox =
        outboxIndex != -1 ? (outbox[outboxIndex] as Map) : null;
    final legs = rows(
      'transactions',
    ).where((r) => r['transfer_id'] == transferId).toList();
    final existingPayload = existingOutbox?['payload'] as Map?;

    final oldFromAccountId =
        transfer?['from_account_id'] ??
        existingPayload?['from_account_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) < 0).firstOrNull?['account_id'];
    final oldToAccountId =
        transfer?['to_account_id'] ??
        existingPayload?['to_account_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) > 0).firstOrNull?['account_id'];

    if (oldFromAccountId == null || oldToAccountId == null) {
      throw const ApiFailure('Transfer tidak ditemukan.');
    }

    final rawOldAmount =
        transfer?['amount'] ??
        existingPayload?['amount'] ??
        legs.firstOrNull?['amount'];
    if (rawOldAmount == null) {
      throw const ApiFailure('Data transfer tidak lengkap.');
    }
    final oldAmount = _parseRupiah(rawOldAmount).abs();

    final from = row('accounts', fromAccountId);
    final to = row('accounts', toAccountId);
    final note = description?.trim();

    if (isMappedObligationAccount(fromAccountId) ||
        isMappedObligationAccount(toAccountId) ||
        isMappedObligationAccount(oldFromAccountId) ||
        isMappedObligationAccount(oldToAccountId)) {
      throw const ApiFailure(
        'Akun terikat pinjaman; gunakan modul Utang / Piutang.',
      );
    }

    if (_tradeTouches('accounts', fromAccountId) ||
        _tradeTouches('accounts', toAccountId) ||
        _tradeTouches('accounts', oldFromAccountId) ||
        _tradeTouches('accounts', oldToAccountId) ||
        fromAccountId == toAccountId ||
        from == null ||
        to == null ||
        amount <= 0 ||
        amount > max ||
        (note?.length ?? 0) > 5000) {
      throw const ApiFailure('Pilih dua akun berbeda dan nominal yang valid.');
    }

    if (isCreditCard(fromAccountId)) {
      throw const ApiFailure('Kartu kredit bukan sumber dana transfer.');
    }

    if (isCreditCard(toAccountId)) {
      final sourceType = row('account_types', '${from['account_type_id']}');
      if (from['user_id'] != userId ||
          to['user_id'] != userId ||
          sourceType?['category'] != 'CASH' ||
          _sharedAccount(fromAccountId) ||
          _sharedAccount(toAccountId) ||
          rows('accounts').any(
            (a) =>
                a['parent_account_id'] == fromAccountId ||
                a['parent_account_id'] == toAccountId,
          )) {
        throw const ApiFailure(
          'Pilih sumber bank pribadi milik pemilik kartu.',
        );
      }
    }

    final affectedAccountIds = {
      oldFromAccountId,
      oldToAccountId,
      fromAccountId,
      toAccountId,
    };
    final affectedAccounts = <String, Map<String, dynamic>>{};
    for (final accId in affectedAccountIds) {
      final acc = row('accounts', accId);
      if (acc == null ||
          acc['deleted_at'] != null ||
          acc['currency'] != 'IDR') {
        throw const ApiFailure('Transfer membutuhkan akun IDR aktif.');
      }
      affectedAccounts[accId] = acc;
    }

    final deltas = <String, BigInt>{};
    void addDelta(String accId, int delta) {
      deltas[accId] = (deltas[accId] ?? BigInt.zero) + BigInt.from(delta);
    }

    // Revert old transfer balances
    addDelta(oldFromAccountId, oldAmount);
    addDelta(oldToAccountId, -oldAmount);
    // Apply new transfer balances
    addDelta(fromAccountId, -amount);
    addDelta(toAccountId, amount);

    final newBalances = <String, String>{};
    for (final entry in deltas.entries) {
      final accId = entry.key;
      final delta = entry.value;
      final acc = affectedAccounts[accId]!;
      final text = '${acc['balance']}';
      if (!RegExp(r'^-?\d+(?:\.00)?$').hasMatch(text)) {
        throw const ApiFailure('Saldo pecahan Rupiah belum didukung.');
      }
      final newBal = BigInt.parse(text.split('.').first) + delta;
      if (newBal.abs() > BigInt.from(max)) {
        throw const ApiFailure('Saldo melampaui batas presisi aman.');
      }
      newBalances[accId] = '$newBal.00';
    }

    final fromId =
        transfer?['from_transaction_id'] ??
        existingPayload?['from_transaction_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) < 0).firstOrNull?['id'] ??
        const Uuid().v4();
    final toId =
        transfer?['to_transaction_id'] ??
        existingPayload?['to_transaction_id'] ??
        legs.where((l) => _parseRupiah(l['amount']) > 0).firstOrNull?['id'] ??
        const Uuid().v4();

    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      date.millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();

    final newPayload = <String, dynamic>{
      'from_account_id': fromAccountId,
      'to_account_id': toAccountId,
      'from_transaction_id': fromId,
      'to_transaction_id': toId,
      'amount': '$amount.00',
      'transacted_at': timestamp,
      'description': note == null || note.isEmpty ? null : note,
    };

    final oldVersion =
        transfer?['version'] ?? legs.firstOrNull?['version'] ?? '0';

    atomic(() {
      if (existingOutbox != null) {
        if (existingOutbox['operation'] == 'CREATE') {
          existingOutbox['payload'] = newPayload;
          existingOutbox['status'] = 'pending';
          existingOutbox['attempts'] = 0;
          existingOutbox['error'] = null;
        } else {
          outbox.removeAt(outboxIndex);
          outbox.add({
            'id': const Uuid().v4(),
            'entity_type': 'transfers',
            'entity_id': transferId,
            'operation': 'UPDATE',
            'payload': newPayload,
            'client_version':
                existingOutbox['client_version'] ?? oldVersion,
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'attempts': 0,
            'status': 'pending',
            'balance_delta': deltas.map((k, v) => MapEntry(k, v.toInt())),
            'before': transfer,
          });
        }
      } else {
        outbox.add({
          'id': const Uuid().v4(),
          'entity_type': 'transfers',
          'entity_id': transferId,
          'operation': 'UPDATE',
          'payload': newPayload,
          'client_version': oldVersion,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'attempts': 0,
          'status': 'pending',
          'balance_delta': deltas.map((k, v) => MapEntry(k, v.toInt())),
          'before': transfer,
        });
      }

      _put('transfers', transferId, {
        ...?transfer,
        ...newPayload,
        'id': transferId,
        'user_id': transfer?['user_id'] ?? userId,
        'version': oldVersion,
      });

      final oldFromLeg =
          legs.where((l) => _parseRupiah(l['amount']) < 0).firstOrNull;
      final oldToLeg =
          legs.where((l) => _parseRupiah(l['amount']) > 0).firstOrNull;

      _put('transactions', fromId as String, {
        'id': fromId,
        'account_id': fromAccountId,
        'amount': '-$amount.00',
        'type': 'TRANSFER',
        'category_id': null,
        'transfer_id': transferId,
        'transacted_at': timestamp,
        'description': newPayload['description'],
        'created_by': oldFromLeg?['created_by'] ?? userId,
        'version': oldFromLeg?['version'] ?? '0',
      });

      _put('transactions', toId as String, {
        'id': toId,
        'account_id': toAccountId,
        'amount': '$amount.00',
        'type': 'TRANSFER',
        'category_id': null,
        'transfer_id': transferId,
        'transacted_at': timestamp,
        'description': newPayload['description'],
        'created_by': oldToLeg?['created_by'] ?? userId,
        'version': oldToLeg?['version'] ?? '0',
      });

      for (final entry in newBalances.entries) {
        final acc = affectedAccounts[entry.key]!;
        _put('accounts', entry.key, {
          ...acc,
          'balance': entry.value,
        });
      }
    });
  }

  bool _transferTouches(String accountId) => outbox.any(
    (item) =>
        item['entity_type'] == 'transfers' &&
        item['payload'] is Map &&
        (item['payload']['from_account_id'] == accountId ||
            item['payload']['to_account_id'] == accountId),
  );

  bool _pendingLeg(String id) => outbox.any(
    (item) =>
        item['entity_type'] == 'transfers' &&
        item['payload'] is Map &&
        (item['payload']['from_transaction_id'] == id ||
            item['payload']['to_transaction_id'] == id),
  );

  HouseholdCategoryReport? cachedCategoryReport(String groupId, String period) {
    validateReportPeriod(period);
    final cached = row('household_category_reports:$groupId', period);
    if (cached == null) return null;
    return HouseholdCategoryReport.fromJson(
      Map<String, dynamic>.from(cached['report'] as Map),
      period,
      DateTime.parse(cached['fetched_at'] as String),
    );
  }

  Future<HouseholdCategoryReport> fetchCategoryReport(
    String groupId,
    String period, {
    required bool Function() isCurrent,
  }) async {
    validateReportPeriod(period);
    await requireOnline();
    final data = await client.request(
      'GET',
      '/groups/$groupId/category-report',
      query: {'period': period},
    );
    final payload = Map<String, dynamic>.from(data as Map);
    final fetchedAt = DateTime.now().toUtc();
    final report = HouseholdCategoryReport.fromJson(payload, period, fetchedAt);
    if (isCurrent() && !offline) {
      atomic(
        () => _put('household_category_reports:$groupId', period, {
          'report': payload,
          'fetched_at': fetchedAt.toIso8601String(),
        }),
      );
    }
    return report;
  }

  Future<void> requireOnline() async {
    if (offline) {
      throw const ApiFailure('Tindakan ini membutuhkan koneksi internet.');
    }
  }

  BudgetSaveRecord saveBudgetLocal({
    required String id,
    required String categoryId,
    required int allocatedAmount,
    String periodType = 'MONTHLY',
    String? anchorDate,
  }) {
    if (allocatedAmount <= 0) {
      throw const ApiFailure('Nominal budget harus lebih dari Rp 0.');
    }
    final existing =
        row('budgets', id) ??
        rows('budgets')
            .where(
              (b) =>
                  b['deleted_at'] == null &&
                  b['category_id'] == categoryId &&
                  b['period_type'] == periodType,
            )
            .firstOrNull;
    final activeExisting =
        existing != null && existing['deleted_at'] == null ? existing : null;
    final budgetId = activeExisting?['id'] as String? ?? id;
    final now = DateTime.now().toUtc();
    final effectiveAnchor =
        anchorDate ??
        (activeExisting?['anchor_date'] as String?) ??
        now.toIso8601String().substring(0, 10);

    final record = <String, dynamic>{
      ...?activeExisting,
      'id': budgetId,
      'category_id': categoryId,
      'anchor_date': effectiveAnchor,
      'period_type': periodType,
      'current_amount': '$allocatedAmount.00',
      'deleted_at': null,
      'sync_status': 'pending',
      'updated_at': now.toIso8601String(),
    };

    atomic(() {
      _put('budgets', budgetId, record);
    });

    return BudgetSaveRecord(
      id: budgetId,
      categoryId: categoryId,
      anchorDate: effectiveAnchor,
      periodType: periodType,
      allocatedAmount: allocatedAmount,
    );
  }

  void markBudgetSynced(String id) {
    final b = row('budgets', id);
    if (b != null) {
      atomic(() {
        _put('budgets', id, {...b, 'sync_status': 'synced'});
      });
    }
  }

  void deleteBudgetLocal(String id) {
    final b = row('budgets', id);
    if (b == null) return;
    final now = DateTime.now().toUtc().toIso8601String();
    atomic(() {
      _put('budgets', id, {
        ...b,
        'deleted_at': now,
        'sync_status': 'pending_delete',
        'updated_at': now,
      });
    });
  }

  Future<void> syncPendingBudgets() async {
    final pendingDeletes = rows('budgets')
        .where((b) => b['sync_status'] == 'pending_delete')
        .toList();
    for (final b in pendingDeletes) {
      final id = b['id'] as String;
      try {
        await writeOnline('DELETE', '/budgets/$id', const {});
        markBudgetSynced(id);
      } on ApiFailure catch (e) {
        if (e.statusCode == 404) {
          markBudgetSynced(id);
        }
      } catch (_) {
        // Leave pending_delete for future sync
      }
    }

    final pending = rows('budgets')
        .where((b) => b['sync_status'] == 'pending' && b['deleted_at'] == null)
        .toList();
    for (final b in pending) {
      final id = b['id'] as String;
      final rawAmount = b['current_amount'];
      final amount =
          int.tryParse('$rawAmount'.split('.').first) ??
          (rawAmount is num ? rawAmount.toInt() : rawAmount);
      final categoryId = b['category_id'] as String;
      final anchorDate = b['anchor_date'] as String;
      final periodType = b['period_type'] as String;
      try {
        await writeOnline('POST', '/budgets', {
          'category_id': categoryId,
          'amount': amount,
          'anchor_date': anchorDate,
          'period_type': periodType,
        });
        markBudgetSynced(id);
      } catch (_) {
        try {
          await writeOnline('PATCH', '/budgets/$id', {'amount': amount});
          markBudgetSynced(id);
        } catch (_) {
          // Leave pending for future sync
        }
      }
    }
  }

  Future<dynamic> writeOnline(
    String method,
    String path,
    Map<String, dynamic> body,
  ) async {
    if (path.split('?').first.replaceAll(RegExp(r'/+$'), '') ==
        '/investment-transactions') {
      throw const ApiFailure(
        'Sinkronisasi transaksi investasi belum tersedia.',
      );
    }
    await requireOnline();
    return client.request(method, path, body: body);
  }

  /// Idempotent device registration with real device model & OS metadata.
  Future<String> registerCurrentDevice() async {
    var deviceId = state['device_id'] as String?;
    if (deviceId == null) {
      deviceId = const Uuid().v4();
      atomic(() {
        state['device_id'] = deviceId;
      });
    }
    final deviceName = await DeviceInfoService.resolveDeviceName();
    await client.request(
      'POST',
      '/devices',
      body: {
        'id': deviceId,
        'name': deviceName,
        'platform': kIsWeb
            ? 'Web'
            : defaultTargetPlatform == TargetPlatform.iOS
            ? 'iOS'
            : 'Android',
        'app_version': const String.fromEnvironment(
          'FLUTTER_BUILD_NAME',
          defaultValue: '1.0.0',
        ),
      },
    );
    return deviceId;
  }

  Future<void> sync({void Function()? onProgress}) {
    if (_syncing != null) return _syncing!;
    final future = _runSync(onProgress: onProgress);
    _syncing = future;
    return future.whenComplete(() {
      _syncing = null;
    });
  }

  Future<void> _runSync({void Function()? onProgress}) async {
    await requireOnline();
    final startedWithGoals = state['goal_history_coverage'] is Map;
    final startedWithEmergencyPlan = state['emergency_plan_coverage'] is Map;
    final startedWithBills = state['bill_history_coverage'] is Map;
    atomic(() {
      final billCoverage = state['bill_history_coverage'];
      if (billCoverage is Map &&
          (billCoverage['schema'] != 1 ||
              billCoverage['user_id'] != userId ||
              billCoverage['cursor'] != state['cursor'] ||
              billCoverage['replay_required'] == true)) {
        // A checkpoint at the current cursor already includes bill history.
        // Resume an interrupted/429 pull there instead of replaying page zero.
        state['cursor'] = '0';
      }
      final emergencyCoverage = state['emergency_plan_coverage'];
      if (emergencyCoverage is Map && emergencyCoverage['complete'] != true) {
        state['cursor'] = '0';
      }
      final goalCoverage = state['goal_history_coverage'];
      if (goalCoverage is Map && goalCoverage['complete'] != true) {
        state['cursor'] = '0';
      }
      if (outbox.any(
        (e) =>
            (_isTrade(e) || _isRecordCommand(e)) &&
            ['acknowledged', 'cancellation_approved'].contains(e['status']),
      )) {
        state['cursor'] = '0';
        state.remove('investment_command_snapshots');
      }
      final coverage = state['investment_history_coverage'];
      final debtCoverage = state['obligation_history_coverage'];
      if (debtCoverage is! Map ||
          debtCoverage['schema'] != 1 ||
          debtCoverage['user_id'] != userId ||
          debtCoverage['cursor'] != state['cursor']) {
        state['cursor'] = '0';
      }
      // Legacy cursors do not prove the investment feed was ever bootstrapped.
      if (coverage is! Map ||
          coverage['schema'] != 1 ||
          coverage['user_id'] != userId ||
          coverage['cursor'] != state['cursor']) {
        state['cursor'] = '0';
      }
      state['investment_history_coverage'] = {
        'schema': 1,
        'user_id': userId,
        'complete': false,
        'cursor': state['cursor'],
      };
      state['obligation_history_coverage'] = {
        'schema': 1,
        'user_id': userId,
        'complete': false,
        'cursor': state['cursor'],
      };
    });
    final deviceId = await registerCurrentDevice();
    await _pollInvestmentRecoveries(deviceId);
    // Catalog failure must not prevent ledger pulls or unrelated commands.
    try {
      await syncInvestmentCatalog();
    } catch (_) {}
    try {
      await syncPendingBudgets();
    } catch (_) {}
    final attempted = <String>{};
    while (true) {
      await requireOnline();
      final pending = outbox
          .where((e) {
            if (e['status'] != 'pending' || attempted.contains(e['id'])) {
              return false;
            }
            if (_isTrade(e)) {
              if (e['recovery_requested'] == true) return false;
              final p = e['payload'] as Map;
              if (outbox.any(
                (d) =>
                    d != e &&
                    ((d['entity_type'] == 'accounts' &&
                            [
                              p['account_id'],
                              p['cash_account_id'],
                            ].contains(d['entity_id'])) ||
                        (d['entity_type'] == 'instruments' &&
                            d['entity_id'] == p['instrument_id'])),
              )) {
                return false;
              }
            }
            if (e['entity_type'] == 'transfers') {
              final payload = e['payload'] as Map?;
              if (payload != null &&
                  outbox.any(
                    (dependency) =>
                        dependency['entity_type'] == 'accounts' &&
                        [
                          payload['from_account_id'],
                          payload['to_account_id'],
                        ].contains(dependency['entity_id']),
                  )) {
                return false;
              }
            }
            if (e['entity_type'] == 'goal_allocations') {
              final goalId =
                  (e['payload'] as Map?)?['goal_id'] ??
                  row('goal_allocations', '${e['entity_id']}')?['goal_id'];
              if (outbox.any(
                (d) => d['entity_type'] == 'goals' && d['entity_id'] == goalId,
              )) {
                return false;
              }
            }
            if (e['entity_type'] == 'emergency_plans') {
              final payload = e['payload'] as Map?;
              if (outbox.any(
                (d) =>
                    d != e &&
                    ((d['entity_type'] == 'goals' &&
                            d['entity_id'] == payload?['goal_id']) ||
                        (d['entity_type'] == 'accounts' &&
                            (payload?['account_ids'] as List? ?? const [])
                                .contains(d['entity_id'])) ||
                        (d['entity_type'] == 'categories' &&
                            (payload?['category_ids'] as List? ?? const [])
                                .contains(d['entity_id']))),
              )) {
                return false;
              }
            }
            final categoryId = (e['payload'] as Map?)?['category_id'];
            return categoryId == null ||
                !outbox.any(
                  (dependency) =>
                      dependency['entity_type'] == 'categories' &&
                      dependency['entity_id'] == categoryId,
                );
          })
          .take(100)
          .toList();
      if (pending.isEmpty) break;
      attempted.addAll(pending.map((e) => e['id'] as String));
      dynamic response;
      try {
        response = await client.request(
          'POST',
          '/sync/push',
          body: {
            'device_id': deviceId,
            'items': pending
                .map(
                  (e) => {
                    'entity_type':
                        _isRecordCommand(e) &&
                            e['cancellation_requested'] == true
                        ? (e['entity_type'] == 'bill_commands'
                              ? 'bill_cancellations'
                              : 'obligation_cancellations')
                        : e['entity_type'],
                    'entity_id': e['entity_id'],
                    'operation': e['operation'],
                    'payload': e['payload'],
                    'client_version': e['client_version'],
                  },
                )
                .toList(),
          },
        );
      } catch (error) {
        atomic(() {
          for (final item in pending) {
            item['attempts'] = (item['attempts'] as int) + 1;
            item['error'] = error.toString();
          }
        });
        rethrow;
      }
      atomic(() {
        final seen = <int>{};
        for (final result in response['results'] as List) {
          final index = result['index'] as int;
          if (index < 0 ||
              index >= pending.length ||
              !seen.add(index) ||
              !['applied', 'conflict', 'rejected'].contains(result['status'])) {
            throw const ApiFailure('Respons sinkronisasi tidak valid.');
          }
          final item = pending[index] as Map;
          if ((result['entity_id'] != null &&
                  result['entity_id'] != item['entity_id']) ||
              ((item['entity_type'] == 'transfers' ||
                      _isTrade(item) ||
                      _isRecordCommand(item)) &&
                  result['status'] == 'applied' &&
                  result['entity_id'] != item['entity_id'])) {
            throw const ApiFailure(
              'Identitas respons sinkronisasi tidak valid.',
            );
          }
          if (result['status'] == 'applied') {
            if (_isTrade(item) || _isRecordCommand(item)) {
              item['status'] = 'acknowledged';
              // Discard pre-ack staging; only a fresh complete replay can settle.
              state.remove('investment_command_snapshots');
              // Replay from zero: an earlier pull may have consumed only some
              // command events after a lost push acknowledgement.
              state['cursor'] = '0';
              continue;
            }
            if (item['entity_type'] == 'transfers') {
              // Pull pages may have advanced past deferred account events while
              // the command was unresolved. Replay the feed after acknowledgement.
              state['cursor'] = '0';
              if (item['operation'] == 'DELETE') {
                _put('transfers', item['entity_id'] as String, null);
              } else {
                _put(
                  'transfers',
                  item['entity_id'] as String,
                  result['server_data'] ??
                      row('transfers', item['entity_id'] as String),
                );
              }
            }
            outbox.remove(item);
            final deferred = state['transfer_account_snapshots'] as Map?;
            for (final id in deferred?.keys.toList() ?? <dynamic>[]) {
              if (!_transferTouches(id as String)) {
                _put(
                  'accounts',
                  id,
                  _reconcileBalance('accounts', id, deferred![id]),
                );
                deferred.remove(id);
              }
            }
          } else {
            item['status'] = result['status'];
            item['server_data'] = result['server_data'];
            item['error'] = result['message'] ?? 'Perubahan ditolak.';
            item['attempts'] = (item['attempts'] as int) + 1;
          }
        }
        if (seen.length != pending.length) {
          throw const ApiFailure('Respons sinkronisasi tidak lengkap.');
        }
      });
    }
    var replayedAheadCursor = false;
    while (true) {
      await requireOnline();
      final compact = _compactPullSupported != false;
      dynamic response;
      try {
        response = await client.request(
          'GET',
          '/sync/pull',
          query: {
            'device_id': deviceId,
            'since_version': state['cursor'],
            'limit': 100,
            if (compact) 'compact': 'true',
          },
        );
        if (compact) _compactPullSupported = true;
      } on ApiFailure catch (error) {
        if (error.code == 'SYNC_CURSOR_AHEAD' &&
            error.statusCode == 422 &&
            !replayedAheadCursor &&
            state['cursor'] != '0') {
          atomic(() {
            // Restart only delivery progress. Keep financial rows, command IDs,
            // outbox and optimistic balances; pull never resubmits those writes.
            state['cursor'] = '0';
            state.remove('investment_command_snapshots');
            for (final key in [
              'investment_history_coverage',
              'obligation_history_coverage',
              'bill_history_coverage',
              'goal_history_coverage',
              'emergency_plan_coverage',
            ]) {
              final coverage = state[key];
              if (coverage is Map) {
                state[key] = {...coverage, 'complete': false, 'cursor': '0'};
              }
            }
          });
          replayedAheadCursor = true;
          onProgress?.call();
          continue;
        }
        // Older strict servers reject the additive query flag. Retry the same
        // cursor once in legacy mode; other failures retain normal retry policy.
        if (compact &&
            _compactPullSupported == null &&
            error.statusCode == 422 &&
            error.code != 'SYNC_CURSOR_AHEAD') {
          _compactPullSupported = false;
          continue;
        }
        rethrow;
      }
      final next = response['next_version'];
      final more = response['has_more'];
      if (next is! String ||
          !RegExp(r'^(0|[1-9]\d*)$').hasMatch(next) ||
          more is! bool ||
          response['changes'] is! List ||
          BigInt.parse(next) < BigInt.parse(state['cursor'] as String) ||
          (more && next == state['cursor'])) {
        throw const ApiFailure('Halaman sinkronisasi tidak valid.');
      }
      atomic(() {
        for (final change in response['changes'] as List) {
          final type = change['entity_type'] as String;
          final id = change['entity_id'] as String;
          if (_tradeTouches(type, id)) {
            _stageTradeChange(
              type,
              id,
              change['operation'] == 'DELETE' ? null : change['payload'],
            );
            continue;
          }
          // A lost push response may mean the command already committed. Do not
          // add its delta to an authoritative balance or assume a pull is an ack.
          if (change['entity_type'] == 'accounts' &&
              _transferTouches(change['entity_id'] as String)) {
            final deferred = state.putIfAbsent(
              'transfer_account_snapshots',
              () => <String, dynamic>{},
            ) as Map;
            deferred[change['entity_id']] = change['operation'] == 'DELETE'
                ? null
                : change['payload'];
            continue;
          }
          // Never overwrite an unacknowledged local edit with a remote snapshot.
          // Goal revocation tombstones override cached projections, while the
          // original command remains available for explicit recovery.
          if (['goals', 'goal_allocations'].contains(type) &&
              change['operation'] == 'DELETE') {
            for (final item in outbox.where(
              (e) => e['entity_type'] == type && e['entity_id'] == id,
            )) {
              item['status'] = 'rejected';
              item['server_data'] = null;
              item['before'] = null;
              item['error'] =
                  'Goal/alokasi dihapus atau akses rumah tangga dicabut.';
            }
            _put(type, id, null);
            continue;
          }
          if (outbox.any(
            (e) =>
                e['entity_type'] == change['entity_type'] &&
                e['entity_id'] == change['entity_id'],
          )) {
            continue;
          }
          _put(
            change['entity_type'] as String,
            change['entity_id'] as String,
            change['operation'] == 'DELETE'
                ? null
                : _reconcileBalance(
                    change['entity_type'] as String,
                    change['entity_id'] as String,
                    change['payload'],
                  ),
          );
        }
        if (!more) _finishTrades();
        state['cursor'] = next;
        if (state['bill_history_coverage'] is Map) {
          state['bill_history_coverage'] = {
            'schema': 1,
            'user_id': userId,
            'complete': !more && startedWithBills,
            'replay_required': !startedWithBills,
            'cursor': next,
          };
        }
        if (state['emergency_plan_coverage'] is Map) {
          state['emergency_plan_coverage'] = {
            'schema': 1,
            'user_id': userId,
            'complete': !more && startedWithEmergencyPlan,
            'cursor': next,
          };
        }
        if (state['goal_history_coverage'] is Map) {
          state['goal_history_coverage'] = {
            'schema': 1,
            'user_id': userId,
            'complete': !more && startedWithGoals,
            'cursor': next,
          };
        }
        state['investment_history_coverage'] = {
          'schema': 1,
          'user_id': userId,
          'complete': !more,
          'cursor': next,
        };
        state['obligation_history_coverage'] = {
          'schema': 1,
          'user_id': userId,
          'complete': !more,
          'cursor': next,
        };
      });
      onProgress?.call();
      if (!more) break;
    }
  }

  void _revertBalanceDelta(dynamic balanceDelta) {
    if (balanceDelta is! Map) return;
    for (final entry in balanceDelta.entries) {
      final accountId = entry.key?.toString() ?? '';
      final delta = entry.value;
      if (accountId.isEmpty || delta is! int || delta == 0) continue;
      final account = row('accounts', accountId);
      if (account == null) continue;
      final current = accountMinor('${account['balance']}');
      final reverted = current - BigInt.from(delta) * BigInt.from(100);
      _put('accounts', accountId, {
        ...account,
        'balance': accountDecimal(reverted),
      });
    }
  }

  bool discardOutboxEntry(String queueId) {
    if (queueId.isEmpty) return false;
    final item = outbox.firstWhere(
      (e) => e['id'] == queueId,
      orElse: () => null,
    );
    if (item is! Map) return false;
    if (_isTrade(item) || _isRecordCommand(item)) {
      return false;
    }
    atomic(() {
      final type = item['entity_type']?.toString() ?? '';
      final entityId = item['entity_id']?.toString() ?? '';
      final operation = item['operation']?.toString() ?? '';
      final balanceDelta = item['balance_delta'];

      if (balanceDelta is Map && balanceDelta.isNotEmpty) {
        _revertBalanceDelta(balanceDelta);
      } else if (type == 'transfers' && operation == 'CREATE') {
        final payload = item['payload'];
        if (payload is Map) {
          final fromId = payload['from_account_id']?.toString() ?? '';
          final toId = payload['to_account_id']?.toString() ?? '';
          final amount = _parseRupiah(payload['amount']);
          if (fromId.isNotEmpty && toId.isNotEmpty && amount != 0) {
            _revertBalanceDelta({fromId: -amount, toId: amount});
          }
        }
      }

      if (type == 'transfers') {
        if (operation == 'CREATE') {
          if (entityId.isNotEmpty) _put('transfers', entityId, null);
          final payload = item['payload'];
          if (payload is Map) {
            final fromTx = payload['from_transaction_id']?.toString();
            final toTx = payload['to_transaction_id']?.toString();
            if (fromTx != null && fromTx.isNotEmpty) {
              _put('transactions', fromTx, null);
            }
            if (toTx != null && toTx.isNotEmpty) {
              _put('transactions', toTx, null);
            }
          }
          final legs = rows('transactions')
              .where((t) => t['transfer_id'] == entityId)
              .toList();
          for (final leg in legs) {
            final legId = leg['id']?.toString() ?? '';
            if (legId.isNotEmpty) _put('transactions', legId, null);
          }
        } else if (item['before'] is Map && entityId.isNotEmpty) {
          _put(
            'transfers',
            entityId,
            Map<String, dynamic>.from(item['before'] as Map),
          );
          state['cursor'] = '0';
        }
      } else if (operation == 'CREATE' && entityId.isNotEmpty) {
        _put(type, entityId, null);
      } else if (item['before'] is Map &&
          type.isNotEmpty &&
          entityId.isNotEmpty) {
        _put(type, entityId, Map<String, dynamic>.from(item['before'] as Map));
      }

      outbox.remove(item);
    });
    return true;
  }

  void resolve(String queueId, {required bool useMine}) {
    final item = outbox.firstWhere((e) => e['id'] == queueId) as Map;
    if (item['entity_type'] == 'transfers' ||
        _isTrade(item) ||
        _isRecordCommand(item)) {
      throw const ApiFailure(
        'Konflik transfer/investasi memerlukan pemeriksaan server; perintah asli tetap disimpan.',
      );
    }
    final server = item['server_data'] as Map?;
    if (useMine && (server == null || server['version'] == null)) {
      throw const ApiFailure('Versi server tidak tersedia; muat ulang data.');
    }
    atomic(() {
      if (useMine) {
        item['client_version'] = server!['version'];
        item['status'] = 'pending';
        item.remove('error');
      } else {
        _revertBalanceDelta(item['balance_delta']);
        _put(
          item['entity_type'] as String,
          item['entity_id'] as String,
          server,
        );
        outbox.remove(item);
      }
    });
  }

  Future<void> refreshList(
    String type,
    String path, {
    Map<String, dynamic>? query,
  }) async {
    await requireOnline();
    final rows = await client.list(path, query: query);
    atomic(() {
      final table = <String, dynamic>{
        for (final row in rows)
          (row['id'] ?? row['user_id']) as String: _reconcileBalance(
            type,
            (row['id'] ?? row['user_id']) as String,
            type == 'groups' && row['code'] == null
                ? {
                    ...row,
                    'code': this.row(
                      type,
                      (row['id'] ?? row['user_id']) as String,
                    )?['code'],
                  }
                : row,
          ),
      };
      if (type == 'instruments') {
        for (final local
            in this.rows(type).where((r) => r['pending_catalog'] == true)) {
          final id = local['id'] as String?;
          if (id != null) table[id] = local;
        }
      }
      // Preserve local edits across online refreshes.
      for (final item in outbox.where((e) => e['entity_type'] == type)) {
        final id = item['entity_id'] as String?;
        if (id == null) continue;
        final local = row(type, id);
        if (local == null) {
          table.remove(id);
        } else {
          table[id] = local;
        }
      }
      if (type == 'transactions') {
        for (final local in this.rows(type)) {
          final id = local['id'] as String?;
          if (id != null && _pendingLeg(id)) {
            table[id] = local;
          }
        }
      }
      if (type == 'accounts') {
        for (final local in this.rows(type)) {
          final id = local['id'] as String?;
          if (id != null && _transferTouches(id)) {
            table[id] = local;
          }
        }
      }
      const tradeRelevantTypes = {
        'bill_schedules',
        'transactions',
        'account_types',
        'categories',
        'accounts',
        'instruments',
        'investment_transactions',
      };
      if (tradeRelevantTypes.contains(type)) {
        for (final local in this.rows(type)) {
          final id = (local['id'] ?? local['user_id']) as String?;
          if (id != null && _tradeTouches(type, id)) {
            table[id] = local;
          }
        }
      }
      entities[type] = table;
      if (type == 'transactions') {
        state['transaction_snapshot_coverage'] = {
          'schema': 1,
          'user_id': userId,
          'complete': true,
        };
      }
    });
  }

  dynamic _reconcileBalance(String type, String id, dynamic payload) {
    if (type != 'accounts' || payload == null) return payload;
    var delta = BigInt.zero;
    for (final item in outbox) {
      delta += BigInt.from(((item['balance_delta'] as Map?)?[id] as int?) ?? 0);
    }
    if (delta == BigInt.zero) return payload;
    final balance = accountMinor('${payload['balance']}');
    final result = balance + delta * BigInt.from(100);
    if (result.abs() > BigInt.from(9007199254740991) * BigInt.from(100)) {
      throw const ApiFailure('Saldo melampaui batas presisi aman.');
    }
    return {...payload as Map, 'balance': accountDecimal(result)};
  }

  Future<void> cacheValue(String key, Future<dynamic> Function() load) async {
    await requireOnline();
    final value = await load();
    atomic(() {
      state[key] = value;
    });
  }
}

/// Durable local representation of an offline or online budget save.
class BudgetSaveRecord {
  final String id;
  final String categoryId;
  final String anchorDate;
  final String periodType;
  final int allocatedAmount;

  const BudgetSaveRecord({
    required this.id,
    required this.categoryId,
    required this.anchorDate,
    required this.periodType,
    required this.allocatedAmount,
  });
}
