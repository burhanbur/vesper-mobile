import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesper_mobile/app/app_state.dart';
import 'package:vesper_mobile/features/reports/pages/budget_page.dart';
import 'package:vesper_mobile/features/reports/pages/reports_page.dart';
import 'package:vesper_mobile/core/utils/date_formatter.dart';

import '../fixtures/cached_finance.dart';

void main() {
  group('Reports & Budget Interactive Tabs Test', () {
    testWidgets('ReportsPage tab switching verification', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final appState = cachedFinanceState();
      addTearDown(appState.dispose);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      appState.repository!.atomic(() {
        appState.repository!.entities['transactions'] = {
          for (final row in [
            ['expense', 'EXPENSE', 'food', '123.00'],
            ['income', 'INCOME', 'salary', '456.00'],
            ['transfer', 'TRANSFER', '', '999.00'],
          ])
            row[0]: {
              'id': row[0],
              'account_id': 'cash',
              'type': row[1],
              'category_id': row[2],
              'amount': row[3],
              'transacted_at': DateTime(
                now.year,
                now.month,
                2,
              ).toUtc().toIso8601String(),
            },
        };
      });
      await tester.pumpWidget(
        AppStateScope(
          state: appState,
          child: const MaterialApp(home: ReportsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Initial tab: Ringkasan (now shows Donut Chart too)
      expect(find.text('Surplus / Neraca Periode'), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Rp 333'), findsOneWidget);
      expect(find.text('Rp 456'), findsOneWidget);
      expect(find.text('Rp 123'), findsNWidgets(2));
      expect(find.text('Rp 999'), findsNothing);

      // Drill-down on category row opens bottom sheet with matching transactions
      await tester.tap(find.text('Food').last);
      await tester.pumpAndSettle();
      expect(find.text('1 transaksi • Rp 123'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // 2. Tap Pengeluaran Tab by Key
      await tester.tap(find.byKey(const ValueKey('reports_tab_1')));
      await tester.pumpAndSettle();

      expect(find.text('Total Pengeluaran Periode'), findsOneWidget);
      expect(find.text('Food'), findsNWidgets(2));
      expect(find.text('Rp 123'), findsNWidgets(2));
      expect(find.text('Rincian Kategori Pengeluaran'), findsOneWidget);
      expect(find.text('Surplus / Neraca Periode'), findsNothing);
      expect(find.text('Salary'), findsNothing);

      // 3. Tap Pemasukan Tab by Key
      await tester.tap(find.byKey(const ValueKey('reports_tab_2')));
      await tester.pumpAndSettle();

      expect(find.text('Total Pemasukan Periode'), findsOneWidget);
      expect(find.text('Salary'), findsNWidgets(2));
      expect(find.text('Rp 456'), findsNWidgets(2));
      expect(find.text('Food'), findsNothing);
      expect(find.text('Rp 999'), findsNothing);
      expect(find.text('Rincian Sumber Pemasukan'), findsOneWidget);

      // 4. Switch back to Ringkasan Tab
      await tester.tap(find.byKey(const ValueKey('reports_tab_0')));
      await tester.pumpAndSettle();

      expect(find.text('Surplus / Neraca Periode'), findsOneWidget);
      expect(find.text('Rp 333'), findsOneWidget);
    });

    testWidgets('BudgetPage tab switching between Bulanan and Tahunan', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final appState = cachedFinanceState();
      addTearDown(appState.dispose);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      await tester.pumpWidget(
        AppStateScope(
          state: appState,
          child: const MaterialApp(home: BudgetPage()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Default Bulanan
      expect(find.text(DateFormatter.formatMonthYear(now)), findsOneWidget);
      expect(find.text('Total Budget Bulanan'), findsOneWidget);
      expect(find.text('Ringkasan Budget Tahunan ${now.year}'), findsNothing);

      // 2. Tap Tahunan Tab
      await tester.tap(find.text('Tahunan'));
      await tester.pumpAndSettle();

      expect(find.text('Tahun ${now.year}'), findsOneWidget);
      expect(find.text('Total Budget Tahunan (12 Bulan)'), findsOneWidget);
      expect(find.text('Ringkasan Budget Tahunan ${now.year}'), findsOneWidget);
      expect(find.text('Total Budget Bulanan'), findsNothing);

      // 3. Tap Chevron next year
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Tahun ${now.year + 1}'), findsOneWidget);

      // 4. Tap Bulanan Tab again
      await tester.tap(find.text('Bulanan'));
      await tester.pumpAndSettle();

      expect(find.text(DateFormatter.formatMonthYear(now)), findsOneWidget);
      expect(find.text('Total Budget Bulanan'), findsOneWidget);
    });

    testWidgets('ReportsPage shows negative sign when period is in deficit', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final appState = cachedFinanceState();
      addTearDown(appState.dispose);
      final now = DateTime.now();
      appState.repository!.atomic(() {
        appState.repository!.entities['transactions'] = {
          'expense': {
            'id': 'expense',
            'account_id': 'cash',
            'type': 'EXPENSE',
            'category_id': 'food',
            'amount': '500000.00',
            'transacted_at': DateTime(
              now.year,
              now.month,
              2,
            ).toUtc().toIso8601String(),
          },
          'income': {
            'id': 'income',
            'account_id': 'cash',
            'type': 'INCOME',
            'category_id': 'salary',
            'amount': '200000.00',
            'transacted_at': DateTime(
              now.year,
              now.month,
              2,
            ).toUtc().toIso8601String(),
          },
        };
      });

      await tester.pumpWidget(
        AppStateScope(
          state: appState,
          child: const MaterialApp(home: ReportsPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Defisit'), findsOneWidget);
      expect(find.text('-Rp 300.000'), findsOneWidget);
    });

    testWidgets(
      'BudgetPage respects privacy mode and supports editing & deleting budgets',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final appState = cachedFinanceState();
        addTearDown(appState.dispose);
        appState.repository!.offline = true;
        appState.toggleOfflineMode();

        await appState.setCategoryBudget(
          categoryName: 'Food',
          allocatedAmount: 1000000,
          periodType: 'MONTHLY',
        );

        await tester.pumpWidget(
          AppStateScope(
            state: appState,
            child: const MaterialApp(home: BudgetPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rp 1.000.000'), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);

        // Privacy mode masks all Rupiah values on BudgetPage.
        appState.toggleHideBalance();
        await tester.pumpAndSettle();
        expect(find.textContaining('Rp '), findsNothing);
        expect(find.text('••••••'), findsWidgets);

        // Reveal again and tap category budget card to edit, then delete.
        appState.toggleHideBalance();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();
        expect(find.text('Ubah Nominal Budget'), findsOneWidget);
        expect(find.text('Hapus Budget'), findsOneWidget);

        await tester.tap(find.text('Hapus Budget'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus Budget?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();

        expect(appState.budgets, isEmpty);
      },
    );
  });
}
