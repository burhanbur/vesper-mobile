import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesper_mobile/app/theme/app_colors.dart';
import 'package:vesper_mobile/app/theme/app_text_styles.dart';
import 'package:vesper_mobile/app/theme/app_theme.dart';
import 'package:vesper_mobile/core/network/api_client.dart';
import 'package:vesper_mobile/core/utils/error_formatter.dart';
import 'package:vesper_mobile/core/widgets/app_bottom_sheet_scaffold.dart';
import 'package:vesper_mobile/core/widgets/app_confirm_dialog.dart';
import 'package:vesper_mobile/core/widgets/app_segmented_control.dart';
import 'package:vesper_mobile/core/widgets/app_toast.dart';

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
}
