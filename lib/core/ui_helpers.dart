import 'package:flutter/material.dart';

import '../models/models.dart';
import 'theme.dart';

IconData circleIconFor(String key) {
  switch (key) {
    case 'family':
      return Icons.family_restroom_rounded;
    case 'friends':
      return Icons.diversity_3_rounded;
    case 'community':
      return Icons.holiday_village_rounded;
    case 'work':
      return Icons.work_rounded;
    case 'home':
      return Icons.home_rounded;
    case 'gym':
      return Icons.fitness_center_rounded;
    case 'book':
      return Icons.menu_book_rounded;
    case 'travel':
      return Icons.flight_takeoff_rounded;
    case 'shield':
    default:
      return Icons.shield_rounded;
  }
}

IconData destinationIconFor(String key) {
  switch (key) {
    case 'home':
      return Icons.home_rounded;
    case 'work':
      return Icons.work_rounded;
    case 'train':
      return Icons.directions_transit_rounded;
    case 'sparkle':
      return Icons.auto_awesome_rounded;
    case 'park':
      return Icons.park_rounded;
    case 'bridge':
      return Icons.water_rounded;
    case 'waves':
      return Icons.waves_rounded;
    case 'coffee':
      return Icons.local_cafe_rounded;
    default:
      return Icons.place_rounded;
  }
}

Color roleColor(UserRole role) {
  switch (role) {
    case UserRole.sister:
      return AppColors.coral;
    case UserRole.guardian:
      return AppColors.violet;
    case UserRole.both:
      return AppColors.safe;
  }
}

IconData roleIconFor(UserRole role) {
  switch (role) {
    case UserRole.sister:
      return Icons.favorite_rounded;
    case UserRole.guardian:
      return Icons.shield_rounded;
    case UserRole.both:
      return Icons.sync_alt_rounded;
  }
}

IconData notificationIconFor(NotificationType type, AlertSeverity severity) {
  if (severity == AlertSeverity.critical) return Icons.sos_rounded;
  switch (type) {
    case NotificationType.sos:
      return Icons.shield_rounded;
    case NotificationType.response:
      return Icons.directions_run_rounded;
    case NotificationType.journey:
      return Icons.route_rounded;
    case NotificationType.checkin:
      return Icons.touch_app_rounded;
    case NotificationType.circle:
      return Icons.group_add_rounded;
    case NotificationType.system:
      return Icons.auto_awesome_rounded;
  }
}

Color notificationColorFor(NotificationType type, AlertSeverity severity) {
  if (severity == AlertSeverity.critical) return AppColors.coral;
  if (severity == AlertSeverity.warning) return AppColors.warning;
  switch (type) {
    case NotificationType.sos:
      return AppColors.coral;
    case NotificationType.response:
      return AppColors.info;
    case NotificationType.journey:
      return AppColors.violet;
    case NotificationType.checkin:
      return AppColors.safe;
    case NotificationType.circle:
      return AppColors.violet;
    case NotificationType.system:
      return AppColors.warning;
  }
}

Color responderColor(ResponderStatus status) {
  switch (status) {
    case ResponderStatus.onMyWay:
      return AppColors.info;
    case ResponderStatus.arrived:
      return AppColors.safe;
    case ResponderStatus.checkingIn:
      return AppColors.violet;
    case ResponderStatus.unable:
      return AppColors.muted;
  }
}

IconData responderIcon(ResponderStatus status) {
  switch (status) {
    case ResponderStatus.onMyWay:
      return Icons.directions_run_rounded;
    case ResponderStatus.arrived:
      return Icons.where_to_vote_rounded;
    case ResponderStatus.checkingIn:
      return Icons.chat_bubble_rounded;
    case ResponderStatus.unable:
      return Icons.do_not_disturb_on_rounded;
  }
}

Color journeyStatusColor(JourneyStatus status) {
  switch (status) {
    case JourneyStatus.active:
      return AppColors.violet;
    case JourneyStatus.overdue:
      return AppColors.coral;
    case JourneyStatus.arrived:
      return AppColors.safe;
    case JourneyStatus.cancelled:
      return AppColors.muted;
  }
}

String journeyStatusLabel(JourneyStatus status) {
  switch (status) {
    case JourneyStatus.active:
      return 'On the move';
    case JourneyStatus.overdue:
      return 'Check-in overdue';
    case JourneyStatus.arrived:
      return 'Arrived safely';
    case JourneyStatus.cancelled:
      return 'Ended';
  }
}

IconData journeyStatusIcon(JourneyStatus status) {
  switch (status) {
    case JourneyStatus.active:
      return Icons.directions_walk_rounded;
    case JourneyStatus.overdue:
      return Icons.warning_amber_rounded;
    case JourneyStatus.arrived:
      return Icons.check_circle_rounded;
    case JourneyStatus.cancelled:
      return Icons.cancel_rounded;
  }
}
