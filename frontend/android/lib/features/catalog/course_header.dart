import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import 'catalog_api.dart';

/// Header ringkasan kursus bersama: sampul, chip kategori/harga, judul,
/// deskripsi. Dipakai detail kursus (mandiri maupun dari Learning Path).
class CourseHeader extends StatelessWidget {
  const CourseHeader({super.key, required this.course, required this.imageUrl});

  final CourseDetail course;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CourseCover(imageUrl: imageUrl, title: course.title),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (course.category != null && course.category!.isNotEmpty)
                      CourseChip(
                          icon: Icons.folder_outlined,
                          label: course.category!),
                    CourseChip(
                      icon: course.isFree
                          ? Icons.free_cancellation_outlined
                          : Icons.payments_outlined,
                      label: course.isFree
                          ? 'Gratis'
                          : course.priceLabel.isNotEmpty
                              ? course.priceLabel
                              : 'Berbayar',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(course.title,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold)),
                if (course.description != null &&
                    course.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    course.description!.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sampul kursus 16:9 dengan fallback gradasi + ikon bila tak ada gambar.
class CourseCover extends StatelessWidget {
  const CourseCover({super.key, required this.imageUrl, required this.title});

  final String? imageUrl;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return CourseCoverFallback(title: title);
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, err, stack) =>
            CourseCoverFallback(title: title),
      ),
    );
  }
}

class CourseCoverFallback extends StatelessWidget {
  const CourseCoverFallback({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primary, AppColors.ink],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(Icons.school_outlined,
              size: 56, color: Colors.white.withValues(alpha: 0.85)),
        ),
      ),
    );
  }
}

/// Chip info berikon (kategori, harga, status) — varian pill primarySoft.
class CourseChip extends StatelessWidget {
  const CourseChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(label,
                style: AppText.small.copyWith(
                    color: AppColors.primary, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
