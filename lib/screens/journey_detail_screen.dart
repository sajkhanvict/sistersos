import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/sister_map.dart';
import 'command_center_screen.dart';

class JourneyDetailScreen extends StatelessWidget {
  final String journeyId;

  const JourneyDetailScreen({Key? key, required this.journeyId}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final journey = state.journeyById(journeyId);
    if (journey == null) {
      return Scaffold(
        body: AmbientBackground(
          child: SafeArea(
            child: Column(
              children: [
                AppPageHeader(title: 'Journey', onBack: () => Navigator.of(context).pop()),
                Expanded(
                  child: EmptyState(
                    icon: Icons.route_rounded,
                    title: 'Journey not found',
                    message: 'This journey is no longer available.',
                    action: GradientButton(
                      label: 'Go back',
                      expand: false,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final user = state.user;
    final own = journey.isOwn(user.id);
    final circle = state.circleById(journey.circleId);
    final cName = circle?.name ?? 'Circle';
    final active = journey.isActive;
    final sosAlert = journey.sosAlertId == null ? null : state.alertById(journey.sosAlertId!);
    final sosActive = sosAlert != null && sosAlert.isActive;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AppPageHeader(
                title: journey.title,
                subtitle: own ? 'To ${journey.destinationName} · $cName' : '${journey.travelerName} · $cName',
                onBack: () => Navigator.of(context).pop(),
                trailing: own && active
                    ? AppIconButton(
                        icon: Icons.sos_rounded,
                        color: AppColors.coralBright,
                        tooltip: 'Send SOS now',
                        onPressed: () => _sendSos(context, state, journey, cName),
                      )
                    : null,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 38 + bottomInset),
                  child: NowBuilder(
                    builder: (context, now) {
                      final statusColor = journeyStatusColor(journey.status);
                      final current = state.journeyPosition(journey, now);
                      final routeProgress = state.journeyProgress(journey, now);
                      final traveled = journey.traveledPathAt(routeProgress);
                      final remaining = journey.remainingPathFrom(routeProgress);
                      final showPath = journey.shareRoute || own;
                      final travelerMember = circle?.memberById(journey.travelerId);
                      final statusLabel = journeyStatusLabel(journey.status);
                      final overdue = journey.status == JourneyStatus.overdue;
                      final nextCheck = journey.nextCheckInAt.difference(now);
                      final overdueFor = now.difference(journey.nextCheckInAt);
                      final destinationShort = journey.destinationName.split(' · ').first;

                      final pins = <MapPinData>[
                        MapPinData(
                          id: 'start',
                          point: journey.route.isNotEmpty ? journey.route.first : current,
                          label: 'Start',
                          kind: MapPinKind.start,
                          showLabel: false,
                        ),
                        MapPinData(
                          id: 'dest',
                          point: journey.destination,
                          label: destinationShort,
                          kind: MapPinKind.destination,
                        ),
                        if (own)
                          MapPinData(
                            id: 'traveler',
                            point: current,
                            label: active ? 'You' : (journey.status == JourneyStatus.arrived ? 'Arrived' : 'Last position'),
                            kind: MapPinKind.user,
                            name: user.name,
                            colorValue: user.colorValue,
                            online: true,
                            pulse: active,
                          )
                        else
                          MapPinData(
                            id: 'traveler',
                            point: current,
                            label: active ? firstNameOf(journey.travelerName) : journey.travelerName,
                            kind: MapPinKind.sister,
                            name: journey.travelerName,
                            colorValue: travelerMember?.colorValue ?? 0xFFB79CFF,
                            online: active,
                            pulse: active,
                          ),
                      ];
                      final lines = <MapLineData>[];
                      if (showPath && journey.route.length > 1) {
                        lines.add(MapLineData(points: journey.route, color: AppColors.mutedDark.withOpacity(0.35), width: 3));
                        if (journey.status == JourneyStatus.arrived) {
                          lines.add(MapLineData(points: journey.route, color: AppColors.safe, width: 4.5));
                        } else {
                          if (traveled.length > 1) {
                            lines.add(MapLineData(points: traveled, color: overdue ? AppColors.coralBright : AppColors.safe, width: 5));
                          }
                          if (remaining.length > 1) {
                            lines.add(MapLineData(points: remaining, color: AppColors.violet, width: 4.5));
                          }
                        }
                      }
                      final areas = <MapAreaData>[
                        MapAreaData(
                          point: current,
                          radiusMeters: 170,
                          color: statusColor.withOpacity(active ? 0.18 : 0.1),
                        ),
                      ];
                      final routeOn = journey.shareRoute;
                      final kmLeft = distanceKm(current, journey.destination);
                      final members = circle?.members.where((m) => m.id != journey.travelerId).toList() ?? <CircleMember>[];
                      final guardians = members.where((m) => m.role.canRespond).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 252,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(color: statusColor.withOpacity(0.35)),
                              boxShadow: [
                                BoxShadow(color: statusColor.withOpacity(0.12), blurRadius: 26, offset: const Offset(0, 12)),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: SisterMap(
                                    pins: pins,
                                    lines: lines,
                                    areas: areas,
                                    initialCenter: current,
                                    fitKey: 'journey-${journey.id}',
                                    borderRadius: BorderRadius.zero,
                                    fitPadding: const EdgeInsets.fromLTRB(48, 58, 48, 64),
                                  ),
                                ),
                                Positioned(
                                  left: 12,
                                  top: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.bg.withOpacity(0.84),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: statusColor.withOpacity(0.4)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(journeyStatusIcon(journey.status), size: 14, color: statusColor),
                                        const SizedBox(width: 5),
                                        Text(statusLabel, style: appText(size: 10.5, weight: FontWeight.w800, color: statusColor)),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 12,
                                  top: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.bg.withOpacity(0.84),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white.withOpacity(0.12)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          routeOn ? Icons.timeline_rounded : Icons.location_on_outlined,
                                          size: 13,
                                          color: routeOn ? AppColors.safe : AppColors.warning,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          routeOn ? 'Live route' : 'Check-ins only',
                                          style: appText(size: 10, weight: FontWeight.w700, color: AppColors.textSoft),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (sosActive) ...[
                            const SizedBox(height: 12),
                            AppCard(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CommandCenterScreen(alertId: sosAlert.id),
                                  ),
                                );
                              },
                              padding: const EdgeInsets.all(14),
                              radius: 22,
                              gradient: const LinearGradient(
                                colors: [Color(0xFF3D1520), Color(0xFF22101A)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderColor: AppColors.coral.withOpacity(0.55),
                              child: Row(
                                children: [
                                  const IconBadge(icon: Icons.sos_rounded, color: AppColors.coral, size: 42, iconSize: 21, radius: 14, filled: true),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          own ? 'Your Auto-SOS is active' : 'Auto-SOS is active',
                                          style: appText(size: 13.5, weight: FontWeight.w800, color: AppColors.coralBright),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          own
                                              ? 'The Command Center is live. Check in safely to close it.'
                                              : 'Guardians can see ${firstNameOf(journey.travelerName)}\'s live location and respond.',
                                          style: appText(size: 11.5, color: AppColors.textSoft, height: 1.4),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.coralBright),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (!active)
                            _OutcomeCard(journey: journey, now: now, circleName: cName, own: own)
                          else if (own)
                            _OwnCheckInCard(
                              journey: journey,
                              now: now,
                              circleName: cName,
                              overdue: overdue,
                              nextCheck: nextCheck,
                              overdueFor: overdueFor,
                              sosActive: sosActive,
                              onCheckIn: () => _checkIn(context, state, journey, cName),
                              onArrived: () => _markArrived(context, state, journey, cName),
                              onEnd: () => _endJourney(context, state, journey, cName),
                            )
                          else
                            _WatchingJourneyCard(
                              journey: journey,
                              now: now,
                              circleName: cName,
                              overdue: overdue,
                              nextCheck: nextCheck,
                              overdueFor: overdueFor,
                              sosActive: sosActive,
                              onNudge: () async {
                                final result = await state.nudgeTraveler(journey.id);
                                if (!context.mounted) return; // ignore: use_build_context_synchronously
                                showAppSnack(
                                  context,
                                  result.message,
                                  icon: result.ok ? Icons.notifications_active_rounded : Icons.info_outline_rounded,
                                  color: result.ok ? AppColors.violet : AppColors.warning,
                                );
                              },
                              onOpenSos: sosAlert == null
                                  ? null
                                  : () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => CommandCenterScreen(alertId: sosAlert.id),
                                        ),
                                      );
                                    },
                            ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _DetailMetric(
                                  icon: Icons.straighten_rounded,
                                  label: 'Distance left',
                                  value: active ? formatDistanceKm(kmLeft) : (journey.status == JourneyStatus.arrived ? '0 m' : '—'),
                                  color: statusColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _DetailMetric(
                                  icon: Icons.schedule_rounded,
                                  label: active ? 'ETA' : 'Outcome',
                                  value: active
                                      ? '${journey.minutesRemaining(now)} min'
                                      : (journey.status == JourneyStatus.arrived ? 'Safe' : 'Ended'),
                                  color: statusColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _DetailMetric(
                                  icon: Icons.touch_app_rounded,
                                  label: 'Check-in',
                                  value: 'Every ${journey.checkInIntervalMinutes}m',
                                  color: AppColors.violet,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          const _BlockTitle(title: 'Journey details'),
                          const SizedBox(height: 9),
                          AppCard(
                            padding: const EdgeInsets.all(15),
                            radius: 22,
                            child: Column(
                              children: [
                                _InfoRow(icon: Icons.place_rounded, label: 'Destination', value: journey.destinationName),
                                _InfoRow(
                                  icon: Icons.diversity_3_rounded,
                                  label: 'Watched by',
                                  value: cName,
                                  last: false,
                                ),
                                if (!own)
                                  _InfoRow(icon: Icons.person_rounded, label: 'Traveler', value: journey.travelerName),
                                _InfoRow(
                                  icon: Icons.play_circle_outline_rounded,
                                  label: 'Started',
                                  value: '${formatShortDate(journey.startedAt, now)} · ${formatClock(journey.startedAt)}',
                                ),
                                _InfoRow(
                                  icon: Icons.flag_rounded,
                                  label: 'Expected arrival',
                                  value: formatClock(journey.expectedArrivalAt),
                                ),
                                _InfoRow(
                                  icon: Icons.sos_rounded,
                                  label: 'Auto-SOS on miss',
                                  value: journey.autoSosOnMiss ? 'On' : 'Off',
                                  valueColor: journey.autoSosOnMiss ? AppColors.safe : AppColors.muted,
                                  last: true,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          _BlockTitle(title: 'Journey timeline', subtitle: '${journey.events.length} updates · newest first'),
                          const SizedBox(height: 9),
                          AppCard(
                            padding: const EdgeInsets.all(15),
                            radius: 22,
                            child: Column(
                              children: [
                                for (var i = journey.events.length - 1; i >= 0; i--)
                                  _TimelineRow(
                                    event: journey.events[i],
                                    now: now,
                                    last: i == 0,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          _BlockTitle(
                            title: 'Watching this journey',
                            subtitle: guardians.isEmpty
                                ? '$cName has no Guardians on watch yet'
                                : '$cName · ${guardians.length} ${guardians.length == 1 ? 'Guardian' : 'Guardians'} can respond',
                          ),
                          const SizedBox(height: 9),
                          AppCard(
                            padding: const EdgeInsets.all(14),
                            radius: 22,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (guardians.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: Text(
                                      'No other Guardians are in this Circle yet. Invite people you trust so someone can respond when it matters.',
                                      style: appText(size: 12, color: AppColors.muted, height: 1.45),
                                    ),
                                  )
                                else
                                  for (final guardian in guardians.take(5))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: Row(
                                        children: [
                                          Avatar(
                                            name: guardian.name,
                                            colorValue: guardian.colorValue,
                                            size: 36,
                                            online: guardian.isOnline,
                                            ringColor: AppColors.surface,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  guardian.name,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: appText(size: 12.8, weight: FontWeight.w800),
                                                ),
                                                const SizedBox(height: 1),
                                                Text(
                                                  '${guardian.relationship} · ${guardian.role.label}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: appText(size: 10.8, color: AppColors.muted),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Pill(
                                            label: guardian.isOnline ? 'On watch' : 'Offline',
                                            icon: guardian.isOnline ? Icons.shield_rounded : Icons.do_not_disturb_on_rounded,
                                            color: guardian.isOnline ? AppColors.safe : AppColors.muted,
                                            fontSize: 9.5,
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                          ),
                                        ],
                                      ),
                                    ),
                                const Divider(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.mutedDark),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        journey.shareRoute
                                            ? 'Only $cName members can see this journey. Live route sharing is on.'
                                            : 'Only $cName members can see this journey. Route sharing is off, so they only see check-in positions.',
                                        style: appText(size: 10.9, color: AppColors.muted, height: 1.45),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (own && active) ...[
                            const SizedBox(height: 18),
                            GradientButton(
                              label: 'Send SOS now',
                              icon: Icons.sos_rounded,
                              style: AppButtonStyle.softDanger,
                              height: 46,
                              fontSize: 13.5,
                              onPressed: () => _sendSos(context, state, journey, cName),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.mutedDark),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  state.isLive
                                      ? 'Live journey: check-ins, nudges and auto-SOS are tracked by the SisterSOS server and synced to your Circle. Background push is not included yet.'
                                      : 'Local preview: movement, check-ins and alerts are simulated on this device. The cloud build adds GPS tracking and background push.',
                                  style: appText(size: 10.6, color: AppColors.mutedDark, height: 1.45),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _snack(BuildContext context, String message, {required bool ok, Color okColor = AppColors.safe, IconData okIcon = Icons.check_circle_rounded}) {
    showAppSnack(
      context,
      message,
      icon: ok ? okIcon : Icons.info_outline_rounded,
      color: ok ? okColor : AppColors.warning,
    );
  }

  Future<void> _checkIn(BuildContext context, AppState state, Journey journey, String cName) async {
    final result = await state.checkInJourney(journey.id);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    _snack(context, result.message, ok: result.ok, okColor: AppColors.safe);
  }

  Future<void> _markArrived(BuildContext context, AppState state, Journey journey, String cName) async {
    final ok = await showAppConfirm(
      context,
      title: 'Mark yourself arrived?',
      message: '$cName will be told you arrived safely at ${journey.destinationName}. Check-ins stop and any auto-SOS closes.',
      confirmLabel: 'I\'ve arrived',
      icon: Icons.where_to_vote_rounded,
    );
    if (!ok) return;
    // ignore: use_build_context_synchronously
    if (!context.mounted) return;
    final result = await state.markJourneyArrived(journey.id);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    _snack(context, result.message, ok: result.ok, okColor: AppColors.safe, okIcon: Icons.verified_rounded);
  }

  Future<void> _endJourney(BuildContext context, AppState state, Journey journey, String cName) async {
    final ok = await showAppConfirm(
      context,
      title: 'End this journey?',
      message: '$cName will be told tracking stopped. You won\'t be marked as arrived.',
      confirmLabel: 'End journey',
      destructive: true,
      icon: Icons.stop_circle_outlined,
    );
    if (!ok) return;
    // ignore: use_build_context_synchronously
    if (!context.mounted) return;
    final result = await state.cancelJourney(journey.id);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    _snack(context, result.message, ok: result.ok, okColor: AppColors.safe);
  }

  Future<void> _sendSos(BuildContext context, AppState state, Journey journey, String cName) async {
    final ok = await showAppConfirm(
      context,
      title: 'Send SOS now?',
      message: 'Your live location and emergency alert go to everyone on watch in $cName right away. Guardians can respond and chat with you in the Command Center.',
      confirmLabel: 'Send SOS',
      destructive: true,
      icon: Icons.sos_rounded,
    );
    if (!ok) return;
    // ignore: use_build_context_synchronously
    if (!context.mounted) return;
    final alert = await state.triggerOwnSos(circleId: journey.circleId);
    if (!context.mounted) return; // ignore: use_build_context_synchronously
    if (alert == null) {
      _snack(
        context,
        state.lastActionError ?? 'Could not start an SOS. Check that you are still in $cName.',
        ok: false,
      );
      return;
    }
    showAppSnack(context, 'SOS sent to $cName. Help is being coordinated.', icon: Icons.sos_rounded, color: AppColors.coralBright);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CommandCenterScreen(alertId: alert.id)),
    );
  }
}

class _BlockTitle extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _BlockTitle({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: appText(size: 16.5, weight: FontWeight.w800, letterSpacing: -0.3)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: appText(size: 12, color: AppColors.muted, height: 1.4)),
        ],
      ],
    );
  }
}

class _OwnCheckInCard extends StatelessWidget {
  final Journey journey;
  final DateTime now;
  final String circleName;
  final bool overdue;
  final Duration nextCheck;
  final Duration overdueFor;
  final bool sosActive;
  final VoidCallback onCheckIn;
  final VoidCallback onArrived;
  final VoidCallback onEnd;

  const _OwnCheckInCard({
    required this.journey,
    required this.now,
    required this.circleName,
    required this.overdue,
    required this.nextCheck,
    required this.overdueFor,
    required this.sosActive,
    required this.onCheckIn,
    required this.onArrived,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final accent = overdue ? AppColors.coral : AppColors.violet;
    final totalSeconds = journey.checkInIntervalMinutes * 60;
    final elapsed = now.difference(journey.lastCheckInAt).inSeconds.clamp(0, totalSeconds);
    final fraction = totalSeconds == 0 ? 1.0 : (elapsed / totalSeconds).clamp(0.03, 1.0);
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      borderColor: accent.withOpacity(overdue ? 0.55 : 0.3),
      gradient: LinearGradient(
        colors: [
          accent.withOpacity(overdue ? 0.18 : 0.12),
          AppColors.surface,
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: overdue ? Icons.warning_amber_rounded : Icons.touch_app_rounded,
                color: accent,
                size: 42,
                iconSize: 21,
                radius: 14,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      overdue ? 'CHECK-IN OVERDUE' : 'NEXT CHECK-IN IN',
                      style: appText(size: 9.5, weight: FontWeight.w800, color: accent, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        overdue ? formatTimer(overdueFor) : formatTimer(nextCheck),
                        style: appText(size: 29, weight: FontWeight.w800, letterSpacing: -0.8, height: 1.15),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Due ${formatClock(journey.nextCheckInAt)}', style: appText(size: 11.5, weight: FontWeight.w700, color: AppColors.textSoft)),
                  const SizedBox(height: 3),
                  Text('Every ${journey.checkInIntervalMinutes} min', style: appText(size: 10.5, color: AppColors.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  const Positioned.fill(child: ColoredBox(color: AppColors.surfaceHighest)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: overdue ? [AppColors.coralBright, AppColors.coralDeep] : [AppColors.violet, AppColors.safe],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Last check-in ${formatClock(journey.lastCheckInAt)}', style: appText(size: 10.8, color: AppColors.muted)),
              const Spacer(),
              Flexible(
                child: Text(
                  overdue
                      ? (sosActive ? 'Auto-SOS is live' : '$circleName was alerted')
                      : (sosActive ? 'Check in to close auto-SOS' : '$circleName is watching'),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 10.8, weight: FontWeight.w700, color: overdue || sosActive ? AppColors.coralBright : AppColors.textSoft),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: overdue ? 'Check in now — I\'m safe' : 'Check in — I\'m safe',
            icon: Icons.verified_user_rounded,
            style: AppButtonStyle.success,
            height: 48,
            fontSize: 14,
            onPressed: onCheckIn,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'I\'ve arrived',
                  icon: Icons.where_to_vote_rounded,
                  style: AppButtonStyle.secondary,
                  height: 42,
                  fontSize: 12.5,
                  padding: EdgeInsets.zero,
                  onPressed: onArrived,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GradientButton(
                  label: 'End journey',
                  icon: Icons.stop_circle_outlined,
                  style: AppButtonStyle.softDanger,
                  height: 42,
                  fontSize: 12.5,
                  padding: EdgeInsets.zero,
                  onPressed: onEnd,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WatchingJourneyCard extends StatelessWidget {
  final Journey journey;
  final DateTime now;
  final String circleName;
  final bool overdue;
  final Duration nextCheck;
  final Duration overdueFor;
  final bool sosActive;
  final VoidCallback onNudge;
  final VoidCallback? onOpenSos;

  const _WatchingJourneyCard({
    required this.journey,
    required this.now,
    required this.circleName,
    required this.overdue,
    required this.nextCheck,
    required this.overdueFor,
    required this.sosActive,
    required this.onNudge,
    this.onOpenSos,
  });

  @override
  Widget build(BuildContext context) {
    final accent = overdue ? AppColors.coral : AppColors.violet;
    final first = firstNameOf(journey.travelerName);
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      borderColor: accent.withOpacity(overdue ? 0.55 : 0.3),
      gradient: LinearGradient(
        colors: [accent.withOpacity(overdue ? 0.18 : 0.1), AppColors.surface],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: overdue ? Icons.warning_amber_rounded : Icons.visibility_rounded,
                color: accent,
                size: 42,
                iconSize: 21,
                radius: 14,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      overdue ? '$first MISSED A CHECK-IN' : 'NEXT CHECK-IN IN',
                      style: appText(size: 9.5, weight: FontWeight.w800, color: accent, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        overdue ? formatTimer(overdueFor) : formatTimer(nextCheck),
                        style: appText(size: 29, weight: FontWeight.w800, letterSpacing: -0.8, height: 1.15),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Due ${formatClock(journey.nextCheckInAt)}', style: appText(size: 11.5, weight: FontWeight.w700, color: AppColors.textSoft)),
                  const SizedBox(height: 3),
                  Text('Every ${journey.checkInIntervalMinutes} min', style: appText(size: 10.5, color: AppColors.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            overdue
                ? '$circleName was alerted when $first missed her check-in. Nudge her, or respond if an SOS is active.'
                : '$first is heading to ${journey.destinationName}. $circleName gets alerted if a check-in is missed.',
            style: appText(size: 12, color: AppColors.muted, height: 1.45),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: sosActive && onOpenSos != null ? 'Open Command Center' : 'Nudge $first',
                  icon: sosActive && onOpenSos != null ? Icons.sos_rounded : Icons.notifications_active_rounded,
                  style: sosActive && onOpenSos != null ? AppButtonStyle.primary : AppButtonStyle.secondary,
                  height: 46,
                  fontSize: 13,
                  padding: EdgeInsets.zero,
                  onPressed: sosActive && onOpenSos != null ? onOpenSos : onNudge,
                ),
              ),
              if (sosActive && onOpenSos != null) ...[
                const SizedBox(width: 8),
                GradientButton(
                  label: 'Nudge',
                  icon: Icons.notifications_active_rounded,
                  style: AppButtonStyle.secondary,
                  expand: false,
                  height: 46,
                  fontSize: 12.5,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  onPressed: onNudge,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  final Journey journey;
  final DateTime now;
  final String circleName;
  final bool own;

  const _OutcomeCard({required this.journey, required this.now, required this.circleName, required this.own});

  @override
  Widget build(BuildContext context) {
    final arrived = journey.status == JourneyStatus.arrived;
    final color = arrived ? AppColors.safe : AppColors.muted;
    final endedAt = journey.endedAt ?? now;
    final who = own ? 'You' : journey.travelerName;
    return AppCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      borderColor: color.withOpacity(0.35),
      gradient: LinearGradient(
        colors: [color.withOpacity(arrived ? 0.16 : 0.08), AppColors.surface],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: arrived ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: color,
            size: 46,
            iconSize: 23,
            radius: 15,
            filled: arrived,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  arrived ? (own ? 'You arrived safely' : '${journey.travelerName} arrived safely') : 'Journey ended',
                  style: appText(size: 16, weight: FontWeight.w800, letterSpacing: -0.2),
                ),
                const SizedBox(height: 4),
                Text(
                  arrived
                      ? '$who arrived at ${journey.destinationName} at ${formatClock(endedAt)}. Check-ins stopped and $circleName was told.'
                      : '$circleName was told tracking stopped at ${formatClock(endedAt)}. $who was not marked as arrived.',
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

class _DetailMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _DetailMetric({required this.icon, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 9.5, color: AppColors.muted, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: appText(size: 14.5, weight: FontWeight.w800, letterSpacing: -0.2)),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool last;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: AppColors.mutedDark),
          ),
          const SizedBox(width: 9),
          Expanded(
            flex: 2,
            child: Text(label, style: appText(size: 12, color: AppColors.muted)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: appText(size: 12.2, weight: FontWeight.w700, color: valueColor ?? AppColors.textSoft, height: 1.38),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final JourneyEvent event;
  final DateTime now;
  final bool last;

  const _TimelineRow({required this.event, required this.now, required this.last});

  IconData _iconFor(JourneyEventKind kind) {
    switch (kind) {
      case JourneyEventKind.started:
        return Icons.play_arrow_rounded;
      case JourneyEventKind.checkIn:
        return Icons.verified_user_rounded;
      case JourneyEventKind.missed:
        return Icons.warning_amber_rounded;
      case JourneyEventKind.sosTriggered:
        return Icons.sos_rounded;
      case JourneyEventKind.arrived:
        return Icons.where_to_vote_rounded;
      case JourneyEventKind.cancelled:
        return Icons.stop_circle_outlined;
    }
  }

  Color _colorFor(JourneyEventKind kind) {
    switch (kind) {
      case JourneyEventKind.started:
        return AppColors.violet;
      case JourneyEventKind.checkIn:
        return AppColors.safe;
      case JourneyEventKind.missed:
        return AppColors.warning;
      case JourneyEventKind.sosTriggered:
        return AppColors.coral;
      case JourneyEventKind.arrived:
        return AppColors.safe;
      case JourneyEventKind.cancelled:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(event.kind);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: _iconFor(event.kind), color: color, size: 36, iconSize: 17, radius: 12),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(event.label, style: appText(size: 13, weight: FontWeight.w800))),
                    const SizedBox(width: 6),
                    Text(
                      '${formatClock(event.at)} · ${timeAgo(event.at, now)}',
                      style: appText(size: 10, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(event.note, style: appText(size: 11.7, color: AppColors.muted, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
