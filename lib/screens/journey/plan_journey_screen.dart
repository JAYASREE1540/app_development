import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/location_service.dart';
import '../../services/routing_service.dart';
import 'live_map_screen.dart';

class PlanJourneyScreen extends StatefulWidget {
  const PlanJourneyScreen({super.key});

  @override
  State<PlanJourneyScreen> createState() => _PlanJourneyScreenState();
}

class _PlanJourneyScreenState extends State<PlanJourneyScreen> {
  final _to = TextEditingController();
  Timer? _debounce;

  LatLng? _origin;
  String _originLabel = 'Finding your location…';

  List<PlaceResult> _suggestions = [];
  PlaceResult? _destination;

  List<TripRoute> _routes = [];
  String? _selectedId;

  bool _searching = false;
  bool _routing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolveOrigin();
    _to.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _to.dispose();
    super.dispose();
  }

  Future<void> _resolveOrigin() async {
    final status = await LocationService.ensurePermission();
    if (status != LocationStatus.granted) {
      if (mounted) setState(() => _originLabel = status.message);
      return;
    }
    try {
      final p = await LocationService.current();
      if (!mounted) return;
      setState(() {
        _origin = LatLng(p.latitude, p.longitude);
        _originLabel = 'Current location';
      });
    } catch (_) {
      if (mounted) setState(() => _originLabel = 'Could not get a GPS fix');
    }
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final q = _to.text.trim();

    if (q.length < 3) {
      setState(() => _suggestions = []);
      return;
    }

    // Nominatim asks for no more than one request per second.
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      setState(() => _searching = true);
      try {
        final results = await RoutingService.search(q, near: _origin);
        if (!mounted) return;
        setState(() {
          _suggestions = results;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _pickDestination(PlaceResult place) async {
    FocusScope.of(context).unfocus();

    if (_origin == null) {
      setState(() => _error = 'Waiting on your GPS fix. Try again in a moment.');
      return;
    }

    setState(() {
      _destination = place;
      _suggestions = [];
      _to.text = place.name;
      _routing = true;
      _error = null;
      _routes = [];
    });

    try {
      final routes = await RoutingService.routes(_origin!, place.point);
      if (!mounted) return;
      setState(() {
        _routes = routes;
        _selectedId = routes.isEmpty ? null : routes.first.id;
        _routing = false;
        if (routes.isEmpty) _error = 'No driving route to that destination.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _routing = false;
        _error = 'Could not reach the routing service. Check your connection.';
      });
    }
  }

  TripRoute? get _selected {
    for (final r in _routes) {
      if (r.id == _selectedId) return r;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plan journey')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // ------------------------------------------------- route inputs
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.panel(),
              child: Column(
                children: [
                  Row(
                    children: [
                      _dot(AppColors.safe),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _originLabel,
                          style: AppTheme.body(15,
                              weight: FontWeight.w500,
                              color: _origin == null
                                  ? AppColors.muted
                                  : AppColors.chalk),
                        ),
                      ),
                      if (_origin == null)
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.muted),
                        ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: LaneDivider(dashWidth: 8, gap: 6),
                  ),
                  Row(
                    children: [
                      _dot(AppColors.danger),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _to,
                          style: AppTheme.body(15, weight: FontWeight.w500),
                          cursorColor: AppColors.safe,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: 'Where are you going?',
                            hintStyle:
                            AppTheme.body(15, color: AppColors.faint),
                          ),
                        ),
                      ),
                      if (_searching)
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.muted),
                        ),
                      if (!_searching && _to.text.isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() {
                            _to.clear();
                            _destination = null;
                            _routes = [];
                          }),
                          child: const Icon(Icons.close,
                              size: 18, color: AppColors.muted),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // ---------------------------------------------- search results
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                decoration: AppTheme.panel(),
                child: Column(
                  children: _suggestions.map((p) {
                    return InkWell(
                      onTap: () => _pickDestination(p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            const Icon(Icons.place_outlined,
                                size: 18, color: AppColors.muted),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name,
                                      style: AppTheme.body(14.5,
                                          weight: FontWeight.w600)),
                                  if (p.detail.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(p.detail,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.body(12.5,
                                            color: AppColors.muted)),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: AppTheme.panel(
                    border: AppColors.caution.withValues(alpha: 0.5)),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        size: 18, color: AppColors.caution),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_error!, style: AppTheme.body(13)),
                    ),
                  ],
                ),
              ),
            ],

            if (_routing) ...[
              const SizedBox(height: 50),
              const Center(
                  child: CircularProgressIndicator(
                      color: AppColors.safe, strokeWidth: 2.5)),
              const SizedBox(height: 18),
              Center(
                child: Text('Comparing routes',
                    style: AppTheme.body(13.5, color: AppColors.muted)),
              ),
            ],

            // ------------------------------------------------- route cards
            if (_routes.isNotEmpty) ...[
              const SizedBox(height: 30),
              SectionHeader(
                  '${_routes.length} route${_routes.length == 1 ? '' : 's'} found'),
              ..._routes.map((r) => _RouteCard(
                route: r,
                selected: r.id == _selectedId,
                onTap: () => setState(() => _selectedId = r.id),
              )),

              const SizedBox(height: 24),
              AppButton(
                label: 'Start this journey',
                icon: Icons.play_arrow_rounded,
                onPressed: _selected == null
                    ? null
                    : () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LiveMapScreen(
                      route: _selected,
                      destinationName: _destination?.name,
                    ),
                  ),
                ),
              ),
            ],

            if (_routes.isEmpty && !_routing && _suggestions.isEmpty) ...[
              const SizedBox(height: 60),
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.alt_route, size: 42, color: AppColors.faint),
                    const SizedBox(height: 16),
                    Text('Search for a destination',
                        style: AppTheme.display(17, color: AppColors.muted)),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 260,
                      child: Text(
                        'Type at least three letters. MARG pulls real routes and compares them on time, distance and congestion.',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(13.5, color: AppColors.faint),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 11,
    height: 11,
    decoration: BoxDecoration(
      color: c,
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: c.withValues(alpha: 0.4), blurRadius: 8)],
    ),
  );
}

class _RouteCard extends StatelessWidget {
  final TripRoute route;
  final bool selected;
  final VoidCallback onTap;

  const _RouteCard({
    required this.route,
    required this.selected,
    required this.onTap,
  });

  Color get _trafficColor => switch (route.trafficLevel) {
    'light' => AppColors.safe,
    'moderate' => AppColors.caution,
    _ => AppColors.danger,
  };

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.panel(
          border: selected ? AppColors.safe : AppColors.asphalt600,
        ).copyWith(
          color: selected
              ? AppColors.safe.withValues(alpha: 0.07)
              : AppColors.asphalt800,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(route.name,
                      style: AppTheme.display(17, weight: FontWeight.w700)),
                ),
                if (route.isFastest)
                  const StatusPill(label: 'Fastest', color: AppColors.safe)
                else if (selected)
                  const StatusPill(label: 'Selected', color: AppColors.safe),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                _Metric(
                    value: route.distanceKm.toStringAsFixed(1),
                    unit: 'km',
                    label: 'Distance'),
                _Metric(
                    value: '${route.durationMin}',
                    unit: 'min',
                    label: 'Travel time'),
                _Metric(
                    value: _clock(route.arrivalTime),
                    unit: '',
                    label: 'Arrival',
                    flex: 2),
              ],
            ),
            const SizedBox(height: 16),
            const LaneDivider(dashWidth: 8, gap: 6),
            const SizedBox(height: 14),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusPill(
                  label: '${route.trafficLevel} traffic',
                  color: _trafficColor,
                  icon: Icons.traffic_outlined,
                ),
                StatusPill(
                  label: '${route.avgSpeedKph.round()} km/h avg',
                  color: AppColors.muted,
                  icon: Icons.speed,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _clock(DateTime t) {
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final period = t.hour >= 12 ? 'PM' : 'AM';
    return '$hour:${t.minute.toString().padLeft(2, '0')} $period';
  }
}

class _Metric extends StatelessWidget {
  final String value, unit, label;
  final int flex;
  const _Metric({
    required this.value,
    required this.unit,
    required this.label,
    this.flex = 2,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: AppTheme.data(20)),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(unit, style: AppTheme.body(12, color: AppColors.muted)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.eyebrow()),
        ],
      ),
    );
  }
}