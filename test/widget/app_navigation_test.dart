import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesper_mobile/app/app_state.dart';
import 'package:vesper_mobile/app/widgets/main_shell.dart';

import '../fixtures/cached_finance.dart';

void main() {
  testWidgets('Bottom navigation and Quick Action Sheet test', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = cachedFinanceState()..currentUserId = 'user';
    state.toggleOfflineMode();
    addTearDown(state.dispose);
    state.repository!.atomic(() {
      state.repository!.entities['groups'] = {
        'group': {'id': 'group', 'name': 'Fixture group'},
      };
    });
    await tester.pumpWidget(
      AppStateScope(
        state: state,
        child: const MaterialApp(home: MainShell()),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify Home elements
    expect(find.text('Kekayaan Bersih'), findsOneWidget);
    expect(find.text('Surplus Bulan ini'), findsOneWidget);
    expect(find.byIcon(Icons.receipt_outlined), findsOneWidget);
    expect(find.byIcon(Icons.receipt_rounded), findsNothing);

    // 2. Tap Transaksi Tab
    await tester.tap(find.text('Transaksi'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.receipt_rounded), findsOneWidget);
    expect(find.byIcon(Icons.receipt_outlined), findsNothing);
    expect(
      find.text('Riwayat Transaksi'),
      findsNothing,
    ); // Title is 'Transaksi'
    expect(find.text('Pemasukan'), findsWidgets);
    expect(find.text('Pengeluaran'), findsWidgets);

    // 3. Tap Grup Tab (Highlight Ruang Bersama & Pasangan)
    await tester.tap(find.text('Grup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak memindahkan dana'), findsOneWidget);
    expect(
      find.text('Daftar anggota belum tersedia di perangkat.'),
      findsOneWidget,
    );

    // 4. Tap Lainnya Tab
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    expect(find.text('Lainnya & Pengaturan'), findsOneWidget);
    expect(find.text('Budget & Perencanaan'), findsOneWidget);
    expect(find.text('Kelola Akun & Kantong (Pockets)'), findsOneWidget);

    // 5. Tap Center Action Button (+) opens AddTransactionModal directly
    await tester.tap(find.byKey(const ValueKey('shell_quick_action')));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Transaksi'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // 6. Long-press Center Action Button (+) opens Quick Action Sheet
    await tester.longPress(find.byKey(const ValueKey('shell_quick_action')));
    await tester.pumpAndSettle();
    expect(find.text('Aksi Cepat'), findsOneWidget);
    expect(find.text('Catat Pengeluaran'), findsOneWidget);
    expect(find.text('Catat Pemasukan'), findsOneWidget);
    expect(find.text('Transfer / Bayar kartu kredit'), findsOneWidget);
  });
}
