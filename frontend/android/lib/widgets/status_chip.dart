import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Chip status kecil berikon (dipakai pendapatan, promo, sertifikat,
/// penilaian). Warna mengikuti semantik status; label selalu teks.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.tone = StatusTone.neutral});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      StatusTone.success => (AppColors.successSoft, AppColors.success),
      StatusTone.warning => (AppColors.warningSoft, AppColors.warning),
      StatusTone.danger => (AppColors.roseSoft, AppColors.rose),
      StatusTone.info => (AppColors.primarySoft, AppColors.primary),
      StatusTone.neutral => (AppColors.primarySoft, AppColors.inkSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

enum StatusTone { success, warning, danger, info, neutral }

/// Peta status penarikan/pendapatan ke tone chip.
StatusTone payoutTone(String status) => switch (status) {
      'berhasil' => StatusTone.success,
      'diajukan' => StatusTone.warning,
      'diproses' => StatusTone.info,
      'ditolak' => StatusTone.danger,
      _ => StatusTone.neutral,
    };

/// Peta status pengajuan promo ke tone chip.
StatusTone proposalTone(String status) => switch (status) {
      'approved' => StatusTone.success,
      'rejected' => StatusTone.danger,
      'pending' => StatusTone.warning,
      _ => StatusTone.neutral,
    };

/// Label Bahasa Indonesia untuk status penarikan.
String payoutStatusLabel(String status) => switch (status) {
      'berhasil' => 'Berhasil',
      'diajukan' => 'Diajukan',
      'diproses' => 'Diproses',
      'ditolak' => 'Ditolak',
      _ => status,
    };

/// Label Bahasa Indonesia untuk status pengajuan promo.
String proposalStatusLabel(String status) => switch (status) {
      'approved' => 'Disetujui',
      'rejected' => 'Ditolak',
      'pending' => 'Menunggu',
      _ => status,
    };
