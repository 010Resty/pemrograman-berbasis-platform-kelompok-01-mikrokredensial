import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../certificate/certificate_api.dart';
import '../certificate/certificates_page.dart';
import '../learning/progress_api.dart';
import '../path/path_api.dart';
import 'catalog_api.dart';
import 'course_header.dart';
import 'material_page.dart';
import 'module_section.dart';

/// Isi kursus: ringkasan + progres + modul → materi + CTA lanjut.
/// K-07 revisi: kunci sekuensial di modul dan materi (tidak bisa lompat).
/// Konteks Path opsional ([pathId] + [pathEnrollmentId]): bila course ini
/// terkunci oleh prasyarat DAG Path, seluruh materi tampil terkunci dengan
/// alasan, dan progres dikirim dalam konteks Path (gate PATH_LOCKED).
class CourseDetailPage extends StatefulWidget {
  const CourseDetailPage({
    super.key,
    required this.api,
    required this.courseId,
    this.pathId,
    this.pathEnrollmentId,
  });

  final ApiClient api;
  final int courseId;
  final int? pathId;
  final int? pathEnrollmentId;

  @override
  State<CourseDetailPage> createState() => _CourseDetailPageState();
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
  CourseCertStatus? _courseCert;
  bool _claiming = false;
  bool _pathLocked = false;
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
      // Status sertifikat level kursus (satu panggilan).
      final certApi = CertificateApi(widget.api);
      final courseCert = await certApi.courseStatus(widget.courseId);
      // Konteks Path: course terbuka hanya bila DAG mengizinkan.
      var pathLocked = false;
      final pid = widget.pathId;
      final eid = widget.pathEnrollmentId;
      if (pid != null && eid != null) {
        try {
          final ca = await PathApi(widget.api).courseAccess(
              pid, eid, widget.courseId);
          pathLocked = !ca.available;
        } catch (_) {
          // Server tetap menegakkan gate saat aksi belajar; di sini
          // kegagalan cek hanya menunda banner, bukan membuka kunci lokal
          // secara paksa untuk materi yang sudah terkunci urutan sub-nya.
          pathLocked = false;
        }
      }
      if (!mounted) return;
      setState(() {
        _course = detail;
        _tree = tree;
        _done = done;
        _courseCert = courseCert;
        _pathLocked = pathLocked;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Kunci sekuensial global (modul+materi): semua materi setelah materi
  /// belum-selesai pertama dalam urutan kursus terkunci.
  Set<String> get _lockedIds {
    final locked = <String>{};
    var seenUnfinished = false;
    for (final mod in _tree) {
      for (final mat in mod.materials) {
        if (seenUnfinished && !_done.contains(mat.id)) locked.add(mat.id);
        if (!_done.contains(mat.id)) seenUnfinished = true;
      }
    }
    return locked;
  }

  _ResumeTarget? get _resume {
    if (_pathLocked) return null;
    for (final mod in _tree) {
      for (final mat in mod.materials) {
        if (!_done.contains(mat.id)) {
          return _ResumeTarget(mod.id, mat);
        }
      }
    }
    return null;
  }

  Future<void> _openMaterial(String moduleId, TreeMaterial mat) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => MaterialDetailPage(
          api: widget.api,
          courseId: widget.courseId,
          moduleId: moduleId,
          material: mat,
          isDone: _done.contains(mat.id),
          pathEnrollmentId: widget.pathEnrollmentId,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _claimCert() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      await CertificateApi(widget.api)
          .claimCourseCertificate(widget.courseId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sertifikat berhasil diterbitkan.')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resume = _resume;
    final cert = _courseCert;
    final canClaim = cert?.eligible == true && cert?.certificateCode == null;
    final hasCert = cert?.certificateCode != null;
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
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CourseHeader(
                                  course: _course!,
                                  imageUrl: resolveAvatarUrl(
                                      _course!.image, widget.api.baseUrl),
                                ),
                                if (_pathLocked)
                                  const Padding(
                                    padding: EdgeInsets.only(
                                        bottom: AppSpacing.md),
                                    child: _PathLockedBanner(),
                                  ),
                              ],
                            );
                          }
                          final mi = index - 1;
                          final mod = _tree[mi];
                          return ModuleSection(
                            module: mod,
                            doneIds: _done,
                            lockedIds: _lockedIds,
                            moduleCertEligible:
                                _courseCert?.moduleEligible(mod.id) ?? false,
                            pathLocked: _pathLocked,
                            initiallyExpanded: mi == 0,
                            onOpenMaterial: (m, mat) =>
                                _openMaterial(m.id, mat),
                          );
                        },
                      ),
                    ),
      bottomNavigationBar: (!_loading &&
              _error == null &&
              (resume != null || canClaim || hasCert))
          ? SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: canClaim
                    ? FilledButton.icon(
                        onPressed: _claiming ? null : _claimCert,
                        icon: _claiming
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : const Icon(Icons.workspace_premium_outlined,
                                size: 20),
                        label: Text(
                            _claiming ? 'Menerbitkan…' : 'Ambil sertifikat saya'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.lg),
                          ),
                        ),
                      )
                    : hasCert
                        ? FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              AppPageRoute(
                                builder: (_) => CertificatesPage(
                                    api: widget.api),
                              ),
                            ),
                            icon: const Icon(Icons.verified, size: 20),
                            label: const Text('Sertifikat terbit — lihat'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                              ),
                            ),
                          )
                        : FilledButton.icon(
                            onPressed: () => _openMaterial(
                                resume!.moduleId, resume.material),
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

/// Banner course terkunci prasyarat Path.
class _PathLockedBanner extends StatelessWidget {
  const _PathLockedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline,
              size: 20, color: AppColors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Course ini terkunci di Learning Path — selesaikan course prasyaratnya terlebih dahulu, lalu kembali ke sini.',
              style: AppText.small.copyWith(
                  color: AppColors.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
