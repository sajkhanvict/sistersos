import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'notifications_screen.dart';
import 'plans_screen.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final settings = state.settings;
    final premium = user.plan == PlanTier.premium;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppPageHeader(
              title: 'Profile',
              subtitle: 'Privacy, plan and safety preferences',
              leadingOverride: const Padding(
                padding: EdgeInsets.only(right: 12),
                child: IconBadge(icon: Icons.person_rounded, color: AppColors.coral, size: 40, radius: 13),
              ),
              trailing: AppIconButton(
                icon: Icons.notifications_none_rounded,
                badgeCount: state.unreadNotificationCount,
                tooltip: 'Notifications',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProfileHeroCard(
                    user: user,
                    onEdit: () => _openEditProfile(context, state),
                  ),
                  const SizedBox(height: 12),
                  if (user.role == UserRole.both)
                    _ModeCard(
                      mode: user.mode,
                      onChanged: (mode) {
                        state.setMode(mode);
                        showAppSnack(
                          context,
                          mode == AppMode.protect
                              ? 'Protect mode is on. SOS and journeys come first.'
                              : 'Respond mode is on. Alerts and response tools come first.',
                          icon: mode == AppMode.protect ? Icons.favorite_rounded : Icons.shield_rounded,
                          color: mode == AppMode.protect ? AppColors.coralBright : AppColors.violet,
                        );
                      },
                    )
                  else
                    _SingleRoleCard(role: user.role),
                  const SizedBox(height: 12),
                  _PlanCard(
                    plan: user.plan,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
                      );
                    },
                  ),
                  if (user.role.canRespond) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      radius: 22,
                      child: Row(
                        children: [
                          IconBadge(
                            icon: user.onWatch ? Icons.shield_rounded : Icons.shield_outlined,
                            color: user.onWatch ? AppColors.safe : AppColors.muted,
                            size: 40,
                            iconSize: 19,
                            radius: 13,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(user.onWatch ? 'You\'re on watch' : 'You\'re off duty', style: appText(size: 13.5, weight: FontWeight.w800)),
                                const SizedBox(height: 3),
                                Text(
                                  user.onWatch
                                      ? 'Your Circles can count on you for SOS alerts and journey check-ins.'
                                      : 'You won\'t receive new SOS alerts from your Circles until you\'re back on watch.',
                                  style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: user.onWatch,
                            onChanged: (value) {
                              state.setOnWatch(value);
                              showAppSnack(
                                context,
                                value ? 'You\'re back on watch.' : 'You\'re off duty. Alerts are paused.',
                                icon: value ? Icons.shield_rounded : Icons.bedtime_rounded,
                                color: value ? AppColors.safe : AppColors.muted,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader(
              title: 'Privacy & safety controls',
              subtitle: 'You decide what your Circles can see and when you\'re alerted.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettingsGroup(
                    title: 'LOCATION & VISIBILITY',
                    children: [
                      _SettingSwitch(
                        icon: Icons.my_location_rounded,
                        color: AppColors.safe,
                        title: 'Share live location with Circles',
                        subtitle: 'When off, members see you as offline. An active SOS still shares your location.',
                        value: settings.shareLocationWithCircles,
                        onChanged: (value) {
                          state.updateSettings(settings.copyWith(shareLocationWithCircles: value));
                          showAppSnack(
                            context,
                            value
                                ? 'Live location sharing is on for your Circles.'
                                : 'Live location sharing is off. SOS still shares your location while active.',
                            icon: value ? Icons.location_on_rounded : Icons.location_off_rounded,
                            color: value ? AppColors.safe : AppColors.warning,
                          );
                        },
                      ),
                      _SettingSwitch(
                        icon: Icons.fact_check_outlined,
                        color: AppColors.violet,
                        title: 'Share journey check-ins',
                        subtitle: 'When off, check-ins still confirm you\'re safe but your position stays private. Missed check-ins always alert your Circle.',
                        value: settings.shareCheckIns,
                        onChanged: (value) {
                          state.updateSettings(settings.copyWith(shareCheckIns: value));
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  _SettingsGroup(
                    title: 'SILENT SOS',
                    children: [
                      _SettingSwitch(
                        icon: Icons.notifications_off_rounded,
                        color: AppColors.violet,
                        title: 'Start SOS in silent mode by default',
                        subtitle: 'No sound or vibration when SOS starts. Guardians still receive the critical alert.',
                        value: premium && settings.silentSosByDefault,
                        locked: !premium,
                        onChanged: (value) {
                          state.updateSettings(settings.copyWith(silentSosByDefault: value));
                          showAppSnack(
                            context,
                            value
                                ? 'Silent SOS is now the default. The swipe slider will start muted.'
                                : 'SOS alerts will sound and vibrate by default.',
                            icon: value ? Icons.notifications_off_rounded : Icons.notifications_active_rounded,
                            color: AppColors.violet,
                          );
                        },
                        onLockedTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  _SettingsGroup(
                    title: 'SMART NOTIFICATIONS',
                    children: [
                      _SettingSwitch(
                        icon: Icons.directions_run_rounded,
                        color: AppColors.info,
                        title: 'Guardian responses',
                        subtitle: 'When a Guardian is on the way, arrives, checks in or can\'t respond.',
                        value: settings.notifyGuardianResponses,
                        onChanged: (value) => state.updateSettings(settings.copyWith(notifyGuardianResponses: value)),
                      ),
                      _SettingSwitch(
                        icon: Icons.route_rounded,
                        color: AppColors.violet,
                        title: 'Journey reminders',
                        subtitle: 'Journey starts, nudges and arrival updates for you and your Circles.',
                        value: settings.notifyJourneyReminders,
                        onChanged: (value) => state.updateSettings(settings.copyWith(notifyJourneyReminders: value)),
                      ),
                      _SettingSwitch(
                        icon: Icons.warning_amber_rounded,
                        color: AppColors.warning,
                        title: 'Missed check-ins',
                        subtitle: 'Critical alerts when you or someone you watch misses a safety check-in.',
                        value: settings.notifyMissedCheckIns,
                        onChanged: (value) => state.updateSettings(settings.copyWith(notifyMissedCheckIns: value)),
                      ),
                      _SettingSwitch(
                        icon: Icons.group_add_rounded,
                        color: AppColors.coral,
                        title: 'Circle updates',
                        subtitle: 'Join requests, new members and Circle changes.',
                        value: settings.notifyCircleUpdates,
                        onChanged: (value) => state.updateSettings(settings.copyWith(notifyCircleUpdates: value)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  _SettingsGroup(
                    title: 'DISCREET DELIVERY',
                    children: [
                      _SettingSwitch(
                        icon: Icons.volume_up_rounded,
                        color: AppColors.coral,
                        title: 'Alert sounds',
                        subtitle: 'Play a sound for urgent alerts. Silent SOS stays quiet.',
                        value: settings.soundEnabled,
                        onChanged: (value) => state.updateSettings(settings.copyWith(soundEnabled: value)),
                      ),
                      _SettingSwitch(
                        icon: Icons.vibration_rounded,
                        color: AppColors.safe,
                        title: 'Vibration',
                        subtitle: 'Vibrate when an SOS or urgent update arrives. Silent SOS stays quiet.',
                        value: settings.vibrationEnabled,
                        onChanged: (value) => state.updateSettings(settings.copyWith(vibrationEnabled: value)),
                      ),
                      _SettingSwitch(
                        icon: Icons.preview_rounded,
                        color: AppColors.info,
                        title: 'Message previews',
                        subtitle: 'Show alert details in notifications. When off, notifications only say "Open SisterSOS".',
                        value: settings.messagePreviews,
                        onChanged: (value) => state.updateSettings(settings.copyWith(messagePreviews: value)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.shield_rounded, size: 15, color: AppColors.safe),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Critical SOS alerts are always delivered to eligible Guardians, even when a notification type is turned off. Silent SOS suppresses sound and vibration only.',
                            style: appText(size: 11, color: AppColors.muted, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SectionHeader(
              title: state.isLive ? 'Live account & data' : 'Preview & data',
              subtitle: state.isLive
                  ? 'How your account stays in sync across devices.'
                  : 'What is local in this build and what needs the cloud.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(15),
                    radius: 22,
                    child: Column(
                      children: [
                        _PreviewStatusRow(
                          icon: state.isLive ? Icons.cloud_done_rounded : Icons.phone_android_rounded,
                          color: AppColors.safe,
                          title: state.isLive ? 'Synced with Neon Postgres' : 'Stored on this device',
                          subtitle: state.isLive
                              ? 'Signed in as ${user.email.isEmpty ? user.name : user.email}. Circles, alerts, journeys and settings come from the SisterSOS server.'
                              : 'Circles, alerts, journeys and settings persist in local storage.',
                        ),
                        _PreviewStatusRow(
                          icon: state.isLive ? Icons.sync_rounded : Icons.cloud_off_rounded,
                          color: state.isLive ? AppColors.safe : AppColors.warning,
                          title: state.isLive
                              ? (state.liveOffline ? 'Realtime: reconnecting' : 'Realtime: live updates on')
                              : 'Cloud sync: not connected',
                          subtitle: state.isLive
                              ? 'Updates arrive over a live WebSocket. If it drops, the app reconnects and catches up automatically.'
                              : 'Email sign up and live sync need the SisterSOS API server. Use Create account on the welcome screen.',
                        ),
                        _PreviewStatusRow(
                          icon: Icons.notifications_active_outlined,
                          color: AppColors.info,
                          title: state.isLive ? 'Alerts: in the app while it is open' : 'Push: on-device only',
                          subtitle: 'Background push is not included yet. Your Circle still gets every alert and update in the app.',
                        ),
                        const _PreviewStatusRow(
                          icon: Icons.credit_card_rounded,
                          color: AppColors.violet,
                          title: 'Payments: preview mode',
                          subtitle: 'Plan changes are saved in the app. Stripe checkout is not connected yet.',
                          last: true,
                        ),
                      ],
                    ),
                  ),
                  if (state.isDemo) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      padding: const EdgeInsets.all(15),
                      radius: 22,
                      gradient: const LinearGradient(colors: [Color(0xFF2B2114), Color(0xFF17131C)]),
                      borderColor: AppColors.warning.withOpacity(0.3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const IconBadge(icon: Icons.auto_awesome_rounded, color: AppColors.warning, size: 38, iconSize: 18, radius: 12),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('You\'re exploring the demo', style: appText(size: 13.5, weight: FontWeight.w800)),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Sample Circles, a live SOS, a walk home and a watched journey are ready to test.',
                                      style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          GradientButton(
                            label: 'Reset demo data',
                            icon: Icons.restart_alt_rounded,
                            style: AppButtonStyle.secondary,
                            height: 44,
                            fontSize: 13,
                            onPressed: () async {
                              final ok = await showAppConfirm(
                                context,
                                title: 'Reset demo data?',
                                message: 'Chats, responder updates, journey progress and plan changes you made in the demo are restored to the original sample state.',
                                confirmLabel: 'Reset demo',
                                icon: Icons.restart_alt_rounded,
                              );
                              if (!ok) return;
                              // ignore: use_build_context_synchronously
                              if (!context.mounted) return;
                              state.startDemo();
                              showAppSnack(context, 'Demo data restored.', icon: Icons.restart_alt_rounded, color: AppColors.warning);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GradientButton(
                    label: 'Sign out',
                    icon: Icons.logout_rounded,
                    style: AppButtonStyle.softDanger,
                    height: 48,
                    fontSize: 14,
                    onPressed: () async {
                      final ok = await showAppConfirm(
                        context,
                        title: state.isLive ? 'Sign out of SisterSOS?' : 'Sign out and clear this device?',
                        message: state.isLive
                            ? 'Your account stays on the server and your Circles keep working. Sign in again with your email and password on any device.'
                            : 'Your local Circles, alerts, journeys and settings will be removed from this device. Sign in is not connected in this preview.',
                        confirmLabel: 'Sign out',
                        destructive: true,
                        icon: Icons.logout_rounded,
                      );
                      if (!ok) return;
                      // ignore: use_build_context_synchronously
                      if (!context.mounted) return;
                      await state.signOut();
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const LogoMark(size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          state.isLive ? 'SisterSOS · Live · ${state.serverUrl}' : 'SisterSOS · Local preview 1.0.0',
                          style: appText(size: 10.8, color: AppColors.mutedDark, weight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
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
    );
  }

  Future<void> _openEditProfile(BuildContext context, AppState state) async {
    final message = await showAppSheet<String>(
      context,
      builder: (_) => _EditProfileSheet(
        initialName: state.user.name,
        initialPhone: state.user.phone,
        initialRole: state.user.role,
      ),
    );
    if (message != null && context.mounted) {
      showAppSnack(context, message, icon: Icons.check_circle_rounded, color: AppColors.safe);
    }
  }
}

class _ProfileHeroCard extends StatelessWidget {
  final UserProfile user;
  final VoidCallback onEdit;

  const _ProfileHeroCard({required this.user, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final planColor = user.plan == PlanTier.premium ? AppColors.violet : AppColors.muted;
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 26,
      gradient: const LinearGradient(
        colors: [Color(0xFF231B30), Color(0xFF15111C)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderColor: AppColors.border,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(
            name: user.name,
            colorValue: user.colorValue,
            size: 62,
            online: true,
            ringColor: AppColors.surfaceHigh,
            ringWidth: 3,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 18, weight: FontWeight.w800, letterSpacing: -0.4, height: 1.2),
                ),
                if (user.email.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    user.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 12, color: AppColors.textSoft, weight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  user.phone.isEmpty ? 'No phone added' : user.phone,
                  style: appText(size: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Pill(label: user.role.label, icon: roleIconFor(user.role), color: roleColor(user.role), fontSize: 10.5, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                    Pill(label: user.plan.label, icon: user.plan == PlanTier.premium ? Icons.auto_awesome_rounded : Icons.bolt_rounded, color: planColor, fontSize: 10.5, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                    if (user.isDemo)
                      const Pill(label: 'DEMO', icon: Icons.science_rounded, color: AppColors.warning, fontSize: 9.5, padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                  ],
                ),
                const SizedBox(height: 11),
                GradientButton(
                  label: 'Edit profile',
                  icon: Icons.edit_rounded,
                  style: AppButtonStyle.secondary,
                  expand: false,
                  height: 38,
                  fontSize: 12.5,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  onPressed: onEdit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final AppMode mode;
  final ValueChanged<AppMode> onChanged;

  const _ModeCard({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final protect = mode == AppMode.protect;
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: protect ? Icons.favorite_rounded : Icons.shield_rounded,
                color: protect ? AppColors.coral : AppColors.violet,
                size: 36,
                iconSize: 17,
                radius: 12,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You\'re in ${mode.label} mode', style: appText(size: 13.5, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      protect
                          ? 'SOS and journeys come first. You can still respond to Circle alerts.'
                          : 'Alerts and response tools come first. You can still send SOS and start journeys.',
                      style: appText(size: 11.2, color: AppColors.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SegmentedPill(
            options: const [
              SegmentedOption('protect', 'Protect mode', icon: Icons.favorite_rounded),
              SegmentedOption('respond', 'Respond mode', icon: Icons.shield_rounded),
            ],
            selectedId: mode.name,
            onChanged: (value) {
              onChanged(value == 'respond' ? AppMode.respond : AppMode.protect);
            },
          ),
        ],
      ),
    );
  }
}

class _SingleRoleCard extends StatelessWidget {
  final UserRole role;

  const _SingleRoleCard({required this.role});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Row(
        children: [
          IconBadge(icon: roleIconFor(role), color: roleColor(role), size: 38, iconSize: 18, radius: 12),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${role.label} account', style: appText(size: 13.5, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  '${role.description} Change your role in Edit profile.',
                  style: appText(size: 11.4, color: AppColors.muted, height: 1.42),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanTier plan;
  final VoidCallback onTap;

  const _PlanCard({required this.plan, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final premium = plan == PlanTier.premium;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(15),
      radius: 24,
      gradient: LinearGradient(
        colors: premium
            ? const [Color(0xFF2F2352), Color(0xFF1A1428)]
            : const [Color(0xFF24202D), Color(0xFF17131D)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderColor: premium ? AppColors.violet.withOpacity(0.55) : AppColors.border,
      child: Row(
        children: [
          IconBadge(
            icon: premium ? Icons.auto_awesome_rounded : Icons.bolt_rounded,
            color: premium ? AppColors.violet : AppColors.textSoft,
            size: 44,
            iconSize: 21,
            radius: 14,
            filled: premium,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${plan.label} plan', style: appText(size: 14.5, weight: FontWeight.w800)),
                    const SizedBox(width: 7),
                    Pill(
                      label: premium ? 'ACTIVE' : 'CURRENT',
                      color: premium ? AppColors.violet : AppColors.muted,
                      fontSize: 8,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  premium
                      ? 'Unlimited Circles, Silent SOS, auto-SOS escalation and insights.'
                      : 'One Circle, instant SOS, standard check-ins and the Command Center.',
                  style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      premium ? 'Manage plan' : 'See Premium',
                      style: appText(size: 12, weight: FontWeight.w800, color: premium ? AppColors.violet : AppColors.coralBright),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 17, color: premium ? AppColors.violet : AppColors.coralBright),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 7),
          child: Text(title, style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 2),
          radius: 22,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  const Padding(
                    padding: EdgeInsets.only(left: 56, right: 12),
                    child: Divider(height: 1, color: AppColors.borderSoft),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool locked;
  final VoidCallback? onLockedTap;

  const _SettingSwitch({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.locked = false,
    this.onLockedTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: locked ? onLockedTap : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Icon(icon, size: 18, color: locked ? AppColors.mutedDark : color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: appText(size: 12.8, weight: FontWeight.w800, height: 1.32)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: appText(size: 11.2, color: AppColors.muted, height: 1.42)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (locked)
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Pill(
                  label: 'PREMIUM',
                  icon: Icons.lock_rounded,
                  color: AppColors.violet,
                  fontSize: 8.2,
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                ),
              )
            else
              Transform.scale(
                scale: 0.82,
                alignment: Alignment.topRight,
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewStatusRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool last;

  const _PreviewStatusRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, color: color, size: 34, iconSize: 16, radius: 11),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: appText(size: 12.5, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(subtitle, style: appText(size: 11.2, color: AppColors.muted, height: 1.42)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final UserRole initialRole;

  const _EditProfileSheet({
    required this.initialName,
    required this.initialPhone,
    required this.initialRole,
  });

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late UserRole _role;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _phoneController = TextEditingController(text: widget.initialPhone);
    _role = widget.initialRole;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final state = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await state.updateProfile(
      name: _nameController.text,
      phone: _phoneController.text,
      role: _role,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() {
        _busy = false;
        _error = result.message;
      });
      return;
    }
    Navigator.of(context).pop('Profile updated.');
  }

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Edit profile',
      subtitle: 'How your Circles see you.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('NAME', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              hintText: 'Your name',
              prefixIcon: Icon(Icons.person_rounded, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 16),
          Text('PHONE (OPTIONAL)', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 8),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              hintText: '+44 7700 900 000',
              prefixIcon: Icon(Icons.phone_rounded, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 18),
          Text('YOUR ROLE', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 8),
          for (final role in UserRole.values) ...[
            _RoleOption(
              role: role,
              selected: _role == role,
              onTap: () => setState(() {
                _role = role;
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          Text(
            'Both lets you switch between Protect and Respond mode at any time. Guardians get SOS alerts and response tools. Sisters send SOS and monitored journeys.',
            style: appText(size: 11.3, color: AppColors.muted, height: 1.45),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.danger.withOpacity(0.1),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.danger.withOpacity(0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.error_outline_rounded, size: 17, color: AppColors.coralBright),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: appText(size: 12, color: AppColors.coralBright, height: 1.4))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          GradientButton(
            label: _busy ? 'Saving…' : 'Save changes',
            icon: _busy ? null : Icons.check_rounded,
            onPressed: _busy ? null : _save,
          ),
        ],
      ),
    );
  }
}

class _RoleOption extends StatelessWidget {
  final UserRole role;
  final bool selected;
  final VoidCallback onTap;

  const _RoleOption({required this.role, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = roleColor(role);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color.withOpacity(0.65) : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            IconBadge(icon: roleIconFor(role), color: color, size: 36, iconSize: 17, radius: 12),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(role.label, style: appText(size: 13.2, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(role.description, style: appText(size: 11.2, color: AppColors.muted, height: 1.38)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? color : Colors.transparent,
                border: Border.all(color: selected ? color : AppColors.mutedDark, width: 1.6),
              ),
              alignment: Alignment.center,
              child: selected ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
            ),
          ],
        ),
      ),
    );
  }
}
