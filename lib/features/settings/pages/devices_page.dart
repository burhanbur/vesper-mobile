import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_formatter.dart';
import '../data/devices_repository.dart';

class DevicesPage extends StatefulWidget {
  final DevicesRepository repository;
  final String? currentDeviceId;
  final Future<void> Function()? onBeforeLoad;

  const DevicesPage({
    super.key,
    required this.repository,
    this.currentDeviceId,
    this.onBeforeLoad,
  });

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  late Future<List<RegisteredDevice>> _devices;
  final Set<String> _revokingIds = {};

  @override
  void initState() {
    super.initState();
    _devices = _fetchDevices();
  }

  Future<void> _revokeDevice(RegisteredDevice device) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        shape: ctx.cardShape(radius: 20),
        title: Text(
          'Cabut akses perangkat?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: ctx.textPrimary,
          ),
        ),
        content: Text(
          'Sesi aktif pada "${device.displayName}" akan langsung dihentikan di server. Perangkat tersebut harus masuk kembali untuk mengakses akun Anda.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: ctx.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cabut Akses'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _revokingIds.add(device.id));
    try {
      await widget.repository.revoke(device.id);
      if (!mounted) return;
      _retry();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primary,
          content: Text('Akses "${device.displayName}" berhasil dicabut.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiFailure
          ? error.message
          : 'Gagal mencabut perangkat. Silakan coba lagi.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.expense,
          content: Text(message),
        ),
      );
    } finally {
      if (mounted) setState(() => _revokingIds.remove(device.id));
    }
  }

  Future<List<RegisteredDevice>> _fetchDevices() {
    final before = widget.onBeforeLoad;
    if (before == null) {
      return widget.repository.list();
    }
    return () async {
      try {
        await before();
      } catch (_) {
        // Best-effort metadata sync; never block reading registered devices.
      }
      return widget.repository.list();
    }();
  }

  void _retry() {
    setState(() {
      _devices = _fetchDevices();
    });
  }

  Future<void> _refresh() async {
    _retry();
    try {
      await _devices;
    } catch (_) {
      // FutureBuilder displays the failure and retry action.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(
        backgroundColor: context.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: context.textPrimary,
        title: Text(
          'Device Terdaftar',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: context.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang',
            onPressed: _retry,
          ),
        ],
      ),
      body: FutureBuilder<List<RegisteredDevice>>(
        future: _devices,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: context.brandColor),
                  const SizedBox(height: 14),
                  Text(
                    'Memuat perangkat terdaftar...',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            final error = snapshot.error;
            final message = error is ApiFailure
                ? error.message
                : 'Daftar perangkat tidak dapat dimuat.';
            return _buildStateCard(
              icon: Icons.cloud_off_rounded,
              iconColor: context.expenseColor,
              iconBg: context.expenseBg,
              title: 'Gagal memuat perangkat',
              message: message,
              buttonLabel: 'Coba lagi',
              onPressed: _retry,
            );
          }

          final devices = snapshot.data ?? [];
          if (devices.isEmpty) {
            return _buildStateCard(
              icon: Icons.devices_other_rounded,
              iconColor: context.brandColor,
              iconBg: context.brandSoftBg,
              title: 'Belum ada perangkat terdaftar.',
              message:
                  'Perangkat Anda akan otomatis tercatat setelah sinkronisasi berhasil.',
              buttonLabel: 'Muat ulang',
              onPressed: _retry,
            );
          }

          // Read again after loading: registration may have completed meanwhile.
          final currentId =
              widget.currentDeviceId ??
              AppStateScope.of(context).repository?.state['device_id']
                  as String?;

          final currentDevices = <RegisteredDevice>[];
          final otherDevices = <RegisteredDevice>[];
          for (final device in devices) {
            if (currentId != null && device.id == currentId) {
              currentDevices.add(device);
            } else {
              otherDevices.add(device);
            }
          }
          otherDevices.sort(_compareByRecencyDesc);

          return RefreshIndicator(
            color: context.brandColor,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                _buildHeroSummary(devices),
                const SizedBox(height: 20),
                if (currentDevices.isNotEmpty) ...[
                  _buildSectionLabel('PERANGKAT SAAT INI'),
                  const SizedBox(height: 8),
                  for (final device in currentDevices) ...[
                    _DeviceCard(device: device, isCurrent: true),
                    const SizedBox(height: 12),
                  ],
                  if (otherDevices.isNotEmpty) const SizedBox(height: 8),
                ],
                if (otherDevices.isNotEmpty) ...[
                  _buildSectionLabel(
                    currentDevices.isNotEmpty
                        ? 'PERANGKAT LAINNYA (${otherDevices.length})'
                        : 'DAFTAR PERANGKAT (${otherDevices.length})',
                  ),
                  const SizedBox(height: 8),
                  for (final device in otherDevices) ...[
                    _DeviceCard(
                      device: device,
                      isCurrent: false,
                      isRevoking: _revokingIds.contains(device.id),
                      onRevoke: () => _revokeDevice(device),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                const SizedBox(height: 4),
                _buildInfoNotice(),
              ],
            ),
          );
        },
      ),
    );
  }

  static int _compareByRecencyDesc(RegisteredDevice a, RegisteredDevice b) {
    final aTime = a.lastActiveAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bTime = b.lastActiveAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return bTime.compareTo(aTime);
  }

  Widget _buildHeroSummary(List<RegisteredDevice> devices) {
    final androidCount = devices.where((d) => d.platform == 'Android').length;
    final iosCount = devices.where((d) => d.platform == 'iOS').length;
    final webCount = devices.where((d) => d.platform == 'Web').length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppColors.primaryGradientStart,
            AppColors.primaryGradientEnd,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: context.isDark
            ? Border.all(color: AppColors.accent.withValues(alpha: 0.22))
            : null,
        boxShadow: context.isDark
            ? const []
            : [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: const Icon(
                  Icons.devices_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${devices.length} Perangkat Terdaftar',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Terhubung untuk sinkronisasi data keuangan Anda',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (androidCount > 0)
                _buildHeroChip(
                  Icons.phone_android_rounded,
                  '$androidCount Android',
                ),
              if (iosCount > 0)
                _buildHeroChip(Icons.phone_iphone_rounded, '$iosCount iOS'),
              if (webCount > 0)
                _buildHeroChip(Icons.laptop_mac_rounded, '$webCount Web'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.accentLight),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: context.textSecondary,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildInfoNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: context.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mencabut akses perangkat lain akan langsung menghentikan sesi aktifnya di server. Perangkat tersebut harus masuk ulang untuk menyinkronkan data.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: context.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStateCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String message,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 28),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: context.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: context.brandColor,
                  foregroundColor: context.onBrand,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  buttonLabel,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final RegisteredDevice device;
  final bool isCurrent;
  final bool isRevoking;
  final VoidCallback? onRevoke;

  const _DeviceCard({
    required this.device,
    required this.isCurrent,
    this.isRevoking = false,
    this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    final style = _platformStyle(context, device.platform, isCurrent);
    final lastActive = device.lastActiveAt;
    final recencyLabel = lastActive != null ? _relativeLabel(lastActive) : null;
    final osChipLabel = _buildOsChipLabel(device);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCurrent
              ? context.brandColor.withValues(alpha: 0.42)
              : context.borderColor,
          width: isCurrent ? 1.4 : 1,
        ),
        boxShadow: context.isDark
            ? const []
            : [
                BoxShadow(
                  color: (isCurrent ? AppColors.primary : Colors.black)
                      .withValues(alpha: isCurrent ? 0.08 : 0.03),
                  blurRadius: isCurrent ? 12 : 6,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(style.icon, color: style.fg, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            device.displayName,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: context.incomeBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: context.incomeColor.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: context.incomeColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Perangkat ini',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: context.incomeColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MetaPill(
                          label: osChipLabel,
                          bg: style.bg,
                          fg: style.fg,
                        ),
                        _MetaPill(
                          label: 'Vesper v${device.appVersion}',
                          bg: context.surfaceVariant,
                          fg: context.textSecondary,
                        ),
                        if (recencyLabel != null)
                          _MetaPill(
                            label: recencyLabel,
                            bg: context.infoBg,
                            fg: context.infoColor,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.borderSubtleColor),
            ),
            child: Column(
              children: [
                _DetailRow(
                  icon: Icons.login_rounded,
                  label: 'Terakhir login / aktif',
                  value: lastActive != null
                      ? DateFormatter.formatFull(lastActive)
                      : 'Belum tercatat',
                  highlight: isCurrent && lastActive != null,
                ),
                Divider(height: 14, color: context.borderSubtleColor),
                _DetailRow(
                  icon: Icons.sync_rounded,
                  label: 'Sinkronisasi terakhir',
                  value: device.lastSyncAt != null
                      ? DateFormatter.formatFull(device.lastSyncAt!)
                      : 'Belum pernah sinkron',
                ),
                if (device.createdAt != null) ...[
                  Divider(height: 14, color: context.borderSubtleColor),
                  _DetailRow(
                    icon: Icons.event_available_rounded,
                    label: 'Pertama terdaftar',
                    value: DateFormatter.formatFull(device.createdAt!),
                  ),
                ],
                Divider(height: 14, color: context.borderSubtleColor),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: device.id));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ID perangkat disalin ke clipboard.'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: _DetailRow(
                    icon: Icons.fingerprint_rounded,
                    label: 'ID Perangkat',
                    value: device.shortId,
                    trailingIcon: Icons.copy_rounded,
                  ),
                ),
              ],
            ),
          ),
          if (!isCurrent && onRevoke != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: ValueKey('revoke_device_${device.id}'),
                onPressed: isRevoking ? null : onRevoke,
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.expenseColor,
                  side: BorderSide(
                    color: context.expenseColor.withValues(alpha: 0.4),
                  ),
                  minimumSize: const Size(0, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: isRevoking
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.expenseColor,
                        ),
                      )
                    : const Icon(Icons.link_off_rounded, size: 16),
                label: Text(
                  isRevoking ? 'Mencabut...' : 'Cabut Akses Perangkat',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _buildOsChipLabel(RegisteredDevice device) {
    final os = device.osDetail;
    if (os == null) return device.platform;
    if (os.toLowerCase().contains(device.platform.toLowerCase())) {
      return os;
    }
    return '${device.platform} • $os';
  }

  static String? _relativeLabel(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.isNegative) return 'Baru saja';
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays == 1) return 'Kemarin';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return null;
  }

  static ({IconData icon, Color fg, Color bg}) _platformStyle(
    BuildContext context,
    String platform,
    bool isCurrent,
  ) {
    switch (platform) {
      case 'Android':
        return (
          icon: Icons.phone_android_rounded,
          fg: isCurrent ? context.brandColor : context.incomeColor,
          bg: isCurrent ? context.brandSoftBg : context.incomeBg,
        );
      case 'iOS':
        return (
          icon: Icons.phone_iphone_rounded,
          fg: context.textPrimary,
          bg: context.surfaceVariant,
        );
      case 'Web':
        return (
          icon: Icons.laptop_mac_rounded,
          fg: context.infoColor,
          bg: context.infoBg,
        );
      default:
        return (
          icon: Icons.devices_rounded,
          fg: context.brandColor,
          bg: context.brandSoftBg,
        );
    }
  }
}

class _MetaPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _MetaPill({required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool highlight;
  final IconData? trailingIcon;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 15,
          color: highlight ? context.incomeColor : context.textMuted,
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: context.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                    color: highlight
                        ? context.incomeColor
                        : context.textPrimary,
                  ),
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 5),
                Icon(trailingIcon, size: 13, color: context.textMuted),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
