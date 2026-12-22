import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Progress bar standar portal peserta (0.0–1.0), dengan label persen
/// opsional dan semantik aksesibel. Dipakai CourseCard, kartu lanjut
/// belajar, kartu metrik, dan section modul.
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({
    super.key,
    required this.value,
    this.label,
    this.semanticsLabel,
    this.showPercent = false,
    this.minHeight = 8,
  });

  /// Nilai 0.0–1.0 (di-clamp).
  final double value;
  final String? label;
  final String? semanticsLabel;
  final bool showPercent;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null || showPercent)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (label != null)
                Expanded(child: Text(label!, style: AppText.small)),
              if (showPercent)
                Text('${(v * 100).round()}%',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary)),
            ],
          ),
        if (label != null || showPercent) const SizedBox(height: AppSpacing.xs),
        Semantics(
          label: semanticsLabel ??
              (showPercent ? '${label ?? 'Progres'} ${(v * 100).round()} persen' : null),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: v,
              minHeight: minHeight,
              backgroundColor: AppColors.primarySoft,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.primaryContainer),
            ),
          ),
        ),
      ],
    );
  }
}
