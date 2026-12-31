import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/models.dart';

const double earthRadiusKm = 6371.0;
const GeoPoint kSohoPoint = GeoPoint(51.5136, -0.1365);

double distanceKm(GeoPoint a, GeoPoint b) {
  final dLat = _radians(b.lat - a.lat);
  final dLng = _radians(b.lng - a.lng);
  final lat1 = _radians(a.lat);
  final lat2 = _radians(b.lat);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * earthRadiusKm * math.asin(math.min(1.0, math.sqrt(h)));
}

double _radians(double degrees) => degrees * math.pi / 180.0;

int etaMinutes(double km, {double speedKmh = 20}) {
  if (km <= 0.02) return 0;
  return math.max(1, (km / speedKmh * 60).ceil());
}

int walkingMinutes(double km) => math.max(5, (km / 4.8 * 60).round());

String formatDistanceKm(double km) {
  if (km < 0.1) {
    final meters = math.max(10, (km * 1000).round());
    return '$meters m';
  }
  if (km < 10) return '${km.toStringAsFixed(1)} km';
  return '${km.round()} km';
}

String formatClock(DateTime date) => DateFormat('h:mm a').format(date);

String formatShortDate(DateTime date, DateTime now) {
  final that = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(that).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat('EEE d MMM').format(date);
}

String timeAgo(DateTime at, DateTime now) {
  final diff = now.difference(at);
  if (diff.isNegative || diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 1) return '${diff.inSeconds}s ago';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return DateFormat('d MMM').format(at);
}

/// Formats a duration as m:ss or mm:ss. Negative durations keep a leading "-".
String formatTimer(Duration duration) {
  final negative = duration.isNegative;
  final totalSeconds = duration.inSeconds.abs();
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final minuteText = minutes < 10 ? '$minutes' : '$minutes';
  return '${negative ? '-' : ''}$minuteText:${seconds.toString().padLeft(2, '0')}';
}

String formatElapsed(DateTime startedAt, DateTime now) {
  final diff = now.difference(startedAt);
  if (diff.isNegative) return '0:00';
  final minutes = diff.inMinutes;
  final seconds = diff.inSeconds % 60;
  if (minutes >= 60) {
    final hours = minutes ~/ 60;
    return '${hours}h ${(minutes % 60).toString().padLeft(2, '0')}m';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

String greetingFor(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}

String initialsOf(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final word = parts.first;
    return word.substring(0, math.min(2, word.length)).toUpperCase();
  }
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

String firstNameOf(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'there';
  return trimmed.split(RegExp(r'\s+')).first;
}

String? parseInviteCode(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri != null && uri.queryParameters.containsKey('code')) {
    value = uri.queryParameters['code'] ?? '';
  } else {
    final match = RegExp(r'code=([A-Za-z0-9\-]+)', caseSensitive: false).firstMatch(value);
    if (match != null) value = match.group(1) ?? value;
  }
  value = value.trim().toUpperCase();
  if (value.isEmpty || value.contains(' ')) return null;
  return value;
}

String inviteCodeFromName(String name) {
  final letters = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (letters.isEmpty) return 'CIRCLE';
  return letters.length <= 5 ? letters : letters.substring(0, 5);
}

/// Position of [point] projected onto [route], as a 0..1 fraction of its length.
/// Used to place a traveler's real GPS fix on the planned journey route.
double progressAlongRoute(GeoPoint point, List<GeoPoint> route) {
  if (route.length < 2) return 0;
  var bestDist = double.infinity;
  var bestT = 0.0;
  final segments = route.length - 1;
  for (var i = 0; i < segments; i++) {
    final a = route[i];
    final b = route[i + 1];
    final dLat = b.lat - a.lat;
    final dLng = b.lng - a.lng;
    final len2 = dLat * dLat + dLng * dLng;
    var s = 0.0;
    if (len2 > 1e-18) {
      s = ((point.lat - a.lat) * dLat + (point.lng - a.lng) * dLng) / len2;
      s = s.clamp(0.0, 1.0);
    }
    final projection = GeoPoint(a.lat + dLat * s, a.lng + dLng * s);
    final d = distanceKm(point, projection);
    if (d < bestDist) {
      bestDist = d;
      bestT = (i + s) / segments;
    }
  }
  return bestT.clamp(0.0, 1.0);
}

/// Curved, deterministic route between two points.
List<GeoPoint> buildCurvedRoute(GeoPoint start, GeoPoint end, {int seed = 1, int segments = 9}) {
  final dLat = end.lat - start.lat;
  final dLng = end.lng - start.lng;
  final points = <GeoPoint>[start];
  for (var i = 1; i < segments; i++) {
    final t = i / segments;
    final bend = math.sin(math.pi * t);
    final wave = bend * 0.13 * math.sin(math.pi * t * 2.4 + (seed % 7) * 0.45);
    points.add(
      GeoPoint(
        start.lat + dLat * t - dLat * wave,
        start.lng + dLng * t + dLng * wave,
      ),
    );
  }
  points.add(end);
  return points;
}

/// Route through explicit waypoints with a slight organic bend between each leg.
List<GeoPoint> buildRouteThrough(List<GeoPoint> waypoints, {int seed = 1}) {
  final cleaned = <GeoPoint>[];
  for (final point in waypoints) {
    if (cleaned.isEmpty || distanceKm(cleaned.last, point) > 0.01) cleaned.add(point);
  }
  if (cleaned.length <= 1) return cleaned;
  final result = <GeoPoint>[];
  for (var i = 0; i < cleaned.length - 1; i++) {
    final a = cleaned[i];
    final b = cleaned[i + 1];
    final bend = buildCurvedRoute(a, b, seed: seed + i * 3, segments: 4);
    for (var j = 0; j < bend.length - 1; j++) {
      result.add(bend[j]);
    }
  }
  result.add(cleaned.last);
  return result;
}

class DestinationPreset {
  final String id;
  final String name;
  final String subtitle;
  final String iconKey;
  final GeoPoint point;
  final List<GeoPoint>? viaFromSoho;

  const DestinationPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.iconKey,
    required this.point,
    this.viaFromSoho,
  });
}

const List<DestinationPreset> kDestinations = [
  DestinationPreset(
    id: 'home',
    name: 'Home',
    subtitle: 'London Bridge',
    iconKey: 'home',
    point: GeoPoint(51.5045, -0.0865),
    viaFromSoho: [
      GeoPoint(51.5126, -0.1266),
      GeoPoint(51.5130, -0.1175),
      GeoPoint(51.5137, -0.1080),
      GeoPoint(51.5134, -0.0985),
      GeoPoint(51.5108, -0.0905),
      GeoPoint(51.5074, -0.0885),
    ],
  ),
  DestinationPreset(
    id: 'work',
    name: 'Work',
    subtitle: 'Soho',
    iconKey: 'work',
    point: GeoPoint(51.5136, -0.1365),
  ),
  DestinationPreset(
    id: 'kings_cross',
    name: 'King\'s Cross',
    subtitle: 'Station',
    iconKey: 'train',
    point: GeoPoint(51.5308, -0.1238),
    viaFromSoho: [
      GeoPoint(51.5160, -0.1315),
      GeoPoint(51.5218, -0.1296),
      GeoPoint(51.5260, -0.1260),
    ],
  ),
  DestinationPreset(
    id: 'covent_garden',
    name: 'Covent Garden',
    subtitle: 'Market & piazza',
    iconKey: 'sparkle',
    point: GeoPoint(51.5117, -0.1240),
    viaFromSoho: [
      GeoPoint(51.5132, -0.1312),
      GeoPoint(51.5124, -0.1272),
    ],
  ),
  DestinationPreset(
    id: 'hyde_park',
    name: 'Hyde Park',
    subtitle: 'Hyde Park Corner',
    iconKey: 'park',
    point: GeoPoint(51.5027, -0.1527),
    viaFromSoho: [
      GeoPoint(51.5100, -0.1418),
      GeoPoint(51.5068, -0.1472),
      GeoPoint(51.5042, -0.1505),
    ],
  ),
  DestinationPreset(
    id: 'tower_bridge',
    name: 'Tower Bridge',
    subtitle: 'Riverside walk',
    iconKey: 'bridge',
    point: GeoPoint(51.5055, -0.0754),
    viaFromSoho: [
      GeoPoint(51.5126, -0.1266),
      GeoPoint(51.5130, -0.1175),
      GeoPoint(51.5137, -0.1080),
      GeoPoint(51.5133, -0.0980),
      GeoPoint(51.5104, -0.0882),
      GeoPoint(51.5068, -0.0815),
      GeoPoint(51.5048, -0.0780),
    ],
  ),
  DestinationPreset(
    id: 'south_bank',
    name: 'South Bank',
    subtitle: 'Riverside',
    iconKey: 'waves',
    point: GeoPoint(51.5055, -0.1160),
    viaFromSoho: [
      GeoPoint(51.5108, -0.1272),
      GeoPoint(51.5084, -0.1210),
      GeoPoint(51.5064, -0.1180),
    ],
  ),
  DestinationPreset(
    id: 'granary',
    name: 'Granary Square',
    subtitle: 'King\'s Cross',
    iconKey: 'coffee',
    point: GeoPoint(51.5355, -0.1255),
    viaFromSoho: [
      GeoPoint(51.5195, -0.1338),
      GeoPoint(51.5265, -0.1300),
      GeoPoint(51.5312, -0.1272),
    ],
  ),
];

DestinationPreset? destinationPresetById(String id) {
  for (final preset in kDestinations) {
    if (preset.id == id) return preset;
  }
  return null;
}

List<GeoPoint> buildRouteForDestination(DestinationPreset preset, GeoPoint start) {
  if (distanceKm(start, kSohoPoint) < 0.35 && preset.viaFromSoho != null) {
    return buildRouteThrough([start, ...preset.viaFromSoho!, preset.point], seed: preset.id.hashCode);
  }
  return buildCurvedRoute(start, preset.point, seed: preset.id.hashCode);
}

const List<int> kAvatarPalette = [
  0xFFFF6B7D,
  0xFFB79CFF,
  0xFF6DB9FF,
  0xFF4FD1A5,
  0xFFFFB454,
  0xFFFF8FB1,
  0xFF7BD8E8,
  0xFFF59E6C,
];
