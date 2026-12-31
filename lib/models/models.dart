import 'dart:math' as math;

class GeoPoint {
  final double lat;
  final double lng;

  const GeoPoint(this.lat, this.lng);

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};

  factory GeoPoint.fromJson(Map<String, dynamic> json) => GeoPoint(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      );

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);

  @override
  String toString() => '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
}

GeoPoint lerpGeo(GeoPoint a, GeoPoint b, double t) {
  final clamped = t.clamp(0.0, 1.0);
  return GeoPoint(
    a.lat + (b.lat - a.lat) * clamped,
    a.lng + (b.lng - a.lng) * clamped,
  );
}

/// Returns [point] at [t] (0..1) through the polyline [points].
GeoPoint pointAlong(List<GeoPoint> points, double t) {
  if (points.isEmpty) return const GeoPoint(51.5136, -0.1365);
  if (points.length == 1) return points.first;
  final clamped = t.clamp(0.0, 1.0);
  final scaled = clamped * (points.length - 1);
  final index = scaled.floor().clamp(0, points.length - 2);
  final local = scaled - index;
  return lerpGeo(points[index], points[index + 1], local);
}

enum UserRole { sister, guardian, both }

extension UserRoleX on UserRole {
  String get label {
    switch (this) {
      case UserRole.sister:
        return 'Sister';
      case UserRole.guardian:
        return 'Guardian';
      case UserRole.both:
        return 'Both';
    }
  }

  String get description {
    switch (this) {
      case UserRole.sister:
        return 'I want trusted people watching over me.';
      case UserRole.guardian:
        return 'I want to respond when someone needs help.';
      case UserRole.both:
        return 'I protect and respond. Switch modes anytime.';
    }
  }

  bool get canProtect => this == UserRole.sister || this == UserRole.both;
  bool get canRespond => this == UserRole.guardian || this == UserRole.both;
}

enum AppMode { protect, respond }

extension AppModeX on AppMode {
  String get label => this == AppMode.protect ? 'Protect' : 'Respond';
}

enum PlanTier { free, premium }

extension PlanTierX on PlanTier {
  String get label => this == PlanTier.premium ? 'Premium' : 'Free';
  bool get isPremium => this == PlanTier.premium;
}

enum ResponderStatus { onMyWay, arrived, checkingIn, unable }

extension ResponderStatusX on ResponderStatus {
  String get label {
    switch (this) {
      case ResponderStatus.onMyWay:
        return 'On my way';
      case ResponderStatus.arrived:
        return 'Arrived';
      case ResponderStatus.checkingIn:
        return 'Checking in';
      case ResponderStatus.unable:
        return 'Unable to respond';
    }
  }

  String get shortLabel {
    switch (this) {
      case ResponderStatus.onMyWay:
        return 'On my way';
      case ResponderStatus.arrived:
        return 'Arrived';
      case ResponderStatus.checkingIn:
        return 'Checking in';
      case ResponderStatus.unable:
        return 'Unavailable';
    }
  }
}

enum SosStatus { active, resolved }

enum SosKind { manual, journey, drill }

enum JourneyStatus { active, overdue, arrived, cancelled }

enum EmergencyRouting { allGuardians, adminsFirst }

extension EmergencyRoutingX on EmergencyRouting {
  String get label => this == EmergencyRouting.allGuardians
      ? 'Alert all guardians'
      : 'Admins first, then guardians';
  String get description => this == EmergencyRouting.allGuardians
      ? 'Every online Guardian in this Circle gets the alert at once.'
      : 'Admins are alerted first. Other Guardians follow 30 seconds later.';
}

enum NotificationType { sos, response, journey, checkin, circle, system }

enum AlertSeverity { critical, warning, info }

enum JourneyEventKind { started, checkIn, missed, sosTriggered, arrived, cancelled }

T _enumFrom<T>(List<T> values, String? name, T fallback) {
  if (name == null) return fallback;
  for (final value in values) {
    if (value.toString().split('.').last == name) return value;
  }
  return fallback;
}

DateTime _dateFrom(dynamic value, DateTime fallback) {
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) return DateTime.tryParse(value) ?? fallback;
  return fallback;
}

int _intFrom(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.round();
  return fallback;
}

double _doubleFrom(dynamic value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return fallback;
}

bool _boolFrom(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  return fallback;
}

class CircleMember {
  final String id;
  final String name;
  final String phone;
  final String relationship;
  final UserRole role;
  final bool isAdmin;
  final int colorValue;
  final GeoPoint point;
  final String locationLabel;
  final double accuracyM;
  final int battery;
  final bool isOnline;
  final bool isSharingLocation;
  final bool isSample;
  final DateTime lastSeenAt;

  const CircleMember({
    required this.id,
    required this.name,
    required this.phone,
    required this.relationship,
    required this.role,
    required this.isAdmin,
    required this.colorValue,
    required this.point,
    required this.locationLabel,
    required this.accuracyM,
    required this.battery,
    required this.isOnline,
    required this.isSharingLocation,
    required this.isSample,
    required this.lastSeenAt,
  });

  CircleMember copyWith({
    String? name,
    String? phone,
    String? relationship,
    UserRole? role,
    bool? isAdmin,
    int? colorValue,
    GeoPoint? point,
    String? locationLabel,
    double? accuracyM,
    int? battery,
    bool? isOnline,
    bool? isSharingLocation,
    bool? isSample,
    DateTime? lastSeenAt,
  }) {
    return CircleMember(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      relationship: relationship ?? this.relationship,
      role: role ?? this.role,
      isAdmin: isAdmin ?? this.isAdmin,
      colorValue: colorValue ?? this.colorValue,
      point: point ?? this.point,
      locationLabel: locationLabel ?? this.locationLabel,
      accuracyM: accuracyM ?? this.accuracyM,
      battery: battery ?? this.battery,
      isOnline: isOnline ?? this.isOnline,
      isSharingLocation: isSharingLocation ?? this.isSharingLocation,
      isSample: isSample ?? this.isSample,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'relationship': relationship,
        'role': role.toString().split('.').last,
        'isAdmin': isAdmin,
        'colorValue': colorValue,
        'point': point.toJson(),
        'locationLabel': locationLabel,
        'accuracyM': accuracyM,
        'battery': battery,
        'isOnline': isOnline,
        'isSharingLocation': isSharingLocation,
        'isSample': isSample,
        'lastSeenAt': lastSeenAt.millisecondsSinceEpoch,
      };

  factory CircleMember.fromJson(Map<String, dynamic> json) => CircleMember(
        id: (json['id'] ?? '') as String,
        name: (json['name'] ?? 'Member') as String,
        phone: (json['phone'] ?? '') as String,
        relationship: (json['relationship'] ?? '') as String,
        role: _enumFrom(UserRole.values, json['role'] as String?, UserRole.sister),
        isAdmin: _boolFrom(json['isAdmin']),
        colorValue: _intFrom(json['colorValue'], 0xFFFF6B7D),
        point: GeoPoint.fromJson(
          Map<String, dynamic>.from(json['point'] as Map? ?? const {}),
        ),
        locationLabel: (json['locationLabel'] ?? 'Location unavailable') as String,
        accuracyM: _doubleFrom(json['accuracyM'], 20),
        battery: _intFrom(json['battery'], 80),
        isOnline: _boolFrom(json['isOnline'], true),
        isSharingLocation: _boolFrom(json['isSharingLocation'], true),
        isSample: _boolFrom(json['isSample']),
        lastSeenAt: _dateFrom(json['lastSeenAt'], DateTime.now()),
      );
}

class Circle {
  final String id;
  final String name;
  final String description;
  final String iconKey;
  final int colorValue;
  final String inviteCode;
  final EmergencyRouting routing;
  final DateTime createdAt;
  final List<CircleMember> members;

  const Circle({
    required this.id,
    required this.name,
    required this.description,
    required this.iconKey,
    required this.colorValue,
    required this.inviteCode,
    required this.routing,
    required this.createdAt,
    required this.members,
  });

  bool isAdmin(String userId) {
    for (final member in members) {
      if (member.id == userId) return member.isAdmin;
    }
    return false;
  }

  bool hasMember(String userId) => members.any((m) => m.id == userId);

  CircleMember? memberById(String id) {
    for (final member in members) {
      if (member.id == id) return member;
    }
    return null;
  }

  List<CircleMember> get responders => members
      .where((m) => m.isOnline && m.isSharingLocation && m.role.canRespond)
      .toList();

  Circle copyWith({
    String? name,
    String? description,
    String? iconKey,
    int? colorValue,
    String? inviteCode,
    EmergencyRouting? routing,
    List<CircleMember>? members,
  }) {
    return Circle(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      inviteCode: inviteCode ?? this.inviteCode,
      routing: routing ?? this.routing,
      createdAt: createdAt,
      members: members ?? this.members,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'inviteCode': inviteCode,
        'routing': routing.toString().split('.').last,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'members': members.map((m) => m.toJson()).toList(),
      };

  factory Circle.fromJson(Map<String, dynamic> json) => Circle(
        id: (json['id'] ?? '') as String,
        name: (json['name'] ?? 'Circle') as String,
        description: (json['description'] ?? '') as String,
        iconKey: (json['iconKey'] ?? 'shield') as String,
        colorValue: _intFrom(json['colorValue'], 0xFFFF6B7D),
        inviteCode: (json['inviteCode'] ?? '') as String,
        routing: _enumFrom(
          EmergencyRouting.values,
          json['routing'] as String?,
          EmergencyRouting.allGuardians,
        ),
        createdAt: _dateFrom(json['createdAt'], DateTime.now()),
        members: (json['members'] as List? ?? const [])
            .map((e) => CircleMember.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class JoinRequest {
  final String id;
  final String circleId;
  final String name;
  final String phone;
  final UserRole role;
  final String note;
  final String relationship;
  final int colorValue;
  final DateTime requestedAt;

  const JoinRequest({
    required this.id,
    required this.circleId,
    required this.name,
    required this.phone,
    required this.role,
    required this.note,
    required this.relationship,
    required this.colorValue,
    required this.requestedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'circleId': circleId,
        'name': name,
        'phone': phone,
        'role': role.toString().split('.').last,
        'note': note,
        'relationship': relationship,
        'colorValue': colorValue,
        'requestedAt': requestedAt.millisecondsSinceEpoch,
      };

  factory JoinRequest.fromJson(Map<String, dynamic> json) => JoinRequest(
        id: (json['id'] ?? '') as String,
        circleId: (json['circleId'] ?? '') as String,
        name: (json['name'] ?? 'Someone') as String,
        phone: (json['phone'] ?? '') as String,
        role: _enumFrom(UserRole.values, json['role'] as String?, UserRole.sister),
        note: (json['note'] ?? '') as String,
        relationship: (json['relationship'] ?? 'Friend') as String,
        colorValue: _intFrom(json['colorValue'], 0xFFB79CFF),
        requestedAt: _dateFrom(json['requestedAt'], DateTime.now()),
      );
}

class Responder {
  final String memberId;
  final String name;
  final ResponderStatus status;
  final int etaMinutes;
  final double distanceKm;
  final DateTime updatedAt;
  final String? note;

  const Responder({
    required this.memberId,
    required this.name,
    required this.status,
    required this.etaMinutes,
    required this.distanceKm,
    required this.updatedAt,
    this.note,
  });

  Responder copyWith({
    ResponderStatus? status,
    int? etaMinutes,
    double? distanceKm,
    DateTime? updatedAt,
    String? note,
  }) {
    return Responder(
      memberId: memberId,
      name: name,
      status: status ?? this.status,
      etaMinutes: etaMinutes ?? this.etaMinutes,
      distanceKm: distanceKm ?? this.distanceKm,
      updatedAt: updatedAt ?? this.updatedAt,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'memberId': memberId,
        'name': name,
        'status': status.toString().split('.').last,
        'etaMinutes': etaMinutes,
        'distanceKm': distanceKm,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'note': note,
      };

  factory Responder.fromJson(Map<String, dynamic> json) => Responder(
        memberId: (json['memberId'] ?? '') as String,
        name: (json['name'] ?? 'Guardian') as String,
        status: _enumFrom(
          ResponderStatus.values,
          json['status'] as String?,
          ResponderStatus.onMyWay,
        ),
        etaMinutes: _intFrom(json['etaMinutes']),
        distanceKm: _doubleFrom(json['distanceKm']),
        updatedAt: _dateFrom(json['updatedAt'], DateTime.now()),
        note: json['note'] as String?,
      );
}

class SosMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime sentAt;
  final bool isSystem;
  final bool isQuickReply;
  final bool isLocation;
  final GeoPoint? point;
  final String? locationLabel;

  const SosMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.sentAt,
    this.isSystem = false,
    this.isQuickReply = false,
    this.isLocation = false,
    this.point,
    this.locationLabel,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'text': text,
        'sentAt': sentAt.millisecondsSinceEpoch,
        'isSystem': isSystem,
        'isQuickReply': isQuickReply,
        'isLocation': isLocation,
        'point': point?.toJson(),
        'locationLabel': locationLabel,
      };

  factory SosMessage.fromJson(Map<String, dynamic> json) => SosMessage(
        id: (json['id'] ?? '') as String,
        senderId: (json['senderId'] ?? '') as String,
        senderName: (json['senderName'] ?? '') as String,
        text: (json['text'] ?? '') as String,
        sentAt: _dateFrom(json['sentAt'], DateTime.now()),
        isSystem: _boolFrom(json['isSystem']),
        isQuickReply: _boolFrom(json['isQuickReply']),
        isLocation: _boolFrom(json['isLocation']),
        point: json['point'] == null
            ? null
            : GeoPoint.fromJson(Map<String, dynamic>.from(json['point'] as Map)),
        locationLabel: json['locationLabel'] as String?,
      );
}

class SosAlert {
  final String id;
  final String circleId;
  final String triggeredById;
  final String triggeredByName;
  final DateTime startedAt;
  final DateTime? endedAt;
  final SosStatus status;
  final bool silent;
  final SosKind kind;
  final String message;
  final GeoPoint point;
  final String label;
  final double accuracyM;
  final List<Responder> responders;
  final List<SosMessage> messages;
  final String? journeyId;
  final GeoPoint? livePoint;
  final String? liveLabel;
  final int simStep;
  final int nextSimAtMs;

  const SosAlert({
    required this.id,
    required this.circleId,
    required this.triggeredById,
    required this.triggeredByName,
    required this.startedAt,
    this.endedAt,
    required this.status,
    required this.silent,
    required this.kind,
    required this.message,
    required this.point,
    required this.label,
    required this.accuracyM,
    required this.responders,
    required this.messages,
    this.journeyId,
    this.livePoint,
    this.liveLabel,
    this.simStep = 0,
    this.nextSimAtMs = 0,
  });

  bool get isActive => status == SosStatus.active;
  bool isOwn(String? userId) => userId != null && triggeredById == userId;

  DateTime get lastActivityAt {
    var latest = startedAt;
    for (final message in messages) {
      if (message.sentAt.isAfter(latest)) latest = message.sentAt;
    }
    return latest;
  }

  Responder? responderFor(String memberId) {
    for (final responder in responders) {
      if (responder.memberId == memberId) return responder;
    }
    return null;
  }

  SosAlert copyWith({
    DateTime? endedAt,
    SosStatus? status,
    bool? silent,
    List<Responder>? responders,
    List<SosMessage>? messages,
    int? simStep,
    int? nextSimAtMs,
  }) {
    return SosAlert(
      id: id,
      circleId: circleId,
      triggeredById: triggeredById,
      triggeredByName: triggeredByName,
      startedAt: startedAt,
      endedAt: endedAt ?? this.endedAt,
      status: status ?? this.status,
      silent: silent ?? this.silent,
      kind: kind,
      message: message,
      point: point,
      label: label,
      accuracyM: accuracyM,
      responders: responders ?? this.responders,
      messages: messages ?? this.messages,
      journeyId: journeyId,
      livePoint: livePoint,
      liveLabel: liveLabel,
      simStep: simStep ?? this.simStep,
      nextSimAtMs: nextSimAtMs ?? this.nextSimAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'circleId': circleId,
        'triggeredById': triggeredById,
        'triggeredByName': triggeredByName,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'endedAt': endedAt?.millisecondsSinceEpoch,
        'status': status.toString().split('.').last,
        'silent': silent,
        'kind': kind.toString().split('.').last,
        'message': message,
        'point': point.toJson(),
        'label': label,
        'accuracyM': accuracyM,
        'responders': responders.map((r) => r.toJson()).toList(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'journeyId': journeyId,
        'livePoint': livePoint?.toJson(),
        'liveLabel': liveLabel,
        'simStep': simStep,
        'nextSimAtMs': nextSimAtMs,
      };

  factory SosAlert.fromJson(Map<String, dynamic> json) => SosAlert(
        id: (json['id'] ?? '') as String,
        circleId: (json['circleId'] ?? '') as String,
        triggeredById: (json['triggeredById'] ?? '') as String,
        triggeredByName: (json['triggeredByName'] ?? 'Sister') as String,
        startedAt: _dateFrom(json['startedAt'], DateTime.now()),
        endedAt: json['endedAt'] == null ? null : _dateFrom(json['endedAt'], DateTime.now()),
        status: _enumFrom(SosStatus.values, json['status'] as String?, SosStatus.resolved),
        silent: _boolFrom(json['silent']),
        kind: _enumFrom(SosKind.values, json['kind'] as String?, SosKind.manual),
        message: (json['message'] ?? '') as String,
        point: GeoPoint.fromJson(
          Map<String, dynamic>.from(json['point'] as Map? ?? const {}),
        ),
        label: (json['label'] ?? 'Location shared') as String,
        accuracyM: _doubleFrom(json['accuracyM'], 15),
        responders: (json['responders'] as List? ?? const [])
            .map((e) => Responder.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        messages: (json['messages'] as List? ?? const [])
            .map((e) => SosMessage.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        journeyId: json['journeyId'] as String?,
        livePoint: json['livePoint'] is Map
            ? GeoPoint.fromJson(Map<String, dynamic>.from(json['livePoint'] as Map))
            : null,
        liveLabel: json['liveLabel'] as String?,
        simStep: _intFrom(json['simStep']),
        nextSimAtMs: _intFrom(json['nextSimAtMs']),
      );
}

class JourneyEvent {
  final String id;
  final JourneyEventKind kind;
  final DateTime at;
  final String label;
  final String note;
  final GeoPoint? point;

  const JourneyEvent({
    required this.id,
    required this.kind,
    required this.at,
    required this.label,
    required this.note,
    this.point,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.toString().split('.').last,
        'at': at.millisecondsSinceEpoch,
        'label': label,
        'note': note,
        'point': point?.toJson(),
      };

  factory JourneyEvent.fromJson(Map<String, dynamic> json) => JourneyEvent(
        id: (json['id'] ?? '') as String,
        kind: _enumFrom(
          JourneyEventKind.values,
          json['kind'] as String?,
          JourneyEventKind.started,
        ),
        at: _dateFrom(json['at'], DateTime.now()),
        label: (json['label'] ?? '') as String,
        note: (json['note'] ?? '') as String,
        point: json['point'] == null
            ? null
            : GeoPoint.fromJson(Map<String, dynamic>.from(json['point'] as Map)),
      );
}

class Journey {
  final String id;
  final String travelerId;
  final String travelerName;
  final String title;
  final String destinationName;
  final String destinationPresetId;
  final GeoPoint destination;
  final String circleId;
  final DateTime startedAt;
  final DateTime expectedArrivalAt;
  final int checkInIntervalMinutes;
  final DateTime nextCheckInAt;
  final DateTime lastCheckInAt;
  final JourneyStatus status;
  final bool autoSosOnMiss;
  final bool shareRoute;
  final List<GeoPoint> route;
  final List<JourneyEvent> events;
  final int missedCount;
  final String? sosAlertId;
  final DateTime? endedAt;
  final GeoPoint? livePoint;
  final String? liveLabel;

  const Journey({
    required this.id,
    required this.travelerId,
    required this.travelerName,
    required this.title,
    required this.destinationName,
    required this.destinationPresetId,
    required this.destination,
    required this.circleId,
    required this.startedAt,
    required this.expectedArrivalAt,
    required this.checkInIntervalMinutes,
    required this.nextCheckInAt,
    required this.lastCheckInAt,
    required this.status,
    required this.autoSosOnMiss,
    required this.shareRoute,
    required this.route,
    required this.events,
    this.missedCount = 0,
    this.sosAlertId,
    this.endedAt,
    this.livePoint,
    this.liveLabel,
  });

  bool isOwn(String? userId) => userId != null && travelerId == userId;
  bool get isActive => status == JourneyStatus.active || status == JourneyStatus.overdue;
  bool get isOverdue => status == JourneyStatus.overdue;

  double progressAt(DateTime now) {
    if (status == JourneyStatus.arrived) return 1.0;
    final total = expectedArrivalAt.millisecondsSinceEpoch - startedAt.millisecondsSinceEpoch;
    if (total <= 0) return 0.05;
    final end = endedAt ?? now;
    final elapsed = end.millisecondsSinceEpoch - startedAt.millisecondsSinceEpoch;
    final fraction = elapsed / total;
    final limit = status == JourneyStatus.overdue ? 0.92 : 0.96;
    return fraction.clamp(0.0, limit);
  }

  GeoPoint pointAt(DateTime now) {
    if (status == JourneyStatus.arrived) {
      return destination;
    }
    return pointAlong(route, progressAt(now));
  }

  List<GeoPoint> traveledPathAt(double progress) {
    final t = progress.clamp(0.0, 1.0);
    if (route.isEmpty) return const [];
    if (t >= 0.999) return List<GeoPoint>.from(route);
    final result = <GeoPoint>[route.first];
    final scaled = t * (route.length - 1);
    for (var i = 1; i < route.length - 1; i++) {
      if (i <= scaled) result.add(route[i]);
    }
    result.add(pointAlong(route, t));
    return result;
  }

  List<GeoPoint> remainingPathFrom(double progress) {
    final t = progress.clamp(0.0, 1.0);
    if (route.isEmpty) return const [];
    if (t >= 0.999) return <GeoPoint>[destination];
    final result = <GeoPoint>[pointAlong(route, t)];
    final scaled = t * (route.length - 1);
    for (var i = 1; i < route.length; i++) {
      if (i >= scaled) result.add(route[i]);
    }
    return result;
  }

  List<GeoPoint> traveledPath(DateTime now) => traveledPathAt(progressAt(now));

  List<GeoPoint> remainingPath(DateTime now) => remainingPathFrom(progressAt(now));

  int minutesRemaining(DateTime now) {
    final remaining = expectedArrivalAt.difference(now).inMinutes;
    return remaining < 1 ? 0 : remaining;
  }

  Journey copyWith({
    DateTime? nextCheckInAt,
    DateTime? lastCheckInAt,
    JourneyStatus? status,
    String? destinationName,
    GeoPoint? destination,
    List<GeoPoint>? route,
    List<JourneyEvent>? events,
    int? missedCount,
    String? sosAlertId,
    DateTime? endedAt,
  }) {
    return Journey(
      id: id,
      travelerId: travelerId,
      travelerName: travelerName,
      title: title,
      destinationName: destinationName ?? this.destinationName,
      destinationPresetId: destinationPresetId,
      destination: destination ?? this.destination,
      circleId: circleId,
      startedAt: startedAt,
      expectedArrivalAt: expectedArrivalAt,
      checkInIntervalMinutes: checkInIntervalMinutes,
      nextCheckInAt: nextCheckInAt ?? this.nextCheckInAt,
      lastCheckInAt: lastCheckInAt ?? this.lastCheckInAt,
      status: status ?? this.status,
      autoSosOnMiss: autoSosOnMiss,
      shareRoute: shareRoute,
      route: route ?? this.route,
      events: events ?? this.events,
      missedCount: missedCount ?? this.missedCount,
      sosAlertId: sosAlertId ?? this.sosAlertId,
      endedAt: endedAt ?? this.endedAt,
      livePoint: livePoint,
      liveLabel: liveLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'travelerId': travelerId,
        'travelerName': travelerName,
        'title': title,
        'destinationName': destinationName,
        'destinationPresetId': destinationPresetId,
        'destination': destination.toJson(),
        'circleId': circleId,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'expectedArrivalAt': expectedArrivalAt.millisecondsSinceEpoch,
        'checkInIntervalMinutes': checkInIntervalMinutes,
        'nextCheckInAt': nextCheckInAt.millisecondsSinceEpoch,
        'lastCheckInAt': lastCheckInAt.millisecondsSinceEpoch,
        'status': status.toString().split('.').last,
        'autoSosOnMiss': autoSosOnMiss,
        'shareRoute': shareRoute,
        'route': route.map((p) => p.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
        'missedCount': missedCount,
        'sosAlertId': sosAlertId,
        'endedAt': endedAt?.millisecondsSinceEpoch,
        'livePoint': livePoint?.toJson(),
        'liveLabel': liveLabel,
      };

  factory Journey.fromJson(Map<String, dynamic> json) => Journey(
        id: (json['id'] ?? '') as String,
        travelerId: (json['travelerId'] ?? '') as String,
        travelerName: (json['travelerName'] ?? 'Sister') as String,
        title: (json['title'] ?? 'Journey') as String,
        destinationName: (json['destinationName'] ?? 'Destination') as String,
        destinationPresetId: (json['destinationPresetId'] ?? '') as String,
        destination: GeoPoint.fromJson(
          Map<String, dynamic>.from(json['destination'] as Map? ?? const {}),
        ),
        circleId: (json['circleId'] ?? '') as String,
        startedAt: _dateFrom(json['startedAt'], DateTime.now()),
        expectedArrivalAt: _dateFrom(json['expectedArrivalAt'], DateTime.now()),
        checkInIntervalMinutes: _intFrom(json['checkInIntervalMinutes'], 10),
        nextCheckInAt: _dateFrom(json['nextCheckInAt'], DateTime.now()),
        lastCheckInAt: _dateFrom(json['lastCheckInAt'], DateTime.now()),
        status: _enumFrom(JourneyStatus.values, json['status'] as String?, JourneyStatus.cancelled),
        autoSosOnMiss: _boolFrom(json['autoSosOnMiss']),
        shareRoute: _boolFrom(json['shareRoute'], true),
        route: (json['route'] as List? ?? const [])
            .map((e) => GeoPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        events: (json['events'] as List? ?? const [])
            .map((e) => JourneyEvent.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        missedCount: _intFrom(json['missedCount']),
        sosAlertId: json['sosAlertId'] as String?,
        endedAt: json['endedAt'] == null ? null : _dateFrom(json['endedAt'], DateTime.now()),
        livePoint: json['livePoint'] is Map
            ? GeoPoint.fromJson(Map<String, dynamic>.from(json['livePoint'] as Map))
            : null,
        liveLabel: json['liveLabel'] as String?,
      );
}

class PrivacySettings {
  final bool shareLocationWithCircles;
  final bool shareCheckIns;
  final bool discoverableProfile;
  final bool silentSosByDefault;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool messagePreviews;
  final bool notifyGuardianResponses;
  final bool notifyJourneyReminders;
  final bool notifyMissedCheckIns;
  final bool notifyCircleUpdates;

  const PrivacySettings({
    this.shareLocationWithCircles = true,
    this.shareCheckIns = true,
    this.discoverableProfile = false,
    this.silentSosByDefault = false,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.messagePreviews = true,
    this.notifyGuardianResponses = true,
    this.notifyJourneyReminders = true,
    this.notifyMissedCheckIns = true,
    this.notifyCircleUpdates = true,
  });

  PrivacySettings copyWith({
    bool? shareLocationWithCircles,
    bool? shareCheckIns,
    bool? discoverableProfile,
    bool? silentSosByDefault,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? messagePreviews,
    bool? notifyGuardianResponses,
    bool? notifyJourneyReminders,
    bool? notifyMissedCheckIns,
    bool? notifyCircleUpdates,
  }) {
    return PrivacySettings(
      shareLocationWithCircles: shareLocationWithCircles ?? this.shareLocationWithCircles,
      shareCheckIns: shareCheckIns ?? this.shareCheckIns,
      discoverableProfile: discoverableProfile ?? this.discoverableProfile,
      silentSosByDefault: silentSosByDefault ?? this.silentSosByDefault,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      messagePreviews: messagePreviews ?? this.messagePreviews,
      notifyGuardianResponses: notifyGuardianResponses ?? this.notifyGuardianResponses,
      notifyJourneyReminders: notifyJourneyReminders ?? this.notifyJourneyReminders,
      notifyMissedCheckIns: notifyMissedCheckIns ?? this.notifyMissedCheckIns,
      notifyCircleUpdates: notifyCircleUpdates ?? this.notifyCircleUpdates,
    );
  }

  Map<String, dynamic> toJson() => {
        'shareLocationWithCircles': shareLocationWithCircles,
        'shareCheckIns': shareCheckIns,
        'discoverableProfile': discoverableProfile,
        'silentSosByDefault': silentSosByDefault,
        'soundEnabled': soundEnabled,
        'vibrationEnabled': vibrationEnabled,
        'messagePreviews': messagePreviews,
        'notifyGuardianResponses': notifyGuardianResponses,
        'notifyJourneyReminders': notifyJourneyReminders,
        'notifyMissedCheckIns': notifyMissedCheckIns,
        'notifyCircleUpdates': notifyCircleUpdates,
      };

  factory PrivacySettings.fromJson(Map<String, dynamic> json) => PrivacySettings(
        shareLocationWithCircles: _boolFrom(json['shareLocationWithCircles'], true),
        shareCheckIns: _boolFrom(json['shareCheckIns'], true),
        discoverableProfile: _boolFrom(json['discoverableProfile'], false),
        silentSosByDefault: _boolFrom(json['silentSosByDefault'], false),
        soundEnabled: _boolFrom(json['soundEnabled'], true),
        vibrationEnabled: _boolFrom(json['vibrationEnabled'], true),
        messagePreviews: _boolFrom(json['messagePreviews'], true),
        notifyGuardianResponses: _boolFrom(json['notifyGuardianResponses'], true),
        notifyJourneyReminders: _boolFrom(json['notifyJourneyReminders'], true),
        notifyMissedCheckIns: _boolFrom(json['notifyMissedCheckIns'], true),
        notifyCircleUpdates: _boolFrom(json['notifyCircleUpdates'], true),
      );
}

class UserProfile {
  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final AppMode mode;
  final PlanTier plan;
  final bool isDemo;
  final bool onWatch;
  final int colorValue;
  final DateTime joinedAt;
  final GeoPoint point;
  final String locationLabel;
  final double locationAccuracyM;
  final DateTime locationUpdatedAt;

  const UserProfile({
    required this.id,
    required this.name,
    this.email = '',
    required this.phone,
    required this.role,
    required this.mode,
    required this.plan,
    required this.isDemo,
    required this.onWatch,
    required this.colorValue,
    required this.joinedAt,
    required this.point,
    required this.locationLabel,
    required this.locationAccuracyM,
    required this.locationUpdatedAt,
  });

  UserProfile copyWith({
    String? name,
    String? email,
    String? phone,
    UserRole? role,
    AppMode? mode,
    PlanTier? plan,
    bool? isDemo,
    bool? onWatch,
    int? colorValue,
    GeoPoint? point,
    String? locationLabel,
    double? locationAccuracyM,
    DateTime? locationUpdatedAt,
  }) {
    return UserProfile(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      mode: mode ?? this.mode,
      plan: plan ?? this.plan,
      isDemo: isDemo ?? this.isDemo,
      onWatch: onWatch ?? this.onWatch,
      colorValue: colorValue ?? this.colorValue,
      joinedAt: joinedAt,
      point: point ?? this.point,
      locationLabel: locationLabel ?? this.locationLabel,
      locationAccuracyM: locationAccuracyM ?? this.locationAccuracyM,
      locationUpdatedAt: locationUpdatedAt ?? this.locationUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role.toString().split('.').last,
        'mode': mode.toString().split('.').last,
        'plan': plan.toString().split('.').last,
        'isDemo': isDemo,
        'onWatch': onWatch,
        'colorValue': colorValue,
        'joinedAt': joinedAt.millisecondsSinceEpoch,
        'point': point.toJson(),
        'locationLabel': locationLabel,
        'locationAccuracyM': locationAccuracyM,
        'locationUpdatedAt': locationUpdatedAt.millisecondsSinceEpoch,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: (json['id'] ?? 'me') as String,
        name: (json['name'] ?? 'Sister') as String,
        email: (json['email'] ?? '') as String,
        phone: (json['phone'] ?? '') as String,
        role: _enumFrom(UserRole.values, json['role'] as String?, UserRole.both),
        mode: _enumFrom(AppMode.values, json['mode'] as String?, AppMode.protect),
        plan: _enumFrom(PlanTier.values, json['plan'] as String?, PlanTier.free),
        isDemo: _boolFrom(json['isDemo']),
        onWatch: _boolFrom(json['onWatch'], true),
        colorValue: _intFrom(json['colorValue'], 0xFFFF6B7D),
        joinedAt: _dateFrom(json['joinedAt'], DateTime.now()),
        point: GeoPoint.fromJson(
          Map<String, dynamic>.from(json['point'] as Map? ?? const {}),
        ),
        locationLabel: (json['locationLabel'] ?? 'Soho, London') as String,
        locationAccuracyM: _doubleFrom(json['accuracyM'] ?? json['locationAccuracyM'], 18),
        locationUpdatedAt: _dateFrom(json['locationUpdatedAt'], DateTime.now()),
      );
}

class AppNotification {
  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final DateTime at;
  final bool read;
  final AlertSeverity severity;
  final String? alertId;
  final String? journeyId;
  final String? circleId;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.at,
    this.read = false,
    this.severity = AlertSeverity.info,
    this.alertId,
    this.journeyId,
    this.circleId,
  });

  AppNotification copyWith({bool? read}) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        at: at,
        read: read ?? this.read,
        severity: severity,
        alertId: alertId,
        journeyId: journeyId,
        circleId: circleId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.toString().split('.').last,
        'title': title,
        'body': body,
        'at': at.millisecondsSinceEpoch,
        'read': read,
        'severity': severity.toString().split('.').last,
        'alertId': alertId,
        'journeyId': journeyId,
        'circleId': circleId,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: (json['id'] ?? '') as String,
        type: _enumFrom(NotificationType.values, json['type'] as String?, NotificationType.system),
        title: (json['title'] ?? '') as String,
        body: (json['body'] ?? '') as String,
        at: _dateFrom(json['at'], DateTime.now()),
        read: _boolFrom(json['read']),
        severity: _enumFrom(AlertSeverity.values, json['severity'] as String?, AlertSeverity.info),
        alertId: json['alertId'] as String?,
        journeyId: json['journeyId'] as String?,
        circleId: json['circleId'] as String?,
      );
}

/// A request from another SisterSOS user to join a Circle (sent from contacts).
/// The recipient must accept or decline it before they become a member.
class CircleInvite {
  final String id;
  final String circleId;
  final String circleName;
  final String fromUserId;
  final String fromName;
  final String toUserId;
  final String toName;
  final String status;
  final DateTime createdAt;
  final bool incoming;

  const CircleInvite({
    required this.id,
    required this.circleId,
    required this.circleName,
    required this.fromUserId,
    required this.fromName,
    required this.toUserId,
    required this.toName,
    required this.status,
    required this.createdAt,
    required this.incoming,
  });

  bool get isPending => status == 'pending';

  Map<String, dynamic> toJson() => {
        'id': id,
        'circleId': circleId,
        'circleName': circleName,
        'fromUserId': fromUserId,
        'fromName': fromName,
        'toUserId': toUserId,
        'toName': toName,
        'status': status,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'incoming': incoming,
      };

  factory CircleInvite.fromJson(Map<String, dynamic> json) => CircleInvite(
        id: (json['id'] ?? '') as String,
        circleId: (json['circleId'] ?? '') as String,
        circleName: (json['circleName'] ?? 'Circle') as String,
        fromUserId: (json['fromUserId'] ?? '') as String,
        fromName: (json['fromName'] ?? 'Someone') as String,
        toUserId: (json['toUserId'] ?? '') as String,
        toName: (json['toName'] ?? '') as String,
        status: (json['status'] ?? 'pending') as String,
        createdAt: _dateFrom(json['createdAt'], DateTime.now()),
        incoming: _boolFrom(json['incoming']),
      );
}

/// A person on SisterSOS found through the phone's contact list.
class ContactMatch {
  final String id;
  final String name;
  final bool alreadyMember;
  final bool invited;
  final bool incomingInvite;
  final String displayName;

  const ContactMatch({
    required this.id,
    required this.name,
    this.alreadyMember = false,
    this.invited = false,
    this.incomingInvite = false,
    this.displayName = '',
  });

  String get label => displayName.trim().isNotEmpty ? displayName.trim() : name;

  factory ContactMatch.fromJson(Map<String, dynamic> json, {String displayName = ''}) => ContactMatch(
        id: (json['id'] ?? '') as String,
        name: (json['name'] ?? 'SisterSOS user') as String,
        alreadyMember: _boolFrom(json['alreadyMember']),
        invited: _boolFrom(json['invited']),
        incomingInvite: _boolFrom(json['incomingInvite']),
        displayName: displayName,
      );
}

/// A saved address the user can pick again when starting a journey.
class FavouritePlace {
  final String id;
  final String name;
  final String address;
  final GeoPoint point;
  final DateTime createdAt;

  const FavouritePlace({
    required this.id,
    required this.name,
    required this.address,
    required this.point,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'point': point.toJson(),
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory FavouritePlace.fromJson(Map<String, dynamic> json) => FavouritePlace(
        id: (json['id'] ?? '') as String,
        name: (json['name'] ?? 'Saved place') as String,
        address: (json['address'] ?? '') as String,
        point: GeoPoint.fromJson(
          Map<String, dynamic>.from(json['point'] as Map? ?? const {}),
        ),
        createdAt: _dateFrom(json['createdAt'], DateTime.now()),
      );
}

class AppSnapshot {
  final UserProfile profile;
  final List<Circle> circles;
  final List<SosAlert> alerts;
  final List<Journey> journeys;
  final List<FavouritePlace> favourites;
  final List<AppNotification> notifications;
  final List<JoinRequest> joinRequests;
  final List<CircleInvite> invites;
  final PrivacySettings settings;

  const AppSnapshot({
    required this.profile,
    required this.circles,
    required this.alerts,
    required this.journeys,
    this.favourites = const [],
    required this.notifications,
    required this.joinRequests,
    this.invites = const [],
    required this.settings,
  });

  Map<String, dynamic> toJson() => {
        'version': 1,
        'profile': profile.toJson(),
        'circles': circles.map((c) => c.toJson()).toList(),
        'alerts': alerts.map((a) => a.toJson()).toList(),
        'journeys': journeys.map((j) => j.toJson()).toList(),
        'favourites': favourites.map((f) => f.toJson()).toList(),
        'notifications': notifications.map((n) => n.toJson()).toList(),
        'joinRequests': joinRequests.map((r) => r.toJson()).toList(),
        'invites': invites.map((i) => i.toJson()).toList(),
        'settings': settings.toJson(),
      };

  factory AppSnapshot.fromJson(Map<String, dynamic> json) => AppSnapshot(
        profile: UserProfile.fromJson(
          Map<String, dynamic>.from(json['profile'] as Map? ?? const {}),
        ),
        circles: (json['circles'] as List? ?? const [])
            .map((e) => Circle.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        alerts: (json['alerts'] as List? ?? const [])
            .map((e) => SosAlert.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        journeys: (json['journeys'] as List? ?? const [])
            .map((e) => Journey.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        favourites: (json['favourites'] as List? ?? const [])
            .map((e) => FavouritePlace.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notifications: (json['notifications'] as List? ?? const [])
            .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        joinRequests: (json['joinRequests'] as List? ?? const [])
            .map((e) => JoinRequest.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        invites: (json['invites'] as List? ?? const [])
            .map((e) => CircleInvite.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        settings: PrivacySettings.fromJson(
          Map<String, dynamic>.from(json['settings'] as Map? ?? const {}),
        ),
      );
}

class ActionResult {
  final bool ok;
  final String message;
  final String? id;

  const ActionResult({required this.ok, required this.message, this.id});

  factory ActionResult.success(String message, {String? id}) =>
      ActionResult(ok: true, message: message, id: id);

  factory ActionResult.failure(String message) =>
      ActionResult(ok: false, message: message);
}

int clampInt(int value, int min, int max) => math.min(math.max(value, min), max);
