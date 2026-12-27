import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_page_route.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../catalog/catalog_api.dart';
import 'instructor_api.dart';
import 'instructor_course_form_page.dart';
import 'instructor_material_form_page.dart';

/// Kursus yang saya ampu → struktur modul → materi (pratinjau struktur),
/// plus panel pengajuan penerbitan untuk kursus draft (paritas web
/// `CoursePublishPanel`: minta diterbitkan / ajukan ulang / status antrean).
class InstructorCoursesPage extends StatefulWidget {
  const InstructorCoursesPage({super.key, required this.api, this.showAppBar = true});

  final ApiClient api;
  final bool showAppBar;

  @override
  State<InstructorCoursesPage> createState() => _InstructorCoursesPageState();
}

class _InstructorCoursesPageState extends State<InstructorCoursesPage> {
  List<InstructorCourse> _courses = [];
  bool _loading = true;
  String? _error;
  int? _openCourseId;
  List<TreeModule> _tree = [];
  bool _treeLoading = false;
  List<InstructorPublishRequest> _publishRequests = [];
  final Map<int, TextEditingController> _noteControllers = {};
  final Map<int, String> _publishErrors = {};
  final Set<int> _publishBusy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final ctrl in _noteControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  TextEditingController _noteCtrl(int courseId) =>
      _noteControllers.putIfAbsent(courseId, TextEditingController.new);

  /// Riwayat pengajuan penerbitanku; keputusan yang belum dibaca
  /// langsung ditandai dibaca (cermin panel web) lalu dimuat ulang.
  /// Gagal muat tidak menggagalkan daftar kursus — tombol ajukan tetap
  /// menampilkan pesan backend apa adanya (mis. 409 bila sudah pending).
  Future<void> _loadPublishRequests() async {
    try {
      var rows = await InstructorApi(widget.api).myPublishRequests();
      final hasUnseenDecision = rows.any(
        (r) => r.status != 'pending' && r.seenAt == null,
      );
      if (hasUnseenDecision) {
        await InstructorApi(widget.api).markPublishRequestsSeen();
        rows = await InstructorApi(widget.api).myPublishRequests();
      }
      if (!mounted) return;
      setState(() => _publishRequests = rows);
    } catch (_) {
      // Biarkan daftar pengajuan terakhir/kosong; form tetap bisa dipakai.
    }
  }

  InstructorPublishRequest? _latestPublishFor(int courseId) {
    InstructorPublishRequest? best;
    for (final r in _publishRequests) {
      if (r.courseId == courseId && (best == null || r.id > best.id)) {
        best = r;
      }
    }
    return best;
  }

  Future<void> _submitPublishRequest(InstructorCourse c) async {
    final trimmed = _noteCtrl(c.id).text.trim();
    if (trimmed.isNotEmpty && trimmed.length < 3) {
      setState(() => _publishErrors[c.id] =
          'Catatan minimal 3 karakter (atau kosongkan).');
      return;
    }
    setState(() {
      _publishBusy.add(c.id);
      _publishErrors.remove(c.id);
    });
    try {
      await InstructorApi(widget.api).requestCoursePublish(
        c.id,
        note: trimmed.isEmpty ? null : trimmed,
      );
      if (!mounted) return;
      _noteCtrl(c.id).clear();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pengajuan terkirim, menunggu persetujuan admin.')));
      await _loadPublishRequests();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _publishErrors[c.id] = e.message);
    } finally {
      if (mounted) setState(() => _publishBusy.remove(c.id));
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await InstructorApi(widget.api).myCourses();
      if (!mounted) return;
      setState(() => _courses = rows);
      await _loadPublishRequests();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(int courseId) async {
    setState(() {
      _openCourseId = courseId;
      _treeLoading = true;
      _tree = [];
    });
    try {
      final tree = await CatalogApi(widget.api).tree(courseId);
      if (!mounted) return;
      setState(() => _tree = tree);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _treeLoading = false);
    }
  }

  String _statusLabel(InstructorCourse c) => switch (c.status) {
        'published' => 'Terbit',
        'archived' => 'Diarsipkan',
        'draft' => 'Draf',
        _ => c.status ?? '—',
      };

  StatusTone _statusTone(InstructorCourse c) => switch (c.status) {
        'published' => StatusTone.success,
        'archived' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  /// Panel pengajuan penerbitan — hanya untuk kursus draft, cermin
  /// `CoursePublishPanel.svelte` di web.
  Widget _publishPanel(InstructorCourse c) {
    if (c.status != 'draft') return const SizedBox.shrink();
    final latest = _latestPublishFor(c.id);
    final busy = _publishBusy.contains(c.id);
    final error = _publishErrors[c.id];

    Widget shell({
      required Color bg,
      required IconData icon,
      required Color iconColor,
      required String title,
      required String body,
      String? noteLine,
      bool showForm = false,
      String buttonLabel = 'Minta diterbitkan',
    }) {
      return Container(
        margin: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(body, style: AppText.caption),
            if (noteLine != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(noteLine, style: AppText.small),
            ],
            if (showForm) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _noteCtrl(c.id),
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Catatan untuk admin (opsional)',
                  hintText:
                      'cth. 5 modul + kuis sudah lengkap, siap direview.',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(error,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.rose)),
              ],
              const SizedBox(height: AppSpacing.sm),
              FilledButton.icon(
                onPressed: busy ? null : () => _submitPublishRequest(c),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.rocket_launch_outlined, size: 18),
                label: Text(busy ? 'Mengirim…' : buttonLabel),
              ),
            ],
          ],
        ),
      );
    }

    if (latest?.status == 'pending') {
      return shell(
        bg: AppColors.warningSoft,
        icon: Icons.hourglass_top_outlined,
        iconColor: AppColors.warning,
        title: 'Menunggu persetujuan admin',
        body:
            'Pengajuanmu sedang antre. Kursus terbit otomatis begitu admin menyetujui.',
        noteLine: latest!.note != null ? 'Catatanmu: “${latest.note}”' : null,
      );
    }
    if (latest?.status == 'rejected') {
      return shell(
        bg: AppColors.roseSoft,
        icon: Icons.cancel_outlined,
        iconColor: AppColors.rose,
        title: 'Pengajuan ditolak admin',
        body: 'Perbaiki kursusmu, lalu ajukan ulang di bawah.',
        noteLine: latest!.decidedNote != null
            ? 'Alasan: “${latest.decidedNote}”'
            : null,
        showForm: true,
        buttonLabel: 'Ajukan ulang',
      );
    }
    return shell(
      bg: AppColors.primarySoft,
      icon: Icons.rocket_launch_outlined,
      iconColor: AppColors.primary,
      title: 'Siap diterbitkan?',
      body:
          'Materi sudah lengkap? Minta admin menerbitkan kursus ini. Kursus terbit otomatis begitu disetujui.',
      showForm: true,
    );
  }

  Widget _cover(InstructorCourse c) {
    final url = resolveAvatarUrl(c.image, widget.api.baseUrl);
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? const Icon(Icons.school_outlined,
              color: AppColors.primary, size: 30)
          : Image.network(
              url,
              fit: BoxFit.cover,
              cacheWidth: 128,
              cacheHeight: 128,
              errorBuilder: (context, err, stack) => const Icon(
                  Icons.school_outlined,
                  color: AppColors.primary,
                  size: 30),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = _loading
        ? StateViews.loading()
        : _error != null
            ? StateViews.error(_error!, _load)
            : _courses.isEmpty
                ? StateViews.empty('Belum ada kursus',
                    'Anda belum tercatat sebagai pengampu kursus apa pun.')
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
                      itemCount: _courses.length,
                      itemBuilder: (context, i) {
                        final c = _courses[i];
                        final open = _openCourseId == c.id;
                        return Card(
                          margin:
                              const EdgeInsets.only(bottom: AppSpacing.md),
                          clipBehavior: Clip.antiAlias,
                          child: ExpansionTile(
                            key: ValueKey(c.id),
                            initiallyExpanded: false,
                            onExpansionChanged: (v) {
                              if (v) {
                                _open(c.id);
                              } else {
                                setState(() => _openCourseId = null);
                              }
                            },
                            leading: _cover(c),
                            title: Text(c.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            subtitle: Padding(
                              padding:
                                  const EdgeInsets.only(top: AppSpacing.xs),
                              child: Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  StatusChip(
                                      label: _statusLabel(c),
                                      tone: _statusTone(c)),
                                  StatusChip(
                                      label: '${c.studentCount} peserta'),
                                  if (c.pendingCount > 0)
                                    StatusChip(
                                        label:
                                            '${c.pendingCount} menunggu dinilai',
                                        tone: StatusTone.warning),
                                  if (c.category != null &&
                                      c.category!.isNotEmpty)
                                    StatusChip(label: c.category!),
                                ],
                              ),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    await Navigator.of(context).push(
                                      AppPageRoute(
                                        builder: (_) =>
                                            InstructorCourseFormPage(
                                                api: widget.api, course: c),
                                      ),
                                    );
                                    if (mounted && _openCourseId == c.id) {
                                      await _open(c.id);
                                    }
                                  },
                                  icon: const Icon(Icons.list_alt_outlined,
                                      size: 18),
                                  label: const Text('Kelola kurikulum'),
                                ),
                              ),
                              _publishPanel(c),
                              if (open && _treeLoading)
                                const Padding(
                                  padding: EdgeInsets.all(AppSpacing.lg),
                                  child: CircularProgressIndicator(),
                                )
                              else if (open)
                                for (final m in _tree)
                                  ExpansionTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.md),
                                    ),
                                    title: Text(
                                        '${m.title} · ${m.materials.length} materi'),
                                    children: [
                                      for (final mat in m.materials)
                                        ListTile(
                                          dense: true,
                                          title: Text(mat.title,
                                              maxLines: 2,
                                              overflow:
                                                  TextOverflow.ellipsis),
                                          subtitle: Text(mat.type,
                                              style: AppText.small),
                                          trailing: const Icon(
                                              Icons.edit_outlined,
                                              size: 18,
                                              color: AppColors.muted),
                                          onTap: () async {
                                            final moduleId =
                                                int.tryParse(m.id);
                                            final materialId =
                                                int.tryParse(mat.id);
                                            if (moduleId == null ||
                                                materialId == null) {
                                              return;
                                            }
                                            final changed =
                                                await Navigator.of(context)
                                                    .push<bool>(
                                              AppPageRoute(
                                                builder: (_) =>
                                                    InstructorMaterialFormPage(
                                                  api: widget.api,
                                                  moduleId: moduleId,
                                                  materialId: materialId,
                                                  courseTitle: c.title,
                                                  moduleTitle: m.title,
                                                ),
                                              ),
                                            );
                                            if (changed == true &&
                                                mounted &&
                                                _openCourseId == c.id) {
                                              await _open(c.id);
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
    if (widget.showAppBar) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kursusku (Instruktur)')),
        body: body,
      );
    }
    return body;
  }
}
