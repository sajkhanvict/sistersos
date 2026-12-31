import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/models.dart';

/// A real position fix from the phone's GPS or network location.
class DeviceLocation {
  final GeoPoint point;
  final double accuracyM;

  const DeviceLocation(this.point, this.accuracyM);
}

class LocationException implements Exception {
  final String message;
  final bool permissionDenied;

  const LocationException(this.message, {this.permissionDenied = false});

  @override
  String toString() => message;
}

/// Reads the phone's real location through the native Android channel.
class LocationService {
  static const MethodChannel _channel = MethodChannel('sistersos/location');

  /// Returns one location fix. Set [requestPermission] only for a user-facing
  /// action, so background sync never opens a surprise permission prompt.
  Future<DeviceLocation> currentLocation({bool requestPermission = false}) async {
    if (!requestPermission) {
      final status = await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        throw const LocationException(
          'Location is off. Allow location access so your Circle can see where you are.',
          permissionDenied: true,
        );
      }
    } else {
      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        if (status.isPermanentlyDenied || status.isRestricted) {
          throw const LocationException(
            'Location permission is blocked. Open Settings > Apps > SisterSOS > Permissions to allow it.',
            permissionDenied: true,
          );
        }
        status = await Permission.locationWhenInUse.request();
        if (!status.isGranted) {
          throw LocationException(
            status.isPermanentlyDenied || status.isRestricted
                ? 'Location permission is blocked. Open Settings > Apps > SisterSOS > Permissions to allow it.'
                : 'Location is off. Allow location access so your Circle can see where you are.',
            permissionDenied: true,
          );
        }
      }
    }
    Map<String, dynamic>? raw;
    try {
      raw = await _channel.invokeMapMethod<String, dynamic>('getLocation');
    } on MissingPluginException {
      throw const LocationException('Live location is available in the Android app.');
    } on PlatformException catch (error) {
      throw LocationException(
        error.message ?? 'Could not get your phone location. Try again.',
        permissionDenied: error.code == 'permission_denied',
      );
    }
    final lat = (raw?['lat'] as num?)?.toDouble();
    final lng = (raw?['lng'] as num?)?.toDouble();
    final accuracy = (raw?['accuracy'] as num?)?.toDouble() ?? 20;
    if (lat == null || lng == null || lat.isNaN || lng.isNaN) {
      throw const LocationException('Could not get your phone location. Try again.');
    }
    return DeviceLocation(GeoPoint(lat, lng), accuracy <= 0 ? 20 : accuracy);
  }
}
