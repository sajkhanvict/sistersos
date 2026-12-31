import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// A real address result from OpenStreetMap.
class PlaceResult {
  final String name;
  final String address;
  final GeoPoint point;

  const PlaceResult({required this.name, required this.address, required this.point});
}

class PlacesException implements Exception {
  final String message;

  const PlacesException(this.message);

  @override
  String toString() => message;
}

/// Address search and reverse geocoding with OpenStreetMap Nominatim.
///
/// Nominatim's usage policy allows at most one request per second from an
/// app and asks for an identifying User-Agent, so both are enforced here.
class PlacesService {
  PlacesService({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;
  static const String _userAgent = 'SisterSOS/1.0 (Android personal safety app)';

  DateTime _lastRequestAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _queue = Future<void>.value();

  Future<T> _throttled<T>(Future<T> Function() action) async {
    final previous = _queue;
    final gate = Completer<void>();
    _queue = gate.future;
    await previous;
    try {
      final wait = const Duration(milliseconds: 1100) - DateTime.now().difference(_lastRequestAt);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      _lastRequestAt = DateTime.now();
      return await action();
    } finally {
      gate.complete();
    }
  }

  Future<Map<String, dynamic>> _requestJson(Uri uri) async {
    try {
      final response = await _throttled(
        () => _http
            .get(uri, headers: {'Accept': 'application/json', 'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 12)),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const PlacesException('Address search is not available right now. Try again.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      if (decoded is List) return <String, dynamic>{'list': decoded};
      return const <String, dynamic>{};
    } on PlacesException {
      rethrow;
    } on TimeoutException {
      throw const PlacesException('Address search took too long. Check your connection and try again.');
    } on SocketException {
      throw const PlacesException("Can't reach address search. Check your connection and try again.");
    } on http.ClientException {
      throw const PlacesException("Can't reach address search. Check your connection and try again.");
    } on FormatException {
      throw const PlacesException('Address search returned an unexpected answer. Try again.');
    } catch (_) {
      throw const PlacesException('Address search is not available right now. Try again.');
    }
  }

  /// Searches real addresses and landmarks. Returns an empty list for short queries.
  Future<List<PlaceResult>> search(String query) async {
    final q = query.trim();
    if (q.length < 3) return const [];
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
      'q': q,
      'format': 'jsonv2',
      'addressdetails': '1',
      'limit': '6',
      'accept-language': 'en',
    });
    final data = await _requestJson(uri);
    final list = data['list'];
    final results = <PlaceResult>[];
    if (list is! List) return results;
    for (final raw in list) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final lat = double.tryParse('${item['lat']}');
      final lng = double.tryParse('${item['lon']}');
      if (lat == null || lng == null || lat.isNaN || lng.isNaN) continue;
      final address = Map<String, dynamic>.from(item['address'] as Map? ?? const {});
      final display = (item['display_name'] ?? '').toString().trim();
      var name = (item['name'] ?? '').toString().trim();
      if (name.isEmpty) {
        for (final key in const ['amenity', 'building', 'shop', 'tourism', 'leisure', 'road', 'suburb', 'city', 'town', 'village']) {
          final value = (address[key] ?? '').toString().trim();
          if (value.isNotEmpty) {
            name = value;
            break;
          }
        }
      }
      if (name.isEmpty && display.isNotEmpty) name = display.split(',').first.trim();
      if (name.isEmpty) name = 'Saved place';
      if (name.length > 80) name = name.substring(0, 80).trim();
      var fullAddress = display.isEmpty ? name : display;
      if (fullAddress.length > 300) fullAddress = fullAddress.substring(0, 300).trim();
      results.add(PlaceResult(name: name, address: fullAddress, point: GeoPoint(lat, lng)));
    }
    return results;
  }

  /// Turns a GPS point into a short readable place label. Returns null when offline.
  Future<String?> reverseLabel(GeoPoint point) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
      'lat': point.lat.toStringAsFixed(6),
      'lon': point.lng.toStringAsFixed(6),
      'format': 'jsonv2',
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': 'en',
    });
    try {
      final data = await _requestJson(uri);
      final address = Map<String, dynamic>.from(data['address'] as Map? ?? const {});
      final parts = <String>[];
      void add(String key) {
        final value = (address[key] ?? '').toString().trim();
        if (value.isNotEmpty && !parts.contains(value)) parts.add(value);
      }

      final placeName = (data['name'] ?? '').toString().trim();
      if (placeName.isNotEmpty && !RegExp(r'^[0-9]+[A-Za-z]?$').hasMatch(placeName)) parts.add(placeName);
      add('amenity');
      add('building');
      add('road');
      add('pedestrian');
      add('footway');
      add('neighbourhood');
      add('suburb');
      add('village');
      add('town');
      add('city');
      add('county');
      String? label;
      if (parts.isNotEmpty) label = parts.take(3).join(', ');
      if (label == null || label.isEmpty) {
        final display = (data['display_name'] ?? '').toString().trim();
        if (display.isNotEmpty) label = display.split(',').take(3).join(',').trim();
      }
      if (label == null || label.isEmpty) return null;
      return label.length > 100 ? label.substring(0, 100).trim() : label;
    } on PlacesException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
