import 'package:flutter/material.dart';

import '../../core/file_url.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_progress_bar.dart';
import 'path_models.dart';

/// Kartu Learning Path bersama (katalog tab Path + section Path Saya).
/// Menampilkan sampul bila ada, judul, harga/gratis, dan progres bila
/// peserta sudah terdaftar ([progress] 0.0–1.0). [badge] untuk status
/// milik ("Path Saya", "Selesai", dst).
class PathCard extends StatelessWidget {
  const PathCard({
    super.key,
    required this.summary,
    required this.onTap,
    this.imageUrl,
    this.progress,
    this.progressLabel,
    this.badge,
  });

  final PathSummary summary;
  final VoidCallback onTap;

  /// URL absolut sampul (resolve di pemanggil via `resolveAvatarUrl`).
  final String? imageUrl;

  /// 0.0–1.0 bila peserta terdaftar.
  final double? progress;
  final String? progressLabel;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cover(),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(badge!,
                                style: AppText.small.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600)),
                          ),
                        if (badge != null)
                          const SizedBox(height: AppSpacing.xs),
                        Text(summary.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink)),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          summary.isFree ? 'GRATIS' : summary.priceLabel,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: summary.isFree
                                  ? AppColors.success
                                  : AppColors.ink),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.muted),
                ],
              ),
              if (progress != null) ...[
                const SizedBox(height: AppSpacing.sm),
                AppProgressBar(
                  value: progress!,
                  label: progressLabel,
                  showPercent: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover() {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: (imageUrl == null || imageUrl!.isEmpty)
          ? const Icon(Icons.route_outlined,
              color: AppColors.primary, size: 32)
          : Image.network(
              imageUrl!,
              fit: BoxFit.cover,
              cacheWidth: 144,
              cacheHeight: 144,
              errorBuilder: (context, err, stack) => const Icon(
                  Icons.route_outlined,
                  color: AppColors.primary,
                  size: 32),
            ),
    );
  }
}

/// Resolusi URL sampul Path relatif backend (helper kecil untuk halaman).
String? pathCoverUrl(String? coverImage, String baseUrl) =>
    resolveAvatarUrl(coverImage, baseUrl);
