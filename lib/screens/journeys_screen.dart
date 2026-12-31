import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/journey_cards.dart';
import 'journey_detail_screen.dart';
import 'start_journey_screen.dart';

class JourneysTab extends StatelessWidget {
  const JourneysTab({Key? key}) : super(key: key);

  void _openStart(BuildContext context, AppState state) {
    final active = state.activeOwnJourney;
    if (active != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => JourneyDetailScreen(journeyId: active.id)),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const StartJourneyScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final canProtect = user.role.canProtect;
    final ownActive = state.activeOwnJourney;
    final ownEnded = state.ownJourneys.where((j) => !j.isActive).toList();
    final watching = state.otherActiveJourneys;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppPageHeader(
              title: 'Journeys',
              subtitle: 'Monitored travel with safety check-ins',
              leadingOverride: const Padding(
                padding: EdgeInsets.only(right: 12),
                child: IconBadge(icon: Icons.route_rounded, color: AppColors.violet, size: 40, radius: 13),
              ),
              trailing: canProtect
                  ? AppIconButton(
                      icon: Icons.add_road_rounded,
                      tooltip: ownActive != null ? 'Open active journey' : 'Start journey',
                      onPressed: () => _openStart(context, state),
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            if (ownActive != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Pill(label: 'YOUR ACTIVE JOURNEY', color: AppColors.violet, fontSize: 9.2, icon: Icons.directions_walk_rounded),
                        const Spacer(),
                        NowBuilder(
                          builder: (context, now) => Text(
                            'Started ${formatClock(ownActive.startedAt)} · ${timeAgo(ownActive.startedAt, now)}',
                            style: appText(size: 10.5, color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    ActiveJourneyCard(
                      journey: ownActive,
                      circleName: state.circleName(ownActive.circleId),
                      onTap: () => _openStart(context, state),
                      onCheckIn: () async {
                        final result = await state.checkInJourney(ownActive.id);
                        if (!context.mounted) return; // ignore: use_build_context_synchronously
                        showAppSnack(
                          context,
                          result.message,
                          icon: result.ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                          color: result.ok ? AppColors.safe : AppColors.warning,
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    GradientButton(
                      label: 'Open live journey view',
                      icon: Icons.map_rounded,
                      style: AppButtonStyle.secondary,
                      height: 44,
                      fontSize: 13,
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => JourneyDetailScreen(journeyId: ownActive.id),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              )
            else if (canProtect)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: GradientButton(
                  label: 'Start a monitored journey',
                  icon: Icons.add_road_rounded,
                  onPressed: () => _openStart(context, state),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  radius: 22,
                  child: Row(
                    children: [
                      const IconBadge(icon: Icons.shield_rounded, color: AppColors.violet, size: 40, iconSize: 19, radius: 13),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('You\'re set up as a Guardian', style: appText(size: 13.5, weight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text(
                              'Sisters share their monitored journeys with you. Nudge them or respond when a check-in is missed.',
                              style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SectionHeader(
              title: 'People you\'re watching',
              subtitle: watching.isEmpty
                  ? 'Active journeys shared with your Circles'
                  : '${watching.length} active ${watching.length == 1 ? 'journey' : 'journeys'} shared with your Circles',
            ),
            if (watching.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  radius: 22,
                  child: Row(
                    children: [
                      const IconBadge(icon: Icons.visibility_rounded, color: AppColors.safe, size: 40, iconSize: 19, radius: 13),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('No one is travelling right now', style: appText(size: 13.5, weight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text(
                              'When someone in your Circles starts a monitored journey, it appears here with live progress and check-ins.',
                              style: appText(size: 11.5, color: AppColors.muted, height: 1.42),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final journey in watching)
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
                  ),
                ),
            if (ownEnded.isNotEmpty) ...[
              SectionHeader(
                title: 'Your journey history',
                subtitle: 'Past journeys and how they ended',
                actionLabel: canProtect ? 'New journey' : null,
                onAction: canProtect ? () => _openStart(context, state) : null,
              ),
              for (final journey in ownEnded)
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
                  ),
                ),
            ],
            const SectionHeader(
              title: 'How journeys protect you',
              subtitle: 'Three steps from door to door',
              padding: EdgeInsets.fromLTRB(20, 26, 20, 12),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: const [
                    _JourneyTip(
                      step: '1',
                      icon: Icons.edit_location_alt_rounded,
                      color: AppColors.coral,
                      title: 'Set your destination and Circle',
                      body: 'Choose where you\'re going and who should watch. They get a heads-up that you\'re moving.',
                    ),
                    _JourneyTip(
                      step: '2',
                      icon: Icons.touch_app_rounded,
                      color: AppColors.violet,
                      title: 'Check in as you travel',
                      body: 'A timer reminds you to tap "I\'m safe" at your chosen interval. Your Circle sees your progress.',
                    ),
                    _JourneyTip(
                      step: '3',
                      icon: Icons.notifications_active_rounded,
                      color: AppColors.safe,
                      title: 'Missed check-in? Guardians act',
                      body: 'Your Circle is alerted straight away. With Premium, auto-SOS starts and shares your live location.',
                      last: true,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.mutedDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.isLive
                          ? 'Live journeys: your phone shares its real location, and the map shows your true position along the route. The SisterSOS server tracks check-ins and starts auto-SOS if you miss one, even if this app is closed.'
                          : 'Local preview: journeys simulate travel from Soho, London. Live GPS route tracking and background checks need the cloud build.',
                      style: appText(size: 10.8, color: AppColors.mutedDark, height: 1.45),
                    ),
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

class _JourneyTip extends StatelessWidget {
  final String step;
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final bool last;

  const _JourneyTip({
    required this.step,
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, color: color, size: 40, iconSize: 19, radius: 13),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('STEP $step', style: appText(size: 8.8, weight: FontWeight.w800, color: color, letterSpacing: 0.8)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(title, style: appText(size: 13.5, weight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(body, style: appText(size: 11.8, color: AppColors.muted, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
