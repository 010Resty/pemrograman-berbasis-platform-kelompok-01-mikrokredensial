import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../certificate/certificate_api.dart';
import '../learning/progress_api.dart';
import 'catalog_api.dart';
import 'material_page.dart';

/// Isi kursus: ringkasan + progres + modul → sub-modul → materi + CTA lanjut.
/// K-07: modul independen; kunci sekuensial hanya di dalam sub-modul yang sama.
class CourseDetailPage extends StatefulWidget {
  const CourseDetailPage({super.key, required this.api, required this.courseId});

  final ApiClient api;
  final int courseId;

  @override
  State<CourseDetailPage> createState() => _CourseDetailPageState();
}

class _ModuleCert {
  _ModuleCert(this.moduleId, this.status);
  final String moduleId;
  final ModuleCertStatus? status;
}

/// Target navigasi "Lanjutkan Belajar": materi pertama yang belum selesai
/// dan tidak terkunci, dalam urutan modul → sub-modul → materi.
class _ResumeTarget {
  _ResumeTarget(this.moduleId, this.material);
  final String moduleId;
  final TreeMaterial material;
}

class _CourseDetailPageState extends State<CourseDetailPage> {
  CourseDetail? _course;
  List<TreeModule> _tree = [];
  Set<String> _done = {};
  List<_ModuleCert> _certs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = CatalogApi(widget.api);
      final results = await Future.wait([
        catalog.detail(widget.courseId),
        catalog.tree(widget.courseId),
        ProgressApi(widget.api).myIds(courseId: widget.courseId),
      ]);
      final detail = results[0] as CourseDetail;
      final tree = results[1] as List<TreeModule>;
      final done = results[2] as Set<String>;
      // Status sertifikat per modul diambil paralel (bukan sekuensial).
      final certApi = CertificateApi(widget.api);
      final certFutures = tree.map((m) async {
        final mid = int.tryParse(m.id);
        final st = mid == null ? null : await certApi.moduleStatus(mid);
        return _ModuleCert(m.id, st);
      });
      final certs = await Future.wait(certFutures);
      if (!mounted) return;
      setState(() {
        _course = detail;
        _tree = tree;
        _done = done;
        _certs = certs;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _locked(List<TreeMaterial> mats, int index) {
    for (var i = 0; i < index; i++) {
      if (!_done.contains(mats[i].id)) return true;
    }
    return false;
  }

  int _doneCount(List<TreeMaterial> mats) =>
      mats.where((m) => _done.contains(m.id)).length;

  _ResumeTarget? get _resume {
    for (final mod in _tree) {
      for (final sub in mod.subModules) {
        for (var i = 0; i < sub.materials.length; i++) {
          final mat = sub.materials[i];
          if (!_done.contains(mat.id) && !_locked(sub.materials, i)) {
            return _ResumeTarget(mod.id, mat);
          }
        }
      }
    }
    return null;
  }

  Future<void> _openMaterial(String moduleId, TreeMaterial mat) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MaterialDetailPage(
          api: widget.api,
          courseId: widget.courseId,
          moduleId: moduleId,
          material: mat,
          isDone: _done.contains(mat.id),
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final resume = _resume;
    return Scaffold(
      appBar: AppBar(title: Text(_course?.title ?? 'Kursus')),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : _tree.isEmpty
                  ? StateViews.empty('Belum ada materi',
                      'Kurikulum kursus ini belum diterbitkan. Tarik ke bawah untuk memuat ulang.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md +
                              MediaQuery.of(context).padding.bottom +
                              AppSpacing.sm,
                        ),
                        itemCount: _tree.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return _Header(
                              course: _course!,
                              imageUrl: resolveAvatarUrl(
                                  _course!.image, widget.api.baseUrl),
                            );
                          }
                          final mi = index - 1;
                          final mod = _tree[mi];
                          final cert = _certs
                              .where((c) => c.moduleId == mod.id)
                              .map((c) => c.status)
                              .firstOrNull;
                          final allMats = mod.subModules
                              .expand((s) => s.materials)
                              .toList();
                          final doneCount = _doneCount(allMats);
                          final progress = allMats.isEmpty
                              ? 0.0
                              : doneCount / allMats.length;
                          return Card(
                            margin: const EdgeInsets.only(
                                bottom: AppSpacing.md),
                            child: ExpansionTile(
                              initiallyExpanded: mi == 0,
                              tilePadding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.xs),
                              childrenPadding:
                                  const EdgeInsets.only(bottom: AppSpacing.sm),
                              title: Text(mod.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(
                                    top: AppSpacing.xs),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '$doneCount/${allMats.length} selesai'),
                                    const SizedBox(height: AppSpacing.xs),
                                    Semantics(
                                      label:
                                          'Progres modul ${(progress * 100).round()} persen',
                                      value:
                                          '$doneCount dari ${allMats.length} materi selesai',
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                        child: LinearProgressIndicator(
                                          value: progress,
                                          minHeight: 6,
                                          backgroundColor:
                                              AppColors.divider,
                                        ),
                                      ),
                                    ),
                                    if (cert != null && cert.eligible) ...[
                                      const SizedBox(
                                          height: AppSpacing.xs),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                              Icons.verified_outlined,
                                              size: 14,
                                              color: AppColors.primary),
                                          const SizedBox(
                                              width: AppSpacing.xs),
                                          Flexible(
                                            child: Text(
                                              'Memenuhi syarat sertifikat',
                                              style: AppText.small.copyWith(
                                                  color: AppColors.primary,
                                                  fontWeight:
                                                      FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              children: [
                                for (final sub in mod.subModules) ...[
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        AppSpacing.sm,
                                        AppSpacing.md,
                                        AppSpacing.xs),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(sub.title,
                                          style: const TextStyle(
                                              fontWeight:
                                                  FontWeight.w600)),
                                    ),
                                  ),
                                  for (var i = 0;
                                      i < sub.materials.length;
                                      i++)
                                    _MaterialTile(
                                      material: sub.materials[i],
                                      done: _done.contains(
                                          sub.materials[i].id),
                                      locked: _locked(sub.materials, i),
                                      onTap: () => _openMaterial(
                                          mod.id, sub.materials[i]),
                                    ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
      bottomNavigationBar: (!_loading && _error == null && resume != null)
          ? SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: FilledButton.icon(
                  onPressed: () =>
                      _openMaterial(resume.moduleId, resume.material),
                  icon: const Icon(Icons.play_arrow, size: 20),
                  label: const Text('Lanjutkan Belajar'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

/// Header ringkasan kursus: sampul, judul, chip, deskripsi, progres total.
class _Header extends StatelessWidget {
  const _Header({required this.course, required this.imageUrl});

  final CourseDetail course;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    // Jumlah total dihitung pemanggil? Header mandiri: tampilkan info kursus.
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Cover(imageUrl: imageUrl, title: course.title),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _Chip(
                        icon: Icons.signal_cellular_alt_outlined,
                        label: course.level),
                    if (course.category != null &&
                        course.category!.isNotEmpty)
                      _Chip(
                          icon: Icons.folder_outlined,
                          label: course.category!),
                    _Chip(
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

class _Cover extends StatelessWidget {
  const _Cover({required this.imageUrl, required this.title});

  final String? imageUrl;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _CoverFallback(title: title);
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, err, stack) =>
            _CoverFallback(title: title),
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.title});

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

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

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
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// Satu baris materi: target sentuh ≥48dp, status non-warna (ikon + label),
/// terkunci menonaktifkan aksi (tanpa jalur khusus gestur).
class _MaterialTile extends StatelessWidget {
  const _MaterialTile({
    required this.material,
    required this.done,
    required this.locked,
    required this.onTap,
  });

  final TreeMaterial material;
  final bool done;
  final bool locked;
  final VoidCallback onTap;

  String get _statusLabel =>
      done ? 'Selesai' : locked ? 'Terkunci' : 'Belum dikerjakan';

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
                              : _iconFor(material.type),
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
                            '${_typeLabel(material.type)} · $_statusLabel',
                            style: AppText.small
                                .copyWith(color: AppColors.muted)),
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

IconData _iconFor(String type) {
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

String _typeLabel(String type) {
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
