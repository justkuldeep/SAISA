import 'package:flutter/material.dart';
import 'package:percent_indicator/percent_indicator.dart';
import '../core/theme/app_theme.dart';

class AttendanceRing extends StatelessWidget {
  final int percentage;
  final String label;
  final double size;
  final double lineWidth;

  const AttendanceRing({
    super.key,
    required this.percentage,
    required this.label,
    this.size = 120,
    this.lineWidth = 10,
  });

  Color get _color {
    if (percentage >= 75) return AppTheme.success;
    if (percentage >= 60) return AppTheme.warning;
    return AppTheme.error;
  }

  @override
  Widget build(BuildContext context) {
    return CircularPercentIndicator(
      radius: size / 2,
      lineWidth: lineWidth,
      percent: (percentage / 100).clamp(0.0, 1.0),
      center: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$percentage%',
            style: TextStyle(
              color: _color,
              fontSize: size * 0.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.textMuted,
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
      progressColor: _color,
      backgroundColor: _color.withOpacity(0.15),
      circularStrokeCap: CircularStrokeCap.round,
      animation: true,
      animationDuration: 800,
    );
  }
}
