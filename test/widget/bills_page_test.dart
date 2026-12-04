import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:vesper_mobile/app/app_state.dart';
import 'package:vesper_mobile/core/network/api_client.dart';
import 'package:vesper_mobile/database/local_store.dart';
import 'package:vesper_mobile/features/bills/pages/bills_page.dart';
import 'package:vesper_mobile/features/sync/data/finance_repository.dart';

import '../unit/bills_test.dart' show seedBills, billId, cashId;

void main() {
  testWidgets(
    'payment requires confirmation, moves cash once and appears in history',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LocalStore(sqlite3.openInMemory());
      final source = FinanceRepository(ApiClient(), store, 'owner')
        ..offline = true;
      seedBills(source);
      source.atomic(() {
        final bill = source.row('bill_schedules', billId)!;
        source.entities['bill_schedules'][billId] = {
          ...bill,
          'frequency': 'ONCE',
        };
      });
      final state = AppState(repository: source)..currentUserId = 'owner';
      state.toggleOfflineMode();
      addTearDown(() {
        state.dispose();
        store.close();
      });
      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage()),
        ),
      );
      await tester.tap(find.text('Catat pembayaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(source.outbox, isEmpty);
      expect(source.row('accounts', cashId)!['balance'], '1000.00');
      await tester.tap(find.text('Catat pembayaran'));
      await tester.pumpAndSettle();
      final actual = find.widgetWithText(TextField, 'Nominal aktual IDR bulat');
      expect(tester.widget<TextField>(actual).controller!.text, '100');
      expect(tester.widget<TextField>(actual).decoration!.prefixText, 'Rp ');
      await tester.enterText(actual, '1000,01');
      expect(tester.widget<TextField>(actual).controller!.text, '1.000,01');
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(source.outbox, isEmpty);
      expect(source.row('accounts', cashId)!['balance'], '1000.00');
      await tester.enterText(actual, '100');
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(source.row('accounts', cashId)!['balance'], '900.00');
      expect(source.rows('transactions'), hasLength(1));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat pembayaran / dilewati').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Lunas'), findsOneWidget);
      expect(find.text('PAID'), findsNothing);
      expect(find.text('Catat pembayaran'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'invalid schedule amount stays in dialog and a changed session hides bills',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LocalStore(sqlite3.openInMemory());
      final source = FinanceRepository(ApiClient(), store, 'owner')
        ..offline = true;
      seedBills(source);
      final state = AppState(repository: source)..currentUserId = 'owner';
      state.toggleOfflineMode();
      addTearDown(() {
        state.dispose();
        store.close();
      });
      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage()),
        ),
      );
      await tester.tap(find.byTooltip('Buat jadwal'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Judul'),
        'Internet',
      );
      final amount = find.widgetWithText(TextField, 'Nominal IDR bulat');
      await tester.enterText(amount, '1000000,01');
      expect(tester.widget<TextField>(amount).controller!.text, '1.000.000,01');
      expect(tester.widget<TextField>(amount).decoration!.prefixText, 'Rp ');
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(
                TextField,
                'Ingatkan sebelum jatuh tempo (0–30 hari)',
              ),
            )
            .inputFormatters,
        isNull,
      );
      await tester.tap(find.text('Simpan jadwal'));
      await tester.pumpAndSettle();
      expect(source.outbox, isEmpty);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      state.currentUserId = 'other';
      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage(key: ValueKey('other'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk membuka tagihan.'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'delete schedule requires confirmation and deletes schedule locally',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LocalStore(sqlite3.openInMemory());
      final source = FinanceRepository(ApiClient(), store, 'owner')
        ..offline = true;
      seedBills(source);
      final state = AppState(repository: source)..currentUserId = 'owner';
      state.toggleOfflineMode();
      addTearDown(() {
        state.dispose();
        store.close();
      });
      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Open schedule modal via 'Kelola jadwal' on the occurrence card
      final manageButton = find.byTooltip('Kelola jadwal').first;
      expect(manageButton, findsOneWidget);
      await tester.tap(manageButton);
      await tester.pumpAndSettle();

      // Inside the schedule modal, delete action exists
      expect(find.text('Ubah pengingat / arsip'), findsOneWidget);
      final deleteInHeader = find.byTooltip('Hapus jadwal');
      expect(deleteInHeader, findsOneWidget);

      // Tap delete in header
      await tester.tap(deleteInHeader);
      await tester.pumpAndSettle();

      // Confirmation dialog should appear
      expect(find.text('Hapus Jadwal Tagihan?'), findsOneWidget);

      // Cancel deletion
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Batal'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        source.rows('bill_schedules').where((b) => b['id'] == billId),
        isNotEmpty,
      );

      // Tap delete again and confirm
      await tester.tap(deleteInHeader);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        source
            .rows('bill_schedules')
            .where((b) => b['id'] == billId && b['deleted_at'] == null),
        isEmpty,
      );
      expect(
        source.outbox.any(
          (e) =>
              e['entity_type'] == 'bill_schedules' &&
              e['entity_id'] == billId &&
              e['operation'] == 'DELETE',
        ),
        isTrue,
      );
      expect(find.text('Jadwal tagihan berhasil dihapus.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'bill payment with admin fee formats currency and deducts amount plus fee, and link list formats currency cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LocalStore(sqlite3.openInMemory());
      final source = FinanceRepository(ApiClient(), store, 'owner')
        ..offline = true;
      seedBills(source);
      source.atomic(() {
        final bill = source.row('bill_schedules', billId)!;
        source.entities['bill_schedules'][billId] = {
          ...bill,
          'frequency': 'ONCE',
          'amount': '100000.00',
          'admin_fee': '2500.00',
        };
        source.entities['categories']['cat_admin'] = {
          'id': 'cat_admin',
          'user_id': 'owner',
          'name': 'Admin',
          'type': 'EXPENSE',
          'version': '1',
        };
        final acc = source.row('accounts', cashId)!;
        source.entities['accounts'][cashId] = {
          ...acc,
          'balance': '500000.00',
        };
        source.entities['transactions'] = {
          'tx_existing': {
            'id': 'tx_existing',
            'account_id': cashId,
            'category_id': bill['category_id'],
            'type': 'EXPENSE',
            'amount': '100000.00',
            'transacted_at': '2026-10-10T08:00:00.000Z',
            'description': 'Bayar sewa manual',
            'version': '1',
          },
        };
      });
      final state = AppState(repository: source)..currentUserId = 'owner';
      state.toggleOfflineMode();
      addTearDown(() {
        state.dispose();
        store.close();
      });

      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage()),
        ),
      );

      // 1) Check Link Transaction modal formats currency and displays clean selectable cards
      await tester.tap(find.text('Tautkan transaksi'));
      await tester.pumpAndSettle();
      expect(find.text('Tautkan pembayaran yang sudah dicatat'), findsOneWidget);
      expect(find.text('Bayar sewa manual'), findsOneWidget);
      expect(find.text('Rp 100.000'), findsWidgets);
      expect(find.textContaining('100000.00 IDR'), findsNothing);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      // 2) Check Confirm Payment modal pre-fills admin fee, formats currency, and deducts amount + fee
      await tester.tap(find.text('Catat pembayaran'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi pencatatan pembayaran'), findsOneWidget);
      expect(find.textContaining('100000.00 IDR'), findsNothing);
      final feeField = find.byKey(const ValueKey('bill_pay_admin_fee_input'));
      expect(tester.widget<TextField>(feeField).controller!.text, '2.500');

      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();

      // 500,000 - 100,000 - 2,500 = 397,500
      expect(source.row('accounts', cashId)!['balance'], '397500.00');
      final feeTxs = source
          .rows('transactions')
          .where((t) => t['description'] == 'Biaya admin: Rent')
          .toList();
      expect(feeTxs, hasLength(1));
      expect(feeTxs.single['category_id'], 'cat_admin');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'hero separates expense and income bills and existing expense bill can edit admin fee',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = LocalStore(sqlite3.openInMemory());
      final source = FinanceRepository(ApiClient(), store, 'owner')
        ..offline = true;
      seedBills(source);
      source.atomic(() {
        final existing = source.row('bill_schedules', billId)!;
        source.entities['bill_schedules'][billId] = {
          ...existing,
          'frequency': 'ONCE',
          'amount': '100000.00',
          'admin_fee': '2500.00',
        };
        const incomeBillId = '00000000-0000-4000-8000-000000000099';
        source.entities['bill_schedules'][incomeBillId] = {
          ...existing,
          'id': incomeBillId,
          'title': 'Gaji Bulanan',
          'transaction_type': 'INCOME',
          'category_id': null,
          'frequency': 'ONCE',
          'amount': '5000000.00',
          'admin_fee': '0.00',
        };
      });
      final state = AppState(repository: source)..currentUserId = 'owner';
      state.toggleOfflineMode();
      addTearDown(() {
        state.dispose();
        store.close();
      });

      await tester.pumpWidget(
        AppStateScope(
          state: state,
          child: const MaterialApp(home: BillsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Hero shows only EXPENSE total (Rp 100.000), not EXPENSE + INCOME (Rp 5.100.000)
      expect(find.text('Rp 5.100.000'), findsNothing);
      expect(find.text('Pemasukan terjadwal: Rp 5.000.000'), findsOneWidget);
      expect(find.text('Tagihan Aktif'), findsOneWidget);
      expect(find.text('Kejadian Aktif'), findsNothing);

      // Open schedule editor for Rent (EXPENSE bill) to edit admin fee.
      // Because 'Gaji Bulanan' sorts alphabetically before 'Rent' on the same day,
      // check the first card (INCOME) does NOT expose admin fee, then edit Rent (.last).
      await tester.tap(find.byTooltip('Kelola jadwal').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bill_admin_fee_input')), findsNothing);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Kelola jadwal').last);
      await tester.pumpAndSettle();

      final feeInput = find.byKey(const ValueKey('bill_admin_fee_input'));
      expect(feeInput, findsOneWidget);
      expect(tester.widget<TextField>(feeInput).controller!.text, '2.500');
      await tester.tap(find.text('Rp 6.500'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();

      expect(source.row('bill_schedules', billId)!['admin_fee'], '6500.00');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
