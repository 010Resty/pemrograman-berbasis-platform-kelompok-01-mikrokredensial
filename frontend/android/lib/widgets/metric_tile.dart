import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Ubin metrik angka+label (pengganti `_mini` yang dulu terduplikasi di
/// dashboard peserta dan Kursus Saya). Memakai Expanded — taruh di dalam Row.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.value,
    required this.label,
    this.color = AppColors.primary,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.divider),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            Text(value,
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: AppSpacing.xs),
            Text(label, textAlign: TextAlign.center, style: AppText.small),
          ],
        ),
      ),
    );
  }
}
