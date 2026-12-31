import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/journey_cards.dart';
import '../widgets/sister_map.dart';
import 'circle_detail_screen.dart';
import 'command_center_screen.dart';
import 'journey_detail_screen.dart';

class LiveMapScreen extends StatefulWidget {
  final bool embedded;

  const LiveMapScreen({Key? key, this.embedded = true}) : super(key: key);

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    if (_filter != 'all' && state.circleById(_filter) == null) {
      _filter = 'all';
    }
    final scopedCircles = _filter == 'all'
        ? state.circles
        : state.circles.where((c) => c.id == _filter).toList();
    final scopedIds = scopedCircles.map((c) => c.id).toSet();
    final scopedJourneys = state.journeys
        .where((j) => j.isActive && scopedIds.contains(j.circleId))
        .toList();
    final sharing = state.settings.shareLocationWithCircles;
    final archived = state.resolvedAlerts;

    final content = SingleChildScrollView(
      padding: EdgeInsets.only(bottom: widget.embedded ? 118 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppPageHeader(
              title: 'Safety map',
              subtitle: 'Live view across your trusted Circles',
              leadingOverride: const Padding(
                padding: EdgeInsets.only(right: 12),
                child: IconBadge(icon: Icons.radar_rounded, color: AppColors.violet, size: 40, radius: 13),
              ),
              trailing: AppIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Circle filters',
                onPressed: () => showAppSnack(
                  context,
                  'Use the chips below the header to filter your map by Circle.',
                  icon: Icons.tune_rounded,
                  color: AppColors.violet,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _FilterChip(
                  label: 'All Circles',
                  color: AppColors.coral,
                  selected: _filter == 'all',
                  onTap: () => setState(() => _filter = 'all'),
                ),
                for (final circle in state.circles) ...[
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: circle.name,
                    color: Color(circle.colorValue),
                    selected: _filter == circle.id,
                    onTap: () => setState(() => _filter = circle.id),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: NowBuilder(
              builder: (context, now) {
                final pins = <MapPinData>[];
                final lines = <MapLineData>[];
                final areas = <MapAreaData>[];
                final seen = <String>{};
                var visibleSharers = 0;

                if (sharing) {
                  seen.add(user.id);
                  visibleSharers++;
                  pins.add(
                    MapPinData(
                      id: 'me',
                      point: user.point,
                      label: 'You',
                      kind: MapPinKind.user,
                      name: user.name,
                      colorValue: user.colorValue,
                      online: true,
                    ),
                  );
                  areas.add(
                    MapAreaData(
                      point: user.point,
                      radiusMeters: user.locationAccuracyM * 4,
                      color: AppColors.coral,
                    ),
                  );
                }

                for (final circle in scopedCircles) {
                  for (final member in circle.members) {
                    if (member.id == user.id) continue;
                    final key = '${circle.id}::${member.id}';
                    if (seen.contains(key)) continue;
                    if (!member.isOnline || !member.isSharingLocation) continue;
                    seen.add(key);
                    Journey? moving;
                    for (final journey in state.journeys) {
                      if (journey.isActive &&
                          journey.travelerId == member.id &&
                          journey.circleId == circle.id) {
                        moving = journey;
                      }
                    }
                    final point = moving != null ? state.journeyPosition(moving, now) : member.point;
                    visibleSharers++;
                    pins.add(
                      MapPinData(
                        id: key,
                        point: point,
                        label: moving != null
                            ? '${firstNameOf(member.name)} · moving'
                            : firstNameOf(member.name),
                        kind: member.role.canRespond ? MapPinKind.guardian : MapPinKind.sister,
                        name: member.name,
                        colorValue: member.colorValue,
                        online: true,
                      ),
                    );
                  }
                }

                for (final journey in scopedJourneys) {
                  final own = journey.isOwn(user.id);
                  final color = own ? AppColors.coral : AppColors.info;
                  final routeProgress = state.journeyProgress(journey, now);
                  lines.add(MapLineData(points: journey.traveledPathAt(routeProgress), color: color, width: 4.5));
                  lines.add(
                    MapLineData(
                      points: journey.remainingPathFrom(routeProgress),
                      color: Colors.white.withOpacity(0.2),
                      width: 3,
                    ),
                  );
                  if (own && !sharing) {
                    pins.add(
                      MapPinData(
                        id: 'journey-me',
                        point: state.journeyPosition(journey, now),
                        label: 'You · moving',
                        kind: MapPinKind.user,
                        name: user.name,
                        colorValue: user.colorValue,
                        online: true,
                      ),
                    );
                  } else if (!own && journey.shareRoute) {
                    final key = '${journey.circleId}::${journey.travelerId}';
                    if (!seen.contains(key)) {
                      seen.add(key);
                      final member = state.circleById(journey.circleId)?.memberById(journey.travelerId);
                      visibleSharers++;
                      pins.add(
                        MapPinData(
                          id: key,
                          point: state.journeyPosition(journey, now),
                          label: '${firstNameOf(journey.travelerName)} · moving',
                          kind: (member?.role.canRespond ?? false) ? MapPinKind.guardian : MapPinKind.sister,
                          name: journey.travelerName,
                          colorValue: member?.colorValue ?? 0xFFB79CFF,
                          online: true,
                        ),
                      );
                    }
                  }
                }

                final fitKey = 'live-map-$_filter-${scopedJourneys.map((j) => j.id).join(',')}';

                return Container(
                  height: 372,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.35),
                        blurRadius: 26,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      SisterMap(
                        pins: pins,
                        lines: lines,
                        areas: areas,
                        initialCenter: user.point,
                        fitKey: fitKey,
                        borderRadius: BorderRadius.zero,
                        fitPadding: const EdgeInsets.fromLTRB(46, 62, 46, 66),
                        onPinTap: (pin) => _handlePinTap(context, state, pin),
                      ),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.bg.withOpacity(0.86),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withOpacity(0.12)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: AppColors.safe,
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: AppColors.safe.withOpacity(0.8), blurRadius: 6)],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'LIVE · $visibleSharers sharing',
                                style: appText(size: 10, weight: FontWeight.w800, color: AppColors.textSoft, letterSpacing: 0.4),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_filter != 'all')
                        Positioned(
                          left: 12,
                          bottom: 30,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.bg.withOpacity(0.84),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white.withOpacity(0.1)),
                            ),
                            child: Text(
                              'Showing ${scopedCircles.first.name}',
                              style: appText(size: 10, weight: FontWeight.w700, color: AppColors.textSoft),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _NetworkSummary(
              sharing: sharing,
              circles: scopedCircles.length,
              journeys: scopedJourneys.length,
            ),
          ),
          if (scopedJourneys.isNotEmpty) ...[
            const SectionHeader(
              title: 'Live journeys',
              subtitle: 'Routes and check-ins in motion',
            ),
            for (final journey in scopedJourneys)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: ActiveJourneyCard(
                  journey: journey,
                  circleName: state.circleName(journey.circleId),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => JourneyDetailScreen(journeyId: journey.id),
                      ),
                    );
                  },
                  onCheckIn: journey.isOwn(user.id)
                      ? () async {
                          final result = await state.checkInJourney(journey.id);
                          if (!context.mounted) return; // ignore: use_build_context_synchronously
                          showAppSnack(
                            context,
                            result.message,
                            icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                            color: result.ok ? AppColors.safe : AppColors.warning,
                          );
                        }
                      : null,
                  onNudge: journey.isOwn(user.id)
                      ? null
                      : () async {
                          final result = await state.nudgeTraveler(journey.id);
                          if (!context.mounted) return; // ignore: use_build_context_synchronously
                          showAppSnack(
                            context,
                            result.message,
                            icon: Icons.notifications_active_rounded,
                            color: AppColors.violet,
                          );
                        },
                ),
              ),
          ],
          if (state.circles.isEmpty) ...[
            const SectionHeader(title: 'No Circles yet'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: EmptyState(
                icon: Icons.diversity_3_rounded,
                title: 'Build your safety network',
                message: 'Create or join a Circle to see trusted people on your live map.',
                action: GradientButton(
                  label: 'Go to Circles',
                  icon: Icons.group_add_rounded,
                  expand: false,
                  onPressed: () => state.setTabIndex(1),
                ),
              ),
            ),
          ],
          SectionHeader(
            title: 'Past alerts',
            subtitle: archived.isEmpty ? 'Resolved SOS alerts will be archived here.' : 'Tap to review the alert and its archived chat.',
          ),
          if (archived.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: const [
                    IconBadge(icon: Icons.history_rounded, color: AppColors.safe, size: 38, iconSize: 18, radius: 12),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'No past alerts. When an SOS ends, its summary and chat are kept here.',
                        style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, color: AppColors.muted, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final alert in archived.take(4))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: _ArchivedAlertRow(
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
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.mutedDark),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Live sharing uses your Circle privacy settings. SOS and active journeys always share location with the selected Circle.',
                    style: appText(size: 10.8, color: AppColors.mutedDark, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) return SafeArea(bottom: false, child: content);
    return Scaffold(body: AmbientBackground(child: SafeArea(child: content)));
  }

  void _handlePinTap(BuildContext context, AppState state, MapPinData pin) {
    if (pin.id == 'me' || pin.id == 'journey-me') {
      showAppSnack(
        context,
        'This is your live position. Update sharing in Profile → Safety & privacy.',
        icon: Icons.my_location_rounded,
        color: AppColors.coral,
      );
      return;
    }
    final parts = pin.id.split('::');
    if (parts.length != 2) return;
    final circle = state.circleById(parts[0]);
    final member = circle?.memberById(parts[1]);
    if (circle == null || member == null) return;
    _showMemberSheet(context, state, circle, member);
  }

  void _showMemberSheet(BuildContext context, AppState state, Circle circle, CircleMember member) {
    final moving = state.journeys
        .where((j) => j.isActive && j.travelerId == member.id && j.circleId == circle.id)
        .toList();
    showAppSheet<void>(
      context,
      builder: (sheetContext) => AppSheet(
        title: member.name,
        subtitle: '${member.relationship} · ${circle.name}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Avatar(
                  name: member.name,
                  colorValue: member.colorValue,
                  size: 62,
                  online: member.isOnline,
                  ringColor: AppColors.surface,
                  ringWidth: 3,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Pill(
                        label: member.role.label,
                        icon: roleIconFor(member.role),
                        color: roleColor(member.role),
                      ),
                      Pill(
                        label: member.isOnline ? 'Online' : 'Offline',
                        color: member.isOnline ? AppColors.safe : AppColors.muted,
                      ),
                      if (moving.isNotEmpty)
                        const Pill(label: 'On a journey', icon: Icons.route_rounded, color: AppColors.violet),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _InfoRow(icon: Icons.place_rounded, label: 'Live location', value: member.locationLabel),
            _InfoRow(
              icon: Icons.my_location_rounded,
              label: 'GPS accuracy',
              value: '±${member.accuracyM.round()} m',
            ),
            _InfoRow(icon: Icons.battery_charging_full_rounded, label: 'Battery', value: '${member.battery}%'),
            NowBuilder(
              builder: (context, now) => _InfoRow(
                icon: Icons.schedule_rounded,
                label: 'Last update',
                value: timeAgo(member.lastSeenAt, now),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: GradientButton(
                    label: 'Call ${firstNameOf(member.name)}',
                    icon: Icons.phone_in_talk_rounded,
                    height: 48,
                    style: AppButtonStyle.secondary,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      dialPhone(context, member.phone);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(
                    label: 'Open Circle',
                    icon: Icons.diversity_3_rounded,
                    height: 48,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CircleDetailScreen(circleId: circle.id),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: appText(size: 12.5, color: AppColors.muted))),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: appText(size: 12.5, weight: FontWeight.w700, color: AppColors.textSoft),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.18) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color.withOpacity(0.65) : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: appText(
                size: 12,
                weight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NetworkSummary extends StatelessWidget {
  final bool sharing;
  final int circles;
  final int journeys;

  const _NetworkSummary({required this.sharing, required this.circles, required this.journeys});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final guardians = <String>{};
    for (final circle in state.circles) {
      for (final member in circle.responders) {
        if (member.id != state.user.id) guardians.add(member.id);
      }
    }
    return AppCard(
      padding: const EdgeInsets.all(15),
      radius: 22,
      gradient: const LinearGradient(colors: [Color(0xFF12251F), AppColors.surface]),
      borderColor: AppColors.safe.withOpacity(0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.verified_user_rounded, color: AppColors.safe, size: 40, iconSize: 19, radius: 13),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('All clear in your network', style: appText(size: 14.5, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      '${guardians.length} Guardians on watch · $circles ${circles == 1 ? 'Circle' : 'Circles'}${journeys > 0 ? ' · $journeys live ${journeys == 1 ? 'journey' : 'journeys'}' : ''}',
                      style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!sharing) ...[
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warning.withOpacity(0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warning.withOpacity(0.22)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.visibility_off_rounded, size: 15, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your routine location is hidden from this map. It shares only during an SOS or active journey.',
                      style: appText(size: 11, color: AppColors.textSoft, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArchivedAlertRow extends StatelessWidget {
  final SosAlert alert;
  final String circleName;
  final VoidCallback onTap;

  const _ArchivedAlertRow({required this.alert, required this.circleName, required this.onTap});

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
