import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sistersos/core/theme.dart';
import 'package:sistersos/core/utils.dart';
import 'package:sistersos/core/widgets.dart';
import 'package:sistersos/models/models.dart';
import 'package:sistersos/screens/onboarding_screen.dart';
import 'package:sistersos/services/api_client.dart';
import 'package:sistersos/services/contacts_service.dart';
import 'package:sistersos/services/notification_service.dart';
import 'package:sistersos/state/app_state.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final state = AppState(notificationService: NotificationService(enabled: false));
  await state.init();
  return state;
}

Finder _byText(String text) => find.text(text);

Map<String, dynamic> _liveSnapshot({List<Map<String, dynamic>> invites = const []}) => <String, dynamic>{
      'profile': <String, dynamic>{
        'id': 'u-amara',
        'name': 'Amara Live',
        'email': 'amara@example.com',
        'phone': '+44 7700 900 123',
        'role': 'both',
        'mode': 'protect',
        'plan': 'free',
        'isDemo': false,
        'onWatch': true,
        'colorValue': 0xFFFF6B7D,
        'joinedAt': '2026-12-30T10:00:00.000Z',
        'point': <String, dynamic>{'lat': 51.5136, 'lng': -0.1365},
        'locationLabel': 'Soho, London',
        'accuracyM': 18,
        'locationUpdatedAt': '2026-12-30T10:00:00.000Z',
      },
      'circles': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '11111111-1111-4111-8111-111111111111',
          'name': 'Family Circle',
          'description': 'A private circle for people I trust.',
          'iconKey': 'shield',
          'colorValue': 0xFFFF6B7D,
          'inviteCode': 'FAMILY-ABCD',
          'routing': 'allGuardians',
          'createdAt': '2026-12-30T10:00:00.000Z',
          'members': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'u-amara',
              'name': 'Amara Live',
              'phone': '+44 7700 900 123',
              'relationship': 'You',
              'role': 'both',
              'isAdmin': true,
              'colorValue': 0xFFFF6B7D,
              'point': <String, dynamic>{'lat': 51.5136, 'lng': -0.1365},
              'locationLabel': 'Soho, London',
              'accuracyM': 18,
              'battery': 80,
              'isOnline': true,
              'isSharingLocation': true,
              'isSample': false,
              'lastSeenAt': '2026-12-30T10:00:00.000Z',
            },
          ],
        },
      ],
      'alerts': <dynamic>[],
      'journeys': <dynamic>[],
      'notifications': <dynamic>[],
      'joinRequests': <dynamic>[],
      'invites': invites,
      'settings': <String, dynamic>{},
      'serverTime': '2026-12-30T10:00:00.000Z',
    };

Map<String, dynamic> _inviteJson({
  String id = 'inv-1',
  bool incoming = true,
  String fromName = 'Maya Chen',
  String toName = 'Amara Live',
}) =>
    <String, dynamic>{
      'id': id,
      'circleId': '11111111-1111-4111-8111-111111111111',
      'circleName': 'Family Circle',
      'fromUserId': incoming ? 'u-maya' : 'u-amara',
      'fromName': fromName,
      'toUserId': incoming ? 'u-amara' : 'u-maya',
      'toName': toName,
      'status': 'pending',
      'createdAt': '2026-12-30T10:05:00.000Z',
      'incoming': incoming,
    };

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: <String, String>{'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Onboarding and plans', () {
    late AppState state;

    setUp(() async {
      state = await _freshState();
    });

    tearDown(() {
      state.dispose();
    });

    test('new account starts Free with one Circle and sample Guardians', () {
      final error = state.completeOnboarding(name: 'Ava Test', role: UserRole.sister);
      expect(error, isNull);
      expect(state.isDemo, isFalse);
      expect(state.user.plan, PlanTier.free);
      expect(state.user.mode, AppMode.protect);
      expect(state.circles, hasLength(1));
      expect(state.primaryCircle!.isAdmin(state.user.id), isTrue);
      expect(state.primaryCircle!.responders, isNotEmpty);
      expect(state.unreadNotificationCount, greaterThan(0));
    });

    test('onboarding rejects a too-short name', () {
      final error = state.completeOnboarding(name: 'A', role: UserRole.sister);
      expect(error, isNotNull);
      expect(state.profile, isNull);
    });

    test('Free plan blocks a second Circle until Premium is active', () async {
      state.completeOnboarding(name: 'Ava Test', role: UserRole.both);
      final blocked = await state.createCircle(name: 'Work Crew');
      expect(blocked.ok, isFalse);
      expect(blocked.message, contains('Premium'));
      expect(state.circles, hasLength(1));

      await state.setPlan(PlanTier.premium);
      final allowed = await state.createCircle(name: 'Work Crew');
      expect(allowed.ok, isTrue);
      expect(state.circles, hasLength(2));
    });

    test('joining with a code works after upgrade, including QR links', () async {
      state.completeOnboarding(name: 'Ava Test', role: UserRole.sister);
      expect(parseInviteCode('sistersos://join?code=work-8t3k'), 'WORK-8T3K');

      final blocked = await state.joinCircleByCode('WORK-8T3K');
      expect(blocked.ok, isFalse);
      expect(state.circles, hasLength(1));

      await state.setPlan(PlanTier.premium);
      final joined = await state.joinCircleByCode('sistersos://join?code=WORK-8T3K');
      expect(joined.ok, isTrue);
      expect(state.circles.any((c) => c.id == 'workfriends'), isTrue);
      expect((await state.joinCircleByCode('WORK-8T3K')).ok, isFalse);

      final unknown = await state.joinCircleByCode('NOPE-0000');
      expect(unknown.ok, isFalse);
    });
  });

  group('SOS engine', () {
    late AppState state;

    setUp(() async {
      state = await _freshState();
      state.completeOnboarding(name: 'Ava Test', role: UserRole.both);
    });

    tearDown(() {
      state.dispose();
    });

    test('swipe SOS creates an active alert that can be resolved', () async {
      final circle = state.primaryCircle!;
      final alert = await state.triggerOwnSos(circleId: circle.id);
      expect(alert, isNotNull);
      expect(alert!.isActive, isTrue);
      expect(alert.silent, isFalse);
      expect(state.ownActiveAlert?.id, alert.id);
      expect(state.focusedAlert?.id, alert.id);
      expect(alert.messages, isNotEmpty);
      expect(alert.nextSimAtMs, greaterThan(0));
      expect(state.unreadNotificationCount, greaterThan(0));

      // A second SOS while one is active returns the same alert.
      expect((await state.triggerOwnSos(circleId: circle.id))?.id, alert.id);

      final resolved = await state.resolveAlert(alert.id);
      expect(resolved.ok, isTrue);
      expect(state.ownActiveAlert, isNull);
      expect(state.alertById(alert.id)!.status, SosStatus.resolved);
      expect((await state.resolveAlert(alert.id)).ok, isFalse);
    });

    test('silent SOS is Premium only and Free falls back to a normal SOS', () async {
      final circle = state.primaryCircle!;
      final fallback = await state.triggerOwnSos(circleId: circle.id, silent: true);
      expect(fallback, isNotNull);
      expect(fallback!.silent, isFalse);
      expect(fallback.message, isNot(contains('Silent SOS')));
      expect((await state.resolveAlert(fallback.id)).ok, isTrue);

      await state.setPlan(PlanTier.premium);
      final alert = await state.triggerOwnSos(circleId: circle.id, silent: true);
      expect(alert, isNotNull);
      expect(alert!.silent, isTrue);
      expect(alert.message, contains('Silent SOS'));

      final toggled = await state.toggleAlertSilent(alert.id);
      expect(toggled.ok, isTrue);
      expect(state.alertById(alert.id)!.silent, isFalse);
    });

    test('going off watch pauses incoming SOS and responder actions', () async {
      final circle = state.primaryCircle!;
      final alert = state.triggerIncomingDemoSos(circleId: circle.id);
      expect(alert, isNotNull);
      expect(state.incomingActiveAlerts, hasLength(1));

      await state.setOnWatch(false);
      expect(state.incomingActiveAlerts, isEmpty);
      expect(state.focusedAlert, isNull);
      final blocked = await state.setMyResponderStatus(alert!.id, ResponderStatus.onMyWay);
      expect(blocked.ok, isFalse);
      expect(blocked.message, contains('on watch'));

      await state.setOnWatch(true);
      expect(state.incomingActiveAlerts, hasLength(1));
      expect((await state.setMyResponderStatus(alert.id, ResponderStatus.arrived)).ok, isTrue);
    });

    test('priority routing is Premium only', () async {
      final circle = state.primaryCircle!;
      final blocked = await state.updateCircleRouting(circle.id, EmergencyRouting.adminsFirst);
      expect(blocked.ok, isFalse);
      expect(blocked.message, contains('Premium'));
      expect(state.primaryCircle!.routing, EmergencyRouting.allGuardians);

      await state.setPlan(PlanTier.premium);
      final allowed = await state.updateCircleRouting(circle.id, EmergencyRouting.adminsFirst);
      expect(allowed.ok, isTrue);
      expect(state.primaryCircle!.routing, EmergencyRouting.adminsFirst);
    });

    test('join requests are reviewed by admins and roles are parsed', () {
      final circle = state.primaryCircle!;
      final first = state.simulateJoinRequest(circle.id);
      expect(first.ok, isTrue);
      var requests = state.requestsForCircle(circle.id);
      expect(requests, hasLength(1));
      expect(requests.first.name, 'Nadia Khan');
      expect(requests.first.role, UserRole.sister);

      expect(state.reviewJoinRequest(requests.first.id, true).ok, isTrue);
      expect(state.primaryCircle!.members.any((m) => m.name == 'Nadia Khan'), isTrue);

      expect(state.simulateJoinRequest(circle.id).ok, isTrue);
      requests = state.requestsForCircle(circle.id);
      expect(requests.first.name, 'Grace Adeyemi');
      expect(requests.first.role, UserRole.guardian);

      expect(state.reviewJoinRequest(requests.first.id, true).ok, isTrue);
      final grace = state.primaryCircle!.members.firstWhere((m) => m.name == 'Grace Adeyemi');
      expect(grace.role, UserRole.guardian);
      expect(grace.isAdmin, isFalse);
      expect(state.requestsForCircle(circle.id), isEmpty);
    });

    test('admin controls protect the last admin and self', () async {
      final circle = state.primaryCircle!;
      final me = state.user.id;
      expect((await state.setMemberAdmin(circle.id, me, false)).ok, isFalse);
      expect((await state.removeCircleMember(circle.id, me)).ok, isFalse);

      final other = circle.members.firstWhere((m) => m.id != me);
      expect((await state.setMemberAdmin(circle.id, other.id, true)).ok, isTrue);
      expect(state.primaryCircle!.memberById(other.id)!.isAdmin, isTrue);
      expect((await state.removeCircleMember(circle.id, other.id)).ok, isTrue);
      expect(state.primaryCircle!.memberById(other.id), isNull);
    });

    test('incoming SOS supports responder status, chat and admin close', () async {
      final circle = state.primaryCircle!;
      final alert = state.triggerIncomingDemoSos(circleId: circle.id);
      expect(alert, isNotNull);
      expect(state.incomingActiveAlerts, hasLength(1));

      final status = await state.setMyResponderStatus(alert!.id, ResponderStatus.onMyWay);
      expect(status.ok, isTrue);
      final updated = state.alertById(alert.id)!;
      expect(updated.responderFor(state.user.id)?.status, ResponderStatus.onMyWay);

      final sent = await state.sendSosMessage(alert.id, text: 'On my way now');
      expect(sent.ok, isTrue);
      expect(state.alertById(alert.id)!.messages.last.text, 'On my way now');

      // The Circle admin (the account owner) can close an incoming SOS.
      expect((await state.resolveAlert(alert.id)).ok, isTrue);
      expect(state.incomingActiveAlerts, isEmpty);
      expect((await state.sendSosMessage(alert.id, text: 'Too late')).ok, isFalse);
    });
  });

  group('Journeys', () {
    late AppState state;
    late Circle circle;

    setUp(() async {
      state = await _freshState();
      state.completeOnboarding(name: 'Ava Test', role: UserRole.sister);
      circle = state.primaryCircle!;
    });

    tearDown(() {
      state.dispose();
    });

    Future<ActionResult> start({required int interval, required bool autoSos}) {
      return state.startJourney(
        title: 'Evening walk',
        destinationName: 'Home',
        destinationPoint: kDestinations.first.point,
        destinationPresetId: 'home',
        circleId: circle.id,
        intervalMinutes: interval,
        autoSosOnMiss: autoSos,
        shareRoute: true,
      );
    }

    test('missed check-in alerts guardians and a check-in resets it', () async {
      final started = await start(interval: 5, autoSos: false);
      expect(started.ok, isTrue);
      final id = started.id!;
      expect(state.activeOwnJourney?.id, id);

      expect(
        (await state.startJourney(
          title: 'Second walk',
          destinationName: 'Home',
          destinationPoint: kDestinations.first.point,
          destinationPresetId: 'home',
          circleId: circle.id,
          intervalMinutes: 5,
          autoSosOnMiss: false,
          shareRoute: true,
        ))
            .ok,
        isFalse,
      );

      final missed = await state.simulateMissedCheckIn(id);
      expect(missed.ok, isTrue);
      expect(state.journeyById(id)!.status, JourneyStatus.overdue);
      expect(state.journeyById(id)!.missedCount, 1);
      expect(state.ownActiveAlert, isNull);

      final checked = await state.checkInJourney(id);
      expect(checked.ok, isTrue);
      expect(state.journeyById(id)!.status, JourneyStatus.active);
      expect(state.journeyById(id)!.nextCheckInAt.isAfter(DateTime.now()), isTrue);
    });

    test('auto-SOS is Premium only and closes when checking in or arriving', () async {
      expect((await start(interval: 5, autoSos: true)).message, contains('Premium'));

      await state.setPlan(PlanTier.premium);
      final started = await start(interval: 5, autoSos: true);
      expect(started.ok, isTrue);
      final id = started.id!;

      expect((await state.simulateMissedCheckIn(id)).ok, isTrue);
      final journey = state.journeyById(id)!;
      expect(journey.status, JourneyStatus.overdue);
      expect(journey.sosAlertId, isNotNull);
      final alert = state.ownActiveAlert;
      expect(alert, isNotNull);
      expect(alert!.kind, SosKind.journey);
      expect(alert.journeyId, id);

      expect((await state.checkInJourney(id)).ok, isTrue);
      expect(state.ownActiveAlert, isNull);
      expect(state.alertById(alert.id)!.status, SosStatus.resolved);

      // Miss again, then arrive: the arrival closes the second auto-SOS.
      expect((await state.simulateMissedCheckIn(id)).ok, isTrue);
      expect(state.ownActiveAlert, isNotNull);
      expect((await state.markJourneyArrived(id)).ok, isTrue);
      expect(state.journeyById(id)!.status, JourneyStatus.arrived);
      expect(state.activeOwnJourney, isNull);
      expect(state.ownActiveAlert, isNull);
    });

    test('turning off check-in sharing keeps the check-in location private', () async {
      final started = await start(interval: 5, autoSos: false);
      expect(started.ok, isTrue);
      await state.updateSettings(state.settings.copyWith(shareCheckIns: false));
      final before = state.user.locationLabel;
      expect((await state.checkInJourney(started.id!)).ok, isTrue);
      expect(state.user.locationLabel, before);
      expect(state.primaryCircle!.memberById(state.user.id)!.locationLabel, before);

      await state.updateSettings(state.settings.copyWith(shareCheckIns: true));
      expect((await state.checkInJourney(started.id!)).ok, isTrue);
      expect(state.user.locationLabel, 'En route · Evening walk');
    });

    test('cancel journey closes it and notifies the Circle', () async {
      final started = await start(interval: 10, autoSos: false);
      final id = started.id!;
      expect((await state.cancelJourney(id)).ok, isTrue);
      expect(state.journeyById(id)!.status, JourneyStatus.cancelled);
      expect(state.activeOwnJourney, isNull);
      expect((await state.cancelJourney(id)).ok, isFalse);
    });
  });

  group('Settings and persistence', () {
    late AppState state;

    setUp(() async {
      state = await _freshState();
      state.completeOnboarding(name: 'Ava Test', role: UserRole.both);
    });

    tearDown(() {
      state.dispose();
    });

    test('location privacy switch updates the member record', () async {
      expect(state.primaryCircle!.memberById(state.user.id)!.isSharingLocation, isTrue);
      await state.updateSettings(state.settings.copyWith(shareLocationWithCircles: false));
      expect(state.primaryCircle!.memberById(state.user.id)!.isSharingLocation, isFalse);
      expect(state.settings.shareLocationWithCircles, isFalse);
    });

    test('downgrade clears the silent default and SOS still sends', () async {
      await state.setPlan(PlanTier.premium);
      await state.updateSettings(state.settings.copyWith(silentSosByDefault: true));
      await state.setPlan(PlanTier.free);
      expect(state.settings.silentSosByDefault, isFalse);
      final alert = await state.triggerOwnSos(circleId: state.primaryCircle!.id, silent: true);
      expect(alert, isNotNull);
      expect(alert!.silent, isFalse);
    });

    test('snapshot survives a restart and clears on sign out', () async {
      await state.setPlan(PlanTier.premium);
      await state.createCircle(name: 'Study Group');
      await state.triggerOwnSos(circleId: state.primaryCircle!.id);

      final restored = AppState(notificationService: NotificationService(enabled: false));
      await restored.init();
      expect(restored.user.name, 'Ava Test');
      expect(restored.user.plan, PlanTier.premium);
      expect(restored.circles, hasLength(2));
      expect(restored.ownActiveAlert, isNotNull);

      await restored.signOut();
      final signedOut = AppState(notificationService: NotificationService(enabled: false));
      await signedOut.init();
      expect(signedOut.profile, isNull);
      expect(signedOut.circles, isEmpty);
      restored.dispose();
      signedOut.dispose();
    });

    test('demo starts Premium with live alerts, journeys and requests', () {
      state.startDemo();
      expect(state.isDemo, isTrue);
      expect(state.user.plan, PlanTier.premium);
      expect(state.circles, hasLength(2));
      expect(state.incomingActiveAlerts, isNotEmpty);
      expect(state.activeOwnJourney, isNotNull);
      expect(state.joinRequests, isNotEmpty);
      expect(state.unreadNotificationCount, greaterThan(0));
    });
  });

  group('Live backend (mocked API)', () {
    test('email sign in stores the session, syncs and signs out', () async {
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path == '/api/auth/signin') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['email'] == 'amara@example.com' && body['password'] == 'password123') {
            return _json(<String, dynamic>{
              'ok': true,
              'token': 'tok-1',
              'message': 'Signed in.',
              'sync': _liveSnapshot(),
            });
          }
          return _json(<String, dynamic>{'ok': false, 'message': 'Email or password is not correct.'}, 401);
        }
        if (request.url.path == '/api/sync') {
          return _json(<String, dynamic>{'ok': true, 'message': 'Synced.', 'sync': _liveSnapshot()});
        }
        if (request.url.path == '/api/auth/signout') {
          return _json(<String, dynamic>{'ok': true, 'message': 'Signed out.'});
        }
        return _json(<String, dynamic>{'ok': false, 'message': 'Not found.'}, 404);
      });
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final state = AppState(
        notificationService: NotificationService(enabled: false),
        apiClient: ApiClient(httpClient: client, realtime: false),
      );
      await state.init();
      final bad = await state.signIn(email: 'amara@example.com', password: 'wrong');
      expect(bad.ok, isFalse);
      expect(bad.message, contains('not correct'));
      expect(state.profile, isNull);

      final ok = await state.signIn(email: 'amara@example.com', password: 'password123');
      expect(ok.ok, isTrue);
      expect(state.isLive, isTrue);
      expect(state.user.email, 'amara@example.com');
      expect(state.primaryCircle!.name, 'Family Circle');
      expect(state.primaryCircle!.inviteCode, 'FAMILY-ABCD');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sistersos_live_session_v1'), 'tok-1');

      await state.signOut();
      expect(state.profile, isNull);
      expect(state.isLive, isFalse);
      expect(prefs.getString('sistersos_live_session_v1'), isNull);
      expect(requests, contains('POST /api/auth/signout'));
      state.dispose();
    });

    test('contacts matching, invites and responses use the live API', () async {
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/auth/signin') {
          return _json(<String, dynamic>{
            'ok': true,
            'token': 'tok-2',
            'message': 'Signed in.',
            'sync': _liveSnapshot(invites: <Map<String, dynamic>>[_inviteJson()]),
          });
        }
        if (path == '/api/contacts/match') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['circleId'], '11111111-1111-4111-8111-111111111111');
          expect(body['hashes'], isA<List<dynamic>>());
          return _json(<String, dynamic>{
            'ok': true,
            'message': 'Done.',
            'matches': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'u-maya',
                'name': 'Maya Chen',
                'alreadyMember': false,
                'invited': false,
                'incomingInvite': true,
              },
            ],
          });
        }
        if (path == '/api/invites/inv-1/respond') {
          return _json(<String, dynamic>{'ok': true, 'message': 'Invite declined.', 'sync': _liveSnapshot()});
        }
        if (path == '/api/contacts/invite') {
          return _json(<String, dynamic>{
            'ok': true,
            'message': 'Request sent to Maya.',
            'id': 'inv-2',
            'sync': _liveSnapshot(invites: <Map<String, dynamic>>[
              _inviteJson(
                id: 'inv-2',
                incoming: false,
                fromName: 'Amara Live',
                toName: 'Maya Chen',
              ),
            ]),
          });
        }
        if (path == '/api/sync') {
          return _json(<String, dynamic>{
            'ok': true,
            'message': 'Synced.',
            'sync': _liveSnapshot(invites: <Map<String, dynamic>>[_inviteJson()]),
          });
        }
        return _json(<String, dynamic>{'ok': false, 'message': 'Not found.'}, 404);
      });
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final state = AppState(
        notificationService: NotificationService(enabled: false),
        apiClient: ApiClient(httpClient: client, realtime: false),
      );
      await state.init();
      expect((await state.signIn(email: 'amara@example.com', password: 'password123')).ok, isTrue);
      expect(state.incomingInvites.single.fromName, 'Maya Chen');
      expect(state.incomingInvites.single.circleName, 'Family Circle');

      final matches = await state.findContacts(
        circleId: state.primaryCircle!.id,
        hashes: <String>['a' * 64],
      );
      expect(matches.single.name, 'Maya Chen');
      expect(matches.single.incomingInvite, isTrue);

      final accepted = await state.respondToInvite('inv-1', true);
      expect(accepted.ok, isTrue);
      expect(state.incomingInvites, isEmpty);

      final sent = await state.inviteContactToCircle(toUserId: 'u-maya', circleId: state.primaryCircle!.id);
      expect(sent.ok, isTrue);
      expect(sent.message, contains('Maya'));
      expect(state.invites.single.incoming, isFalse);

      // A rejected action returns a readable failure and keeps the snapshot.
      final missing = await state.respondToInvite('missing-id', true);
      expect(missing.ok, isFalse);
      expect(missing.message, 'Not found.');
      state.dispose();
    });

    test('contact hashing matches the server phone key format', () {
      final expected = sha256.convert(utf8.encode('sistersos:phone:700900123')).toString();
      expect(ContactsService.hashPhone('+44 7700 900123'), expected);
      expect(ContactsService.hashPhone('07700-900-123'), expected);
      expect(
        ContactsService.hashPhone('12345678'),
        sha256.convert(utf8.encode('sistersos:phone:12345678')).toString(),
      );
      expect(ContactsService.hashPhone('123'), isNull);
    });

    test('invite and contact models parse API JSON', () {
      final invite = CircleInvite.fromJson(_inviteJson());
      expect(invite.id, 'inv-1');
      expect(invite.incoming, isTrue);
      expect(invite.isPending, isTrue);
      final roundTrip = CircleInvite.fromJson(invite.toJson());
      expect(roundTrip.circleName, 'Family Circle');
      expect(roundTrip.createdAt.millisecondsSinceEpoch, invite.createdAt.millisecondsSinceEpoch);

      final match = ContactMatch.fromJson(<String, dynamic>{
        'id': 'u-maya',
        'name': 'Maya Chen',
        'alreadyMember': true,
        'invited': false,
        'incomingInvite': false,
      }, displayName: 'Maya (work)');
      expect(match.alreadyMember, isTrue);
      expect(match.label, 'Maya (work)');

      final profile = UserProfile.fromJson(_liveSnapshot()['profile'] as Map<String, dynamic>);
      expect(profile.email, 'amara@example.com');
      expect(UserProfile.fromJson(profile.toJson()).email, 'amara@example.com');
    });
  });

  testWidgets('Welcome screen shows the demo and setup actions', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = AppState(notificationService: NotificationService(enabled: false));

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const WelcomeScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(_byText('Explore live demo'), findsOneWidget);
    expect(_byText('Set up my safety network'), findsOneWidget);
    expect(find.textContaining('trusted Circle'), findsOneWidget);

    await tester.ensureVisible(_byText('Set up my safety network'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(_byText('Set up my safety network'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);

    state.dispose();
  });
}
