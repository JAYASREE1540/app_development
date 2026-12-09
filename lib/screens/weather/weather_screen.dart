import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/location_service.dart';
import '../../services/weather_service.dart';

class WeatherScreen extends StatefulWidget {
  /// When true this renders inside the home shell (no app bar of its own).
  final bool embedded;
  const WeatherScreen({super.key, this.embedded = false});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  WeatherReading? _reading;
  String _place = 'Locating…';
  String? _error;
  bool _loading = true;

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
      final status = await LocationService.ensurePermission();
      if (status != LocationStatus.granted) {
        setState(() {
          _loading = false;
          _error = status.message;
        });
        return;
      }

      final pos = await LocationService.current();
      final results = await Future.wait([
        WeatherService.fetch(pos.latitude, pos.longitude),
        WeatherService.placeName(pos.latitude, pos.longitude),
      ]);

      if (!mounted) return;
      setState(() {
        _reading = results[0] as WeatherReading;
        _place = results[1] as String;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not reach the weather service. Check your connection.';
      });
    }
  }

  Color _riskColor(String level) => switch (level) {
        'safe' => AppColors.safe,
        'caution' => AppColors.caution,
        _ => AppColors.danger,
      };

  @override
  Widget build(BuildContext context) {
    Widget body;

    if (_loading) {
      body = _centered(
        const CircularProgressIndicator(color: AppColors.safe, strokeWidth: 2.5),
        'Reading conditions where you are',
      );
    } else if (_error != null) {
      body = _centered(
        const Icon(Icons.cloud_off, size: 42, color: AppColors.faint),
        _error!,
        action: SizedBox(
          width: 180,
          child: AppButton(label: 'Try again', onPressed: _load),
        ),
      );
    } else {
      body = _content(_reading!);
    }

    if (widget.embedded) {
      return RefreshIndicator(
        onRefresh: _load,
        color: AppColors.safe,
        backgroundColor: AppColors.asphalt800,
        child: body,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_place),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, size: 20)),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppColors.safe,
          backgroundColor: AppColors.asphalt800,
          child: body,
        ),
      ),
    );
  }

  Widget _centered(Widget icon, String message, {Widget? action}) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 90),
      children: [
        Center(
          child: Column(
            children: [
              icon,
              const SizedBox(height: 20),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTheme.body(14, color: AppColors.muted),
              ),
              if (action != null) ...[const SizedBox(height: 24), action],
            ],
          ),
        ),
      ],
    );
  }

  Widget _content(WeatherReading w) {
    final risk = _riskColor(w.riskLevel);

    return ListView(
      padding: EdgeInsets.fromLTRB(20, widget.embedded ? 16 : 8, 20, 32),
      children: [
        if (widget.embedded) ...[
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('WEATHER', style: AppTheme.eyebrow()),
                    const SizedBox(height: 6),
                    Text(_place,
                        style: AppTheme.display(24, weight: FontWeight.w800)),
                  ],
                ),
              ),
              IconButton(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 20, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],

        // ------------------------------------------------- current reading
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: risk.withValues(alpha: 0.3)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [risk.withValues(alpha: 0.14), AppColors.asphalt800],
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(w.icon, size: 52, color: risk),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${w.tempC}',
                                style: AppTheme.data(48, weight: FontWeight.w700)),
                            Text('°C',
                                style: AppTheme.body(17, color: AppColors.muted)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(w.condition,
                            style: AppTheme.body(15, weight: FontWeight.w600)),
                        Text('Feels like ${w.feelsLikeC}°',
                            style: AppTheme.body(13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const LaneDivider(dashWidth: 8, gap: 6),
              const SizedBox(height: 18),

              // Driving advice — the reason this screen exists
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 19, color: risk),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('DRIVING CONDITIONS',
                            style: AppTheme.eyebrow(color: risk)),
                        const SizedBox(height: 6),
                        Text(w.drivingAdvice, style: AppTheme.body(13.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),

        // ---------------------------------------------------------- detail
        const SectionHeader('Conditions'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 2.1,
          children: [
            _Stat(
                icon: Icons.visibility_outlined,
                label: 'Visibility',
                value: w.visibilityKm >= 10
                    ? '10+'
                    : w.visibilityKm.toStringAsFixed(1),
                unit: 'km',
                color: w.visibilityKm < 4 ? AppColors.caution : AppColors.safe),
            _Stat(
                icon: Icons.air,
                label: 'Wind',
                value: '${w.windKph}',
                unit: 'km/h',
                color: w.windKph > 40 ? AppColors.caution : AppColors.safe),
            _Stat(
                icon: Icons.water_drop_outlined,
                label: 'Humidity',
                value: '${w.humidity}',
                unit: '%',
                color: AppColors.safe),
            _Stat(
                icon: Icons.umbrella_outlined,
                label: 'Rain chance',
                value: '${w.rainChance}',
                unit: '%',
                color: w.rainChance > 55 ? AppColors.caution : AppColors.safe),
          ],
        ),
        const SizedBox(height: 26),

        // --------------------------------------------------------- hourly
        const SectionHeader('Next five hours'),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: w.hourly.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final h = w.hourly[i];
              return Container(
                width: 78,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: AppTheme.panel(radius: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(h.label, style: AppTheme.eyebrow()),
                    Icon(h.icon, size: 22, color: AppColors.muted),
                    Text('${h.temp}°', style: AppTheme.data(15)),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 22),

        Center(
          child: Text('Live data from Open-Meteo · pull down to refresh',
              style: AppTheme.body(11.5, color: AppColors.faint)),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label, value, unit;
  final Color color;

  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.panel(),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label.toUpperCase(), style: AppTheme.eyebrow()),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(value, style: AppTheme.data(18)),
                  const SizedBox(width: 3),
                  Text(unit, style: AppTheme.body(11, color: AppColors.muted)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
