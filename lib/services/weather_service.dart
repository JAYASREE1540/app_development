import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Live weather from Open-Meteo. No API key, no signup.
/// Docs: https://open-meteo.com/en/docs
class WeatherService {
  static const _base = 'https://api.open-meteo.com/v1/forecast';
  static const _geo = 'https://geocoding-api.open-meteo.com/v1/search';

  static Future<WeatherReading> fetch(double lat, double lon) async {
    final uri = Uri.parse(
      '$_base?latitude=$lat&longitude=$lon'
      '&current=temperature_2m,apparent_temperature,relative_humidity_2m,'
      'weather_code,wind_speed_10m,visibility,precipitation'
      '&hourly=temperature_2m,weather_code,precipitation_probability'
      '&forecast_days=1&timezone=auto',
    );

    final res = await http.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('Weather service returned ${res.statusCode}');
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final current = json['current'] as Map<String, dynamic>;
    final hourly = json['hourly'] as Map<String, dynamic>;

    // Build the next five hours starting from the current hour.
    final times = (hourly['time'] as List).cast<String>();
    final temps = (hourly['temperature_2m'] as List);
    final codes = (hourly['weather_code'] as List);
    final now = DateTime.now();

    var startIdx = times.indexWhere((t) => DateTime.parse(t).isAfter(now));
    if (startIdx < 0) startIdx = 0;

    final forecast = <HourlyReading>[];
    for (var i = startIdx; i < startIdx + 5 && i < times.length; i++) {
      final t = DateTime.parse(times[i]);
      final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
      forecast.add(HourlyReading(
        label: '$hour12 ${t.hour >= 12 ? 'PM' : 'AM'}',
        temp: (temps[i] as num).round(),
        code: (codes[i] as num).toInt(),
      ));
    }

    // Rain probability for the current hour, if present.
    final probs = hourly['precipitation_probability'] as List?;
    final rainChance = (probs != null && startIdx < probs.length)
        ? (probs[startIdx] as num?)?.round() ?? 0
        : 0;

    final code = (current['weather_code'] as num).toInt();
    final visibilityM = (current['visibility'] as num?)?.toDouble() ?? 10000;
    final windKph = (current['wind_speed_10m'] as num).toDouble();

    return WeatherReading(
      tempC: (current['temperature_2m'] as num).round(),
      feelsLikeC: (current['apparent_temperature'] as num).round(),
      humidity: (current['relative_humidity_2m'] as num).round(),
      windKph: windKph.round(),
      visibilityKm: (visibilityM / 1000),
      rainChance: rainChance,
      code: code,
      hourly: forecast,
    );
  }

  /// Turns coordinates into a place name for the screen header.
  static Future<String> placeName(double lat, double lon) async {
    try {
      // Open-Meteo's geocoder is forward-only, so use Nominatim for reverse.
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?lat=$lat&lon=$lon&format=json&zoom=10',
      );
      final res = await http.get(uri, headers: {
        'User-Agent': 'MARG-RoadSafety/1.0',
      }).timeout(const Duration(seconds: 8));

      if (res.statusCode != 200) return 'Your location';
      final a = (jsonDecode(res.body)['address'] as Map<String, dynamic>?) ?? {};
      final city = a['city'] ?? a['town'] ?? a['village'] ?? a['county'];
      final state = a['state'];
      if (city != null && state != null) return '$city, $state';
      return city ?? state ?? 'Your location';
    } catch (_) {
      return 'Your location';
    }
  }

  /// Unused for now, but handy when you add a city search box.
  static Future<List<Map<String, dynamic>>> searchCity(String q) async {
    final uri = Uri.parse('$_geo?name=${Uri.encodeComponent(q)}&count=5');
    final res = await http.get(uri);
    if (res.statusCode != 200) return [];
    return ((jsonDecode(res.body)['results'] as List?) ?? [])
        .cast<Map<String, dynamic>>();
  }
}

class HourlyReading {
  final String label;
  final int temp;
  final int code;
  const HourlyReading(
      {required this.label, required this.temp, required this.code});

  IconData get icon => WmoCode.icon(code);
}

class WeatherReading {
  final int tempC, feelsLikeC, humidity, windKph, rainChance, code;
  final double visibilityKm;
  final List<HourlyReading> hourly;

  const WeatherReading({
    required this.tempC,
    required this.feelsLikeC,
    required this.humidity,
    required this.windKph,
    required this.visibilityKm,
    required this.rainChance,
    required this.code,
    required this.hourly,
  });

  String get condition => WmoCode.label(code);
  IconData get icon => WmoCode.icon(code);

  /// Road-safety risk, not general weather severity. This is the part of the
  /// screen that belongs to MARG rather than to a weather app.
  String get riskLevel {
    if (visibilityKm < 1 || code >= 95 || (code >= 82 && code <= 86)) {
      return 'danger';
    }
    if (visibilityKm < 4 || windKph > 40 || code >= 51 || rainChance > 55) {
      return 'caution';
    }
    return 'safe';
  }

  String get drivingAdvice {
    if (code >= 95) {
      return 'Thunderstorms in the area. Pull over somewhere safe if visibility drops or lightning is close.';
    }
    if (code >= 71 && code <= 86) {
      return 'Snow or hail on the surface. Brake early, avoid sudden steering, and double your following distance.';
    }
    if (visibilityKm < 1) {
      return 'Visibility under 1 km. Use low beams, not high — high beams reflect back off fog and make it worse.';
    }
    if (visibilityKm < 4) {
      return 'Reduced visibility. Switch on headlights and cut speed so you can stop inside the distance you can see.';
    }
    if (code >= 61) {
      return 'Wet surface reduces grip. Increase following distance and cut speed by 10–15 km/h.';
    }
    if (code >= 51) {
      return 'Light drizzle makes the first minutes slippery as oil lifts off the road. Ease into corners.';
    }
    if (windKph > 40) {
      return 'Strong crosswinds. Grip the wheel firmly on open stretches and give two-wheelers extra room.';
    }
    if (tempC >= 38) {
      return 'High heat raises tyre pressure and blowout risk. Check pressures before a long run.';
    }
    return 'Conditions are clear. Normal speed limits apply.';
  }
}

/// WMO weather interpretation codes used by Open-Meteo.
class WmoCode {
  static String label(int c) {
    if (c == 0) return 'Clear sky';
    if (c <= 2) return 'Partly cloudy';
    if (c == 3) return 'Overcast';
    if (c <= 48) return 'Fog';
    if (c <= 55) return 'Drizzle';
    if (c <= 57) return 'Freezing drizzle';
    if (c <= 65) return 'Rain';
    if (c <= 67) return 'Freezing rain';
    if (c <= 75) return 'Snow';
    if (c == 77) return 'Snow grains';
    if (c <= 82) return 'Rain showers';
    if (c <= 86) return 'Snow showers';
    return 'Thunderstorm';
  }

  static IconData icon(int c) {
    if (c == 0) return Icons.wb_sunny_outlined;
    if (c <= 2) return Icons.wb_cloudy_outlined;
    if (c == 3) return Icons.cloud_outlined;
    if (c <= 48) return Icons.foggy;
    if (c <= 57) return Icons.grain;
    if (c <= 67) return Icons.water_drop_outlined;
    if (c <= 77) return Icons.ac_unit;
    if (c <= 86) return Icons.grain;
    return Icons.thunderstorm_outlined;
  }
}
