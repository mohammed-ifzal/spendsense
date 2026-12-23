import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/account.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'setup_screen.dart';

/// Back, "Step n of 4", Skip and the four progress bars.
class SetupHeader extends StatelessWidget {
  final int step;
  final int steps;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  const SetupHeader(
      {super.key,
      required this.step,
      this.steps = 4,
      required this.onBack,
      required this.onSkip});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The glyphs hang 4 outside the margin, as in the other headers.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                if (step > 1)
                  Pressable(
                    onTap: onBack,
                    label: 'Back',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Transform.translate(
                          offset: const Offset(-4, -4),
                          child: const Icon(Icons.arrow_back_rounded,
                              size: 24, color: AppColors.text),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Transform.translate(
                    offset: Offset(step > 1 ? -16 : 0, -4),
                    child: Text('Step $step of $steps', style: AppText.small),
                  ),
                ),
                Pressable(
                  onTap: onSkip,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    child: Align(
                      alignment: Alignment.centerRight,
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Transform.translate(
                        offset: const Offset(4, -4),
                        child: Text('Skip',
                            style: AppText.link
                                .copyWith(color: AppColors.muted)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              for (var i = 1; i <= 4; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: i <= step ? AppColors.accent : AppColors.track,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      );
}

/// Icon and name, what the account is for, and today's balance.
class AccountSetupCard extends StatelessWidget {
  final Account account;
  final AccountDraft draft;
  final VoidCallback onPickIcon;

  const AccountSetupCard(
      {super.key,
      required this.account,
      required this.draft,
      required this.onPickIcon});

  static const _purpose = {
    'spending': 'Everyday payments. Safe to spend is worked out from this one',
    'savings': 'Money you keep aside',
    'other': 'Anything you keep separate, like cash or a second bank',
  };

  @override
  Widget build(BuildContext context) => AppCard.box(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Pressable(
                  onTap: onPickIcon,
                  label: 'Change icon for ${draft.originalName}',
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.card1,
                      border: Border.all(color: AppColors.line),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(accountIconFor(draft.icon, account.name),
                        size: 22, color: AppColors.accent),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    label: 'Account name',
                    child: AppTextField(
                      controller: draft.name,
                      capitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              child: Text(_purpose[account.name] ?? '', style: AppText.small),
            ),
            Semantics(
              label: '${draft.originalName} balance today',
              child: MoneyField(
                controller: draft.balance,
                hint: '${kRupeeSymbol}0.00',
                error: draft.balanceError,
              ),
            ),
          ],
        ),
      );
}

/// A money input whose hint sits flush left: the field's hidden ₹ prefix
/// would otherwise indent it while empty.
class MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String? label;
  final String hint;
  final String? error;
  final TextInputAction textInputAction;

  const MoneyField(
      {super.key,
      required this.controller,
      required this.hint,
      this.label,
      this.error,
      this.textInputAction = TextInputAction.next});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => AppTextField(
          label: label,
          controller: controller,
          isMoney: value.text.isNotEmpty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          hint: hint,
          error: error,
          textInputAction: textInputAction,
        ),
      );
}

const _iconNames = {
  'wallet': 'Wallet',
  'work': 'Work',
  'savings': 'Savings',
  'home': 'Home',
  'school': 'School',
  'bag': 'Bag',
};

Future<String?> pickAccountIcon(BuildContext context, String selected) =>
    showAppSheet<String>(
      context,
      title: 'Choose an icon',
      builder: (ctx) => ChipWrap(
        children: [
          for (final key in kAccountIconChoices)
            AppChip(null,
                icon: kAccountIcons[key],
                semanticLabel: _iconNames[key] ?? key,
                selected: key == selected,
                onTap: () => Navigator.pop(ctx, key)),
        ],
      ),
    );

/// How to add the tile by hand, for phones that can't ask.
Future<void> showTileSteps(BuildContext context) => showAppSheet<void>(
      context,
      title: 'Add the tile yourself',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, line) in const [
            'Swipe down twice from the top of your screen.',
            'Tap the pencil or Edit button.',
            'Drag Log Transaction up into your tiles, then go back.',
          ].indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Text('${i + 1}. $line', style: AppText.body),
          ],
          const SizedBox(height: 20),
          PrimaryButton('Done', onTap: () => Navigator.pop(ctx)),
        ],
      ),
    );

/// A drawing of the phone's quick settings with the tile in it.
class QuickSettingsPicture extends StatelessWidget {
  const QuickSettingsPicture({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: AppCard.box(
          child: const Column(
            children: [
              Row(
                children: [
                  _Tile(Icons.wifi_rounded, 'Wi-Fi'),
                  SizedBox(width: 10),
                  _Tile(Icons.bluetooth_rounded, 'Bluetooth'),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  _Tile(Icons.add_circle_outline_rounded, 'Log\nTransaction',
                      on: true),
                  SizedBox(width: 10),
                  _Tile(Icons.flashlight_on_outlined, 'Torch'),
                ],
              ),
            ],
          ),
        ),
      );
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  const _Tile(this.icon, this.label, {this.on = false});

  @override
  Widget build(BuildContext context) {
    final color = on ? AppColors.onAccent : AppColors.muted;
    return Expanded(
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: on ? AppColors.accent : AppColors.track,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 10),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(label,
                    textScaler: TextScaler.noScaling,
                    style: (on ? AppText.link : AppText.support).copyWith(
                        color: color,
                        height: 18 / 14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
