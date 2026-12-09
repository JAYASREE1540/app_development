import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';

/// What a guardian sees when they tap an SOS notification.
///
/// Polls every 15 seconds rather than holding a socket open. Slightly less
/// immediate, but it survives the app being backgrounded and needs no
/// server-side connection handling.
class ResponderMapScreen extends StatefulWidget {
  final int alertId;
  const ResponderMapScreen({super.key, required this.alertId});

  @override
  State<ResponderMapScreen> createState() => _ResponderMapScreenState();
}

class _ResponderMapScreenState extends State<ResponderMapScreen> {
  final MapController _map = MapController();
  Timer? _poll;

  Map<String, dynamic>? _alert;
  LatLng? _me;
  bool _loading = true;
  String? _error;
  bool _centredOnce = false;

  static const _pollEvery = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    _load();
    _locateSelf();
    _poll = Timer.periodic(_pollEvery, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);

    try {
      final a = await ApiService.sosAlert(widget.alertId);
      if (!mounted) return;

      setState(() {
        _alert = a;
        _loading = false;
        _error = null;
      });

      // Stop polling once it's over — no point hammering the server.
      if (a['status'] != 'active') _poll?.cancel();

      if (!_centredOnce) {
        _centredOnce = true;
        _map.move(LatLng(a['latitude'] as double, a['longitude'] as double), 15);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = e.message;
      });
    }
  }

  Future<void> _locateSelf() async {
    try {
      final status = await LocationService.ensurePermission();
      if (status != LocationStatus.granted) return;
      final p = await LocationService.current();
      if (!mounted) return;
      setState(() => _me = LatLng(p.latitude, p.longitude));
    } catch (_) {}
  }

  Future<void> _call(String number) async {
    final uri = Uri(scheme: 'tel', path: number);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the dialler for $number')),
        );
      }
    }
  }

  /// Hands the coordinates to whatever navigation app is installed.
  Future<void> _navigate() async {
    final a = _alert;
    if (a == null) return;

    final lat = a['latitude'];
    final lng = a['longitude'];
    final uri = Uri.parse(
        'google.navigation:q=$lat,$lng&mode=d');

    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (ok) return;
    } catch (_) {}

    // Fall back to a plain maps URL if Google Maps isn't installed.
    try {
      await launchUrl(
        Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No navigation app available')),
        );
      }
    }
  }

  double? get _distanceKm {
    final a = _alert;
    if (a == null || _me == null) return null;
    return LocationService.distanceKm(
      _me!,
      LatLng(a['latitude'] as double, a['longitude'] as double),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _alert == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(
              color: AppColors.danger, strokeWidth: 2.5),
        ),
      );
    }

    if (_error != null && _alert == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('SOS')),
        body: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off, size: 42, color: AppColors.faint),
              const SizedBox(height: 18),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppTheme.body(13.5, color: AppColors.muted)),
              const SizedBox(height: 24),
              AppButton(label: 'Try again', onPressed: _load),
            ],
          ),
        ),
      );
    }

    final a = _alert!;
    final active = a['status'] == 'active';
    final target = LatLng(a['latitude'] as double, a['longitude'] as double);
    final stale = (a['seconds_since_update'] as int?) ?? 0;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: target,
              initialZoom: 15,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.marg.app',
              ),
              if (_me != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [_me!, target],
                      color: AppColors.danger.withValues(alpha: 0.5),
                      strokeWidth: 3,
                      pattern: StrokePattern.dashed(segments: const [10, 8]),
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_me != null)
                    Marker(
                      point: _me!,
                      width: 34,
                      height: 34,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.safe,
                          shape: BoxShape.circle,
                          border:
                          Border.all(color: AppColors.chalk, width: 2.5),
                        ),
                        child: const Icon(Icons.person,
                            size: 16, color: AppColors.asphalt900),
                      ),
                    ),
                  Marker(
                    point: target,
                    width: 56,
                    height: 56,
                    child: Container(
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.danger
                            : AppColors.safe,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.chalk, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: (active ? AppColors.danger : AppColors.safe)
                                .withValues(alpha: 0.55),
                            blurRadius: 22,
                            spreadRadius: 3,
                          ),
                        ],
                      ),
                      child: Icon(
                        active ? Icons.priority_high : Icons.check,
                        size: 26,
                        color: AppColors.asphalt900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ------------------------------------------------------ top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Material(
                    color: AppColors.asphalt800,
                    shape: const CircleBorder(
                        side: BorderSide(color: AppColors.asphalt600)),
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.arrow_back,
                            size: 20, color: AppColors.chalk),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 11),
                      decoration: AppTheme.panel(
                        radius: 12,
                        border: active ? AppColors.danger : AppColors.safe,
                      ),
                      child: Row(
                        children: [
                          Icon(active ? Icons.emergency : Icons.check_circle,
                              size: 16,
                              color:
                              active ? AppColors.danger : AppColors.safe),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              active
                                  ? '${a['user_name']} needs help'
                                  : '${a['user_name']} is safe',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                              AppTheme.body(13.5, weight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Staleness warning — a pin that hasn't moved in five minutes
          // might mean their phone died, which is worth knowing.
          if (active && stale > 300)
            Positioned(
              top: 92,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: AppTheme.panel(
                    border: AppColors.caution.withValues(alpha: 0.6)),
                child: Row(
                  children: [
                    const Icon(Icons.gps_off,
                        size: 17, color: AppColors.caution),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'Position last updated ${(stale / 60).floor()} min ago. Their phone may be off.',
                        style: AppTheme.body(12.5, color: AppColors.chalk),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // -------------------------------------------------- detail sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
              decoration: BoxDecoration(
                color: AppColors.asphalt900,
                borderRadius:
                const BorderRadius.vertical(top: Radius.circular(22)),
                border: Border(
                  top: BorderSide(
                      color: active ? AppColors.danger : AppColors.safe,
                      width: 3),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: (active
                            ? AppColors.danger
                            : AppColors.safe)
                            .withValues(alpha: 0.18),
                        child: Text(
                          (a['user_name'] as String)[0].toUpperCase(),
                          style: AppTheme.display(19,
                              weight: FontWeight.w800,
                              color:
                              active ? AppColors.danger : AppColors.safe),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a['user_name'] as String,
                                style: AppTheme.display(20,
                                    weight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Text(
                              a['place_name'] ??
                                  '${(a['latitude'] as double).toStringAsFixed(4)}, ${(a['longitude'] as double).toStringAsFixed(4)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                              AppTheme.body(13, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      if (_distanceKm != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(_distanceKm!.toStringAsFixed(1),
                                style: AppTheme.data(20,
                                    color: AppColors.caution)),
                            Text('KM AWAY', style: AppTheme.eyebrow()),
                          ],
                        ),
                    ],
                  ),

                  const SizedBox(height: 16),
                  const LaneDivider(dashWidth: 8, gap: 6),
                  const SizedBox(height: 14),

                  // Details a first responder actually needs
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (a['blood_group'] != null &&
                          a['blood_group'] != 'Not sure')
                        StatusPill(
                          label: 'Blood ${a['blood_group']}',
                          color: AppColors.danger,
                          icon: Icons.bloodtype_outlined,
                        ),
                      if (a['vehicle_number'] != null)
                        StatusPill(
                          label: a['vehicle_number'] as String,
                          color: AppColors.muted,
                          icon: Icons.directions_car_outlined,
                        ),
                      StatusPill(
                        label: active
                            ? 'Updated ${stale < 60 ? "just now" : "${(stale / 60).floor()} min ago"}'
                            : 'Resolved',
                        color: active ? AppColors.safe : AppColors.muted,
                        icon: Icons.schedule,
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  if (active) ...[
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'Call',
                            icon: Icons.call,
                            color: AppColors.safe,
                            outlined: true,
                            onPressed: a['user_phone'] == null
                                ? null
                                : () => _call(a['user_phone'] as String),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppButton(
                            label: 'Navigate',
                            icon: Icons.directions,
                            color: AppColors.danger,
                            onPressed: _navigate,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        'Position refreshes every 15 seconds',
                        style: AppTheme.body(11.5, color: AppColors.faint),
                      ),
                    ),
                  ] else
                    Container(
                      padding: const EdgeInsets.all(14),
                      width: double.infinity,
                      decoration: AppTheme.panel(
                          border: AppColors.safe.withValues(alpha: 0.4)),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle,
                              size: 19, color: AppColors.safe),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'They marked themselves safe. No action needed.',
                              style: AppTheme.body(13),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}