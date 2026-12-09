import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Static reference data — not mocks. Everything dynamic now comes from
/// the Flask backend or a live API.

// ---------------------------------------------------------------- HAZARDS

class HazardType {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const HazardType(this.id, this.label, this.icon, this.color);
}

/// Must stay in sync with the `valid` list in the backend's /api/hazards.
const hazardTypes = [
  HazardType('pothole', 'Pothole', Icons.dangerous_outlined, AppColors.caution),
  HazardType('construction', 'Construction', Icons.construction, AppColors.caution),
  HazardType('traffic', 'Heavy traffic', Icons.traffic_outlined, AppColors.caution),
  HazardType('accident', 'Accident', Icons.car_crash_outlined, AppColors.danger),
  HazardType('fallen_tree', 'Fallen tree', Icons.park_outlined, AppColors.danger),
  HazardType('breakdown', 'Vehicle breakdown', Icons.car_repair_outlined, AppColors.muted),
];

// ------------------------------------------------------ EMERGENCY NUMBERS

/// Indian national emergency numbers. These are fixed, not user data.
const emergencyServices = [
  {'name': 'Police', 'number': '100', 'icon': Icons.local_police_outlined},
  {'name': 'Ambulance', 'number': '108', 'icon': Icons.emergency_outlined},
  {'name': 'Fire & Rescue', 'number': '101', 'icon': Icons.local_fire_department_outlined},
  {'name': 'Highway Patrol', 'number': '1033', 'icon': Icons.traffic_outlined},
];

// -------------------------------------------------------- SPEED THRESHOLDS

/// Drives the three-state signal system on the live map.
///
/// The limit is fixed for now. Real per-road limits would need OSM `maxspeed`
/// tags, which are patchily filled in for Indian roads, so a single default
/// is more honest than a number that's wrong half the time.
class SpeedState {
  static const int limit = 60;

  static String label(double kmh) {
    if (kmh > limit + 5) return 'Overspeed';
    if (kmh < limit * 0.5) return 'Reduced speed';
    return 'Safe speed';
  }

  static Color color(double kmh) {
    if (kmh > limit + 5) return AppColors.danger;
    if (kmh < limit * 0.5) return AppColors.caution;
    return AppColors.safe;
  }
}