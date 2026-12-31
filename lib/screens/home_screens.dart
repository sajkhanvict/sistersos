import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/journey_cards.dart';
import '../widgets/sos_swipe_card.dart';
import 'circle_detail_screen.dart';
import 'command_center_screen.dart';
import 'journey_detail_screen.dart';
import 'notifications_screen.dart';
import 'plans_screen.dart';
import 'start_journey_screen.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final showRespond = user.mode == AppMode.respond && user.role.canRespond;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: showRespond
          ? const _RespondHome(key: ValueKey('respond-home'))
          : const _ProtectHome(key: ValueKey('protect-home')),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final bool showModeToggle;

  const _HomeHeader({required this.showModeToggle});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const BrandLockup(markSize: 32, fontSize: 17),
            const Spacer(),
            AppIconButton(
              icon: Icons.notifications_none_rounded,
              badgeCount: state.unreadNotificationCount,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
                );
              },
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => state.setTabIndex(4),
              child: Avatar(
                name: user.name,
                colorValue: user.colorValue,
                size: 42,
                ringColor: AppColors.coral.withOpacity(0.5),
                ringWidth: 1.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          '${greetingFor(state.now.value)},',
          style: appText(size: 13, weight: FontWeight.w600, color: AppColors.muted),
        ),
        const SizedBox(height: 1),
        Row(
          children: [
            Expanded(
              child: Text(
                firstNameOf(user.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: appText(size: 29, weight: FontWeight.w800, letterSpacing: -0.8, height: 1.15),
              ),
            ),
            if (!showModeToggle)
              Pill(
                label: user.role.label,
                icon: roleIconFor(user.role),
                color: roleColor(user.role),
              )
            else
              Pill(
                label: '${user.role.label} mode',
                icon: Icons.auto_awesome_rounded,
                color: AppColors.violet,
                fontSize: 10.5,
              ),
          ],
        ),
        if (showModeToggle) ...[
          const SizedBox(height: 13),
          SegmentedPill(
            options: const [
              SegmentedOption('protect', 'Protect', icon: Icons.favorite_rounded),
              SegmentedOption('respond', 'Respond', icon: Icons.shield_rounded),
            ],
            selectedId: user.mode.name,
            onChanged: (value) {
              state.setMode(value == 'respond' ? AppMode.respond : AppMode.protect);
            },
          ),
        ],
        const SizedBox(height: 12),
        _LocationPill(),
      ],
    );
  }
}

class _LocationPill extends StatefulWidget {
  @override
  State<_LocationPill> createState() => _LocationPillState();
}

class _LocationPillState extends State<_LocationPill> {
  Future<void> _turnOnLocation() async {
    final retry = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.7),
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconBadge(
                icon: Icons.location_off_rounded,
                color: AppColors.coral,
                size: 52,
                iconSize: 25,
                radius: 18,
              ),
              const SizedBox(height: 16),
              Text('Turn on location', textAlign: TextAlign.center, style: appText(size: 19, weight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                'SisterSOS needs your phone location to show you and your Guardians where you really are on the map, for SOS and journeys.',
                textAlign: TextAlign.center,
                style: appText(size: 13.5, color: AppColors.muted, height: 1.5),
              ),
              const SizedBox(height: 20),
              GradientButton(
                label: 'Try again',
                icon: Icons.my_location_rounded,
                height: 48,
                onPressed: () => Navigator.of(dialogContext).pop(true),
              ),
              const SizedBox(height: 8),
              GradientButton(
                label: 'Open phone settings',
                style: AppButtonStyle.ghost,
                height: 44,
                onPressed: () {
                  Navigator.of(dialogContext).pop(false);
                  openAppSettings();
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (retry != true || !mounted) return;
    final state = AppScope.of(context);
    final ok = await state.refreshMyLocation();
    if (!mounted) return;
    if (!ok) {
      showAppSnack(
        context,
        'Location is still off. Allow location for SisterSOS in phone settings.',
        icon: Icons.location_off_rounded,
        color: AppColors.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final sharing = state.settings.shareLocationWithCircles;
    final denied = state.locationDenied;
    final dotColor = denied ? AppColors.warning : (sharing ? AppColors.safe : AppColors.warning);
    final label = denied
        ? 'Location off · Tap to turn on'
        : (sharing ? 'Live · ${user.locationLabel}' : 'Location hidden on routine map · SOS still shares it');
    final trailing = denied ? 'Fix' : (sharing ? 'Accuracy ${user.locationAccuracyM.round()} m' : 'Privacy');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: denied ? _turnOnLocation : () => state.setTabIndex(2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface.withOpacity(0.85),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: denied ? AppColors.warning.withOpacity(0.45) : AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: dotColor.withOpacity(0.7), blurRadius: 7)],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: appText(size: 12, weight: FontWeight.w700, color: AppColors.textSoft),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              trailing,
              style: appText(size: 10.5, weight: FontWeight.w600, color: denied ? AppColors.coralBright : AppColors.muted),
            ),
            const SizedBox(width: 3),
            Icon(
              denied ? Icons.my_location_rounded : Icons.chevron_right_rounded,
              size: 16,
              color: denied ? AppColors.coralBright : AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Protect home (Sister dashboard)
// ---------------------------------------------------------------------------

class _ProtectHome extends StatefulWidget {
  const _ProtectHome({Key? key}) : super(key: key);

  @override
  State<_ProtectHome> createState() => _ProtectHomeState();
}

class _ProtectHomeState extends State<_ProtectHome> {
  String? _selectedCircleId;
  bool _silent = false;
  bool _silentReady = false;
  bool _silentDefault = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    final nextDefault = state.settings.silentSosByDefault && state.user.plan == PlanTier.premium;
    // Follow the profile setting until the user flips the card toggle themselves.
    if (!_silentReady || nextDefault != _silentDefault) {
      _silent = nextDefault;
      _silentDefault = nextDefault;
      _silentReady = true;
    }
  }

  Future<void> _triggerSos(AppState state, String circleId) async {
    final alert = await state.triggerOwnSos(circleId: circleId, silent: _silent);
    if (!mounted) return;
    if (alert == null) {
      showAppSnack(
        context,
        state.lastActionError ?? 'Could not start SOS. Check your Circle.',
        icon: Icons.error_outline_rounded,
        color: AppColors.coralBright,
      );
      return;
    }
    final circleName = state.circleName(circleId);
    state.setTabIndex(2);
    showAppSnack(
      context,
      alert.silent
          ? 'Silent SOS sent to $circleName. Guardians have your live location.'
          : 'SOS sent to $circleName. Guardians have your live location.',
      icon: Icons.sos_rounded,
      color: AppColors.coralBright,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    String? selectedId = _selectedCircleId;
    if (selectedId == null || !state.circles.any((c) => c.id == selectedId)) {
      selectedId = state.circles.isEmpty ? null : state.circles.first.id;
    }
    final activeOwn = state.ownActiveAlert;
    final incoming = state.incomingActiveAlerts;
    final activeJourney = state.activeOwnJourney;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _HomeHeader(showModeToggle: user.role == UserRole.both),
            ),
            const SizedBox(height: 16),
            for (final alert in incoming.take(2))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: _IncomingAlertBanner(
                  alert: alert,
                  onTap: () => state.setTabIndex(2),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: activeOwn != null
                  ? _OwnSosActiveCard(
                      alert: activeOwn,
                      circleName: state.circleName(activeOwn.circleId),
                      onOpen: () => state.setTabIndex(2),
                    )
                  : SosSwipeCard(
                      circles: state.circles,
                      selectedCircleId: selectedId,
                      onCircleChanged: (id) => setState(() => _selectedCircleId = id),
                      silent: _silent,
                      isPremium: user.plan == PlanTier.premium,
                      onLockedSilent: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
                        );
                      },
                      onSilentChanged: (value) => setState(() => _silent = value),
                      onTrigger: () async {
                        final circleId = selectedId;
                        if (circleId == null) {
                          state.setTabIndex(1);
                          return;
                        }
                        await _triggerSos(state, circleId);
                      },
                    ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _QuickActions(
                activeJourney: activeJourney,
                onStartJourney: () {
                  if (activeJourney != null) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => JourneyDetailScreen(journeyId: activeJourney.id),
                      ),
                    );
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const StartJourneyScreen()),
                    );
                  }
                },
                onCheckIn: () async {
                  final journey = activeJourney;
                  if (journey == null) {
                    showAppSnack(
                      context,
                      'Start a journey first. Then you can check in along the way.',
                      icon: Icons.route_rounded,
                      color: AppColors.violet,
                    );
                    return;
                  }
                  final result = await state.checkInJourney(journey.id);
                  if (!mounted) return;
                  showAppSnack(
                    context,
                    result.message,
                    icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                    color: result.ok ? AppColors.safe : AppColors.warning,
                  );
                },
                onOpenMap: () => state.setTabIndex(2),
                guardiansOnWatch: _guardiansOnWatch(state),
                hasJourney: activeJourney != null,
              ),
            ),
            if (activeJourney != null) ...[
              const SectionHeader(title: 'On the move', subtitle: 'Someone is watching until you arrive.'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ActiveJourneyCard(
                  journey: activeJourney,
                  circleName: state.circleName(activeJourney.circleId),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => JourneyDetailScreen(journeyId: activeJourney.id),
                      ),
                    );
                  },
                  onCheckIn: () async {
                    final result = await state.checkInJourney(activeJourney.id);
                    if (!mounted) return;
                    showAppSnack(
                      context,
                      result.message,
                      icon: Icons.check_circle_rounded,
                      color: AppColors.safe,
                    );
                  },
                ),
              ),
            ],
            SectionHeader(
              title: 'Your Circles',
              subtitle: state.circles.isEmpty
                  ? 'Create or join a Circle to build your safety network.'
                  : '${state.circles.length} private ${state.circles.length == 1 ? 'Circle' : 'Circles'} · ${_totalMembers(state)} trusted people',
              actionLabel: 'Manage',
              onAction: () => state.setTabIndex(1),
            ),
            if (state.circles.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _NoCirclesCard(
                  onCreate: () => state.setTabIndex(1),
                  onJoin: () => state.setTabIndex(1),
                ),
              )
            else
              SizedBox(
                height: 180,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: state.circles.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final circle = state.circles[index];
                    return _CirclePreviewCard(
                      circle: circle,
                      pendingCount: state.requestsForCircle(circle.id).length,
                      isAdmin: circle.isAdmin(user.id),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CircleDetailScreen(circleId: circle.id),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            if (state.notifications.isNotEmpty) ...[
              SectionHeader(
                title: 'Recent activity',
                actionLabel: 'See all',
                onAction: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < state.notifications.length.clamp(0, 3); i++) ...[
                        _ActivityRow(notification: state.notifications[i]),
                        if (i < state.notifications.length.clamp(0, 3) - 1)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: Divider(),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 26),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 12, color: AppColors.mutedDark),
                  const SizedBox(width: 5),
                  Text(
                    state.isLive ? 'Live · Synced privately with your Circles' : 'Local preview · Your data stays on this device',
                    style: appText(size: 10.5, color: AppColors.mutedDark),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

int _totalMembers(AppState state) {
  final ids = <String>{};
  for (final circle in state.circles) {
    for (final member in circle.members) {
      ids.add(member.id);
    }
  }
  return ids.length;
}

int _guardiansOnWatch(AppState state) {
  final ids = <String>{};
  for (final circle in state.circles) {
    for (final member in circle.responders) {
      if (member.id != state.profile?.id) ids.add(member.id);
    }
  }
  return ids.length;
}

class _IncomingAlertBanner extends StatelessWidget {
  final SosAlert alert;
  final VoidCallback onTap;

  const _IncomingAlertBanner({required this.alert, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 20,
      gradient: const LinearGradient(colors: [Color(0xFF3E1420), Color(0xFF25121B)]),
      borderColor: AppColors.coral.withOpacity(0.45),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.coral.withOpacity(0.2),
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.coral.withOpacity(0.5)),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.sos_rounded, color: AppColors.coralBright, size: 19),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${alert.triggeredByName} needs help',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 13.5, weight: FontWeight.w800, color: AppColors.text),
                ),
                const SizedBox(height: 2),
                NowBuilder(
                  builder: (context, now) => Text(
                    '${state.circleName(alert.circleId)} · ${timeAgo(alert.startedAt, now)} · Tap to help coordinate',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 11, color: AppColors.rose),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.coralBright),
        ],
      ),
    );
  }
}

class _OwnSosActiveCard extends StatelessWidget {
  final SosAlert alert;
  final String circleName;
  final VoidCallback onOpen;

  const _OwnSosActiveCard({required this.alert, required this.circleName, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      gradient: const LinearGradient(colors: [Color(0xFF481724), Color(0xFF241019)]),
      borderColor: AppColors.coral.withOpacity(0.6),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.coral,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppColors.coral.withOpacity(0.5), blurRadius: 18)],
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.sos_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('YOUR SOS IS ACTIVE', style: appText(size: 11, weight: FontWeight.w800, color: AppColors.coralBright, letterSpacing: 0.8)),
                        if (alert.silent) ...[
                          const SizedBox(width: 7),
                          const Pill(label: 'SILENT', color: AppColors.violet, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    NowBuilder(
                      builder: (context, now) => Text(
                        '$circleName · live for ${formatElapsed(alert.startedAt, now)}',
                        style: appText(size: 12.5, weight: FontWeight.w600, color: AppColors.textSoft),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            alert.responders.isEmpty
                ? 'Guardians in $circleName are being alerted. Keep this screen close.'
                : '${alert.responders.where((r) => r.status != ResponderStatus.unable).length} Guardian${alert.responders.where((r) => r.status != ResponderStatus.unable).length == 1 ? '' : 's'} responding. Open the Command Center to follow help in real time.',
            style: appText(size: 12, color: AppColors.textSoft, height: 1.45),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: 'Open Command Center',
            icon: Icons.radar_rounded,
            trailingIcon: Icons.arrow_forward_rounded,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  final Journey? activeJourney;
  final VoidCallback onStartJourney;
  final VoidCallback onCheckIn;
  final VoidCallback onOpenMap;
  final int guardiansOnWatch;
  final bool hasJourney;

  const _QuickActions({
    required this.activeJourney,
    required this.onStartJourney,
    required this.onCheckIn,
    required this.onOpenMap,
    required this.guardiansOnWatch,
    required this.hasJourney,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickAction(
            icon: activeJourney == null ? Icons.route_rounded : Icons.map_rounded,
            color: AppColors.violet,
            title: activeJourney == null ? 'Start journey' : 'View journey',
            subtitle: activeJourney == null ? 'Share your route' : '$guardiansOnWatch on watch',
            onTap: onStartJourney,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickAction(
            icon: Icons.touch_app_rounded,
            color: hasJourney ? AppColors.safe : AppColors.muted,
            title: 'Check in',
            subtitle: hasJourney ? 'I\'m safe' : 'No journey yet',
            onTap: onCheckIn,
            muted: !hasJourney,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickAction(
            icon: Icons.radar_rounded,
            color: AppColors.coral,
            title: 'Command',
            subtitle: guardiansOnWatch > 0 ? '$guardiansOnWatch on watch' : 'Open live map',
            onTap: onOpenMap,
          ),
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool muted;

  const _QuickAction({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      radius: 20,
      borderColor: muted ? AppColors.borderSoft : AppColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, color: muted ? AppColors.muted : color, size: 36, iconSize: 18, radius: 12),
          const SizedBox(height: 11),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: appText(size: 12.5, weight: FontWeight.w800, color: muted ? AppColors.textSoft : AppColors.text),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: appText(size: 10.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _CirclePreviewCard extends StatelessWidget {
  final Circle circle;
  final int pendingCount;
  final bool isAdmin;
  final VoidCallback onTap;

  const _CirclePreviewCard({
    required this.circle,
    required this.pendingCount,
    required this.isAdmin,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color(circle.colorValue);
    final responders = circle.responders;
    return SizedBox(
      width: 244,
      height: 178,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(15),
        radius: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(icon: circleIconFor(circle.iconKey), color: color, size: 38, iconSize: 19, radius: 13),
                const Spacer(),
                if (pendingCount > 0)
                  Pill(
                    label: '$pendingCount pending',
                    icon: Icons.hourglass_top_rounded,
                    color: AppColors.warning,
                    fontSize: 9.5,
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  )
                else
                  Pill(
                    label: isAdmin ? 'ADMIN' : 'MEMBER',
                    color: isAdmin ? AppColors.safe : AppColors.muted,
                    fontSize: 8.5,
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              circle.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appText(size: 15, weight: FontWeight.w800, letterSpacing: -0.2),
            ),
            const SizedBox(height: 3),
            Text(
              circle.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
            ),
            const Spacer(),
            Row(
              children: [
                AvatarStack(members: circle.members, size: 26, maxVisible: 3),
                const Spacer(),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                Text(
                  '${responders.length} on watch',
                  style: appText(size: 10.5, weight: FontWeight.w700, color: AppColors.textSoft),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NoCirclesCard extends StatelessWidget {
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  const _NoCirclesCard({required this.onCreate, required this.onJoin});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const IconBadge(icon: Icons.group_add_rounded, color: AppColors.violet, size: 46),
          const SizedBox(height: 12),
          Text('You\'re not in a Circle yet', style: appText(size: 15, weight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Circles are private groups of people who look out for each other.',
            textAlign: TextAlign.center,
            style: appText(size: 12, color: AppColors.muted, height: 1.45),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: GradientButton(label: 'Create', icon: Icons.add_rounded, height: 44, fontSize: 13, onPressed: onCreate)),
              const SizedBox(width: 8),
              Expanded(child: GradientButton(label: 'Join', icon: Icons.key_rounded, style: AppButtonStyle.secondary, height: 44, fontSize: 13, onPressed: onJoin)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  final AppNotification notification;

  const _ActivityRow({required this.notification});

  @override
  Widget build(BuildContext context) {
    final color = notificationColorFor(notification.type, notification.severity);
    return NowBuilder(
      builder: (context, now) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            IconBadge(
              icon: notificationIconFor(notification.type, notification.severity),
              color: color,
              size: 36,
              iconSize: 17,
              radius: 12,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(
                      size: 12.5,
                      weight: notification.read ? FontWeight.w600 : FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    notification.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(timeAgo(notification.at, now), style: appText(size: 10, color: AppColors.mutedDark)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Respond home (Guardian dashboard)
// ---------------------------------------------------------------------------

class _PersonRef {
  final Circle circle;
  final CircleMember member;

  _PersonRef(this.circle, this.member);
}

List<_PersonRef> _peopleToProtect(AppState state) {
  final me = state.profile;
  if (me == null) return [];
  final refs = <_PersonRef>[];
  for (final circle in state.circles) {
    for (final member in circle.members) {
      if (member.id != me.id) refs.add(_PersonRef(circle, member));
    }
  }
  refs.sort((a, b) {
    if (a.member.isOnline != b.member.isOnline) return a.member.isOnline ? -1 : 1;
    final ag = a.member.role.canRespond ? 0 : 1;
    final bg = b.member.role.canRespond ? 0 : 1;
    return ag.compareTo(bg);
  });
  return refs;
}

class _RespondHome extends StatelessWidget {
  const _RespondHome({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final active = <SosAlert>[
      ...state.incomingActiveAlerts,
      if (state.ownActiveAlert != null) state.ownActiveAlert!,
    ];
    final people = _peopleToProtect(state);
    final resolved = state.resolvedAlerts;
    final canDrill = state.incomingActiveAlerts.isEmpty &&
        state.circles.any((c) => c.members.any((m) => m.id != user.id));

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _HomeHeader(showModeToggle: user.role == UserRole.both),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _OnWatchCard(isOnWatch: user.onWatch, circleCount: state.circles.length),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
              child: Row(
                children: [
                  Text('Active alerts', style: appText(size: 18, weight: FontWeight.w800, letterSpacing: -0.3)),
                  const SizedBox(width: 8),
                  if (active.isNotEmpty)
                    Pill(
                      label: '${active.length} LIVE',
                      color: AppColors.coralBright,
                      fontSize: 9,
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    ),
                  const Spacer(),
                  Text(
                    user.onWatch ? 'Listening for your Circles' : 'You\'re off duty',
                    style: appText(size: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (active.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _CalmCard(),
              )
            else
              for (final alert in active)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _ResponderAlertCard(
                    alert: alert,
                    onOpen: () => state.setTabIndex(2),
                  ),
                ),
            if (canDrill && !state.isLive)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: _DrillCard(
                  onStart: () {
                    final alert = state.triggerIncomingDemoSos();
                    if (alert == null) {
                      showAppSnack(
                        context,
                        'Add another member to a Circle before running a drill.',
                        icon: Icons.info_outline_rounded,
                        color: AppColors.warning,
                      );
                      return;
                    }
                    state.setTabIndex(2);
                    showAppSnack(
                      context,
                      'Incoming SOS drill started for ${alert.triggeredByName}.',
                      icon: Icons.sos_rounded,
                      color: AppColors.coralBright,
                    );
                  },
                ),
              ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _InsightsCard(locked: user.plan != PlanTier.premium),
            ),
            if (people.isNotEmpty) ...[
              SectionHeader(
                title: 'People you protect',
                subtitle: 'Live status from your Circles',
                actionLabel: 'Circles',
                onAction: () => state.setTabIndex(1),
              ),
              for (final ref in people.take(4))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: _PersonRow(
                    person: ref,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CircleDetailScreen(circleId: ref.circle.id),
                        ),
                      );
                    },
                  ),
                ),
            ],
            if (resolved.isNotEmpty) ...[
              const SectionHeader(
                title: 'Past alerts',
                subtitle: 'Archived chats stay available for review.',
              ),
              for (final alert in resolved.take(2))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: _PastAlertRow(
                    alert: alert,
                    circleName: state.circleName(alert.circleId),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CommandCenterScreen(alertId: alert.id),
                        ),
                      );
                    },
                  ),
                ),
            ],
            const SizedBox(height: 22),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 12, color: AppColors.mutedDark),
                  const SizedBox(width: 5),
                  Text(state.isLive ? 'Live · Synced privately with your Circles' : 'Local preview · Your data stays on this device', style: appText(size: 10.5, color: AppColors.mutedDark)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnWatchCard extends StatelessWidget {
  final bool isOnWatch;
  final int circleCount;

  const _OnWatchCard({required this.isOnWatch, required this.circleCount});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final color = isOnWatch ? AppColors.safe : AppColors.muted;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      gradient: isOnWatch
          ? const LinearGradient(
              colors: [Color(0xFF13271F), Color(0xFF16141D)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            )
          : null,
      borderColor: isOnWatch ? AppColors.safe.withOpacity(0.3) : AppColors.border,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.14),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.35)),
            ),
            alignment: Alignment.center,
            child: Icon(isOnWatch ? Icons.shield_rounded : Icons.bedtime_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isOnWatch ? 'You\'re on watch' : 'You\'re off duty',
                      style: appText(size: 15, weight: FontWeight.w800),
                    ),
                    const SizedBox(width: 6),
                    if (isOnWatch)
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppColors.safe,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: AppColors.safe.withOpacity(0.8), blurRadius: 6)],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  isOnWatch
                      ? 'Ready to respond across $circleCount ${circleCount == 1 ? 'Circle' : 'Circles'}.'
                      : 'Go on watch when you can respond to a Circle.',
                  style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
          Switch(value: isOnWatch, onChanged: state.setOnWatch),
        ],
      ),
    );
  }
}

class _CalmCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.safeGradient,
              boxShadow: [BoxShadow(color: AppColors.safe.withOpacity(0.28), blurRadius: 18)],
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.verified_user_rounded, color: Color(0xFF06251B), size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('All quiet. You\'re on watch.', style: appText(size: 15, weight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'No active SOS in your Circles. We\'ll alert you the moment someone needs help.',
                  style: appText(size: 12, color: AppColors.muted, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResponderAlertCard extends StatelessWidget {
  final SosAlert alert;
  final VoidCallback onOpen;

  const _ResponderAlertCard({required this.alert, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final own = alert.triggeredById == user.id;
    final circle = state.circleById(alert.circleId);
    final victim = circle?.memberById(alert.triggeredById);
    final km = distanceKm(user.point, alert.point);
    final eta = etaMinutes(km);
    final myStatus = alert.responderFor(user.id);
    return AppCard(
      onTap: onOpen,
      padding: const EdgeInsets.all(16),
      radius: 24,
      gradient: const LinearGradient(
        colors: [Color(0xFF431523), Color(0xFF23101A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderColor: AppColors.coral.withOpacity(0.48),
      boxShadow: [
        BoxShadow(color: AppColors.coral.withOpacity(0.12), blurRadius: 24, offset: const Offset(0, 10)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(
                name: alert.triggeredByName,
                colorValue: victim?.colorValue ?? 0xFFFF6B7D,
                size: 46,
                ringColor: AppColors.coral,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            alert.triggeredByName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: appText(size: 16, weight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (own)
                          const Pill(label: 'YOUR SOS', color: AppColors.coralBright, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3))
                        else if (alert.silent)
                          const Pill(label: 'SILENT', color: AppColors.violet, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SOS · ${state.circleName(alert.circleId)} · ${alert.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 11.5, color: AppColors.rose),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              NowBuilder(
                builder: (context, now) => Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('LIVE', style: appText(size: 8.5, weight: FontWeight.w800, color: AppColors.coralBright, letterSpacing: 0.7)),
                    const SizedBox(height: 2),
                    Text(formatElapsed(alert.startedAt, now), style: appText(size: 14, weight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            '"${alert.message}"',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: appText(size: 12.5, color: AppColors.textSoft, height: 1.45),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.07)),
            ),
            child: Row(
              children: [
                Icon(own ? Icons.notifications_active_rounded : Icons.near_me_rounded, size: 15, color: AppColors.coralBright),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    own
                        ? '${alert.responders.length} Guardian${alert.responders.length == 1 ? '' : 's'} responding'
                        : myStatus != null
                            ? 'Your status: ${myStatus.status.label}'
                            : '${formatDistanceKm(km)} away · ETA $eta min',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 11.5, weight: FontWeight.w700, color: AppColors.textSoft),
                  ),
                ),
                Text('Open command center', style: appText(size: 11.5, weight: FontWeight.w800, color: AppColors.coralBright)),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.coralBright),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrillCard extends StatelessWidget {
  final VoidCallback onStart;

  const _DrillCard({required this.onStart});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 20,
      color: AppColors.surfaceHigh,
      child: Row(
        children: [
          const IconBadge(icon: Icons.science_rounded, color: AppColors.violet, size: 40, iconSize: 19, radius: 13),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Test the command center', style: appText(size: 13, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('Run an incoming SOS drill from a Circle member.', style: appText(size: 11, color: AppColors.muted, height: 1.35)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GradientButton(
            label: 'Start drill',
            icon: Icons.play_arrow_rounded,
            style: AppButtonStyle.violet,
            expand: false,
            height: 38,
            fontSize: 11.5,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}

class _InsightsCard extends StatelessWidget {
  final bool locked;

  const _InsightsCard({required this.locked});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.insights_rounded, color: AppColors.violet, size: 40, iconSize: 19, radius: 13),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Response insights', style: appText(size: 14.5, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Your guardian activity · last 7 days', style: appText(size: 11, color: AppColors.muted)),
                  ],
                ),
              ),
              Pill(
                label: locked ? 'LOCKED' : 'PREMIUM',
                icon: locked ? Icons.lock_rounded : Icons.auto_awesome_rounded,
                color: locked ? AppColors.warning : AppColors.violet,
                fontSize: 8.5,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Opacity(
            opacity: locked ? 0.32 : 1,
            child: Column(
              children: [
                Row(
                  children: const [
                    Expanded(child: _InsightMetric(value: '4m 12s', label: 'Avg response')),
                    SizedBox(width: 8),
                    Expanded(child: _InsightMetric(value: '6', label: 'Alerts answered')),
                    SizedBox(width: 8),
                    Expanded(child: _InsightMetric(value: '94%', label: 'Check-ins kept')),
                  ],
                ),
                const SizedBox(height: 14),
                const _InsightBars(),
              ],
            ),
          ),
          if (locked) ...[
            const SizedBox(height: 12),
            Text(
              'See your average response time, weekly trends and answered alerts with Premium.',
              style: appText(size: 11.5, color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 10),
            GradientButton(
              label: 'Unlock with Premium',
              icon: Icons.auto_awesome_rounded,
              style: AppButtonStyle.violet,
              height: 42,
              fontSize: 13,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _InsightMetric extends StatelessWidget {
  final String value;
  final String label;

  const _InsightMetric({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: appText(size: 17, weight: FontWeight.w800, letterSpacing: -0.4)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: appText(size: 9.8, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _InsightBars extends StatelessWidget {
  const _InsightBars();

  @override
  Widget build(BuildContext context) {
    const heights = [0.48, 0.66, 0.38, 0.82, 0.6, 0.94, 0.72];
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < heights.length; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 54,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: heights[i],
                      child: Container(
                        width: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: i == 5
                                ? [AppColors.coralBright, AppColors.coralDeep]
                                : [AppColors.violet, AppColors.violet.withOpacity(0.35)],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(days[i], style: appText(size: 9.5, weight: FontWeight.w600, color: AppColors.mutedDark)),
              ],
            ),
          ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  final _PersonRef person;
  final VoidCallback onTap;

  const _PersonRow({required this.person, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final member = person.member;
    final km = distanceKm(state.user.point, member.point);
    final live = member.isOnline && member.isSharingLocation;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      radius: 20,
      child: Row(
        children: [
          Avatar(
            name: member.name,
            colorValue: member.colorValue,
            size: 42,
            online: member.isOnline,
            ringColor: AppColors.surface,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 13.5, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${member.relationship} · ${person.circle.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (live)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: AppColors.safe, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    Text('LIVE', style: appText(size: 8.5, weight: FontWeight.w800, color: AppColors.safe, letterSpacing: 0.5)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(formatDistanceKm(km), style: appText(size: 11, weight: FontWeight.w700, color: AppColors.textSoft)),
              ],
            )
          else
            const Pill(label: 'OFFLINE', color: AppColors.muted, fontSize: 8.5, padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4)),
        ],
      ),
    );
  }
}

class _PastAlertRow extends StatelessWidget {
  final SosAlert alert;
  final String circleName;
  final VoidCallback onTap;

  const _PastAlertRow({required this.alert, required this.circleName, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ended = alert.endedAt ?? alert.startedAt;
    final duration = ended.difference(alert.startedAt);
    return NowBuilder(
      builder: (context, now) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        radius: 20,
        child: Row(
          children: [
            const IconBadge(icon: Icons.history_rounded, color: AppColors.safe, size: 40, iconSize: 19, radius: 13),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${alert.triggeredByName} · ${timeAgo(ended, now)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 13, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$circleName · resolved in ${formatTimer(duration)} · chat archived',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
