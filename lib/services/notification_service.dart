import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

/// Wraps local device notifications. Remote push (FCM/VAPID) is wired in the
/// cloud backend; this service makes alerts visible outside the app on device.
class NotificationService {
  NotificationService({this.enabled = true});

  final bool enabled;
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 4200;

  bool get isReady => _ready;

  Future<void> init() async {
    if (!enabled || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = IOSInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _plugin.initialize(settings);
      _ready = true;
      if (defaultTargetPlatform == TargetPlatform.android) {
        // Android 13+ needs a runtime permission. Older versions return granted.
        await Permission.notification.request();
      }
    } catch (error) {
      _ready = false;
      debugPrint('SisterSOS notifications unavailable: $error');
    }
  }

  Future<void> show({
    required String title,
    required String body,
    required bool critical,
    required bool playSound,
    required bool vibrate,
  }) async {
    if (!enabled || !_ready) return;
    try {
      final id = _nextId++;
      final quiet = !playSound && !vibrate;
      // Android 8+ locks sound and vibration to the channel, so silent alerts
      // need their own low-importance channel instead of the critical one.
      final channelId = quiet ? 'sistersos_silent' : (critical ? 'sistersos_critical' : 'sistersos_updates');
      final androidDetails = AndroidNotificationDetails(
        channelId,
        quiet ? 'Silent safety updates' : (critical ? 'Critical safety alerts' : 'Safety updates'),
        channelDescription: quiet
            ? 'Quiet updates while Silent SOS is active. No sound or vibration.'
            : critical
                ? 'SOS alerts, missed check-ins and escalation updates.'
                : 'Guardian responses, journey reminders and Circle updates.',
        importance: quiet ? Importance.low : (critical ? Importance.max : Importance.high),
        priority: quiet ? Priority.low : (critical ? Priority.high : Priority.defaultPriority),
        playSound: !quiet && playSound,
        enableVibration: !quiet && vibrate,
        styleInformation: BigTextStyleInformation(body),
        color: critical ? const Color(0xFFFF6175) : const Color(0xFFA88BFF),
      );
      final iosDetails = IOSNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: playSound,
      );
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(android: androidDetails, iOS: iosDetails),
      );
    } catch (error) {
      debugPrint('SisterSOS notification skipped: $error');
    }
  }
}
