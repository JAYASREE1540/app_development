import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/mock_data.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';

class JourneyHistoryScreen extends StatefulWidget {
  const JourneyHistoryScreen({super.key});

  @override
  State<JourneyHistoryScreen> createState() => _JourneyHistoryScreenState();
}

class _JourneyHistoryScreenState extends State<JourneyHistoryScreen> {
  List<Map<String, dynamic>> _journeys = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.journeyHistory();
      if (!mounted) return;
      setState(() {
        _journeys = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  /// Totals across everything returned, shown as a summary strip.
  ({double distance, int trips, int overspeeds, double topSpeed}) get _totals {
    var distance = 0.0;
    var overspeeds = 0;
    var top = 0.0;
    var trips = 0;

    for (final j in _journeys) {
      if (j['status'] != 'completed') continue;
      trips++;
      distance += (j['distance_km'] as num?)?.toDouble() ?? 0;
      overspeeds += (j['overspeed_events'] as int?) ?? 0;
      final t = (j['top_speed_kph'] as num?)?.toDouble() ?? 0;
      if (t > top) top = t;
    }

    return (distance: distance, trips: trips, overspeeds: overspeeds, topSpeed: top);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Journey history')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppColors.safe,
          backgroundColor: AppColors.asphalt800,
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(
              color: AppColors.safe, strokeWidth: 2.5));
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(40),
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.cloud_off, size: 42, color: AppColors.faint),
          const SizedBox(height: 18),
          Text(_error!,
              textAlign: TextAlign.center,
              style: AppTheme.body(13.5, color: AppColors.muted)),
          const SizedBox(height: 24),
          AppButton(label: 'Try again', onPressed: _load),
        ],
      );
    }

    if (_journeys.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 110),
          Padding(
            padding: const EdgeInsets.all(40),
            child: Column(
              children: [
                const Icon(Icons.route_outlined,
                    size: 46, color: AppColors.faint),
                const SizedBox(height: 18),
                Text('No journeys yet',
                    style: AppTheme.display(19, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Trips appear here once you start one from the home screen and it finishes.',
                  textAlign: TextAlign.center,
                  style: AppTheme.body(13.5, color: AppColors.muted),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Plan a journey',
                  icon: Icons.navigation_outlined,
                  onPressed: () => Navigator.pushNamed(context, '/plan'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final t = _totals;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        // ------------------------------------------------------- summary
        Container(
          padding: const EdgeInsets.all(18),
          decoration: AppTheme.panel(radius: 16),
          child: Column(
            children: [
              Row(
                children: [
                  _Total(
                      value: t.distance.toStringAsFixed(0),
                      unit: 'km',
                      label: 'Distance'),
                  _divider(),
                  _Total(value: '${t.trips}', unit: '', label: 'Trips'),
                  _divider(),
                  _Total(
                      value: t.topSpeed.round().toString(),
                      unit: 'km/h',
                      label: 'Top speed',
                      color: t.topSpeed > SpeedState.limit + 5
                          ? AppColors.caution
                          : AppColors.chalk),
                ],
              ),
              if (t.overspeeds > 0) ...[
                const SizedBox(height: 16),
                const LaneDivider(dashWidth: 8, gap: 6),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 17, color: AppColors.caution),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        '${t.overspeeds} overspeed event${t.overspeeds == 1 ? '' : 's'} across these trips',
                        style: AppTheme.body(13, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 26),

        SectionHeader('${_journeys.length} recorded'),
        ..._journeys.map(_journeyCard),
      ],
    );
  }

  Widget _divider() =>
      Container(width: 1, height: 34, color: AppColors.asphalt600);

  Widget _journeyCard(Map<String, dynamic> j) {
    final status = j['status'] as String;
    final completed = status == 'completed';
    final active = status == 'active';

    final overspeeds = (j['overspeed_events'] as int?) ?? 0;
    final topSpeed = (j['top_speed_kph'] as num?)?.toDouble() ?? 0;
    final distance = (j['distance_km'] as num?)?.toDouble() ?? 0;

    final statusColor = active
        ? AppColors.safe
        : completed
        ? AppColors.muted
        : AppColors.caution;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(
        border: active ? AppColors.safe : AppColors.asphalt600,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                active ? Icons.navigation : Icons.place_outlined,
                size: 18,
                color: statusColor,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  j['destination_name'] as String? ?? 'Unnamed destination',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(15.5, weight: FontWeight.w600),
                ),
              ),
              if (active)
                const StatusPill(label: 'In progress', color: AppColors.safe)
              else if (status == 'abandoned')
                const StatusPill(label: 'Incomplete', color: AppColors.caution),
            ],
          ),
          const SizedBox(height: 6),
          Text(_formatDate(j['started_at'] as String),
              style: AppTheme.body(12.5, color: AppColors.muted)),

          const SizedBox(height: 14),
          const LaneDivider(dashWidth: 8, gap: 6),
          const SizedBox(height: 14),

          Row(
            children: [
              _Metric(
                  value: distance.toStringAsFixed(1),
                  unit: 'km',
                  label: 'Distance'),
              _Metric(
                  value: '${j['duration_min']}', unit: 'min', label: 'Duration'),
              _Metric(
                value: topSpeed.round().toString(),
                unit: 'km/h',
                label: 'Top speed',
                color: topSpeed > SpeedState.limit + 5
                    ? AppColors.caution
                    : AppColors.chalk,
              ),
            ],
          ),

          if (overspeeds > 0) ...[
            const SizedBox(height: 12),
            StatusPill(
              label:
              '$overspeeds overspeed${overspeeds == 1 ? '' : 's'}',
              color: AppColors.caution,
              icon: Icons.speed,
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return iso;

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];

    final now = DateTime.now();
    final sameDay =
        t.year == now.year && t.month == now.month && t.day == now.day;

    final yesterday = now.subtract(const Duration(days: 1));
    final wasYesterday = t.year == yesterday.year &&
        t.month == yesterday.month &&
        t.day == yesterday.day;

    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final time =
        '$hour:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';

    if (sameDay) return 'Today · $time';
    if (wasYesterday) return 'Yesterday · $time';
    return '${t.day} ${months[t.month - 1]} · $time';
  }
}

class _Total extends StatelessWidget {
  final String value, unit, label;
  final Color color;
  const _Total({
    required this.value,
    required this.unit,
    required this.label,
    this.color = AppColors.chalk,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: AppTheme.data(22, color: color)),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(unit,
                      style: AppTheme.body(11, color: AppColors.muted)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(label.toUpperCase(), style: AppTheme.eyebrow()),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String value, unit, label;
  final Color color;
  const _Metric({
    required this.value,
    required this.unit,
    required this.label,
    this.color = AppColors.chalk,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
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
                Text(value, style: AppTheme.data(18, color: color)),
                const SizedBox(width: 3),
                Text(unit, style: AppTheme.body(11, color: AppColors.muted)),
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