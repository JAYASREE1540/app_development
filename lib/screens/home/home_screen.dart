import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/mock_data.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../journey/responder_map_screen.dart';
import '../weather/weather_screen.dart';
import '../sos/sos_screen.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: const [
            _DashboardTab(),
            WeatherScreen(embedded: true),
            SosScreen(embedded: true),
            ProfileScreen(embedded: true),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.asphalt900,
          border: Border(
            top: BorderSide(color: AppColors.safe.withValues(alpha: 0.28)),
          ),
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return AppTheme.body(
                11.5,
                weight: FontWeight.w600,
                color: selected ? AppColors.safe : AppColors.muted,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            backgroundColor: Colors.transparent,
            indicatorColor: AppColors.safe.withValues(alpha: 0.18),
            surfaceTintColor: Colors.transparent,
            height: 66,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.explore_outlined, color: AppColors.muted),
                selectedIcon: Icon(Icons.explore, color: AppColors.safe),
                label: 'Road',
              ),
              NavigationDestination(
                icon: Icon(Icons.cloud_outlined, color: AppColors.muted),
                selectedIcon: Icon(Icons.cloud, color: AppColors.safe),
                label: 'Weather',
              ),
              NavigationDestination(
                icon: Icon(Icons.shield_outlined, color: AppColors.muted),
                selectedIcon: Icon(Icons.shield, color: AppColors.danger),
                label: 'SOS',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline, color: AppColors.muted),
                selectedIcon: Icon(Icons.person, color: AppColors.safe),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardTab extends StatefulWidget {
  const _DashboardTab();

  @override
  State<_DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<_DashboardTab> {
  List<Map<String, dynamic>> _hazards = [];
  bool _loading = true;
  String? _hazardError;
  int _guardianCount = 0;

  /// Alerts raised by people who listed this user as their guardian. Shown
  /// as a banner so an SOS isn't missed just because the notification was
  /// swiped away or arrived while the phone was silent.
  List<Map<String, dynamic>> _incoming = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _hazardError = null;
    });

    // Guardian count is a nice-to-have on the SOS tile, so its failure
    // shouldn't block the hazard feed.
    ApiService.getGuardians().then((list) {
      if (mounted) setState(() => _guardianCount = list.length);
    }).catchError((_) {});

    ApiService.incomingAlerts().then((list) {
      if (mounted) setState(() => _incoming = list);
    }).catchError((_) {});

    try {
      final status = await LocationService.ensurePermission();
      if (status != LocationStatus.granted) {
        setState(() {
          _loading = false;
          _hazardError = status.message;
        });
        return;
      }

      final pos = await LocationService.current();
      final list = await ApiService.nearbyHazards(
        lat: pos.latitude,
        lng: pos.longitude,
        radiusKm: 15,
      );

      if (!mounted) return;
      setState(() {
        _hazards = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hazardError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hazardError = 'Could not get your location.';
      });
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final name = ApiService.userName;

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.safe,
      backgroundColor: AppColors.asphalt800,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.emeraldDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.safe.withValues(alpha: 0.45)),
                ),
                child: const Icon(Icons.shield_moon_outlined,
                    color: AppColors.safe, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_greeting().toUpperCase(),
                        style: AppTheme.eyebrow(color: AppColors.safe)),
                    const SizedBox(height: 4),
                    Text(name.isEmpty ? 'Driver' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.display(25, weight: FontWeight.w800)),
                  ],
                ),
              ),
              const StatusPill(
                  label: 'Protected',
                  color: AppColors.safe,
                  icon: Icons.verified_user_outlined),
            ],
          ),
          const SizedBox(height: 20),

          // An active SOS from someone you guard outranks everything else
          // on this screen, so it sits above the journey card.
          ..._incoming.map((a) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.danger, width: 1.5),
              color: AppColors.danger.withValues(alpha: 0.12),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ResponderMapScreen(alertId: a['id'] as int),
                  ),
                ).then((_) => _load()),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.emergency,
                          color: AppColors.danger, size: 26),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${a['user_name']} needs help',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.display(17,
                                    weight: FontWeight.w700,
                                    color: AppColors.danger)),
                            const SizedBox(height: 3),
                            Text(
                              a['place_name'] ?? 'Tap to see their location',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(12.5,
                                  color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right,
                          color: AppColors.danger),
                    ],
                  ),
                ),
              ),
            ),
          )),

          if (_incoming.isNotEmpty) const SizedBox(height: 8),

          _StartJourneyCard(
            guardianCount: _guardianCount,
            hazardCount: _hazards.length,
          ),
          const SizedBox(height: 28),

          const SectionHeader('On the road'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.05,
            children: [
              _ActionTile(
                icon: Icons.map_outlined,
                label: 'Live map',
                note: 'Track speed & arrival',
                color: AppColors.safe,
                onTap: () => Navigator.pushNamed(context, '/live'),
              ),
              _ActionTile(
                icon: Icons.report_gmailerrorred_outlined,
                label: 'Report hazard',
                note: 'Warn drivers behind you',
                color: AppColors.caution,
                onTap: () =>
                    Navigator.pushNamed(context, '/report').then((_) => _load()),
              ),
              _ActionTile(
                icon: Icons.cloud_outlined,
                label: 'Weather',
                note: 'Conditions & advice',
                color: AppColors.safe,
                onTap: () => Navigator.pushNamed(context, '/weather'),
              ),
              _ActionTile(
                icon: Icons.shield_outlined,
                label: 'SOS',
                note: _guardianCount == 0
                    ? 'No guardians yet'
                    : '$_guardianCount guardian${_guardianCount == 1 ? '' : 's'} ready',
                color: AppColors.danger,
                onTap: () => Navigator.pushNamed(context, '/sos'),
              ),
            ],
          ),
          const SizedBox(height: 28),

          SectionHeader(
            'Reported near you',
            trailing: GestureDetector(
              onTap: () =>
                  Navigator.pushNamed(context, '/report').then((_) => _load()),
              child: Text('Report', style: AppTheme.eyebrow(color: AppColors.safe)),
            ),
          ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Center(
                  child: CircularProgressIndicator(
                      color: AppColors.safe, strokeWidth: 2.5)),
            )
          else if (_hazardError != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: AppTheme.panel(
                  border: AppColors.caution.withValues(alpha: 0.4)),
              child: Row(
                children: [
                  const Icon(Icons.cloud_off, size: 19, color: AppColors.caution),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(_hazardError!,
                          style: AppTheme.body(13, color: AppColors.muted))),
                  TextButton(
                    onPressed: _load,
                    child: Text('Retry',
                        style: AppTheme.body(13,
                            color: AppColors.safe, weight: FontWeight.w600)),
                  ),
                ],
              ),
            )
          else if (_hazards.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: AppTheme.panel(),
                child: Column(
                  children: [
                    const Icon(Icons.check_circle_outline,
                        size: 28, color: AppColors.safe),
                    const SizedBox(height: 12),
                    Text('Nothing reported nearby',
                        style: AppTheme.body(14.5, weight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text('Roads within 15 km are clear as far as MARG knows.',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(12.5, color: AppColors.muted)),
                  ],
                ),
              )
            else
              ..._hazards.map(_hazardCard),
        ],
      ),
    );
  }

  Widget _hazardCard(Map<String, dynamic> h) {
    final type = hazardTypes.firstWhere(
          (t) => t.id == h['type'],
      orElse: () => hazardTypes.first,
    );

    final minutes = h['age_minutes'] as int? ?? 0;
    final age = minutes < 60
        ? '$minutes min ago'
        : minutes < 1440
        ? '${(minutes / 60).floor()} hr ago'
        : '${(minutes / 1440).floor()} d ago';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.panel(),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: type.color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(type.icon, color: type.color, size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label,
                    style: AppTheme.body(15, weight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text('${h['reported_by']} · $age',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body(12.5, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${h['distance_km']} km',
                  style: AppTheme.data(12.5, color: type.color)),
              const SizedBox(height: 4),
              Text('${h['confirmations']} confirmed',
                  style: AppTheme.body(11.5, color: AppColors.faint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _StartJourneyCard extends StatelessWidget {
  final int guardianCount;
  final int hazardCount;

  const _StartJourneyCard({
    required this.guardianCount,
    required this.hazardCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.safe.withValues(alpha: 0.45),
          width: 1.2,
        ),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.emeraldDark,
            AppColors.asphalt800,
            AppColors.asphalt900,
          ],
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.safe.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.safe.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.safe.withValues(alpha: 0.35)),
                ),
                child: const Icon(Icons.navigation_outlined,
                    color: AppColors.safe, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Start a journey',
                    style: AppTheme.display(20, weight: FontWeight.w700)),
              ),
              const StatusPill(label: 'Live GPS', color: AppColors.safe),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Pick a destination and MARG compares routes for distance, traffic and hazards before you set off.',
            style: AppTheme.body(13.5, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.asphalt900.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.asphalt600),
            ),
            child: Row(
              children: [
                const _HeroMetric(
                  label: 'Limit',
                  value: '${SpeedState.limit} km/h',
                ),
                _heroDivider(),
                _HeroMetric(
                  label: 'Guardians',
                  value: '$guardianCount ready',
                ),
                _heroDivider(),
                _HeroMetric(
                  label: 'Nearby',
                  value: '$hazardCount alerts',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppButton(
            label: 'Choose destination',
            icon: Icons.arrow_forward,
            onPressed: () => Navigator.pushNamed(context, '/plan'),
          ),
        ],
      ),
    );
  }

  Widget _heroDivider() =>
      Container(width: 1, height: 26, color: AppColors.asphalt600);
}

class _HeroMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeroMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.data(13, color: AppColors.safe),
          ),
          const SizedBox(height: 3),
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.eyebrow(),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String note;
  final Color color;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.note,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: AppTheme.panel(
            border: color == AppColors.safe
                ? AppColors.safe.withValues(alpha: 0.28)
                : AppColors.asphalt600,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(14.5, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(note,
                      style: AppTheme.body(11.5, color: AppColors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}