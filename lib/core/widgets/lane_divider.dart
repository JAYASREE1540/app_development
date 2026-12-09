import 'package:flutter/material.dart';
import '../app_theme.dart';

/// MARG's signature motif: a dashed road centre-line.
/// Used as a section divider, and animated on the splash screen.
class LaneDivider extends StatelessWidget {
  final double dashWidth;
  final double gap;
  final double thickness;
  final Color color;

  const LaneDivider({
    super.key,
    this.dashWidth = 18,
    this.gap = 12,
    this.thickness = 2,
    this.color = AppColors.asphalt600,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: thickness,
      child: CustomPaint(
        painter: _DashPainter(
          dashWidth: dashWidth,
          gap: gap,
          thickness: thickness,
          color: color,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  final double dashWidth, gap, thickness;
  final Color color;

  _DashPainter({
    required this.dashWidth,
    required this.gap,
    required this.thickness,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;

    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset((x + dashWidth).clamp(0, size.width), size.height / 2),
        paint,
      );
      x += dashWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) =>
      old.color != color || old.dashWidth != dashWidth;
}

/// Vertical version — a lane running up the screen. Used on the splash.
class VerticalLane extends StatelessWidget {
  final double progress; // 0..1, scrolls the dashes
  final Color color;

  const VerticalLane({super.key, this.progress = 0, this.color = AppColors.lane});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _VerticalLanePainter(progress: progress, color: color),
      size: Size.infinite,
    );
  }
}

class _VerticalLanePainter extends CustomPainter {
  final double progress;
  final Color color;

  _VerticalLanePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 30.0;
    const gap = 22.0;
    const period = dash + gap;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    // Offset scrolls downward, giving the sense of forward motion.
    double y = (progress * period) - period;
    while (y < size.height) {
      final start = y.clamp(0.0, size.height);
      final end = (y + dash).clamp(0.0, size.height);
      if (end > start) {
        canvas.drawLine(
          Offset(size.width / 2, start),
          Offset(size.width / 2, end),
          paint,
        );
      }
      y += period;
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalLanePainter old) =>
      old.progress != progress;
}

/// Section header: signage eyebrow + optional trailing action.
class SectionHeader extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const SectionHeader(this.label, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(label.toUpperCase(), style: AppTheme.eyebrow()),
          const SizedBox(width: 12),
          const Expanded(child: LaneDivider(dashWidth: 10, gap: 8)),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}
