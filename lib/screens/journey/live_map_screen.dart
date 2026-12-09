import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_theme.dart';
import '../../core/mock_data.dart';
import '../../core/widgets/app_controls.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../../services/routing_service.dart';

class LiveMapScreen extends StatefulWidget {
  /// Passed in from the plan screen once a route is chosen.
  final TripRoute? route;
  final String? destinationName;

  const LiveMapScreen({super.key, this.route, this.destinationName});

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final MapController _map = MapController();
  StreamSubscription<Position>? _sub;

  LatLng? _current;
  double _speed = 0;
  double _topSpeed = 0;
  double _distanceLeftKm = 0;
  bool _following = true;
  String? _error;

  // Journey recording
  int? _journeyId;
  int _overspeedEvents = 0;
  bool _wasOverspeed = false;

  List<LatLng> get _polyline => widget.route?.polyline ?? const [];
  LatLng? get _destination => _polyline.isEmpty ? null : _polyline.last;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Opens a journey record so the trip shows up in history and profile stats.
  Future<void> _openJourney(LatLng origin) async {
    if (_journeyId != null || widget.route == null) return;
    try {
      _journeyId = await ApiService.startJourney(
        originLat: origin.latitude,
        originLng: origin.longitude,
        destLat: widget.route!.polyline.last.latitude,
        destLng: widget.route!.polyline.last.longitude,
        destinationName: widget.destinationName,
        distanceKm: widget.route!.distanceKm,
        durationMin: widget.route!.durationMin,
      );
    } catch (_) {
      // A failed journey record shouldn't stop navigation.
    }
  }

  Future<void> _closeJourney() async {
    final id = _journeyId;
    if (id == null) return;
    _journeyId = null;
    try {
      await ApiService.endJourney(
        id,
        topSpeedKph: _topSpeed,
        overspeedEvents: _overspeedEvents,
        distanceKm: widget.route?.distanceKm,
      );
    } catch (_) {}
  }

  Future<void> _start() async {
    final status = await LocationService.ensurePermission();
    if (status != LocationStatus.granted) {
      if (mounted) setState(() => _error = status.message);
      return;
    }

    // Snap to the first fix immediately so the map isn't stuck at 0,0.
    try {
      final first = await LocationService.current();
      _onPosition(first, recentre: true);
      await _openJourney(LatLng(first.latitude, first.longitude));
    } catch (_) {/* the stream will catch up */}

    _sub = LocationService.stream().listen(
      _onPosition,
      onError: (_) {
        if (mounted) setState(() => _error = 'Lost the GPS signal.');
      },
    );
  }

  void _onPosition(Position p, {bool recentre = false}) {
    if (!mounted) return;

    final here = LatLng(p.latitude, p.longitude);
    final kmh = LocationService.kmh(p);

    // Count each crossing into overspeed as one event, not one per GPS tick.
    final overNow = kmh > SpeedState.limit + 5;
    if (overNow && !_wasOverspeed) _overspeedEvents++;
    _wasOverspeed = overNow;

    setState(() {
      _current = here;
      _speed = kmh;
      if (kmh > _topSpeed) _topSpeed = kmh;
      _error = null;
      if (_destination != null) {
        _distanceLeftKm = LocationService.distanceKm(here, _destination!);
      }
    });

    if (_following || recentre) {
      _map.move(here, _map.camera.zoom < 5 ? 15 : _map.camera.zoom);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    // Only fires if the screen was torn down without going through
    // _confirmExit — a safety net, not the normal path.
    _closeJourney();
    super.dispose();
  }

  /// Asks before leaving an active journey. Backing out by accident used to
  /// silently end the trip, which is bad on a screen you glance at while
  /// driving.
  Future<void> _confirmExit() async {
    if (_journeyId == null) {
      if (mounted) Navigator.pop(context);
      return;
    }

    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.asphalt800,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.navigation, size: 20, color: AppColors.safe),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Journey in progress',
                  style: AppTheme.display(18, weight: FontWeight.w700)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are still being tracked. What would you like to do?',
              style: AppTheme.body(13.5, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: AppTheme.panel(radius: 12),
              child: Row(
                children: [
                  _DialogStat(
                      value: _distanceLeftKm.toStringAsFixed(1),
                      label: 'km left'),
                  _DialogStat(
                      value: _topSpeed.round().toString(), label: 'top km/h'),
                  _DialogStat(
                      value: '$_overspeedEvents', label: 'overspeeds'),
                ],
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'stay'),
            child: Text('Keep driving',
                style: AppTheme.body(14,
                    color: AppColors.safe, weight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'end'),
            child: Text('End journey',
                style: AppTheme.body(14,
                    color: AppColors.danger, weight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (choice != 'end') return;

    // Save the trip before leaving, so distance and overspeed counts make it
    // into the history rather than being lost on teardown.
    _sub?.cancel();
    await _closeJourney();
    if (mounted) Navigator.pop(context);
  }

  /// Straight-line distance divided by current speed. Rough, but honest —
  /// a proper remaining-time figure needs re-routing from your position.
  int get _minutesLeft {
    if (_speed < 5 || _distanceLeftKm <= 0) {
      return widget.route?.durationMin ?? 0;
    }
    return (_distanceLeftKm / _speed * 60).round();
  }

  @override
  Widget build(BuildContext context) {
    final speedColor = SpeedState.color(_speed);
    final speedLabel = SpeedState.label(_speed);
    final centre = _current ?? const LatLng(13.0827, 80.2707);

    return PopScope(
      // Never pop automatically — _confirmExit decides.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        body: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: centre,
                initialZoom: 15,
                onPointerDown: (_, __) {
                  // Any manual pan releases auto-follow.
                  if (_following) setState(() => _following = false);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.marg.app',
                ),
                if (_polyline.isNotEmpty)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _polyline,
                        color: AppColors.safe,
                        strokeWidth: 5.5,
                        borderColor: AppColors.asphalt900,
                        borderStrokeWidth: 1.5,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_current != null)
                      Marker(
                        point: _current!,
                        width: 44,
                        height: 44,
                        child: Container(
                          decoration: BoxDecoration(
                            color: speedColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.chalk, width: 3),
                            boxShadow: [
                              BoxShadow(
                                  color: speedColor.withValues(alpha: 0.5),
                                  blurRadius: 14),
                            ],
                          ),
                          child: const Icon(Icons.navigation,
                              color: AppColors.asphalt900, size: 20),
                        ),
                      ),
                    if (_destination != null)
                      Marker(
                        point: _destination!,
                        width: 36,
                        height: 36,
                        child: const Icon(Icons.location_on,
                            color: AppColors.danger, size: 34),
                      ),
                  ],
                ),
              ],
            ),

            // ---------------------------------------------------- top bar
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _CircleBtn(
                      icon: Icons.arrow_back,
                      onTap: _confirmExit,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: AppTheme.panel(radius: 12),
                        child: Row(
                          children: [
                            Icon(
                              _destination == null
                                  ? Icons.my_location
                                  : Icons.location_on,
                              size: 16,
                              color: _destination == null
                                  ? AppColors.safe
                                  : AppColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.destinationName ?? 'Tracking your position',
                                style:
                                AppTheme.body(13.5, weight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _CircleBtn(
                      icon: _following ? Icons.gps_fixed : Icons.gps_not_fixed,
                      color: _following ? AppColors.safe : AppColors.muted,
                      onTap: () {
                        setState(() => _following = true);
                        if (_current != null) _map.move(_current!, 16);
                      },
                    ),
                  ],
                ),
              ),
            ),

            if (_error != null)
              Positioned(
                top: 92,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: AppTheme.panel(
                      border: AppColors.caution.withValues(alpha: 0.5)),
                  child: Row(
                    children: [
                      const Icon(Icons.gps_off,
                          size: 18, color: AppColors.caution),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(_error!,
                            style: AppTheme.body(13, color: AppColors.chalk)),
                      ),
                      TextButton(
                        onPressed: _start,
                        child: Text('Retry',
                            style: AppTheme.body(13,
                                color: AppColors.safe, weight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ),

            // ------------------------------------------- speed + telemetry
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                decoration: BoxDecoration(
                  color: AppColors.asphalt900,
                  borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
                  border: Border(top: BorderSide(color: speedColor, width: 3)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(_speed.round().toString(),
                                    style: AppTheme.data(46,
                                        weight: FontWeight.w700,
                                        color: speedColor)),
                                const SizedBox(width: 6),
                                Text('km/h',
                                    style:
                                    AppTheme.body(14, color: AppColors.muted)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            StatusPill(
                              label: speedLabel,
                              color: speedColor,
                              icon: _speed > SpeedState.limit + 5
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline,
                            ),
                          ],
                        ),
                        const Spacer(),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('SPEED LIMIT', style: AppTheme.eyebrow()),
                            const SizedBox(height: 6),
                            Container(
                              width: 56,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.chalk,
                                shape: BoxShape.circle,
                                border:
                                Border.all(color: AppColors.danger, width: 4),
                              ),
                              child: Text('${SpeedState.limit}',
                                  style: AppTheme.data(19,
                                      weight: FontWeight.w800,
                                      color: AppColors.asphalt900)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (_speed / 100).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: AppColors.asphalt700,
                        valueColor: AlwaysStoppedAnimation(speedColor),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        _Tele(
                          label: 'Remaining',
                          value: _destination == null
                              ? '—'
                              : _distanceLeftKm.toStringAsFixed(1),
                          unit: _destination == null ? '' : 'km',
                        ),
                        _Tele(
                          label: 'ETA',
                          value: _destination == null ? '—' : '$_minutesLeft',
                          unit: _destination == null ? '' : 'min',
                        ),
                        _Tele(
                          label: 'Top speed',
                          value: _topSpeed.round().toString(),
                          unit: 'km/h',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'Report hazard',
                            icon: Icons.report_gmailerrorred_outlined,
                            color: AppColors.caution,
                            outlined: true,
                            onPressed: () =>
                                Navigator.pushNamed(context, '/report'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppButton(
                            label: 'SOS',
                            icon: Icons.shield_outlined,
                            color: AppColors.danger,
                            onPressed: () => Navigator.pushNamed(context, '/sos'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small stat shown inside the "end journey?" dialog.
class _DialogStat extends StatelessWidget {
  final String value, label;
  const _DialogStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: AppTheme.data(17)),
          ),
          const SizedBox(height: 3),
          Text(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.eyebrow()),
        ],
      ),
    );
  }
}

class _Tele extends StatelessWidget {
  final String label, value, unit;
  const _Tele({required this.label, required this.value, required this.unit});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppTheme.eyebrow()),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: AppTheme.data(19)),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(unit, style: AppTheme.body(11.5, color: AppColors.muted)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  const _CircleBtn({
    required this.icon,
    required this.onTap,
    this.color = AppColors.chalk,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.asphalt800,
      shape: const CircleBorder(side: BorderSide(color: AppColors.asphalt600)),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: color),
        ),
      ),
    );
  }
}