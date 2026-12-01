import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme_ext.dart';

/// Conceals application content while inactive. Not an authentication lock.
class LifecyclePrivacyShield extends StatefulWidget {
  final Widget child;
  const LifecyclePrivacyShield({super.key, required this.child});

  @override
  State<LifecyclePrivacyShield> createState() => _LifecyclePrivacyShieldState();
}

class _LifecyclePrivacyShieldState extends State<LifecyclePrivacyShield>
    with WidgetsBindingObserver {
  bool _concealed = false;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _concealed = lifecycle != null && lifecycle != AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final concealed = state != AppLifecycleState.resumed;
    if (_concealed != concealed && mounted) {
      setState(() => _concealed = concealed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: _concealed,
        child: ExcludeFocus(
          excluding: _concealed,
          child: IgnorePointer(ignoring: _concealed, child: widget.child),
        ),
      ),
      if (_concealed)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: context.isDark
                    ? const [
                        Color(0xFF050A0E),
                        Color(0xFF081B18),
                        AppColors.primaryDark,
                      ]
                    : const [
                        Color(0xFF07211C),
                        AppColors.primaryDark,
                        AppColors.primary,
                      ],
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      size: 38,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'VESPER',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3.5,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
