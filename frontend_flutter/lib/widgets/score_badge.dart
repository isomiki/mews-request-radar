import 'package:flutter/material.dart';
import '../models/request.dart';
import '../utils/labels.dart';

class ScoreBadge extends StatelessWidget {
  final int? score;
  final Label label;
  final bool dim;

  const ScoreBadge({
    super.key,
    required this.score,
    required this.label,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = labelStyle(label);
    final bg = dim ? s.background.withValues(alpha: 0.45) : s.background;
    final fg = s.foreground;
    final scoreText = score == null ? '\u2014' : score!.toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            scoreText,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label.text,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 11,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String status;
  final bool dim;

  const StatusBadge({super.key, required this.status, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final s = statusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: dim ? s.background.withValues(alpha: 0.45) : s.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: s.foreground,
          fontWeight: FontWeight.w700,
          fontSize: 11,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
