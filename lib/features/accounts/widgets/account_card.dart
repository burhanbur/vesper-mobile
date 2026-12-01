import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_state.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/utils/currency_formatter.dart';
import '../models/account.dart';

/// Sleek Apple Wallet / Revolut-inspired horizontal account tile.
/// Credit cards render as Obsidian dark cards; Cash/Bank/E-Wallet/Investment
/// render as borderless elevated cards with crisp color identity.
class AccountCard extends StatelessWidget {
  final Account account;
  final VoidCallback? onTap;

  const AccountCard({super.key, required this.account, this.onTap});

  IconData _getAccountIcon() {
    return AccountTypeDefinition.getDefinition(account.type).icon;
  }

  Color _getAccountColor() {
    return AccountTypeDefinition.getDefinition(account.type).color;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final isHidden = state.isBalanceHidden;
    final color = _getAccountColor();
    final typeDef = AccountTypeDefinition.getDefinition(account.type);
    final isCreditCard = account.isCreditCard;
    final isDark = context.isDark;

    final cardDecoration = isCreditCard
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFF141C26), Color(0xFF243242)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          )
        : context.cardDecoration(radius: 22);

    final primaryFg = isCreditCard ? Colors.white : context.textPrimary;
    final mutedFg = isCreditCard
        ? Colors.white.withValues(alpha: 0.72)
        : context.textMuted;

    return Container(
      width: 200,
      decoration: cardDecoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: Stack(
            children: [
              // Subtle top-right accent glow for visual personality
              Positioned(
                right: -18,
                top: -18,
                child: IgnorePointer(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (isCreditCard ? AppColors.accent : color)
                          .withValues(alpha: isCreditCard ? 0.12 : 0.07),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isCreditCard
                                ? Colors.white.withValues(alpha: 0.14)
                                : color.withValues(
                                    alpha: isDark ? 0.20 : 0.11,
                                  ),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            _getAccountIcon(),
                            color: isCreditCard
                                ? Colors.white
                                : (isDark
                                      ? Color.lerp(color, Colors.white, 0.25)
                                      : color),
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                state.accountDisplayName(account),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: primaryFg,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                typeDef.categoryGroup,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: mutedFg,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (account.isShared) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6.5,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: isCreditCard
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : context.brandSoftBg,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              'Bersama',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: isCreditCard
                                    ? Colors.white
                                    : context.brandSoftFg,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isHidden
                          ? '•••••••'
                          : CurrencyFormatter.formatRupiah(account.balance),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.money(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: primaryFg,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (account.accountNumber.trim().isNotEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.credit_card_outlined,
                            size: 12,
                            color: mutedFg,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              account.accountNumber.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: mutedFg,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (isCreditCard ? AppColors.accent : color)
                                  .withValues(alpha: 0.75),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              typeDef.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: mutedFg,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
