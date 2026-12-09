import 'dart:async';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/api_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _road;   // dashes rushing toward you
  late final AnimationController _reveal; // sign plate drops in
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    _road = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();

    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _decideNextScreen();
  }

  /// Restores a saved session, so a returning user skips the login screen.
  Future<void> _decideNextScreen() async {
    await ApiService.loadSession();

    // Hold the splash for its full run even if the check was instant —
    // a screen that flashes past looks broken rather than fast.
    _navTimer = Timer(const Duration(milliseconds: 2600), () {
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        !ApiService.isAuthenticated
            ? '/login'
            : ApiService.isAdmin
            ? '/admin'
            : '/home',
      );
    });
  }

  @override
  void dispose() {
    _road.dispose();
    _reveal.dispose();
    _navTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final drop = Tween<double>(begin: -30, end: 0).animate(
      CurvedAnimation(parent: _reveal, curve: Curves.easeOutCubic),
    );

    return Scaffold(
      backgroundColor: AppColors.asphalt900,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF0B1114),
                  Color(0xFF101B20),
                  Color(0xFF0B1114),
                ],
                stops: [0.0, 0.45, 1.0],
              ),
            ),
          ),

          reduceMotion
              ? const _Road(progress: 0)
              : AnimatedBuilder(
            animation: _road,
            builder: (_, __) => _Road(progress: _road.value),
          ),

          Align(
            alignment: const Alignment(0, -0.42),
            child: AnimatedBuilder(
              animation: _reveal,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, drop.value),
                child: Opacity(opacity: _reveal.value, child: child),
              ),
              child: const _SignPlate(),
            ),
          ),

          Align(
            alignment: const Alignment(0, 0.55),
            child: FadeTransition(
              opacity: _reveal,
              child: Text(
                'Know the road ahead',
                style: AppTheme.body(15, color: AppColors.muted),
              ),
            ),
          ),

          Align(
            alignment: const Alignment(0, 0.93),
            child: FadeTransition(
              opacity: _reveal,
              child: Text(
                'SMART ROAD SAFETY AWARENESS',
                style: AppTheme.eyebrow(color: AppColors.faint),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A green direction sign, the way it appears on Indian highways:
/// white border, white type, mounted on a post.
class _SignPlate extends StatelessWidget {
  const _SignPlate();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(30, 16, 30, 18),
          decoration: BoxDecoration(
            color: const Color(0xFF0F6B45),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.chalk, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.safe.withValues(alpha: 0.25),
                blurRadius: 40,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'MARG',
                style: AppTheme.display(
                  46,
                  weight: FontWeight.w900,
                  spacing: 8,
                  color: AppColors.chalk,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.arrow_forward,
                      size: 14, color: AppColors.chalk),
                  const SizedBox(width: 8),
                  Text('ROAD SAFETY',
                      style: AppTheme.eyebrow(color: AppColors.chalk)),
                ],
              ),
            ],
          ),
        ),
        Container(width: 5, height: 44, color: AppColors.asphalt600),
      ],
    );
  }
}

class _Road extends StatelessWidget {
  final double progress;
  const _Road({required this.progress});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _RoadPainter(progress), size: Size.infinite);
  }
}

/// Draws a road in one-point perspective: two edges converging on a vanishing
/// point, with centre-line dashes scaled and spaced by depth so they appear to
/// rush toward the viewer.
class _RoadPainter extends CustomPainter {
  final double progress;
  _RoadPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final horizon = h * 0.42;
    final depth = h - horizon;

    final surface = Path()
      ..moveTo(cx - 6, horizon)
      ..lineTo(cx + 6, horizon)
      ..lineTo(w * 1.35, h)
      ..lineTo(-w * 0.35, h)
      ..close();

    canvas.drawPath(
      surface,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF16232A), Color(0xFF0E171B)],
        ).createShader(Rect.fromLTWH(0, horizon, w, depth)),
    );

    canvas.drawRect(
      Rect.fromLTWH(0, horizon - 60, w, 60),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            AppColors.safe.withValues(alpha: 0.13),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, horizon - 60, w, 60)),
    );

    final edge = Paint()
      ..color = AppColors.chalk.withValues(alpha: 0.14)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(cx - 6, horizon), Offset(-w * 0.35, h), edge);
    canvas.drawLine(Offset(cx + 6, horizon), Offset(w * 1.35, h), edge);

    final dash = Paint()..strokeCap = StrokeCap.butt;

    for (var i = 0; i < 26; i++) {
      final z = i + 1 - (progress % 1.0);
      if (z < 0.55) continue;

      final yNear = horizon + depth / z;
      final yFar = horizon + depth / (z + 0.55);
      if (yNear > h + 40) continue;

      final wNear = (26 / z).clamp(1.0, 26.0);
      final wFar = (26 / (z + 0.55)).clamp(1.0, 26.0);

      dash.color = AppColors.lane.withValues(
        alpha: (1 - (z / 22)).clamp(0.0, 1.0) * 0.9,
      );

      canvas.drawPath(
        Path()
          ..moveTo(cx - wNear / 2, yNear)
          ..lineTo(cx + wNear / 2, yNear)
          ..lineTo(cx + wFar / 2, yFar)
          ..lineTo(cx - wFar / 2, yFar)
          ..close(),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) => old.progress != progress;
}