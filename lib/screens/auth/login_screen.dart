import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/widgets/app_controls.dart';
import '../../core/widgets/lane_divider.dart';
import '../../services/api_service.dart';
import '../../services/push_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _obscure = true;
  bool _loading = false;
  bool _remember = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await ApiService.logIn(
        email: _email.text.trim(),
        password: _password.text,
        // Sent at login so the server can push to this device immediately.
        fcmToken: PushService.token,
        remember: _remember,
      );

      if (!mounted) return;
      // Admins land in the console; everyone else in the app.
      Navigator.pushReplacementNamed(
          context, ApiService.isAdmin ? '/admin' : '/home');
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MARG',
                    style: AppTheme.display(30,
                        weight: FontWeight.w900, spacing: 5)),
                const SizedBox(height: 10),
                const SizedBox(
                    width: 60, child: LaneDivider(color: AppColors.safe)),
                const SizedBox(height: 32),

                Text('Welcome back',
                    style: AppTheme.display(28, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Sign in to keep your journeys monitored.',
                  style: AppTheme.body(14.5, color: AppColors.muted),
                ),
                const SizedBox(height: 36),

                AppTextField(
                  label: 'Email',
                  hint: 'you@example.com',
                  controller: _email,
                  icon: Icons.alternate_email,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Enter your email address';
                    }
                    if (!v.contains('@') || !v.contains('.')) {
                      return 'That email address is not valid';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                AppTextField(
                  label: 'Password',
                  hint: 'Your password',
                  controller: _password,
                  icon: Icons.lock_outline,
                  obscure: _obscure,
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Password must be at least 6 characters'
                      : null,
                  suffix: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: AppColors.muted,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: _remember,
                        onChanged: (v) => setState(() => _remember = v ?? false),
                        activeColor: AppColors.safe,
                        checkColor: AppColors.asphalt900,
                        side: const BorderSide(
                            color: AppColors.asphalt600, width: 1.5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Keep me signed in',
                        style: AppTheme.body(13.5, color: AppColors.muted)),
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
                        Expanded(
                          child: Text(_error!, style: AppTheme.body(13)),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 26),
                AppButton(label: 'Sign in', loading: _loading, onPressed: _signIn),
                const SizedBox(height: 28),

                const LaneDivider(),
                const SizedBox(height: 22),

                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('New to MARG?',
                          style: AppTheme.body(14, color: AppColors.muted)),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(context, '/signup'),
                        child: Text('Create an account',
                            style: AppTheme.body(14,
                                color: AppColors.safe,
                                weight: FontWeight.w600)),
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