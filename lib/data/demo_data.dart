import '../core/utils.dart';
import '../models/models.dart';

class DirectoryHint {
  final String code;
  final String name;
  final String description;

  const DirectoryHint(this.code, this.name, this.description);
}

class DemoData {
  static const String meId = 'me';
  static const String familyCircleId = 'family';
  static const String friendsCircleId = 'friends';
  static const String mayaAlertId = 'sos-maya';
  static const String walkJourneyId = 'journey-walk';
  static const String zaraJourneyId = 'journey-zara';

  static const List<DirectoryHint> directoryHints = [
    DirectoryHint(
      'RIVERSIDE-4M8T',
      'Riverside Community',
      'Neighbours looking out for each other along the river.',
    ),
    DirectoryHint(
      'WORK-8T3K',
      'Work Friends',
      'The people who make the commute and late shifts safer.',
    ),
  ];

  static const Map<String, String> directoryIndex = {
    'RIVERSIDE-4M8T': 'Riverside Community',
    'WORK-8T3K': 'Work Friends',
  };

  static GeoPoint offsetGeo(GeoPoint origin, double northKm, double eastKm) {
    const kmPerLat = 111.0;
    final lat = origin.lat + northKm / kmPerLat;
    final lng = origin.lng + eastKm / (kmPerLat * 0.62);
    return GeoPoint(lat, lng);
  }

  /// Three sample members placed around [center] so new accounts can test SOS
  /// and journeys immediately. They are replaced by real Circle members once
  /// cloud sync is connected.
  static List<CircleMember> sampleMembers(DateTime now, GeoPoint center) {
    final isSoho = distanceKm(center, kSohoPoint) < 0.35;
    return [
      CircleMember(
        id: 'maya',
        name: 'Maya Chen',
        phone: '+44 7700 900 241',
        relationship: 'Sister',
        role: UserRole.sister,
        isAdmin: false,
        colorValue: 0xFFB79CFF,
        point: isSoho ? const GeoPoint(51.5308, -0.1238) : offsetGeo(center, 1.3, 0.5),
        locationLabel: isSoho ? 'King\'s Cross, London' : 'Nearby',
        accuracyM: 16,
        battery: 34,
        isOnline: true,
        isSharingLocation: true,
        isSample: true,
        lastSeenAt: now,
      ),
      CircleMember(
        id: 'david',
        name: 'David Okafor',
        phone: '+44 7700 900 352',
        relationship: 'Brother',
        role: UserRole.guardian,
        isAdmin: false,
        colorValue: 0xFF6DB9FF,
        point: isSoho ? const GeoPoint(51.5108, -0.1242) : offsetGeo(center, -0.5, 0.8),
        locationLabel: isSoho ? 'Covent Garden, London' : 'Nearby',
        accuracyM: 14,
        battery: 82,
        isOnline: true,
        isSharingLocation: true,
        isSample: true,
        lastSeenAt: now,
      ),
      CircleMember(
        id: 'ngozi',
        name: 'Ngozi Okafor',
        phone: '+44 7700 900 463',
        relationship: 'Mum',
        role: UserRole.guardian,
        isAdmin: false,
        colorValue: 0xFF4FD1A5,
        point: isSoho ? const GeoPoint(51.5068, -0.1160) : offsetGeo(center, -1.1, 0.6),
        locationLabel: isSoho ? 'South Bank, London' : 'Nearby',
        accuracyM: 20,
        battery: 67,
        isOnline: true,
        isSharingLocation: true,
        isSample: true,
        lastSeenAt: now,
      ),
    ];
  }

  static Circle? buildDirectoryCircle(String code, UserProfile profile, DateTime now) {
    final me = CircleMember(
      id: profile.id,
      name: profile.name,
      phone: profile.phone,
      relationship: 'You',
      role: profile.role,
      isAdmin: false,
      colorValue: profile.colorValue,
      point: profile.point,
      locationLabel: profile.locationLabel,
      accuracyM: profile.locationAccuracyM,
      battery: 78,
      isOnline: true,
      isSharingLocation: true,
      isSample: false,
      lastSeenAt: now,
    );

    switch (code) {
      case 'RIVERSIDE-4M8T':
        return Circle(
          id: 'riverside',
          name: 'Riverside Community',
          description: 'Neighbours looking out for each other along the river.',
          iconKey: 'community',
          colorValue: 0xFF7BD8E8,
          inviteCode: code,
          routing: EmergencyRouting.allGuardians,
          createdAt: now.subtract(const Duration(days: 46)),
          members: [
            CircleMember(
              id: 'daniel',
              name: 'Daniel Cole',
              phone: '+44 7700 900 571',
              relationship: 'Circle admin',
              role: UserRole.guardian,
              isAdmin: true,
              colorValue: 0xFF6DB9FF,
              point: const GeoPoint(51.5080, -0.1210),
              locationLabel: 'Southwark, London',
              accuracyM: 18,
              battery: 74,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'priya',
              name: 'Priya Nair',
              phone: '+44 7700 900 582',
              relationship: 'Neighbour',
              role: UserRole.sister,
              isAdmin: false,
              colorValue: 0xFFFF8FB1,
              point: const GeoPoint(51.5052, -0.0912),
              locationLabel: 'London Bridge, London',
              accuracyM: 24,
              battery: 58,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'marcus',
              name: 'Marcus Reed',
              phone: '+44 7700 900 593',
              relationship: 'Neighbour',
              role: UserRole.guardian,
              isAdmin: false,
              colorValue: 0xFFFFB454,
              point: const GeoPoint(51.5004, -0.1120),
              locationLabel: 'Waterloo, London',
              accuracyM: 15,
              battery: 88,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'leila',
              name: 'Leila Haddad',
              phone: '+44 7700 900 604',
              relationship: 'Neighbour',
              role: UserRole.both,
              isAdmin: false,
              colorValue: 0xFFB79CFF,
              point: const GeoPoint(51.5195, -0.0960),
              locationLabel: 'Clerkenwell, London',
              accuracyM: 19,
              battery: 63,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'sam',
              name: 'Sam Osei',
              phone: '+44 7700 900 615',
              relationship: 'Neighbour',
              role: UserRole.guardian,
              isAdmin: false,
              colorValue: 0xFF4FD1A5,
              point: const GeoPoint(51.4930, -0.1040),
              locationLabel: 'Elephant & Castle, London',
              accuracyM: 21,
              battery: 49,
              isOnline: false,
              isSharingLocation: false,
              isSample: true,
              lastSeenAt: now.subtract(const Duration(minutes: 24)),
            ),
            me,
          ],
        );
      case 'WORK-8T3K':
        return Circle(
          id: 'workfriends',
          name: 'Work Friends',
          description: 'The people who make the commute and late shifts safer.',
          iconKey: 'work',
          colorValue: 0xFFFFB454,
          inviteCode: code,
          routing: EmergencyRouting.allGuardians,
          createdAt: now.subtract(const Duration(days: 18)),
          members: [
            CircleMember(
              id: 'sophie',
              name: 'Sophie Laurent',
              phone: '+44 7700 900 726',
              relationship: 'Circle admin',
              role: UserRole.both,
              isAdmin: true,
              colorValue: 0xFFB79CFF,
              point: const GeoPoint(51.5150, -0.1320),
              locationLabel: 'Soho, London',
              accuracyM: 14,
              battery: 71,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'ben',
              name: 'Ben Carter',
              phone: '+44 7700 900 737',
              relationship: 'Colleague',
              role: UserRole.guardian,
              isAdmin: false,
              colorValue: 0xFF6DB9FF,
              point: const GeoPoint(51.5198, -0.1390),
              locationLabel: 'Fitzrovia, London',
              accuracyM: 17,
              battery: 55,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            CircleMember(
              id: 'imani',
              name: 'Imani Davis',
              phone: '+44 7700 900 748',
              relationship: 'Colleague',
              role: UserRole.sister,
              isAdmin: false,
              colorValue: 0xFFFF8FB1,
              point: const GeoPoint(51.5085, -0.1380),
              locationLabel: 'Mayfair, London',
              accuracyM: 22,
              battery: 61,
              isOnline: true,
              isSharingLocation: true,
              isSample: true,
              lastSeenAt: now,
            ),
            me,
          ],
        );
      default:
        return null;
    }
  }

  static AppSnapshot build(DateTime now) {
    final meMember = CircleMember(
      id: meId,
      name: 'Amara Okafor',
      phone: '+44 7700 900 118',
      relationship: 'You',
      role: UserRole.both,
      isAdmin: true,
      colorValue: 0xFFFF6B7D,
      point: kSohoPoint,
      locationLabel: 'Soho, London',
      accuracyM: 12,
      battery: 78,
      isOnline: true,
      isSharingLocation: true,
      isSample: false,
      lastSeenAt: now,
    );

    final maya = CircleMember(
      id: 'maya',
      name: 'Maya Chen',
      phone: '+44 7700 900 241',
      relationship: 'Sister',
      role: UserRole.sister,
      isAdmin: false,
      colorValue: 0xFFB79CFF,
      point: const GeoPoint(51.5308, -0.1238),
      locationLabel: 'King\'s Cross, London',
      accuracyM: 16,
      battery: 34,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(seconds: 18)),
    );

    final david = CircleMember(
      id: 'david',
      name: 'David Okafor',
      phone: '+44 7700 900 352',
      relationship: 'Brother',
      role: UserRole.guardian,
      isAdmin: false,
      colorValue: 0xFF6DB9FF,
      point: const GeoPoint(51.5108, -0.1242),
      locationLabel: 'Covent Garden, London',
      accuracyM: 14,
      battery: 82,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(seconds: 9)),
    );

    final ngozi = CircleMember(
      id: 'ngozi',
      name: 'Ngozi Okafor',
      phone: '+44 7700 900 463',
      relationship: 'Mum',
      role: UserRole.guardian,
      isAdmin: false,
      colorValue: 0xFF4FD1A5,
      point: const GeoPoint(51.5068, -0.1160),
      locationLabel: 'South Bank, London',
      accuracyM: 20,
      battery: 67,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(seconds: 25)),
    );

    final tunde = CircleMember(
      id: 'tunde',
      name: 'Tunde Bello',
      phone: '+44 7700 900 574',
      relationship: 'Family friend',
      role: UserRole.guardian,
      isAdmin: false,
      colorValue: 0xFFFFB454,
      point: const GeoPoint(51.5390, -0.1426),
      locationLabel: 'Islington, London',
      accuracyM: 18,
      battery: 71,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(minutes: 1)),
    );

    final zara = CircleMember(
      id: 'zara',
      name: 'Zara Ali',
      phone: '+44 7700 900 685',
      relationship: 'Best friend',
      role: UserRole.sister,
      isAdmin: false,
      colorValue: 0xFFFF8FB1,
      point: const GeoPoint(51.5073, -0.1490),
      locationLabel: 'Hyde Park, London',
      accuracyM: 15,
      battery: 52,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(seconds: 12)),
    );

    final liam = CircleMember(
      id: 'liam',
      name: 'Liam Patel',
      phone: '+44 7700 900 796',
      relationship: 'University friend',
      role: UserRole.guardian,
      isAdmin: false,
      colorValue: 0xFF7BD8E8,
      point: const GeoPoint(51.5255, -0.0785),
      locationLabel: 'Shoreditch, London',
      accuracyM: 19,
      battery: 64,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(seconds: 31)),
    );

    final chloe = CircleMember(
      id: 'chloe',
      name: 'Chloe Mensah',
      phone: '+44 7700 900 807',
      relationship: 'Netball team',
      role: UserRole.guardian,
      isAdmin: false,
      colorValue: 0xFFF59E6C,
      point: const GeoPoint(51.5416, -0.1390),
      locationLabel: 'Camden, London',
      accuracyM: 23,
      battery: 91,
      isOnline: true,
      isSharingLocation: true,
      isSample: true,
      lastSeenAt: now.subtract(const Duration(minutes: 2)),
    );

    final family = Circle(
      id: familyCircleId,
      name: 'Family Circle',
      description: 'The people who always pick up.',
      iconKey: 'family',
      colorValue: 0xFFFF6B7D,
      inviteCode: 'FAMILY-7K2P',
      routing: EmergencyRouting.allGuardians,
      createdAt: now.subtract(const Duration(days: 124)),
      members: [meMember, maya, david, ngozi, tunde],
    );

    final friends = Circle(
      id: friendsCircleId,
      name: 'Friends Circle',
      description: 'Your chosen crew for nights out and commutes.',
      iconKey: 'friends',
      colorValue: 0xFFA88BFF,
      inviteCode: 'FRIENDS-9QX4',
      routing: EmergencyRouting.adminsFirst,
      createdAt: now.subtract(const Duration(days: 86)),
      members: [meMember, zara, liam, chloe],
    );

    final profile = UserProfile(
      id: meId,
      name: 'Amara Okafor',
      phone: '+44 7700 900 118',
      role: UserRole.both,
      mode: AppMode.protect,
      plan: PlanTier.premium,
      isDemo: true,
      onWatch: true,
      colorValue: 0xFFFF6B7D,
      joinedAt: now.subtract(const Duration(days: 124)),
      point: kSohoPoint,
      locationLabel: 'Soho, London',
      locationAccuracyM: 12,
      locationUpdatedAt: now.subtract(const Duration(seconds: 8)),
    );

    final joinRequests = [
      JoinRequest(
        id: 'req-elena',
        circleId: friendsCircleId,
        name: 'Elena Rossi',
        phone: '+44 7700 900 912',
        role: UserRole.sister,
        note: 'Zara shared your Friends Circle code with me.',
        relationship: 'Zara\'s friend',
        colorValue: 0xFFFFB454,
        requestedAt: now.subtract(const Duration(hours: 2, minutes: 12)),
      ),
      JoinRequest(
        id: 'req-ada',
        circleId: familyCircleId,
        name: 'Ada Okafor',
        phone: '+44 7700 900 923',
        role: UserRole.guardian,
        note: 'Ngozi asked me to join so I can help when you\'re out.',
        relationship: 'Cousin',
        colorValue: 0xFFB79CFF,
        requestedAt: now.subtract(const Duration(hours: 5, minutes: 4)),
      ),
    ];

    // -------- Journeys --------
    final homePreset = destinationPresetById('home')!;
    final walkRoute = buildRouteForDestination(homePreset, kSohoPoint);
    final walkStarted = now.subtract(const Duration(minutes: 11));
    final walkCheckedAt = now.subtract(const Duration(minutes: 3));
    final walkCheckPoint = pointAlong(walkRoute, 0.3);
    final walk = Journey(
      id: walkJourneyId,
      travelerId: meId,
      travelerName: 'Amara Okafor',
      title: 'Evening walk home',
      destinationName: 'Home · London Bridge',
      destinationPresetId: homePreset.id,
      destination: homePreset.point,
      circleId: friendsCircleId,
      startedAt: walkStarted,
      expectedArrivalAt: now.add(const Duration(minutes: 27)),
      checkInIntervalMinutes: 10,
      nextCheckInAt: now.add(const Duration(minutes: 7)),
      lastCheckInAt: walkCheckedAt,
      status: JourneyStatus.active,
      autoSosOnMiss: true,
      shareRoute: true,
      route: walkRoute,
      missedCount: 0,
      events: [
        JourneyEvent(
          id: 'walk-evt-start',
          kind: JourneyEventKind.started,
          at: walkStarted,
          label: 'Journey started',
          note: 'Friends Circle notified. Live route sharing is on.',
          point: kSohoPoint,
        ),
        JourneyEvent(
          id: 'walk-evt-check-1',
          kind: JourneyEventKind.checkIn,
          at: walkCheckedAt,
          label: 'Checked in safely',
          note: 'Next check-in was due 10 minutes later.',
          point: walkCheckPoint,
        ),
      ],
    );

    const zaraStart = GeoPoint(51.5073, -0.1490);
    final southBankPreset = destinationPresetById('south_bank')!;
    final zaraRoute = buildRouteForDestination(southBankPreset, zaraStart);
    final zaraStarted = now.subtract(const Duration(minutes: 7));
    final zaraJourney = Journey(
      id: zaraJourneyId,
      travelerId: 'zara',
      travelerName: 'Zara Ali',
      title: 'Sunset run',
      destinationName: 'South Bank',
      destinationPresetId: southBankPreset.id,
      destination: southBankPreset.point,
      circleId: friendsCircleId,
      startedAt: zaraStarted,
      expectedArrivalAt: now.add(const Duration(minutes: 24)),
      checkInIntervalMinutes: 15,
      nextCheckInAt: now.add(const Duration(minutes: 8)),
      lastCheckInAt: zaraStarted,
      status: JourneyStatus.active,
      autoSosOnMiss: false,
      shareRoute: true,
      route: zaraRoute,
      events: [
        JourneyEvent(
          id: 'zara-evt-start',
          kind: JourneyEventKind.started,
          at: zaraStarted,
          label: 'Journey started',
          note: 'Friends Circle notified. Next check-in in 15 minutes.',
          point: zaraStart,
        ),
      ],
    );

    final workPreset = destinationPresetById('work')!;
    const commuteStart = GeoPoint(51.5045, -0.0865);
    final commuteRoute = buildCurvedRoute(commuteStart, workPreset.point, seed: 4, segments: 11);
    final pastStart = now.subtract(const Duration(days: 2, hours: 2));
    final pastEnd = pastStart.add(const Duration(minutes: 38));
    final pastJourney = Journey(
      id: 'journey-past',
      travelerId: meId,
      travelerName: 'Amara Okafor',
      title: 'Morning commute',
      destinationName: 'Work · Soho',
      destinationPresetId: workPreset.id,
      destination: workPreset.point,
      circleId: friendsCircleId,
      startedAt: pastStart,
      expectedArrivalAt: pastStart.add(const Duration(minutes: 40)),
      checkInIntervalMinutes: 10,
      nextCheckInAt: pastEnd,
      lastCheckInAt: pastEnd,
      status: JourneyStatus.arrived,
      autoSosOnMiss: true,
      shareRoute: true,
      route: commuteRoute,
      missedCount: 0,
      endedAt: pastEnd,
      events: [
        JourneyEvent(
          id: 'past-evt-start',
          kind: JourneyEventKind.started,
          at: pastStart,
          label: 'Journey started',
          note: 'Friends Circle notified.',
          point: commuteStart,
        ),
        JourneyEvent(
          id: 'past-evt-check-1',
          kind: JourneyEventKind.checkIn,
          at: pastStart.add(const Duration(minutes: 12)),
          label: 'Checked in safely',
          note: 'On the Tube at London Bridge.',
          point: pointAlong(commuteRoute, 0.32),
        ),
        JourneyEvent(
          id: 'past-evt-check-2',
          kind: JourneyEventKind.checkIn,
          at: pastStart.add(const Duration(minutes: 25)),
          label: 'Checked in safely',
          note: 'Walking from Covent Garden.',
          point: pointAlong(commuteRoute, 0.68),
        ),
        JourneyEvent(
          id: 'past-evt-arrive',
          kind: JourneyEventKind.arrived,
          at: pastEnd,
          label: 'Arrived safely',
          note: 'Friends Circle was told you arrived.',
          point: workPreset.point,
        ),
      ],
    );

    // -------- Active incoming SOS --------
    final mayaStarted = now.subtract(const Duration(minutes: 4, seconds: 20));
    final davidToMaya = distanceKm(david.point, maya.point);
    final ngoziToMaya = distanceKm(ngozi.point, maya.point);
    final tundeToMaya = distanceKm(tunde.point, maya.point);
    final mayaAlert = SosAlert(
      id: mayaAlertId,
      circleId: familyCircleId,
      triggeredById: 'maya',
      triggeredByName: 'Maya Chen',
      startedAt: mayaStarted,
      status: SosStatus.active,
      silent: false,
      kind: SosKind.manual,
      message: 'Someone is following me near King\'s Cross. I\'m walking towards the station lights.',
      point: maya.point,
      label: 'King\'s Cross Station, London',
      accuracyM: 18,
      journeyId: null,
      responders: [
        Responder(
          memberId: 'ngozi',
          name: 'Ngozi Okafor',
          status: ResponderStatus.onMyWay,
          etaMinutes: etaMinutes(ngoziToMaya),
          distanceKm: ngoziToMaya,
          updatedAt: mayaStarted.add(const Duration(seconds: 42)),
        ),
        Responder(
          memberId: 'david',
          name: 'David Okafor',
          status: ResponderStatus.onMyWay,
          etaMinutes: etaMinutes(davidToMaya),
          distanceKm: davidToMaya,
          updatedAt: mayaStarted.add(const Duration(seconds: 72)),
        ),
        Responder(
          memberId: 'tunde',
          name: 'Tunde Bello',
          status: ResponderStatus.unable,
          etaMinutes: 0,
          distanceKm: tundeToMaya,
          updatedAt: mayaStarted.add(const Duration(seconds: 108)),
          note: 'Stuck at work for another 20 minutes.',
        ),
      ],
      messages: [
        SosMessage(
          id: 'maya-msg-1',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'SOS alert sent to Family Circle. Live location shared.',
          sentAt: mayaStarted,
          isSystem: true,
        ),
        SosMessage(
          id: 'maya-msg-2',
          senderId: 'maya',
          senderName: 'Maya Chen',
          text: 'Someone is following me near King\'s Cross. I\'m walking towards the station lights.',
          sentAt: mayaStarted.add(const Duration(seconds: 10)),
        ),
        SosMessage(
          id: 'maya-msg-3',
          senderId: 'ngozi',
          senderName: 'Ngozi Okafor',
          text: 'I\'m on my way, baby. Stay in a bright, busy place.',
          sentAt: mayaStarted.add(const Duration(seconds: 42)),
        ),
        SosMessage(
          id: 'maya-msg-4',
          senderId: 'david',
          senderName: 'David Okafor',
          text: 'Leaving Covent Garden now. I\'ll be there as fast as I can.',
          sentAt: mayaStarted.add(const Duration(seconds: 72)),
        ),
        SosMessage(
          id: 'maya-msg-5',
          senderId: 'tunde',
          senderName: 'Tunde Bello',
          text: 'I\'m stuck at work. Maya, call 999 if he gets closer.',
          sentAt: mayaStarted.add(const Duration(seconds: 108)),
        ),
        SosMessage(
          id: 'maya-msg-6',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'Ngozi Okafor is on the way · ETA ${etaMinutes(ngoziToMaya)} min.',
          sentAt: mayaStarted.add(const Duration(seconds: 115)),
          isSystem: true,
        ),
        SosMessage(
          id: 'maya-msg-7',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'David Okafor is on the way · ETA ${etaMinutes(davidToMaya)} min.',
          sentAt: mayaStarted.add(const Duration(seconds: 130)),
          isSystem: true,
        ),
        SosMessage(
          id: 'maya-msg-8',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'Tunde Bello is unable to respond right now.',
          sentAt: mayaStarted.add(const Duration(seconds: 136)),
          isSystem: true,
        ),
      ],
    );

    // -------- Resolved SOS (archived chat) --------
    final prevStart = now.subtract(const Duration(days: 3, hours: 2));
    final prevEnd = prevStart.add(const Duration(minutes: 14));
    const zaraPrevPoint = GeoPoint(51.5055, -0.1160);
    final prevAlert = SosAlert(
      id: 'sos-zara-prev',
      circleId: friendsCircleId,
      triggeredById: 'zara',
      triggeredByName: 'Zara Ali',
      startedAt: prevStart,
      endedAt: prevEnd,
      status: SosStatus.resolved,
      silent: false,
      kind: SosKind.manual,
      message: 'I felt unwell on the train home. Please check on me.',
      point: zaraPrevPoint,
      label: 'Waterloo Station, London',
      accuracyM: 22,
      responders: [
        Responder(
          memberId: meId,
          name: 'Amara Okafor',
          status: ResponderStatus.arrived,
          etaMinutes: 0,
          distanceKm: 0.05,
          updatedAt: prevStart.add(const Duration(minutes: 8)),
        ),
        Responder(
          memberId: 'liam',
          name: 'Liam Patel',
          status: ResponderStatus.onMyWay,
          etaMinutes: 4,
          distanceKm: 1.8,
          updatedAt: prevStart.add(const Duration(minutes: 2)),
        ),
      ],
      messages: [
        SosMessage(
          id: 'prev-msg-1',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'SOS alert sent to Friends Circle. Live location shared.',
          sentAt: prevStart,
          isSystem: true,
        ),
        SosMessage(
          id: 'prev-msg-2',
          senderId: 'zara',
          senderName: 'Zara Ali',
          text: 'I felt unwell on the train home. Please check on me.',
          sentAt: prevStart.add(const Duration(seconds: 12)),
        ),
        SosMessage(
          id: 'prev-msg-3',
          senderId: 'liam',
          senderName: 'Liam Patel',
          text: 'I\'m nearby. Coming to you now.',
          sentAt: prevStart.add(const Duration(minutes: 1)),
        ),
        SosMessage(
          id: 'prev-msg-4',
          senderId: meId,
          senderName: 'Amara Okafor',
          text: 'I\'m at the south entrance. Can you see me?',
          sentAt: prevStart.add(const Duration(minutes: 7)),
        ),
        SosMessage(
          id: 'prev-msg-5',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'Amara Okafor arrived on scene.',
          sentAt: prevStart.add(const Duration(minutes: 8)),
          isSystem: true,
        ),
        SosMessage(
          id: 'prev-msg-6',
          senderId: 'zara',
          senderName: 'Zara Ali',
          text: 'I can see you. Thank you for coming.',
          sentAt: prevStart.add(const Duration(minutes: 9)),
        ),
        SosMessage(
          id: 'prev-msg-7',
          senderId: 'system',
          senderName: 'SisterSOS',
          text: 'Zara Ali marked herself safe. Chat archived.',
          sentAt: prevEnd,
          isSystem: true,
        ),
      ],
    );

    // -------- Notifications --------
    final notifications = [
      AppNotification(
        id: 'notif-maya-sos',
        type: NotificationType.sos,
        title: 'Maya Chen needs help',
        body: 'SOS in Family Circle · King\'s Cross, London',
        at: mayaStarted,
        read: false,
        severity: AlertSeverity.critical,
        alertId: mayaAlertId,
        circleId: familyCircleId,
      ),
      AppNotification(
        id: 'notif-maya-ngozi',
        type: NotificationType.response,
        title: 'Ngozi Okafor is on the way',
        body: 'ETA ${etaMinutes(ngoziToMaya)} min · Family Circle',
        at: mayaStarted.add(const Duration(seconds: 115)),
        read: true,
        severity: AlertSeverity.info,
        alertId: mayaAlertId,
        circleId: familyCircleId,
      ),
      AppNotification(
        id: 'notif-maya-david',
        type: NotificationType.response,
        title: 'David Okafor is on the way',
        body: 'ETA ${etaMinutes(davidToMaya)} min · Family Circle',
        at: mayaStarted.add(const Duration(seconds: 130)),
        read: true,
        severity: AlertSeverity.info,
        alertId: mayaAlertId,
        circleId: familyCircleId,
      ),
      AppNotification(
        id: 'notif-maya-tunde',
        type: NotificationType.response,
        title: 'Tunde Bello can\'t respond',
        body: 'Stuck at work for another 20 minutes.',
        at: mayaStarted.add(const Duration(seconds: 136)),
        read: true,
        severity: AlertSeverity.warning,
        alertId: mayaAlertId,
        circleId: familyCircleId,
      ),
      AppNotification(
        id: 'notif-zara-journey',
        type: NotificationType.journey,
        title: 'Zara started a journey',
        body: 'Sunset run · Friends Circle is watching.',
        at: zaraStarted,
        read: true,
        severity: AlertSeverity.info,
        journeyId: zaraJourneyId,
        circleId: friendsCircleId,
      ),
      AppNotification(
        id: 'notif-walk-journey',
        type: NotificationType.journey,
        title: 'Journey started',
        body: 'Friends Circle is watching your evening walk home.',
        at: walkStarted,
        read: true,
        severity: AlertSeverity.info,
        journeyId: walkJourneyId,
        circleId: friendsCircleId,
      ),
      AppNotification(
        id: 'notif-elena-request',
        type: NotificationType.circle,
        title: 'Elena Rossi asked to join Friends Circle',
        body: 'Open the Circle to review the request.',
        at: now.subtract(const Duration(hours: 2, minutes: 12)),
        read: true,
        severity: AlertSeverity.info,
        circleId: friendsCircleId,
      ),
      AppNotification(
        id: 'notif-ada-request',
        type: NotificationType.circle,
        title: 'Ada Okafor asked to join Family Circle',
        body: 'Ngozi vouched for her. Review the request.',
        at: now.subtract(const Duration(hours: 5, minutes: 4)),
        read: true,
        severity: AlertSeverity.info,
        circleId: familyCircleId,
      ),
      AppNotification(
        id: 'notif-zara-safe',
        type: NotificationType.sos,
        title: 'Zara marked herself safe',
        body: 'The Friends Circle SOS has ended. Chat archived.',
        at: prevEnd,
        read: true,
        severity: AlertSeverity.info,
        alertId: 'sos-zara-prev',
        circleId: friendsCircleId,
      ),
    ];

    return AppSnapshot(
      profile: profile,
      circles: [family, friends],
      alerts: [mayaAlert, prevAlert],
      journeys: [walk, zaraJourney, pastJourney],
      notifications: notifications,
      joinRequests: joinRequests,
      settings: const PrivacySettings(),
    );
  }
}
