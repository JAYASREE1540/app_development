import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../services/api_service.dart';
import '../../services/push_service.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  final _vehicleNumber = TextEditingController();

  String _vehicleType = 'Car';
  String _bloodGroup = 'O+';
  String _drivingPreference = 'Balanced';
  bool _obscure = true;
  bool _agreed = false;
  bool _loading = false;
  String? _error;

  static const _vehicles = ['Car', 'Two-wheeler', 'Truck', 'Bus', 'Pedestrian'];
  static const _bloodGroups = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Not sure'
  ];
  static const _preferences = ['Fastest', 'Balanced', 'Safest'];

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    _vehicleNumber.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Accept the safety terms to continue.')),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await ApiService.signUp(
        name: _name.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        password: _password.text,
        bloodGroup: _bloodGroup,
        vehicleType: _vehicleType,
        vehicleNumber: _vehicleNumber.text.trim().toUpperCase(),
        drivingPreference: _drivingPreference,
        fcmToken: PushService.token,
      );

      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/home');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Create your account',
                    style: AppTheme.display(28, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Your guardians will be alerted if a journey goes wrong.',
                  style: AppTheme.body(14.5, color: AppColors.muted),
                ),
                const SizedBox(height: 32),

                AppTextField(
                  label: 'Full name',
                  hint: 'As it should appear to your guardians',
                  controller: _name,
                  icon: Icons.person_outline,
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Enter your full name'
                      : null,
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Email',
                  hint: 'you@example.com',
                  controller: _email,
                  icon: Icons.alternate_email,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter your email address';
                    if (!v.contains('@') || !v.contains('.')) {
                      return 'That email address is not valid';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Mobile number',
                  hint: '10-digit number',
                  controller: _phone,
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                    return digits.length < 10 ? 'Enter a valid 10-digit number' : null;
                  },
                ),
                const SizedBox(height: 20),

                _Dropdown(
                  label: 'Blood group',
                  value: _bloodGroup,
                  items: _bloodGroups,
                  note: 'Shared with responders during an SOS.',
                  onChanged: (v) => setState(() => _bloodGroup = v),
                ),
                const SizedBox(height: 20),

                _Dropdown(
                  label: 'Vehicle type',
                  value: _vehicleType,
                  items: _vehicles,
                  note: 'Sets your default speed thresholds.',
                  onChanged: (v) => setState(() => _vehicleType = v),
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Vehicle number',
                  hint: 'TN 09 BX 4471',
                  controller: _vehicleNumber,
                  icon: Icons.pin_outlined,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 20),

                Text('DRIVING PREFERENCE', style: AppTheme.eyebrow()),
                const SizedBox(height: 8),
                Row(
                  children: _preferences.map((p) {
                    final on = _drivingPreference == p;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _drivingPreference = p),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: on
                                ? AppColors.safe.withValues(alpha: 0.14)
                                : AppColors.asphalt800,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: on ? AppColors.safe : AppColors.asphalt600),
                          ),
                          child: Text(p,
                              style: AppTheme.body(13.5,
                                  weight: FontWeight.w600,
                                  color: on ? AppColors.safe : AppColors.muted)),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                Text(
                  'Which route MARG puts first when comparing.',
                  style: AppTheme.body(12.5, color: AppColors.faint),
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Password',
                  hint: 'At least 6 characters',
                  controller: _password,
                  icon: Icons.lock_outline,
                  obscure: _obscure,
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Password must be at least 6 characters'
                      : null,
                  suffix: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      size: 20,
                      color: AppColors.muted,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Confirm password',
                  hint: 'Type it once more',
                  controller: _confirm,
                  icon: Icons.lock_reset_outlined,
                  obscure: _obscure,
                  validator: (v) =>
                  v != _password.text ? 'Passwords do not match' : null,
                ),
                const SizedBox(height: 22),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: _agreed,
                        onChanged: (v) => setState(() => _agreed = v ?? false),
                        activeColor: AppColors.safe,
                        checkColor: AppColors.asphalt900,
                        side: const BorderSide(color: AppColors.asphalt600, width: 1.5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'I understand MARG shares my live location with my chosen guardians during an active journey.',
                        style: AppTheme.body(13, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: AppTheme.panel(
                        border: AppColors.danger.withValues(alpha: 0.5)),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            size: 18, color: AppColors.danger),
                        const SizedBox(width: 12),
                        Expanded(child: Text(_error!, style: AppTheme.body(13))),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 26),

                AppButton(
                  label: 'Create account',
                  loading: _loading,
                  onPressed: _createAccount,
                ),
                const SizedBox(height: 24),

                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Already registered?',
                          style: AppTheme.body(14, color: AppColors.muted)),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text('Sign in',
                            style: AppTheme.body(14,
                                color: AppColors.safe, weight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Labelled dropdown matching the AppTextField styling.
class _Dropdown extends StatelessWidget {
  final String label, value, note;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const _Dropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.note,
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
          decoration: AppTheme.panel(radius: 12),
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
        const SizedBox(height: 6),
        Text(note, style: AppTheme.body(12.5, color: AppColors.faint)),
      ],
    );
  }
}