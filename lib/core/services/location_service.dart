import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../models/app_models.dart';

class PanditMatchResult {
  final PanditModel pandit;
  final double distanceKm;
  final int estimatedMinutes;
  final double aStarScore;
  final bool isNearest;

  PanditMatchResult({
    required this.pandit,
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.aStarScore,
    required this.isNearest,
  });
}

class LocationService {
  static Future<Position> getCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) return last;
        throw StateError('Turn on device location services and try again.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) return last;
        throw StateError('Location permission was denied.');
      }
      if (permission == LocationPermission.deniedForever) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) return last;
        throw StateError(
          'Location permission is disabled. Enable it in the app settings.',
        );
      }

      LocationSettings locationSettings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
          forceLocationManager: true,
        );
      } else if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        locationSettings = AppleSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        );
      } else {
        locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        );
      }

      return await Geolocator.getCurrentPosition(
          locationSettings: locationSettings);
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      rethrow;
    }
  }

  static double haversineKm(
      double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(lat1)) *
            cos(_degToRad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * pi / 180.0;

  /// A* Cost f(n) = g(n) [road distance factor] + h(n) [Haversine km heuristic]
  static List<PanditMatchResult> rankNearestPandits({
    required double userLat,
    required double userLng,
    required List<PanditModel> pandits,
  }) {
    final results = pandits.map((p) {
      final straightKm = haversineKm(userLat, userLng, p.latitude, p.longitude);
      final roadKm = double.parse((straightKm * 1.18).toStringAsFixed(1));
      final mins = max(10, (roadKm * 2.1).round());
      final hCost = max(0.0, straightKm - (p.ratings - 4.5) * 0.6);
      return PanditMatchResult(
        pandit: p,
        distanceKm: roadKm,
        estimatedMinutes: mins,
        aStarScore: roadKm + hCost,
        isNearest: false,
      );
    }).toList();

    results.sort((a, b) => a.aStarScore.compareTo(b.aStarScore));
    if (results.isEmpty) return results;

    return results.asMap().entries.map((entry) {
      final r = entry.value;
      return PanditMatchResult(
        pandit: r.pandit,
        distanceKm: r.distanceKm,
        estimatedMinutes: r.estimatedMinutes,
        aStarScore: r.aStarScore,
        isNearest: entry.key == 0,
      );
    }).toList();
  }
}
