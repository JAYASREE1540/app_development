import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Real routing from OSRM and place search from Nominatim.
/// Both are free OpenStreetMap services with no API key.
///
/// Note: these are demo servers with fair-use limits — fine for a project,
/// not for production traffic. Nominatim requires a User-Agent header.
class RoutingService {
  static const _osrm = 'https://router.project-osrm.org/route/v1/driving';
  static const _nominatim = 'https://nominatim.openstreetmap.org';
  static const _ua = 'MARG-RoadSafety/1.0';

  /// Search for a destination by name. Biased toward the user's position.
  static Future<List<PlaceResult>> search(String query, {LatLng? near}) async {
    if (query.trim().length < 3) return [];

    final params = {
      'q': query,
      'format': 'json',
      'limit': '6',
      'addressdetails': '1',
    };
    if (near != null) {
      // Roughly a 1-degree box around the user, to favour nearby matches.
      params['viewbox'] =
      '${near.longitude - 1},${near.latitude + 1},${near.longitude + 1},${near.latitude - 1}';
    }

    final uri = Uri.parse('$_nominatim/search').replace(queryParameters: params);
    final res = await http
        .get(uri, headers: {'User-Agent': _ua})
        .timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) return [];

    return (jsonDecode(res.body) as List).map((r) {
      final name = (r['display_name'] as String).split(',');
      return PlaceResult(
        name: name.first.trim(),
        detail: name.skip(1).take(2).join(',').trim(),
        point: LatLng(
          double.parse(r['lat'] as String),
          double.parse(r['lon'] as String),
        ),
      );
    }).toList();
  }

  /// Fetches real routes between two points, including alternatives so the
  /// comparison screen has something genuine to compare.
  static Future<List<TripRoute>> routes(LatLng from, LatLng to) async {
    final uri = Uri.parse(
      '$_osrm/${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
          '?overview=full&geometries=geojson&alternatives=true&steps=false',
    );

    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('Routing service returned ${res.statusCode}');
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['code'] != 'Ok') {
      throw Exception('No route found between those points.');
    }

    final list = (json['routes'] as List);
    final result = <TripRoute>[];

    for (var i = 0; i < list.length; i++) {
      final r = list[i] as Map<String, dynamic>;
      final coords = (r['geometry']['coordinates'] as List)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();

      result.add(TripRoute(
        id: 'route_$i',
        // OSRM doesn't name routes, so describe it by its midpoint bearing.
        name: i == 0 ? 'Recommended route' : 'Alternative $i',
        distanceKm: (r['distance'] as num) / 1000,
        durationMin: ((r['duration'] as num) / 60).round(),
        polyline: coords,
        isFastest: i == 0,
      ));
    }

    // OSRM returns fastest first; sort so that stays true if that changes.
    result.sort((a, b) => a.durationMin.compareTo(b.durationMin));
    return result;
  }
}

class PlaceResult {
  final String name, detail;
  final LatLng point;
  const PlaceResult(
      {required this.name, required this.detail, required this.point});
}

class TripRoute {
  final String id, name;
  final double distanceKm;
  final int durationMin;
  final List<LatLng> polyline;
  final bool isFastest;

  /// Hazard and construction counts still come from your own database —
  /// OSRM has no idea where the potholes are. These stay 0 until Flask
  /// can answer "which reported hazards fall near this polyline?"
  final int hazardCount;
  final int constructionZones;

  const TripRoute({
    required this.id,
    required this.name,
    required this.distanceKm,
    required this.durationMin,
    required this.polyline,
    required this.isFastest,
    this.hazardCount = 0,
    this.constructionZones = 0,
  });

  /// Average speed is a real signal OSRM does give us — a route averaging
  /// under 25 km/h is congested or full of junctions.
  double get avgSpeedKph =>
      durationMin == 0 ? 0 : distanceKm / (durationMin / 60);

  String get trafficLevel {
    if (avgSpeedKph >= 45) return 'light';
    if (avgSpeedKph >= 25) return 'moderate';
    return 'heavy';
  }

  DateTime get arrivalTime => DateTime.now().add(Duration(minutes: durationMin));
}