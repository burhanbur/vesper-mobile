import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/app_time_zone.dart';

class TimeZoneSheet {
  const TimeZoneSheet._();

  static Future<void> show(BuildContext context) {
    final state = AppStateScope.of(context);
    final session = state.netWorthSessionKey;
    String? error;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Zona waktu',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mengatur tanggal transaksi, ringkasan dashboard, dan periode laporan.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: context.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final zone in AppTimeZone.values)
                    ListTile(
                      key: ValueKey('time_zone_${zone.name}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        zone.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: state.timeZone == zone
                              ? context.brandColor
                              : context.textPrimary,
                        ),
                      ),
                      subtitle: zone == AppTimeZone.device
                          ? Text(
                              'Saat ini ${zone.abbreviation(DateTime.now())}',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.textSecondary,
                              ),
                            )
                          : null,
                      trailing: Icon(
                        state.timeZone == zone
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: state.timeZone == zone
                            ? context.brandColor
                            : context.textMuted,
                      ),
                      selected: state.timeZone == zone,
                      selectedColor: context.brandColor,
                      onTap: () {
                        try {
                          if (session != state.netWorthSessionKey) {
                            throw const ApiFailure('Sesi telah berubah.');
                          }
                          state.setTimeZone(zone);
                          Navigator.of(sheetContext).pop();
                        } catch (e) {
                          update(() => error = e.toString());
                        }
                      },
                    ),
                  Divider(color: context.borderSubtleColor),
                  Text(
                    'Transaksi, laporan pribadi, ekspor, dan indikator mengikuti pilihan ini. Tanggal acuan server dan zona jadwal tagihan mengikuti aturannya masing-masing. Pilihan tersimpan untuk akun ini di perangkat ini.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: context.textMuted,
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.expenseColor,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
