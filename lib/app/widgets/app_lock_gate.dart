import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_assets.dart';
import '../../core/security/app_lock_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme_ext.dart';

/// PopScope needs a ModalRoute ancestor. The visual gate sits above Navigator,
/// so register a pop guard on every root route, including dialogs and sheets.
class AppLockRouteObserver extends NavigatorObserver {
  final AppLockController controller;
  final Map<ModalRoute<dynamic>, _LockPopEntry> _entries = {};

  AppLockRouteObserver(this.controller) {
    controller.addListener(_changed);
  }

  void _changed() {
    for (final entry in _entries.values) {
      entry.canPopNotifier.value = !controller.blocksContent;
    }
  }

  void _register(Route<dynamic>? route) {
    if (route is ModalRoute<dynamic>) {
      final entry = _LockPopEntry(!controller.blocksContent);
      _entries[route] = entry;
      route.registerPopEntry(entry);
    }
  }

  void _unregister(Route<dynamic>? route) {
    if (route is ModalRoute<dynamic>) {
      final entry = _entries.remove(route);
      if (entry != null) {
        route.unregisterPopEntry(entry);
        entry.canPopNotifier.dispose();
      }
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _register(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unregister(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unregister(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _unregister(oldRoute);
    _register(newRoute);
  }

  void dispose() {
    controller.removeListener(_changed);
    for (final route in _entries.keys.toList()) {
      _unregister(route);
    }
  }
}

class _LockPopEntry extends PopEntry<Object?> {
  @override
  final ValueNotifier<bool> canPopNotifier;
  _LockPopEntry(bool canPop) : canPopNotifier = ValueNotifier(canPop);
  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {}
}

class AppLockScope extends InheritedNotifier<AppLockController> {
  const AppLockScope({
    super.key,
    required AppLockController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppLockController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLockScope>()?.notifier;
}

/// Above the Navigator: dialogs, routes, focus and semantics are all concealed.
/// Offstage retains drafts and scroll state while preventing painting/hit tests.
class AppLockGate extends StatefulWidget {
  final AppLockController controller;
  final Widget child;
  const AppLockGate({super.key, required this.controller, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      widget.controller.lock(
        invalidatePrompt:
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final lock = widget.controller;
      final blocked = lock.blocksContent;
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: blocked,
            child: TickerMode(
              enabled: !blocked,
              child: ExcludeFocus(excluding: blocked, child: widget.child),
            ),
          ),
          if (blocked)
            PopScope(
              canPop: false,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: Scaffold(
                  backgroundColor: context.isDark
                      ? AppColors.darkBackground
                      : AppColors.primaryDark,
                  body: Container(
                    width: double.infinity,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: context.isDark
                            ? const [
                                Color(0xFF050B0D),
                                Color(0xFF071B17),
                                AppColors.primaryDark,
                                Color(0xFF0E382E),
                              ]
                            : const [
                                Color(0xFF07211C),
                                AppColors.primaryDark,
                                AppColors.primary,
                                Color(0xFF134C3F),
                              ],
                        stops: const [0.0, 0.35, 0.75, 1.0],
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          top: -70,
                          right: -70,
                          child: IgnorePointer(
                            child: Container(
                              width: 240,
                              height: 240,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.accent.withValues(alpha: 0.1),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -90,
                          left: -90,
                          child: IgnorePointer(
                            child: Container(
                              width: 280,
                              height: 280,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primaryLight.withValues(
                                  alpha: 0.24,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SafeArea(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 24,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 360,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 84,
                                      height: 84,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius: BorderRadius.circular(24),
                                        border: Border.all(
                                          color: AppColors.accent.withValues(
                                            alpha: 0.45,
                                          ),
                                          width: 1.8,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.accent.withValues(
                                              alpha: 0.24,
                                            ),
                                            blurRadius: 28,
                                            offset: const Offset(0, 8),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(22),
                                        child: Image.asset(
                                          AppAssets.logoBg,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const Center(
                                                child: Icon(
                                                  Icons.lock_outline_rounded,
                                                  size: 38,
                                                  color: Colors.white,
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    const Text(
                                      'Vesper terkunci',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Buka dengan keamanan perangkat Anda.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: AppColors.sageMuted,
                                        height: 1.45,
                                      ),
                                    ),
                                    if (lock.error != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 18),
                                        child: Semantics(
                                          liveRegion: true,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFFEF4444,
                                              ).withValues(alpha: 0.18),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFFFCA5A5,
                                                ).withValues(alpha: 0.45),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.error_outline_rounded,
                                                  color: Color(0xFFFCA5A5),
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    lock.error!,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      height: 1.35,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 28),
                                    if (lock.busy ||
                                        (!lock.loaded && lock.error == null))
                                      const CircularProgressIndicator(
                                        color: AppColors.accent,
                                        semanticsLabel:
                                            'Memverifikasi keamanan',
                                      )
                                    else
                                      SizedBox(
                                        width: double.infinity,
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: context.isDark
                                                ? AppColors.accent
                                                : Colors.white,
                                            foregroundColor:
                                                AppColors.primaryDark,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 24,
                                              vertical: 15,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                            ),
                                          ),
                                          onPressed: () {
                                            HapticFeedback.selectionClick();
                                            if (lock.loaded) {
                                              lock.unlock();
                                            } else {
                                              lock.initialize();
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.lock_open_rounded,
                                            size: 20,
                                          ),
                                          label: Text(
                                            lock.loaded
                                                ? 'Buka aplikasi'
                                                : 'Coba lagi',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
