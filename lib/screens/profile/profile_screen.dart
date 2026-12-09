import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';

class ProfileScreen extends StatefulWidget {
  final bool embedded;
  const ProfileScreen({super.key, this.embedded = false});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _name = '';
  String _email = '';
  String _bloodGroup = 'Not sure';
  String _vehicleType = 'Car';
  String _vehicleNumber = '—';
  String _drivingPreference = 'Balanced';

  bool _overspeedAlerts = true;
  bool _hazardAlerts = true;
  bool _autoSos = false;
  bool _shareLocation = true;

  Map<String, dynamic> _stats = {'distance_km': 0, 'journeys': 0, 'overspeeds': 0};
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
      final p = await ApiService.getProfile();
      if (!mounted) return;
      final settings = (p['settings'] as Map?) ?? {};
      setState(() {
        _name = p['name'] ?? '';
        _email = p['email'] ?? '';
        _bloodGroup = p['blood_group'] ?? 'Not sure';
        _vehicleType = p['vehicle_type'] ?? 'Car';
        _vehicleNumber = p['vehicle_number'] ?? '—';
        _drivingPreference = p['driving_preference'] ?? 'Balanced';
        _overspeedAlerts = settings['alert_overspeed'] ?? true;
        _hazardAlerts = settings['alert_hazards'] ?? true;
        _autoSos = settings['auto_sos'] ?? false;
        _shareLocation = settings['share_location'] ?? true;
        _stats = (p['stats'] as Map?)?.cast<String, dynamic>() ?? _stats;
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

  /// Toggles save immediately rather than behind a Save button — a settings
  /// switch that needs confirming feels broken.
  Future<void> _saveSetting(String key, bool value) async {
    try {
      await ApiService.updateProfile({'settings': {key: value}});
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      _load();
    }
  }

  static const _vehicles = ['Car', 'Two-wheeler', 'Truck', 'Bus', 'Pedestrian'];
  static const _bloodGroups = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Not sure'
  ];
  static const _preferences = ['Fastest', 'Balanced', 'Safest'];

  void _openEditSheet() {
    final name = TextEditingController(text: _name);
    final vehicleNo = TextEditingController(text: _vehicleNumber);
    var blood = _bloodGroup;
    var vehicle = _vehicleType;
    var pref = _drivingPreference;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
            decoration: const BoxDecoration(
              color: AppColors.asphalt800,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.asphalt600,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Edit profile',
                      style: AppTheme.display(21, weight: FontWeight.w700)),
                  const SizedBox(height: 20),

                  AppTextField(
                    label: 'Full name',
                    hint: 'Your name',
                    controller: name,
                    icon: Icons.person_outline,
                  ),
                  const SizedBox(height: 16),

                  _SheetDropdown(
                    label: 'Blood group',
                    value: blood,
                    items: _bloodGroups,
                    onChanged: (v) => setSheet(() => blood = v),
                  ),
                  const SizedBox(height: 16),

                  _SheetDropdown(
                    label: 'Vehicle type',
                    value: vehicle,
                    items: _vehicles,
                    onChanged: (v) => setSheet(() => vehicle = v),
                  ),
                  const SizedBox(height: 16),

                  AppTextField(
                    label: 'Vehicle number',
                    hint: 'TN 09 BX 4471',
                    controller: vehicleNo,
                    icon: Icons.pin_outlined,
                    textCapitalization: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 16),

                  Text('DRIVING PREFERENCE', style: AppTheme.eyebrow()),
                  const SizedBox(height: 8),
                  Row(
                    children: _preferences.map((p) {
                      final on = pref == p;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setSheet(() => pref = p),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: on
                                  ? AppColors.safe.withValues(alpha: 0.14)
                                  : AppColors.asphalt700,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color:
                                  on ? AppColors.safe : AppColors.asphalt600),
                            ),
                            child: Text(p,
                                style: AppTheme.body(13,
                                    weight: FontWeight.w600,
                                    color:
                                    on ? AppColors.safe : AppColors.muted)),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),

                  AppButton(
                    label: 'Save changes',
                    onPressed: () async {
                      try {
                        await ApiService.updateProfile({
                          'name': name.text.trim(),
                          'vehicle_number': vehicleNo.text.trim().toUpperCase(),
                          'blood_group': blood,
                          'vehicle_type': vehicle,
                          'driving_preference': pref,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        _load();
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: EdgeInsets.fromLTRB(20, widget.embedded ? 16 : 8, 20, 32),
      children: [
        // ------------------------------------------------------- identity
        // Fixed the 24px overflow: the avatar row now holds only name and
        // email, and the vehicle details moved to their own grid below.
        Container(
          padding: const EdgeInsets.all(20),
          decoration: AppTheme.panel(radius: 18),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.safe.withValues(alpha: 0.15),
                      border: Border.all(
                          color: AppColors.safe.withValues(alpha: 0.5),
                          width: 2),
                    ),
                    child: Text(
                      _name.isEmpty ? '?' : _name[0].toUpperCase(),
                      style: AppTheme.display(24,
                          weight: FontWeight.w800, color: AppColors.safe),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                            AppTheme.display(21, weight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Text(_email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                            AppTheme.body(13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _openEditSheet,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: const Icon(Icons.edit_outlined,
                        size: 19, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const LaneDivider(dashWidth: 8, gap: 6),
              const SizedBox(height: 16),

              // Vehicle and medical detail, two per row so nothing overflows
              Row(
                children: [
                  _Detail(
                      icon: Icons.bloodtype_outlined,
                      label: 'Blood group',
                      value: _bloodGroup,
                      color: AppColors.danger),
                  _Detail(
                      icon: Icons.directions_car_outlined,
                      label: 'Vehicle',
                      value: _vehicleType),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Detail(
                      icon: Icons.pin_outlined,
                      label: 'Number',
                      value: _vehicleNumber,
                      mono: true),
                  _Detail(
                      icon: Icons.route_outlined,
                      label: 'Preference',
                      value: _drivingPreference,
                      color: AppColors.safe),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),

        // ---------------------------------------------------- driving log
        const SectionHeader('Your driving'),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: AppTheme.panel(),
          child: Row(
            children: [
              _Stat(
                  value: '${_stats['distance_km']}',
                  unit: 'km',
                  label: 'This week'),
              _divider(),
              _Stat(
                  value: '${_stats['journeys']}',
                  unit: '',
                  label: 'Journeys'),
              _divider(),
              _Stat(
                  value: '${_stats['overspeeds']}',
                  unit: '',
                  label: 'Overspeeds',
                  color: (_stats['overspeeds'] ?? 0) > 0
                      ? AppColors.caution
                      : AppColors.chalk),
            ],
          ),
        ),
        const SizedBox(height: 26),

        // ------------------------------------------------------- settings
        const SectionHeader('Alerts'),
        _SwitchRow(
          icon: Icons.speed,
          title: 'Overspeed warning',
          note: 'Sound and vibrate above the posted limit',
          value: _overspeedAlerts,
          onChanged: (v) {
            setState(() => _overspeedAlerts = v);
            _saveSetting('alert_overspeed', v);
          },
        ),
        _SwitchRow(
          icon: Icons.warning_amber_rounded,
          title: 'Hazard warnings',
          note: 'Alert me to reports on my route',
          value: _hazardAlerts,
          onChanged: (v) {
            setState(() => _hazardAlerts = v);
            _saveSetting('alert_hazards', v);
          },
        ),
        _SwitchRow(
          icon: Icons.shield_outlined,
          title: 'Automatic SOS',
          note: 'Trigger if a sudden stop is detected',
          value: _autoSos,
          onChanged: (v) {
            setState(() => _autoSos = v);
            _saveSetting('auto_sos', v);
          },
        ),
        _SwitchRow(
          icon: Icons.share_location,
          title: 'Share location during journeys',
          note: 'Guardians can see you while travelling',
          value: _shareLocation,
          onChanged: (v) {
            setState(() => _shareLocation = v);
            _saveSetting('share_location', v);
          },
        ),
        const SizedBox(height: 26),

        // ---------------------------------------------------------- links
        const SectionHeader('Account'),
        _LinkRow(
          icon: Icons.group_outlined,
          title: 'Guardians',
          onTap: () => Navigator.pushNamed(context, '/guardians'),
        ),
        _LinkRow(
          icon: Icons.history,
          title: 'Journey history',
          onTap: () => Navigator.pushNamed(context, '/history'),
        ),
        _LinkRow(
          icon: Icons.privacy_tip_outlined,
          title: 'Privacy',
          // Reloads on return so a sharing toggle changed there is reflected
          // in the switch on this screen.
          onTap: () => Navigator.pushNamed(context, '/privacy').then((_) => _load()),
        ),
        const SizedBox(height: 26),

        AppButton(
          label: 'Sign out',
          color: AppColors.danger,
          outlined: true,
          icon: Icons.logout,
          onPressed: () async {
            await ApiService.signOut();
            if (!context.mounted) return;
            Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
          },
        ),
        const SizedBox(height: 20),
        Center(
          child: Text('MARG v1.0 · Smart Road Safety Awareness',
              style: AppTheme.body(11.5, color: AppColors.faint)),
        ),
      ],
    );

    Widget body = content;

    if (_loading) {
      body = const Center(
          child: CircularProgressIndicator(
              color: AppColors.safe, strokeWidth: 2.5));
    } else if (_error != null) {
      body = ListView(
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

    if (widget.embedded) {
      return RefreshIndicator(
        onRefresh: _load,
        color: AppColors.safe,
        backgroundColor: AppColors.asphalt800,
        child: body,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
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

  Widget _divider() =>
      Container(width: 1, height: 34, color: AppColors.asphalt600);
}

/// One labelled fact in the identity card. Half-width, so two fit per row.
class _Detail extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  final bool mono;

  const _Detail({
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppColors.muted,
    this.mono = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(), style: AppTheme.eyebrow()),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono
                      ? AppTheme.data(13)
                      : AppTheme.body(14, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetDropdown extends StatelessWidget {
  final String label, value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const _SheetDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTheme.eyebrow()),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.asphalt700,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.asphalt600),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              dropdownColor: AppColors.asphalt700,
              borderRadius: BorderRadius.circular(12),
              icon: const Icon(Icons.expand_more, color: AppColors.muted),
              style: AppTheme.body(15, weight: FontWeight.w500),
              padding: const EdgeInsets.symmetric(vertical: 6),
              items: items
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: (v) => onChanged(v ?? value),
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, unit, label;
  final Color color;
  const _Stat({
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
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: AppTheme.data(23, color: color)),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(unit, style: AppTheme.body(11.5, color: AppColors.muted)),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(label.toUpperCase(), style: AppTheme.eyebrow()),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String title, note;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.note,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: AppTheme.panel(radius: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: value ? AppColors.safe : AppColors.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.body(14.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(note, style: AppTheme.body(12, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.asphalt900,
            activeTrackColor: AppColors.safe,
            inactiveThumbColor: AppColors.muted,
            inactiveTrackColor: AppColors.asphalt600,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _LinkRow({required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.panel(radius: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.muted),
              const SizedBox(width: 14),
              Expanded(
                child: Text(title,
                    style: AppTheme.body(14.5, weight: FontWeight.w600)),
              ),
              const Icon(Icons.chevron_right, size: 20, color: AppColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}