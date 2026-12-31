import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';

class ActiveJourneyCard extends StatelessWidget {
  final Journey journey;
  final String circleName;
  final VoidCallback? onTap;
  final VoidCallback? onCheckIn;
  final VoidCallback? onNudge;
  final EdgeInsetsGeometry margin;

  const ActiveJourneyCard({
    Key? key,
    required this.journey,
    required this.circleName,
    this.onTap,
    this.onCheckIn,
    this.onNudge,
    this.margin = EdgeInsets.zero,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return NowBuilder(
      builder: (context, now) {
        final state = AppScope.of(context);
        final own = journey.isOwn(state.profile?.id);
        final overdue = journey.status == JourneyStatus.overdue;
        final statusColor = journeyStatusColor(journey.status);
        final progress = state.journeyProgress(journey, now);
        final sosActive = journey.sosAlertId != null &&
            (state.alertById(journey.sosAlertId!)?.isActive ?? false);

        String timing;
        Color timingColor = AppColors.muted;
        if (journey.status == JourneyStatus.active) {
          final remaining = journey.nextCheckInAt.difference(now);
          timing = remaining.isNegative ? 'Check-in due now' : 'Check-in in ${formatTimer(remaining)}';
          if (remaining.inSeconds <= 90) timingColor = AppColors.warning;
        } else if (overdue) {
          timing = 'Overdue ${formatTimer(now.difference(journey.nextCheckInAt))}';
          timingColor = AppColors.coralBright;
        } else if (journey.status == JourneyStatus.arrived) {
          timing = 'Arrived ${timeAgo(journey.endedAt ?? now, now)}';
          timingColor = AppColors.safe;
        } else {
          timing = 'Ended ${timeAgo(journey.endedAt ?? now, now)}';
        }

        return Padding(
          padding: margin,
          child: AppCard(
            onTap: onTap,
            padding: const EdgeInsets.all(16),
            radius: 24,
            borderColor: overdue ? AppColors.coral.withOpacity(0.5) : AppColors.border,
            gradient: overdue
                ? LinearGradient(
                    colors: [AppColors.coral.withOpacity(0.16), AppColors.surface],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBadge(
                      icon: journeyStatusIcon(journey.status),
                      color: statusColor,
                      size: 42,
                      radius: 14,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            journey.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: appText(size: 15, weight: FontWeight.w800, letterSpacing: -0.2),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            own
                                ? 'to ${journey.destinationName} · $circleName'
                                : '${journey.travelerName} · $circleName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: appText(size: 11.5, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.border),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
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
                            widthFactor: progress.clamp(0.03, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: overdue
                                      ? [AppColors.coralBright, AppColors.coralDeep]
                                      : [AppColors.violet, AppColors.safe],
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
                const SizedBox(height: 11),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.13),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: statusColor.withOpacity(0.22)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(journeyStatusIcon(journey.status), size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            journeyStatusLabel(journey.status),
                            style: appText(size: 10, weight: FontWeight.w700, color: statusColor),
                          ),
                        ],
                      ),
                    ),
                    if (sosActive) ...[
                      const SizedBox(width: 6),
                      const Pill(
                        label: 'Auto-SOS active',
                        icon: Icons.sos_rounded,
                        color: AppColors.coralBright,
                        fontSize: 9.5,
                        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      ),
                    ],
                    const Spacer(),
                    Icon(Icons.schedule_rounded, size: 13, color: timingColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        timing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 11, weight: FontWeight.w700, color: timingColor),
                      ),
                    ),
                  ],
                ),
                if (journey.isActive && (onCheckIn != null || onNudge != null)) ...[
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      if (onCheckIn != null)
                        Expanded(
                          child: GradientButton(
                            label: 'Check in',
                            icon: Icons.touch_app_rounded,
                            style: AppButtonStyle.success,
                            height: 42,
                            fontSize: 13,
                            padding: EdgeInsets.zero,
                            onPressed: onCheckIn,
                          ),
                        ),
                      if (onCheckIn != null && onNudge != null) const SizedBox(width: 8),
                      if (onNudge != null)
                        Expanded(
                          child: GradientButton(
                            label: 'Nudge ${firstNameOf(journey.travelerName)}',
                            icon: Icons.notifications_active_rounded,
                            style: AppButtonStyle.secondary,
                            height: 42,
                            fontSize: 12.5,
                            padding: EdgeInsets.zero,
                            onPressed: onNudge,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
