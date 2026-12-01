import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesper_mobile/app/app_state.dart';
import 'package:vesper_mobile/app/theme/app_colors.dart';
import 'package:vesper_mobile/app/theme/app_text_styles.dart';
import 'package:vesper_mobile/app/theme/app_theme.dart';
import 'package:vesper_mobile/core/network/api_client.dart';
import 'package:vesper_mobile/core/utils/error_formatter.dart';
import 'package:vesper_mobile/core/widgets/app_bottom_sheet_scaffold.dart';
import 'package:vesper_mobile/core/widgets/app_confirm_dialog.dart';
import 'package:vesper_mobile/core/widgets/app_segmented_control.dart';
import 'package:vesper_mobile/core/widgets/app_toast.dart';
import 'package:vesper_mobile/features/accounts/pages/accounts_page.dart';
import 'package:vesper_mobile/features/bills/pages/bills_page.dart';
import 'package:vesper_mobile/features/dashboard/pages/dashboard_page.dart';
import 'package:vesper_mobile/features/reports/pages/reports_page.dart';
import 'package:vesper_mobile/features/settings/pages/open_source_licenses_page.dart';
import 'package:vesper_mobile/features/settings/pages/settings_page.dart';
import 'package:vesper_mobile/features/transactions/models/transaction.dart';
import 'package:vesper_mobile/features/transactions/pages/transactions_page.dart';
import 'package:vesper_mobile/features/transactions/widgets/add_transaction_modal.dart';

void main() {
  tearDown(() => AppToast.dismiss());

  test('AppTheme & AppTextStyles configure PlusJakartaSans and tabular numerals', () {
    expect(AppTheme.lightTheme.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
    expect(AppTheme.darkTheme.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
    expect(AppTheme.darkTheme.brightness, Brightness.dark);

    final moneyStyle = AppTextStyles.money(fontSize: 18);
    expect(moneyStyle.fontFamily, 'PlusJakartaSans');
    expect(moneyStyle.fontFeatures, contains(const FontFeature.tabularFigures()));
  });

  test('formatUserError unwraps technical prefixes cleanly', () {
    expect(
      formatUserError(const ApiFailure('Koneksi bermasalah')),
      'Koneksi bermasalah',
    );
    expect(
      formatUserError(StateError('Koneksi online diperlukan.')),
      'Koneksi online diperlukan.',
    );
    expect(
      formatUserError(Exception('Gagal memuat data')),
      'Gagal memuat data',
    );
    expect(formatUserError(null), 'Terjadi kesalahan. Silakan coba lagi.');
  });

  testWidgets('AppSegmentedControl switches selection and ignores active tap', (
    tester,
  ) async {
    var selected = 'A';
    var changes = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => AppSegmentedControl<String>(
              selectedValue: selected,
              onChanged: (value) {
                changes++;
                setState(() => selected = value);
              },
              options: const [
                AppSegmentOption(value: 'A', label: 'Tab A'),
                AppSegmentOption(value: 'B', label: 'Tab B'),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Tab A'));
    await tester.pump();
    expect(changes, 0);

    await tester.tap(find.text('Tab B'));
    await tester.pumpAndSettle();
    expect(selected, 'B');
    expect(changes, 1);
  });

  testWidgets('AppConfirmDialog.showDestructive renders red confirm button', (
    tester,
  ) async {
    bool? confirmed;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                confirmed = await AppConfirmDialog.showDestructive(
                  context,
                  title: 'Hapus Item?',
                  message: 'Tindakan ini tidak dapat dibatalkan.',
                  confirmLabel: 'Hapus permanen',
                );
              },
              child: const Text('Trigger'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pumpAndSettle();

    expect(find.text('Hapus Item?'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Hapus permanen'),
    );
    expect(
      button.style?.backgroundColor?.resolve(const {}),
      AppColors.expense,
    );

    await tester.tap(find.text('Hapus permanen'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  });

  testWidgets('AppBottomSheetScaffold renders header, body, footer and closes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => const AppBottomSheetScaffold(
                  title: 'Judul Sheet',
                  subtitle: 'Subjudul ringkas',
                  footer: Text('Footer CTA'),
                  child: Text('Konten Sheet'),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Judul Sheet'), findsOneWidget);
    expect(find.text('Subjudul ringkas'), findsOneWidget);
    expect(find.text('Konten Sheet'), findsOneWidget);
    expect(find.text('Footer CTA'), findsOneWidget);

    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();
    expect(find.text('Judul Sheet'), findsNothing);
  });

  testWidgets('AppToast warning uses WCAG AA amber and cleans up on dispose', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AppToast.showWarning(
                context,
                'Periksa koneksi Anda.',
              ),
              child: const Text('Warn'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Warn'));
    await tester.pump();
    expect(find.text('Periksa koneksi Anda.'), findsOneWidget);

    final containers = tester.widgetList<Container>(find.byType(Container));
    expect(
      containers.any(
        (c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).color == AppColors.warning,
      ),
      isTrue,
    );

    // Disposing without waiting for duration must not leave pending timers.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsPage switches ThemeMode between Light, Dark, and System', (
    tester,
  ) async {
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: state,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: state.themeMode,
          home: AppStateScope(state: state, child: const SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(state.themeMode, ThemeMode.light);

    final darkOption = find.byKey(const ValueKey('theme_mode_dark'));
    await tester.scrollUntilVisible(darkOption, 200);
    await tester.tap(darkOption);
    await tester.pumpAndSettle();

    expect(state.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.dark,
    );
    expect(find.text('Mode Gelap aktif'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme_mode_system')));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.system);
    expect(find.text('Mengikuti tema perangkat'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme_mode_light')));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.light);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AddTransactionModal and core screens render in Dark Mode without hardcoded white surfaces',
    (tester) async {
      final state = AppState()..setThemeMode(ThemeMode.dark);
      addTearDown(state.dispose);

      // 1. AddTransactionModal in Dark Mode must use darkSurface, never white.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: AppStateScope(
            state: state,
            child: const Scaffold(
              body: AddTransactionModal(initialType: TransactionType.expense),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final modalContainers = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(AddTransactionModal),
          matching: find.byType(Container),
        ),
      );
      expect(
        modalContainers.any(
          (c) =>
              c.color == Colors.white ||
              (c.decoration is BoxDecoration &&
                  (c.decoration as BoxDecoration).color == Colors.white),
        ),
        isFalse,
        reason:
            'AddTransactionModal must not contain any hardcoded Colors.white surfaces in Dark Mode.',
      );
      expect(
        modalContainers.any(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration as BoxDecoration).color == AppColors.darkSurface,
        ),
        isTrue,
      );

      // 2. Core screens must render on AppColors.darkBackground with zero exceptions.
      final pages = <Widget>[
        DashboardPage(
          onNavigateToTransactions: () {},
          onNavigateToHousehold: () {},
          onNavigateToReports: () {},
          onNavigateToInvestments: () {},
        ),
        const TransactionsPage(),
        const AccountsPage(),
        const ReportsPage(),
        const BillsPage(),
        const SettingsPage(),
      ];

      for (final page in pages) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: AppStateScope(state: state, child: page),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(
          scaffold.backgroundColor,
          anyOf(isNull, AppColors.darkBackground),
          reason: '${page.runtimeType} must use darkBackground in Dark Mode.',
        );
      }
    },
  );

  testWidgets('OpenSourceLicensesPage renders, filters, and opens license detail in Dark Mode', (
    tester,
  ) async {
    LicenseRegistry.addLicense(
      () => Stream.value(
        const LicenseEntryWithLineBreaks(
          ['vesper_test_pkg'],
          'MIT License\n\nPermission is hereby granted.',
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const OpenSourceLicensesPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lisensi Sumber Terbuka'), findsOneWidget);
    expect(find.text('Vesper'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('licenses_search_field')),
      'test_pkg',
    );
    await tester.pumpAndSettle();

    expect(find.text('vesper_test_pkg'), findsOneWidget);
    await tester.tap(find.text('vesper_test_pkg'));
    await tester.pumpAndSettle();

    expect(find.textContaining('MIT License'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
