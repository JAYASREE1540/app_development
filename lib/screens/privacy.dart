import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/widgets/app_controls.dart';
import '../core/widgets/lane_divider.dart';
import '../services/api_service.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _shareLocation = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ApiService.getProfile();
      if (!mounted) return;
      setState(() {
        _shareLocation = (p['settings'] as Map?)?['share_location'] ?? true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleSharing(bool value) async {
    setState(() => _shareLocation = value);
    try {
      await ApiService.updateProfile({
        'settings': {'share_location': value}
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _shareLocation = !value);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text(
              'MARG only works because it knows where you are. Here is exactly what that means.',
              style: AppTheme.body(14, color: AppColors.muted),
            ),
            const SizedBox(height: 28),

            // ------------------------------------------------- the control
            const SectionHeader('Your control'),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.panel(
                border: _shareLocation
                    ? AppColors.safe.withValues(alpha: 0.35)
                    : AppColors.caution.withValues(alpha: 0.35),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _shareLocation
                            ? Icons.share_location
                            : Icons.location_disabled,
                        size: 20,
                        color: _shareLocation
                            ? AppColors.safe
                            : AppColors.caution,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Share location during journeys',
                            style:
                            AppTheme.body(15, weight: FontWeight.w600)),
                      ),
                      if (!_loading)
                        Switch(
                          value: _shareLocation,
                          onChanged: _toggleSharing,
                          activeThumbColor: AppColors.asphalt900,
                          activeTrackColor: AppColors.safe,
                          inactiveThumbColor: AppColors.muted,
                          inactiveTrackColor: AppColors.asphalt600,
                          materialTapTargetSize:
                          MaterialTapTargetSize.shrinkWrap,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _shareLocation
                        ? 'Your guardians can see where you are while a journey is running.'
                        : 'Guardians cannot see your position during journeys. An SOS still sends your location — turning that off would defeat the point.',
                    style: AppTheme.body(13, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // -------------------------------------------------- what's kept
            const SectionHeader('What MARG stores'),
            const _Item(
              icon: Icons.person_outline,
              title: 'Your account',
              body:
              'Name, email, phone, blood group and vehicle details. Blood group and vehicle number are sent with an SOS so responders know what they are looking for.',
            ),
            const _Item(
              icon: Icons.lock_outline,
              title: 'Your password',
              body:
              'Stored as a bcrypt hash, never as text. Nobody — including an administrator — can read it back.',
            ),
            const _Item(
              icon: Icons.route_outlined,
              title: 'Journeys',
              body:
              'Destination, distance, duration, top speed and overspeed count. The route you actually drove is not recorded, only the start and end points.',
            ),
            const _Item(
              icon: Icons.warning_amber_rounded,
              title: 'Hazard reports',
              body:
              'Location, type and your name. These are visible to every other MARG user near that spot — that is the whole purpose.',
            ),
            const _Item(
              icon: Icons.emergency_outlined,
              title: 'SOS alerts',
              body:
              'Location and time, kept after the alert is resolved so there is a record of what happened.',
            ),
            const SizedBox(height: 22),

            // ------------------------------------------------- what's not
            const SectionHeader('What MARG does not do'),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.panel(),
              child: const Column(
                children: [
                  _Never('Track you when no journey is running'),
                  _Never('Sell or share your data with advertisers'),
                  _Never('Record audio, contacts, or messages'),
                  _Never('Show your live position to other drivers'),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // ------------------------------------------------------- access
            const SectionHeader('Who can see what'),
            const _Item(
              icon: Icons.shield_outlined,
              title: 'Your guardians',
              body:
              'Only your name and location, and only during an active journey or SOS. They cannot see your history or other trips.',
            ),
            const _Item(
              icon: Icons.people_outline,
              title: 'Other drivers',
              body:
              'Only hazards you report, with your first name attached. Nothing else about you is visible to them.',
            ),
            const _Item(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Administrators',
              body:
              'Account details, SOS history and hazard reports, so they can respond to emergencies and remove false reports. Not your password.',
            ),
            const SizedBox(height: 28),

            const SectionHeader('Removing your data'),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.panel(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Deleting your account removes your guardians, journeys, hazard reports and SOS history along with it. There is no recovery.',
                    style: AppTheme.body(13.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: 'Request account deletion',
                    color: AppColors.danger,
                    outlined: true,
                    icon: Icons.delete_outline,
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppColors.asphalt800,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          title: Text('Delete your account?',
                              style: AppTheme.display(18,
                                  weight: FontWeight.w700)),
                          content: Text(
                            'Contact your administrator to have the account removed. Self-service deletion is not available yet.',
                            style:
                            AppTheme.body(13.5, color: AppColors.muted),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text('Close',
                                  style: AppTheme.body(14,
                                      color: AppColors.safe,
                                      weight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 26),
            const LaneDivider(),
            const SizedBox(height: 18),
            Center(
              child: Text('MARG v1.0 · Last updated August 2026',
                  style: AppTheme.body(11.5, color: AppColors.faint)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String title, body;
  const _Item({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(radius: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: AppColors.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppTheme.body(14.5, weight: FontWeight.w600)),
                const SizedBox(height: 5),
                Text(body, style: AppTheme.body(12.5, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Never extends StatelessWidget {
  final String text;
  const _Never(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          const Icon(Icons.close, size: 16, color: AppColors.danger),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppTheme.body(13.5))),
        ],
      ),
    );
  }
}