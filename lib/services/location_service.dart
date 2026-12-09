import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Real GPS. Wraps geolocator so the screens never touch it directly.
class LocationService {
  static StreamSubscription<Position>? _sub;

  /// Asks for permission and reports what happened. Call before anything else.
  static Future<LocationStatus> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationStatus.serviceOff;
    }

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }

    if (perm == LocationPermission.deniedForever) {
      return LocationStatus.deniedForever;
    }
    if (perm == LocationPermission.denied) {
      return LocationStatus.denied;
    }
    return LocationStatus.granted;
  }

  /// One-shot fix — used by the weather screen and hazard reporting.
  static Future<Position> current() {
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
      ),
    );
  }

  /// Continuous stream — used by the live map. Emits on every 5 m of movement.
  ///
  /// This replaces the Timer.periodic simulation. Position.speed is in
  /// metres/second, so multiply by 3.6 for km/h.
  static Stream<Position> stream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
      ),
    );
  }

  static void listen(void Function(Position) onUpdate) {
    _sub?.cancel();
    _sub = stream().listen(onUpdate);
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
  }

  static double kmh(Position p) {
    final v = p.speed; // m/s, negative if unavailable
    if (v.isNaN || v < 0) return 0;
    return v * 3.6;
  }

  static double distanceKm(LatLng a, LatLng b) {
    return Geolocator.distanceBetween(
          a.latitude,
          a.longitude,
          b.latitude,
          b.longitude,
        ) /
        1000;
  }
}

enum LocationStatus { granted, denied, deniedForever, serviceOff }

extension LocationStatusMessage on LocationStatus {
  String get message => switch (this) {
        LocationStatus.granted => '',
        LocationStatus.denied =>
          'MARG needs location access to track your journey.',
        LocationStatus.deniedForever =>
          'Location is blocked. Enable it for MARG in your phone settings.',
        LocationStatus.serviceOff =>
          'Turn on location services to start a journey.',
      };
}
