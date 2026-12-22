import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import 'catalog_api.dart';

/// Ikon per tipe materi (dinormalisasi server: materi/tugas/kuis + varian lama).
IconData materialTypeIcon(String type) {
  switch (type) {
    case 'kuis':
      return Icons.quiz_outlined;
    case 'tugas':
      return Icons.assignment_outlined;
    case 'video':
      return Icons.play_circle_outline;
    case 'audio':
      return Icons.headphones_outlined;
    case 'foto':
      return Icons.image_outlined;
    default:
      return Icons.article_outlined;
  }
}

/// Label tipe materi untuk baris daftar.
String materialTypeLabel(String type) {
  switch (type) {
    case 'kuis':
      return 'Kuis';
    case 'tugas':
      return 'Tugas';
    case 'video':
      return 'Video';
    case 'audio':
      return 'Audio';
    case 'foto':
      return 'Foto';
    default:
      return 'Materi';
  }
}

/// Satu baris materi bersama: target sentuh ≥48dp, status non-warna
/// (ikon + label teks), terkunci menonaktifkan aksi sepenuhnya.
class MaterialTile extends StatelessWidget {
  const MaterialTile({
    super.key,
    required this.material,
    required this.done,
    required this.locked,
    required this.onTap,
    this.lockedReason,
  });

  final TreeMaterial material;
  final bool done;
  final bool locked;
  final VoidCallback onTap;

  /// Alasan terkunci khusus (mis. prasyarat Path) — menggantikan label
  /// status bawaan bila diisi.
  final String? lockedReason;

  String get _statusLabel => done
      ? 'Selesai'
      : locked
          ? (lockedReason ?? 'Terkunci')
          : 'Belum dikerjakan';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
        color: done ? AppColors.successSoft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: AppColors.divider),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: locked ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Semantics(
                    label: 'Status: $_statusLabel',
                    child: Icon(
                      done
                          ? Icons.check_circle
                          : locked
                              ? Icons.lock_outline
                              : materialTypeIcon(material.type),
                      color: done
                          ? AppColors.success
                          : locked
                              ? AppColors.muted
                              : colorScheme.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(material.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body.copyWith(
                                fontWeight: FontWeight.w600,
                                color: locked
                                    ? AppColors.muted
                                    : AppColors.ink)),
                        const SizedBox(height: 2),
                        Text(
                            '${materialTypeLabel(material.type)} · $_statusLabel',
                            style:
                                AppText.small.copyWith(color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Icon(
                    locked ? Icons.lock_outline : Icons.chevron_right,
                    color: AppColors.muted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
