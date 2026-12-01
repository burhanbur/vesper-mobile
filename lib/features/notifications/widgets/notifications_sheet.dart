import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/date_formatter.dart';
import '../models/notification_item.dart';
import '../../bills/pages/bills_page.dart';

class NotificationsSheet {
  static void show(BuildContext context) {
    final state = AppStateScope.of(context);
    unawaited(state.markNotificationsAsRead());

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Material(
          color: ctx.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: ctx.borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Notifikasi & Aktivitas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: ctx.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: ctx.textSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const BillsPage()),
                      );
                    },
                    icon: const Icon(Icons.event_repeat, size: 18),
                    label: const Text('Buka Tagihan & Jadwal'),
                  ),
                ),

                if (state.notifications.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Belum ada notifikasi.',
                        style: TextStyle(color: ctx.textMuted),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: state.notifications.length,
                      separatorBuilder: (context, index) =>
                          Divider(height: 1, color: context.dividerColor),
                      itemBuilder: (context, index) {
                        final notif = state.notifications[index];
                        IconData icon;
                        Color iconColor;

                        switch (notif.type) {
                          case NotificationType.warning:
                            icon = Icons.warning_amber_rounded;
                            iconColor = context.warningColor;
                            break;
                          case NotificationType.error:
                            icon = Icons.error_outline_rounded;
                            iconColor = context.expenseColor;
                            break;
                          case NotificationType.info:
                            icon = Icons.info_outline_rounded;
                            iconColor = context.brandColor;
                            break;
                        }

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          leading: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: iconColor.withValues(
                                alpha: context.isDark ? 0.16 : 0.1,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: iconColor, size: 20),
                          ),
                          title: Text(
                            notif.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text(
                                notif.body,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                DateFormatter.formatRelativeOrDate(
                                  notif.createdAt,
                                  timeZone: state.timeZone,
                                ),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: context.textMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),

                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
