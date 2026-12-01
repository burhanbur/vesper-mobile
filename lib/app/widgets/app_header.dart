import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/notifications/widgets/notifications_sheet.dart';
import '../../features/offline/widgets/offline_mode_sheet.dart';
import '../../features/settings/pages/edit_profile_page.dart';
import '../app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme_ext.dart';

class AppHeader extends StatelessWidget {
  final VoidCallback? onHouseholdTap;
  final VoidCallback? onProfileTap;

  const AppHeader({super.key, this.onHouseholdTap, this.onProfileTap});

  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'U';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, math.min(2, trimmed.length)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final initials = _getInitials(state.userName);
    final greetingName = state.userName.isNotEmpty
        ? state.userName.split(' ').first
        : 'Pengguna';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            // Left: Avatar (Profile) + Greeting + Active Group
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: 'Profil saya',
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        if (onProfileTap != null) {
                          onProfileTap!();
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const EditProfilePage(),
                            ),
                          );
                        }
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.primaryLight,
                              AppColors.primaryDark,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.24),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            initials,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Greeting & Household Switcher
                Flexible(
                  child: InkWell(
                    onTap: onHouseholdTap,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Halo, $greetingName',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  state.household.name,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: context.textSecondary,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Right: Status Pill (only when Offline / Syncing / Pending / Error) + Elevated Bell
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.isOfflineMode ||
                    state.loading ||
                    state.pendingSyncCount > 0 ||
                    state.dataError != null) ...[
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        OfflineModeSheet.show(context);
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: state.isOfflineMode || state.dataError != null
                              ? context.warningBg
                              : context.brandSoftBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    state.isOfflineMode ||
                                        state.dataError != null
                                    ? context.warningColor
                                    : context.brandSoftFg,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              state.isOfflineMode
                                  ? 'Offline'
                                  : state.loading
                                  ? 'Sync…'
                                  : state.pendingSyncCount > 0
                                  ? '${state.pendingSyncCount} Tertunda'
                                  : 'Cek Sync',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color:
                                    state.isOfflineMode ||
                                        state.dataError != null
                                    ? context.warningColor
                                    : context.brandSoftFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],

                // Elevated Circular Notification Bell
                IconButton(
                  tooltip: 'Notifikasi',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    NotificationsSheet.show(context);
                  },
                  icon: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.surface,
                      shape: BoxShape.circle,
                      border: context.isDark
                          ? Border.all(color: context.borderColor)
                          : null,
                      boxShadow: context.softCardShadow,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.notifications_none_rounded,
                          color: context.textPrimary,
                          size: 20,
                        ),
                        if (state.unreadNotificationCount > 0)
                          Positioned(
                            right: 9,
                            top: 8,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: AppColors.expense,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: context.surface,
                                  width: 1.5,
                                ),
                              ),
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
      ),
    );
  }
}
