import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';

class PlansScreen extends StatelessWidget {
  const PlansScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final plan = state.user.plan;
    final premium = plan == PlanTier.premium;

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AppPageHeader(
                title: 'Plans',
                subtitle: 'Protect more of your everyday',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.warning.withOpacity(0.28)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const IconBadge(icon: Icons.science_rounded, color: AppColors.warning, size: 36, iconSize: 17, radius: 12),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Preview mode — no payments', style: appText(size: 12.8, weight: FontWeight.w800, color: AppColors.warning)),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Switch plans here to try every feature. No card is collected and nothing is charged. Stripe Checkout will replace this in production.',
                                    style: appText(size: 11.5, color: AppColors.textSoft, height: 1.45),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      _PlanOptionCard(
                        title: 'Free',
                        tagline: 'Core protection for you and one trusted Circle.',
                        price: '£0',
                        period: 'forever',
                        icon: Icons.bolt_rounded,
                        iconColor: AppColors.info,
                        features: const [
                          '1 trusted Circle',
                          'Instant swipe SOS with live location',
                          'Journey check-ins & missed check-in alerts',
                          'SOS Command Center, live map & chat',
                          'Guardian response coordination',
                          'On-device safety notifications',
                        ],
                        active: !premium,
                        buttonLabel: 'Switch to Free',
                        buttonStyle: AppButtonStyle.secondary,
                        onPressed: premium ? () => _downgrade(context, state) : null,
                      ),
                      const SizedBox(height: 14),
                      _PlanOptionCard(
                        title: 'Premium',
                        tagline: 'Full command-center protection for you and every Circle.',
                        price: '£4.99',
                        period: '/ month',
                        icon: Icons.auto_awesome_rounded,
                        iconColor: AppColors.violet,
                        highlighted: true,
                        badge: 'RECOMMENDED',
                        features: const [
                          'Everything in Free',
                          'Unlimited trusted Circles',
                          'Silent SOS — no sound or vibration',
                          'Auto-SOS escalation on missed check-ins',
                          'Priority guardian routing (Admins first)',
                          'Advanced response insights',
                        ],
                        footnote: 'Or £39.99 / year. Preview activation is free and instant.',
                        active: premium,
                        buttonLabel: 'Unlock Premium',
                        buttonStyle: AppButtonStyle.violet,
                        onPressed: premium ? null : () => _openCheckout(context, state),
                      ),
                      const SizedBox(height: 24),
                      Text('COMPARE PLANS', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
                      const SizedBox(height: 9),
                      const _ComparisonTable(),
                      const SizedBox(height: 20),
                      const _BillingInfoCard(),
                      const SizedBox(height: 16),
                      Text(
                        'Prices are shown in GBP for this preview. Final pricing, taxes and trials are configured in Stripe when payments are connected.',
                        textAlign: TextAlign.center,
                        style: appText(size: 10.5, color: AppColors.mutedDark, height: 1.45),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCheckout(BuildContext context, AppState state) async {
    final activated = await showAppSheet<bool>(
      context,
      builder: (sheetContext) => AppSheet(
        title: 'Premium preview',
        subtitle: 'Try every SisterSOS feature with no charge.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(colors: [Color(0xFF2F2352), Color(0xFF1A1428)]),
                border: Border.all(color: AppColors.violet.withOpacity(0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconBadge(icon: Icons.auto_awesome_rounded, color: AppColors.violet, size: 40, iconSize: 19, radius: 13, filled: true),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('SisterSOS Premium', style: appText(size: 14.5, weight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('Monthly plan', style: appText(size: 11.5, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('£4.99', style: appText(size: 19, weight: FontWeight.w800, letterSpacing: -0.4)),
                          Text('/ month', style: appText(size: 10.5, color: AppColors.muted)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  for (final line in const [
                    'Unlimited Circles',
                    'Silent SOS and auto-SOS escalation',
                    'Priority guardian routing',
                    'Advanced response insights',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, size: 16, color: AppColors.violet),
                          const SizedBox(width: 8),
                          Expanded(child: Text(line, style: appText(size: 12.3, color: AppColors.textSoft, weight: FontWeight.w600))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IconBadge(icon: Icons.credit_card_off_rounded, color: AppColors.warning, size: 36, iconSize: 17, radius: 12),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Payments are not connected yet', style: appText(size: 12.8, weight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                          AppScope.of(context).isLive
                              ? 'Plan changes on your live account are saved immediately for preview purposes. No card details are requested, stored or charged. When Stripe is connected, this action opens secure Stripe Checkout and activates Premium after payment.'
                              : 'This local preview does not process payments. No card details are requested, stored or charged. When Stripe is connected, this action opens secure Stripe Checkout and activates Premium after payment.',
                          style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Activate Premium preview',
              icon: Icons.auto_awesome_rounded,
              style: AppButtonStyle.violet,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
            const SizedBox(height: 8),
            GradientButton(
              label: 'Not now',
              style: AppButtonStyle.ghost,
              height: 44,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
          ],
        ),
      ),
    );
    if (activated != true) return;
    // ignore: use_build_context_synchronously
    if (!context.mounted) return;
    await state.setPlan(PlanTier.premium);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    showAppSnack(
      context,
      state.isLive
          ? 'Premium unlocked on your live account. No payment was taken.'
          : 'Premium preview unlocked. No charge was made.',
      icon: Icons.auto_awesome_rounded,
      color: AppColors.violet,
    );
  }

  Future<void> _downgrade(BuildContext context, AppState state) async {
    final ok = await showAppConfirm(
      context,
      title: 'Switch to Free?',
      message: 'Your existing Circles stay active. You won\'t be able to create or join another Circle, and Silent SOS, auto-SOS, priority routing and insights will lock.',
      confirmLabel: 'Switch to Free',
      icon: Icons.bolt_rounded,
    );
    if (!ok) return;
    // ignore: use_build_context_synchronously
    if (!context.mounted) return;
    await state.setPlan(PlanTier.free);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    showAppSnack(
      context,
      'You\'re on the Free plan. Existing Circles stay active.',
      icon: Icons.bolt_rounded,
      color: AppColors.info,
    );
  }
}

class _PlanOptionCard extends StatelessWidget {
  final String title;
  final String tagline;
  final String price;
  final String period;
  final IconData icon;
  final Color iconColor;
  final List<String> features;
  final bool highlighted;
  final String? badge;
  final String? footnote;
  final bool active;
  final String buttonLabel;
  final AppButtonStyle buttonStyle;
  final VoidCallback? onPressed;

  const _PlanOptionCard({
    required this.title,
    required this.tagline,
    required this.price,
    required this.period,
    required this.icon,
    required this.iconColor,
    required this.features,
    this.highlighted = false,
    this.badge,
    this.footnote,
    required this.active,
    required this.buttonLabel,
    required this.buttonStyle,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      radius: 26,
      gradient: highlighted
          ? const LinearGradient(
              colors: [Color(0xFF2E2254), Color(0xFF191426)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            )
          : null,
      borderColor: highlighted ? AppColors.violet.withOpacity(0.55) : AppColors.border,
      boxShadow: highlighted
          ? [BoxShadow(color: AppColors.violet.withOpacity(0.18), blurRadius: 30, offset: const Offset(0, 14))]
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(icon: icon, color: iconColor, size: 38, iconSize: 18, radius: 12, filled: highlighted),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            title,
                            style: appText(size: 18, weight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                        ),
                      ],
                    ),
                    if (badge != null) ...[
                      const SizedBox(height: 9),
                      Pill(
                        label: badge!,
                        icon: Icons.auto_awesome_rounded,
                        color: AppColors.violet,
                        fontSize: 8.8,
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      ),
                    ],
                    const SizedBox(height: 9),
                    Text(tagline, style: appText(size: 12, color: AppColors.muted, height: 1.45)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(price, style: appText(size: 25, weight: FontWeight.w800, letterSpacing: -0.8, height: 1.15)),
                  const SizedBox(height: 2),
                  Text(period, style: appText(size: 11, color: AppColors.muted, weight: FontWeight.w600)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 15),
          for (final feature in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: highlighted ? AppColors.violet : AppColors.safe,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(feature, style: appText(size: 12.3, color: AppColors.textSoft, height: 1.4, weight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 9),
          if (active)
            Container(
              height: 50,
              decoration: BoxDecoration(
                color: (highlighted ? AppColors.violet : AppColors.safe).withOpacity(0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: (highlighted ? AppColors.violet : AppColors.safe).withOpacity(0.3)),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_rounded, size: 18, color: highlighted ? AppColors.violet : AppColors.safe),
                  const SizedBox(width: 7),
                  Text(
                    highlighted ? 'Premium is active' : 'Your current plan',
                    style: appText(size: 14, weight: FontWeight.w800, color: highlighted ? AppColors.violet : AppColors.safe),
                  ),
                ],
              ),
            )
          else
            GradientButton(
              label: buttonLabel,
              icon: highlighted ? Icons.auto_awesome_rounded : Icons.swap_horiz_rounded,
              style: buttonStyle,
              height: 50,
              fontSize: 14,
              onPressed: onPressed,
            ),
          if (footnote != null) ...[
            const SizedBox(height: 9),
            Text(
              footnote!,
              textAlign: TextAlign.center,
              style: appText(size: 10.5, color: AppColors.mutedDark, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable();

  static const List<List<String>> _rows = [
    ['Trusted Circles', '1', 'Unlimited'],
    ['Swipe SOS, live map & chat', 'yes', 'yes'],
    ['Journey check-ins & alerts', 'yes', 'yes'],
    ['Guardian response tools', 'yes', 'yes'],
    ['Silent SOS', 'no', 'yes'],
    ['Auto-SOS escalation', 'no', 'yes'],
    ['Priority guardian routing', 'no', 'yes'],
    ['Advanced response insights', 'no', 'yes'],
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      radius: 24,
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(flex: 5, child: SizedBox()),
              Expanded(
                flex: 2,
                child: Text(
                  'Free',
                  textAlign: TextAlign.center,
                  style: appText(size: 11, weight: FontWeight.w800, color: AppColors.info),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'Premium',
                  textAlign: TextAlign.center,
                  style: appText(size: 11, weight: FontWeight.w800, color: AppColors.violet),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: AppColors.borderSoft),
          ),
          for (var i = 0; i < _rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      _rows[i][0],
                      style: appText(size: 11.8, weight: FontWeight.w600, color: AppColors.textSoft, height: 1.35),
                    ),
                  ),
                  Expanded(flex: 2, child: Center(child: _cell(_rows[i][1], AppColors.info))),
                  Expanded(flex: 3, child: Center(child: _cell(_rows[i][2], AppColors.violet))),
                ],
              ),
            ),
            if (i < _rows.length - 1)
              const Divider(height: 1, color: AppColors.borderSoft),
          ],
        ],
      ),
    );
  }

  Widget _cell(String value, Color color) {
    if (value == 'yes') {
      return const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.safe);
    }
    if (value == 'no') {
      return const Icon(Icons.remove_circle_outline_rounded, size: 17, color: AppColors.mutedDark);
    }
    return Text(
      value,
      textAlign: TextAlign.center,
      style: appText(size: 11.2, weight: FontWeight.w800, color: color),
    );
  }
}

class _BillingInfoCard extends StatelessWidget {
  const _BillingInfoCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              IconBadge(icon: Icons.credit_card_rounded, color: AppColors.info, size: 36, iconSize: 17, radius: 12),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'When Stripe is connected',
                  style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _BillingRow(
            icon: Icons.lock_rounded,
            text: 'Stripe Checkout handles cards, Apple Pay and Google Pay securely. SisterSOS never sees your card details.',
          ),
          const _BillingRow(
            icon: Icons.receipt_long_rounded,
            text: 'Stripe Billing manages renewals, receipts and the customer portal so you can cancel in a tap.',
          ),
          const _BillingRow(
            icon: Icons.swap_horiz_rounded,
            text: 'Cancelling or downgrading keeps your existing Circles safe. Premium features lock at the end of the billing period.',
            last: true,
          ),
        ],
      ),
    );
  }
}

class _BillingRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool last;

  const _BillingRow({required this.icon, required this.text, this.last = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: AppColors.info),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: appText(size: 11.8, color: AppColors.muted, height: 1.45))),
        ],
      ),
    );
  }
}
