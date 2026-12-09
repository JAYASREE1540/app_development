import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/mock_data.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../../services/weather_service.dart';

class ReportHazardScreen extends StatefulWidget {
  const ReportHazardScreen({super.key});

  @override
  State<ReportHazardScreen> createState() => _ReportHazardScreenState();
}

class _ReportHazardScreenState extends State<ReportHazardScreen> {
  String? _selected;
  String _severity = 'Moderate';
  final _note = TextEditingController();
  bool _submitting = false;

  // Real coordinates for the report.
  double? _lat, _lng;
  String _placeLabel = 'Getting your location…';

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    final status = await LocationService.ensurePermission();
    if (status != LocationStatus.granted) {
      if (mounted) setState(() => _placeLabel = status.message);
      return;
    }
    try {
      final p = await LocationService.current();
      final name = await WeatherService.placeName(p.latitude, p.longitude);
      if (!mounted) return;
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
        _placeLabel = name;
      });
    } catch (_) {
      if (mounted) setState(() => _placeLabel = 'Could not get a GPS fix');
    }
  }

  static const _severities = ['Minor', 'Moderate', 'Severe'];

  Color _severityColor(String s) => switch (s) {
    'Minor' => AppColors.safe,
    'Moderate' => AppColors.caution,
    _ => AppColors.danger,
  };

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_lat == null || _lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waiting on your GPS fix — try again in a moment.')),
      );
      return;
    }

    setState(() => _submitting = true);

    Map<String, dynamic> result;
    try {
      result = await ApiService.reportHazard(
        type: _selected!,
        latitude: _lat!,
        longitude: _lng!,
        severity: _severity,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        placeName: _placeLabel,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    // The server merges reports within 100m, so this may be a confirmation
    // of someone else's pin rather than a brand new one.
    final wasConfirmation = result['message'] == 'Existing report confirmed';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
        decoration: const BoxDecoration(
          color: AppColors.asphalt800,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              wasConfirmation ? Icons.how_to_reg : Icons.check_circle,
              color: AppColors.safe,
              size: 46,
            ),
            const SizedBox(height: 16),
            Text(
              wasConfirmation ? 'Report confirmed' : 'Hazard reported',
              style: AppTheme.display(21, weight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              wasConfirmation
                  ? 'Someone already flagged this spot. Your confirmation makes the warning more credible.'
                  : 'Drivers approaching this stretch will be warned. Thank you.',
              textAlign: TextAlign.center,
              style: AppTheme.body(14, color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Done',
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report a hazard')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // Location strip
            Container(
              padding: const EdgeInsets.all(14),
              decoration: AppTheme.panel(radius: 12),
              child: Row(
                children: [
                  Icon(Icons.my_location,
                      size: 18,
                      color: _lat == null ? AppColors.muted : AppColors.safe),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Reporting at your current location',
                            style: AppTheme.body(13.5, weight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(
                          _lat == null
                              ? _placeLabel
                              : '${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)} · $_placeLabel',
                          style: AppTheme.data(11.5, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            const SectionHeader('What did you see?'),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.95,
              children: hazardTypes.map((h) {
                final on = _selected == h.id;
                return GestureDetector(
                  onTap: () => setState(() => _selected = h.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: on
                          ? h.color.withValues(alpha: 0.14)
                          : AppColors.asphalt800,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: on ? h.color : AppColors.asphalt600,
                        width: on ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(h.icon,
                            size: 26,
                            color: on ? h.color : AppColors.muted),
                        const SizedBox(height: 10),
                        Text(
                          h.label,
                          textAlign: TextAlign.center,
                          style: AppTheme.body(11.5,
                              weight: FontWeight.w600,
                              color: on ? AppColors.chalk : AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),

            const SectionHeader('How bad is it?'),
            Row(
              children: _severities.map((s) {
                final on = _severity == s;
                final c = _severityColor(s);
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _severity = s),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on ? c.withValues(alpha: 0.14) : AppColors.asphalt800,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: on ? c : AppColors.asphalt600),
                      ),
                      child: Text(s,
                          style: AppTheme.body(13.5,
                              weight: FontWeight.w600,
                              color: on ? c : AppColors.muted)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),

            const SectionHeader('Anything else? (optional)'),
            TextField(
              controller: _note,
              maxLines: 3,
              style: AppTheme.body(14.5),
              cursorColor: AppColors.safe,
              decoration: InputDecoration(
                hintText: 'e.g. deep pothole in the left lane, hard to see at night',
                hintStyle: AppTheme.body(14, color: AppColors.faint),
                filled: true,
                fillColor: AppColors.asphalt800,
                contentPadding: const EdgeInsets.all(14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.asphalt600),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.safe, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 26),

            AppButton(
              label: 'Submit report',
              loading: _submitting,
              color: AppColors.caution,
              onPressed: _selected == null ? null : _submit,
            ),
            if (_selected == null) ...[
              const SizedBox(height: 10),
              Center(
                child: Text('Pick a hazard type to continue',
                    style: AppTheme.body(12.5, color: AppColors.faint)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}