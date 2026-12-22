import 'package:flutter/material.dart';

import '../../widgets/app_progress_bar.dart';
import '../../theme/app_tokens.dart';
import 'catalog_api.dart';
import 'material_tile.dart';

/// Satu section modul bersama: judul + progres modul + daftar materi
/// langsung. Dipakai detail course mandiri maupun dari Learning Path.
///
/// Kunci sekuensial modul+materi (K-07 revisi): materi terkunci bila
/// [lockedIds] memuatnya (dihitung pemanggil dari urutan global kursus),
/// atau seluruh modul terkunci oleh [pathLocked] (prasyarat DAG Path).
class ModuleSection extends StatelessWidget {
  const ModuleSection({
    super.key,
    required this.module,
    required this.doneIds,
    required this.onOpenMaterial,
    this.moduleCertEligible = false,
    this.pathLocked = false,
    this.lockedIds = const {},
    this.initiallyExpanded = false,
  });

  final TreeModule module;
  final Set<String> doneIds;

  /// Id materi yang terkunci oleh urutan global kursus (modul+materi).
  final Set<String> lockedIds;
  final void Function(TreeModule module, TreeMaterial material) onOpenMaterial;
  final bool moduleCertEligible;
  final bool pathLocked;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final allMats = module.materials;
    final doneCount = allMats.where((m) => doneIds.contains(m.id)).length;
    final progress = allMats.isEmpty ? 0.0 : doneCount / allMats.length;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
        title: Text(module.title,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppProgressBar(
                value: progress,
                label: '$doneCount/${allMats.length} selesai',
                semanticsLabel:
                    'Progres modul ${(progress * 100).round()} persen',
                minHeight: 6,
              ),
              if (moduleCertEligible) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_outlined,
                        size: 14, color: AppColors.primary),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        'Modul tuntas — sertifikat terbit saat seluruh modul tuntas',
                        style: AppText.small.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        children: [
          if (pathLocked)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xs),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Selesaikan course prasyarat di Learning Path untuk membuka materi ini.',
                  style: AppText.small,
                ),
              ),
            ),
          for (final mat in allMats)
            MaterialTile(
              material: mat,
              done: doneIds.contains(mat.id),
              locked: pathLocked || lockedIds.contains(mat.id),
              lockedReason:
                  pathLocked ? 'Terkunci — prasyarat Path' : null,
              onTap: () => onOpenMaterial(module, mat),
            ),
        ],
      ),
    );
  }
}
