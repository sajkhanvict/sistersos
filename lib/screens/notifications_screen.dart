import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'circle_detail_screen.dart';
import 'command_center_screen.dart';
import 'journey_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({Key? key}) : super(key: key);

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'all';

  String _typeLabel(NotificationType type) {
    switch (type) {
      case NotificationType.sos:
        return 'SOS';
      case NotificationType.response:
        return 'RESPONSE';
      case NotificationType.journey:
        return 'JOURNEY';
      case NotificationType.checkin:
        return 'CHECK-IN';
      case NotificationType.circle:
        return 'CIRCLE';
      case NotificationType.system:
        return 'SYSTEM';
    }
  }

  bool _hasDestination(AppState state, AppNotification n) {
    if (n.alertId != null && state.alertById(n.alertId!) != null) return true;
    if (n.journeyId != null && state.journeyById(n.journeyId!) != null) return true;
    if (n.circleId != null && state.circleById(n.circleId!) != null) return true;
    return false;
  }

  void _open(AppState state, AppNotification notification) {
    state.markNotificationRead(notification.id);
    final alertId = notification.alertId;
    if (alertId != null && state.alertById(alertId) != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CommandCenterScreen(alertId: alertId)),
      );
      return;
    }
    final journeyId = notification.journeyId;
    if (journeyId != null && state.journeyById(journeyId) != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => JourneyDetailScreen(journeyId: journeyId)),
      );
      return;
    }
    final circleId = notification.circleId;
    if (circleId != null && state.circleById(circleId) != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CircleDetailScreen(circleId: circleId)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.notifications;
    final unread = state.unreadNotificationCount;
    final visible = _filter == 'unread' ? all.where((n) => !n.read).toList() : all;
    final hasRead = all.any((n) => n.read);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AppPageHeader(
                title: 'Notifications',
                subtitle: all.isEmpty ? 'No updates yet' : '$unread unread · ${all.length} total',
                onBack: () => Navigator.of(context).pop(),
                trailing: unread > 0
                    ? AppIconButton(
                        icon: Icons.done_all_rounded,
                        tooltip: 'Mark all as read',
                        onPressed: () {
                          state.markAllNotificationsRead();
                          showAppSnack(
                            context,
                            'All notifications marked as read.',
                            icon: Icons.done_all_rounded,
                            color: AppColors.safe,
                          );
                        },
                      )
                    : null,
              ),
              if (all.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                  child: SegmentedPill(
                    options: [
                      const SegmentedOption('all', 'All', icon: Icons.inbox_rounded),
                      SegmentedOption('unread', unread > 0 ? 'Unread · $unread' : 'Unread', icon: Icons.mark_email_unread_rounded),
                    ],
                    selectedId: _filter,
                    onChanged: (value) => setState(() => _filter = value),
                  ),
                ),
              Expanded(
                child: all.isEmpty
                    ? EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'You\'re all caught up',
                        message: 'SOS alerts, Guardian responses, journey reminders and Circle requests will appear here.',
                        action: GradientButton(
                          label: 'Back to safety hub',
                          style: AppButtonStyle.secondary,
                          expand: false,
                          height: 46,
                          fontSize: 13.5,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      )
                    : visible.isEmpty
                        ? EmptyState(
                            icon: Icons.done_all_rounded,
                            color: AppColors.safe,
                            title: 'No unread notifications',
                            message: 'You\'ve read everything. New alerts and updates will show up here.',
                            action: GradientButton(
                              label: 'Show all',
                              style: AppButtonStyle.secondary,
                              expand: false,
                              height: 44,
                              fontSize: 13,
                              onPressed: () => setState(() => _filter = 'all'),
                            ),
                          )
                        : NowBuilder(
                            builder: (context, now) => SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 10, 20, 38),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final notification in visible)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 9),
                                      child: _NotificationTile(
                                        notification: notification,
                                        now: now,
                                        typeLabel: _typeLabel(notification.type),
                                        hasDestination: _hasDestination(state, notification),
                                        onTap: () => _open(state, notification),
                                      ),
                                    ),
                                  if (hasRead && _filter == 'all') ...[
                                    const SizedBox(height: 4),
                                    GradientButton(
                                      label: 'Clear read notifications',
                                      icon: Icons.cleaning_services_rounded,
                                      style: AppButtonStyle.secondary,
                                      height: 44,
                                      fontSize: 13,
                                      onPressed: () {
                                        state.clearReadNotifications();
                                        showAppSnack(
                                          context,
                                          'Read notifications cleared.',
                                          icon: Icons.cleaning_services_rounded,
                                          color: AppColors.muted,
                                        );
                                      },
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.mutedDark),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          AppScope.of(context).isLive
                                              ? 'Tap a notification to open its SOS Command Center, journey or Circle. Live updates arrive while the app is open. Background push is not included yet.'
                                              : 'Tap a notification to open its SOS Command Center, journey or Circle. Local preview: notifications come from the on-device engine. Background push needs the cloud backend.',
                                          style: appText(size: 10.8, color: AppColors.mutedDark, height: 1.45),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification notification;
  final DateTime now;
  final String typeLabel;
  final bool hasDestination;
  final VoidCallback onTap;

  const _NotificationTile({
    required this.notification,
    required this.now,
    required this.typeLabel,
    required this.hasDestination,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = notificationColorFor(notification.type, notification.severity);
    final unread = !notification.read;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      radius: 21,
      color: unread ? const Color(0xFF1B1524) : AppColors.surface,
      borderColor: unread ? color.withOpacity(0.32) : AppColors.border,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconBadge(
                icon: notificationIconFor(notification.type, notification.severity),
                color: color,
                size: 42,
                iconSize: 20,
                radius: 14,
              ),
              if (unread)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: AppColors.coralBright,
                      shape: BoxShape.circle,
                      border: Border.all(color: unread ? const Color(0xFF1B1524) : AppColors.surface, width: 2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        notification.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: appText(
                          size: 13.2,
                          weight: unread ? FontWeight.w800 : FontWeight.w700,
                          color: unread ? AppColors.text : AppColors.textSoft,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (hasDestination) ...[
                      const SizedBox(width: 6),
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.chevron_right_rounded, size: 17, color: AppColors.mutedDark),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  notification.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 11.8, color: AppColors.muted, height: 1.42),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Pill(
                      label: typeLabel,
                      color: color,
                      fontSize: 8.2,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '${formatClock(notification.at)} · ${timeAgo(notification.at, now)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(size: 10, color: AppColors.mutedDark, weight: FontWeight.w600),
                      ),
                    ),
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
