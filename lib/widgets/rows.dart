import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../theme/categories.dart';
import 'buttons.dart';

/// Gradient card with a brighter top edge. Its [children] are rows, split by
/// dividers; use [AppCard.box] for free content.
class AppCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  final bool dividers;

  const AppCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.card),
    this.dividers = true,
  });

  AppCard.box({
    super.key,
    required Widget child,
    this.padding = const EdgeInsets.all(AppSpace.card),
  })  : children = [child],
        dividers = false;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: const _CardPainter(),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0 && dividers) const AppDivider(),
                child,
              ],
            ],
          ),
        ),
      );
}

/// Fill card1 to card2, 1px border that is brighter along the top.
class _CardPainter extends CustomPainter {
  const _CardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
        rect.deflate(0.5), const Radius.circular(AppRadius.card));
    canvas.drawRRect(shape,
        Paint()..shader = AppSurface.cardGradient.createShader(rect));
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        // The bright edge fades out along the corner curve.
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.edge, AppColors.line],
        ).createShader(Rect.fromLTWH(0, 0, size.width, AppRadius.card)),
    );
  }

  @override
  bool shouldRepaint(_CardPainter oldDelegate) => false;
}

class AppDivider extends StatelessWidget {
  const AppDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 1, child: ColoredBox(color: AppColors.line));
}

/// 40dp rounded square with an icon.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color background;
  final Color color;

  const IconTile(this.icon,
      {super.key,
      this.background = AppColors.track,
      this.color = AppColors.muted});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Icon(icon, size: 20, color: color),
      );
}

class CategoryTile extends StatelessWidget {
  final String? category;
  const CategoryTile(this.category, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = categoryStyle(category);
    return IconTile(style.icon,
        background: style.tileColor, color: style.iconColor);
  }
}

/// A person's initial in a circle.
class PersonTile extends StatelessWidget {
  final String name;
  final bool muted;
  const PersonTile(this.name, {super.key, this.muted = false});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
            color: AppColors.avatar, shape: BoxShape.circle),
        child: Text(
          name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: muted
              ? AppText.bodyStrong.copyWith(color: AppColors.muted)
              : AppText.bodyStrong,
        ),
      );
}

/// Tile, name, second line, amount. A chevron only if it opens something.
class ListRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? amount;
  final Color amountColor;
  final String? amountNote;
  final Color titleColor;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final double minHeight;

  /// Two for names that must stay readable on a narrow phone.
  final int titleLines;

  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.amount,
    this.amountColor = AppColors.text,
    this.amountNote,
    this.titleColor = AppColors.text,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.minHeight = 64,
    this.titleLines = 1,
  });

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          // Large text needs the second line.
                          maxLines:
                              MediaQuery.textScalerOf(context).scale(10) > 11
                                  ? 2
                                  : titleLines,
                          overflow: TextOverflow.ellipsis,
                          style:
                              AppText.bodyStrong.copyWith(color: titleColor)),
                      if (subtitle != null)
                        Text(subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.small),
                    ],
                  ),
                ),
                if (amount != null) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(amount!,
                          style:
                              AppText.bodyStrong.copyWith(color: amountColor)),
                      if (amountNote != null)
                        Text(amountNote!, style: AppText.small),
                    ],
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  trailing!,
                ],
                if (chevron) const RowChevron(),
              ],
            ),
          ),
        ),
      );
}

class RowChevron extends StatelessWidget {
  const RowChevron({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(left: 6),
        // The icon's own margin hangs over the edge, so its tip lines up.
        child: Align(
          widthFactor: 0.7,
          heightFactor: 1,
          child: Icon(Icons.chevron_right_rounded,
              size: 20, color: AppColors.muted),
        ),
      );
}

/// One ledger entry, the same everywhere.
class TransactionRow extends StatelessWidget {
  final Transaction tx;

  /// Shown after the category; null leaves it out.
  final String? accountName;
  final VoidCallback? onTap;

  const TransactionRow(this.tx, {super.key, this.accountName, this.onTap});

  @override
  Widget build(BuildContext context) => ListRow(
        leading: CategoryTile(tx.category),
        title: entryTitle(tx),
        subtitle: [categoryStyle(tx.category).label, ?accountName].join(', '),
        amount: signedMoney(amountPaise(tx), credit: tx.isCredit),
        amountColor: tx.isCredit ? AppColors.income : AppColors.text,
        amountNote: tx.isSplit && tx.ownShare != null
            ? 'your share ${money(ownPaise(tx))}'
            : null,
        minHeight: 60,
        onTap: onTap,
      );
}

/// A move between own accounts, as one row.
class TransferRow extends StatelessWidget {
  final Transfer transfer;
  final Map<String, String> accountNames;
  final VoidCallback? onTap;

  const TransferRow(this.transfer,
      {super.key, required this.accountNames, this.onTap});

  @override
  Widget build(BuildContext context) => ListRow(
        leading: const CategoryTile('transfer'),
        title: '${accountNames[transfer.out.accountId] ?? 'Account'} → '
            '${accountNames[transfer.into.accountId] ?? 'Account'}',
        subtitle: 'Transfer',
        amount: money(amountPaise(transfer.out)),
        minHeight: 60,
        onTap: onTap,
      );
}

/// Icon, account name and balance.
class AccountRow extends StatelessWidget {
  final Account account;

  /// Null leaves the amount out (settings).
  final int? balancePaise;
  final String? subtitle;
  final VoidCallback? onTap;

  const AccountRow(this.account,
      {super.key, this.balancePaise, this.subtitle, this.onTap});

  @override
  Widget build(BuildContext context) => ListRow(
        leading: IconTile(accountIconFor(account.icon, account.name)),
        title: account.displayName,
        titleLines: 2,
        subtitle: subtitle,
        amount: balancePaise == null ? null : money(balancePaise!),
        chevron: onTap != null,
        onTap: onTap,
      );
}

/// "Category ......... Food", inside a card.
class KeyValueRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;

  const KeyValueRow(this.label, this.value, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              Text(label, style: AppText.body.copyWith(color: AppColors.muted)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(value,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong),
              ),
              if (onTap != null) const RowChevron(),
            ],
          ),
        ),
      );
}

/// Icon and words, inside a card: "Delete entry", "Sign out".
class ActionRow extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;

  const ActionRow(this.label, {super.key, this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: AppColors.muted),
                const SizedBox(width: 12),
              ],
              Expanded(child: Text(label, style: AppText.bodyStrong)),
            ],
          ),
        ),
      );
}

/// "Today ............ ₹300.00 spent".
class DayHeader extends StatelessWidget {
  final String day;
  final int? spentPaise;

  /// No gap above the first one in a list.
  final bool first;

  const DayHeader(this.day, {super.key, this.spentPaise, this.first = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: first ? 0 : 20),
        child: Row(
          children: [
            Expanded(
                child: Semantics(
                    header: true, child: Text(day, style: AppText.small))),
            if (spentPaise != null)
              Text('${money(spentPaise!)} spent', style: AppText.small),
          ],
        ),
      );
}

/// Section heading with an optional link or hint on the right and a line of
/// explanation, 32 above and 12 below.
class Section extends StatelessWidget {
  final String title;
  final String? link;
  final VoidCallback? onLink;
  final String? hint;
  final String? support;
  final Widget child;
  final double top;

  const Section({
    super.key,
    required this.title,
    this.link,
    this.onLink,
    this.hint,
    this.support,
    required this.child,
    this.top = AppSpace.section,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: OverflowBox(
                maxHeight: 48,
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.section),
                      ),
                    ),
                    if (link != null) TextLink(link!, onTap: onLink, alignEnd: true),
                    if (hint != null) Text(hint!, style: AppText.small),
                  ],
                ),
              ),
            ),
            if (support != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(support!, style: AppText.support),
              ),
            const SizedBox(height: AppSpace.heading),
            child,
          ],
        ),
      );
}
