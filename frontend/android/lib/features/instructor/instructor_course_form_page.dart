import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_page_route.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import 'instructor_api.dart';
import 'instructor_material_form_page.dart';

/// Kelola kurikulum kursus yang diampu (authoring instruktur Android).
///
/// Backend membatasi: `POST /courses` dan `PATCH /courses/:id` hanya
/// admin (`course.routes.ts`: `requireRole("admin")`; kontrak API §3 —
/// guru 403, "tambah kursus hak admin", "ubah isi via modul/materi"),
/// sedangkan tulis kurikulum (`/courses/:id/modules`,
/// `/modules/*`, `/materials/*`) untuk teacher/admin pengelola kursus.
/// Halaman ini karena itu TIDAK membuat formulir kursus yang selalu
/// 403: info kursus ditampilkan hanya-baca (dikelola admin), dan yang
/// bisa diubah instruktur adalah modul + materi di dalamnya — persis
/// perilaku web instruktur ("Kursus dibuat oleh admin; tugasmu
/// mengelola materi di dalamnya").
class InstructorCourseFormPage extends StatefulWidget {
  const InstructorCourseFormPage({
    super.key,
    required this.api,
    required this.course,
  });

  final ApiClient api;
  final InstructorCourse course;

  @override
  State<InstructorCourseFormPage> createState() =>
      _InstructorCourseFormPageState();
}

class _InstructorCourseFormPageState extends State<InstructorCourseFormPage> {
  List<CurriculumModule> _modules = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  InstructorApi get _inst => InstructorApi(widget.api);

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
      final modules = await _inst.modules(widget.course.id);
      final withMaterials = await Future.wait([
        for (final m in modules)
          _inst.moduleMaterials(m.id).then((mats) => m.copyWith(materials: mats)),
      ]);
      if (!mounted) return;
      setState(() => _modules = withMaterials);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(String? status) => switch (status) {
        'published' => 'Terbit',
        'archived' => 'Diarsipkan',
        'draft' => 'Draf',
        _ => status ?? '—',
      };

  StatusTone _statusTone(String? status) => switch (status) {
        'published' => StatusTone.success,
        'archived' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  String _moduleTypeLabel(String type) => switch (type) {
        'tugas' => 'Modul tugas',
        'kuis' => 'Modul kuis',
        _ => 'Modul materi',
      };

  String _materialTypeLabel(String type) => switch (type) {
        'kuis' => 'Kuis',
        'tugas' => 'Tugas',
        'foto' => 'Foto',
        'audio' => 'Audio',
        'video' => 'Video',
        'bacaan' => 'Bacaan',
        _ => 'Materi',
      };

  /// Tambah/ubah posisi semua modul sesuai urutan daftar
  /// (web `move` mendaftarkan ulang `position: i` untuk semua modul).
  Future<void> _renumberModules() async {
    for (var i = 0; i < _modules.length; i++) {
      await _inst.updateModule(_modules[i].id, position: i);
    }
  }

  /// Tambah/ubah posisi semua materi dalam satu modul
  /// (web `renumberMaterials`).
  Future<void> _renumberMaterials(CurriculumModule module) async {
    for (var i = 0; i < module.materials.length; i++) {
      await _inst.patchMaterial(module.materials[i].id, {'position': i});
    }
  }

  Future<void> _showSnack(String message) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addOrEditModule({CurriculumModule? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var type = existing?.type ?? 'materi';
    String? dialogError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Modul' : 'Ubah Modul'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  maxLength: 255,
                  decoration: const InputDecoration(
                    labelText: 'Judul modul',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  maxLength: 5000,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi (opsional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Jenis modul',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: type,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'materi', child: Text('Materi')),
                        DropdownMenuItem(value: 'tugas', child: Text('Tugas')),
                        DropdownMenuItem(value: 'kuis', child: Text('Kuis')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => type = v);
                      },
                    ),
                  ),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(dialogError!,
                      style: const TextStyle(
                          color: AppColors.rose, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                if (title.length < 3 || title.length > 255) {
                  setDialogState(() => dialogError =
                      'Judul modul 3–255 karakter (aturan server).');
                  return;
                }
                final description = descCtrl.text.trim();
                try {
                  if (existing == null) {
                    await _inst.createModule(
                      widget.course.id,
                      title: title,
                      description: description.isEmpty ? null : description,
                      type: type,
                      position: _modules.length,
                    );
                  } else {
                    await _inst.updateModule(
                      existing.id,
                      title: title,
                      description: description.isEmpty ? null : description,
                      type: type,
                    );
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } on ApiException catch (e) {
                  setDialogState(() => dialogError = e.message);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    if (saved == true) {
      await _load();
      await _showSnack(existing == null ? 'Modul ditambahkan.' : 'Modul tersimpan.');
    }
  }

  Future<void> _deleteModule(CurriculumModule module) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus modul?',
      message:
          '“${module.title}” beserta ${module.materials.length} materi di dalamnya akan dihapus dari server. Tindakan ini tidak bisa dibatalkan.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _inst.deleteModule(module.id);
      await _renumberModulesAfterDelete();
      if (!mounted) return;
      await _showSnack('Modul dihapus.');
      await _load();
    } on ApiException catch (e) {
      await _showSnack(e.message);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renumberModulesAfterDelete() async {
    // Daftar lokal masih memuat modul terhapus sampai _load(); nomor
    // urut ulang hanya bermakna setelah muat ulang, jadi cukup muat
    // ulang lalu daftarkan ulang posisi dari data server.
    final fresh = await _inst.modules(widget.course.id);
    for (var i = 0; i < fresh.length; i++) {
      if (fresh[i].position != i) {
        await _inst.updateModule(fresh[i].id, position: i);
      }
    }
  }

  Future<void> _moveModule(int index, int dir) async {
    final target = index + dir;
    if (target < 0 || target >= _modules.length || _busy) return;
    setState(() => _busy = true);
    try {
      setState(() {
        final tmp = _modules[index];
        _modules[index] = _modules[target];
        _modules[target] = tmp;
      });
      await _renumberModules();
      await _showSnack('Modul dipindah ke posisi ${target + 1}.');
    } on ApiException catch (e) {
      await _showSnack(e.message);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openMaterialForm({
    required CurriculumModule module,
    CurriculumMaterial? material,
  }) async {
    final result = await Navigator.of(context).push<bool>(
      AppPageRoute(
        builder: (_) => InstructorMaterialFormPage(
          api: widget.api,
          moduleId: module.id,
          materialId: material?.id,
          courseTitle: widget.course.title,
          moduleTitle: module.title,
          position: material == null ? module.materials.length : null,
        ),
      ),
    );
    if (result == true && mounted) {
      await _load();
    }
  }

  Future<void> _deleteMaterial(
    CurriculumModule module,
    CurriculumMaterial material,
  ) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus materi?',
      message:
          '“${material.title}” akan dihapus dari server. Tindakan ini tidak bisa dibatalkan.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _inst.deleteMaterial(material.id);
      if (!mounted) return;
      await _showSnack('Materi dihapus.');
      await _load();
    } on ApiException catch (e) {
      await _showSnack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _moveMaterial(
    CurriculumModule module,
    int index,
    int dir,
  ) async {
    final target = index + dir;
    if (target < 0 || target >= module.materials.length || _busy) return;
    setState(() => _busy = true);
    try {
      final mats = [...module.materials];
      final tmp = mats[index];
      mats[index] = mats[target];
      mats[target] = tmp;
      setState(() {
        final mi = _modules.indexWhere((m) => m.id == module.id);
        if (mi >= 0) _modules[mi] = _modules[mi].copyWith(materials: mats);
      });
      await _renumberMaterials(module.copyWith(materials: mats));
      await _showSnack('Materi dipindah ke posisi ${target + 1}.');
    } on ApiException catch (e) {
      await _showSnack(e.message);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _infoCard() {
    final c = widget.course;
    final coverUrl = resolveAvatarUrl(c.image, widget.api.baseUrl);
    final totalMaterials =
        _modules.fold<int>(0, (n, m) => n + m.materials.length);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (coverUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Image.network(
                      coverUrl,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      cacheWidth: 128,
                      errorBuilder: (_, _, _) => Container(
                        width: 64,
                        height: 64,
                        color: AppColors.primarySoft,
                        child: const Icon(Icons.school_outlined,
                            color: AppColors.primary),
                      ),
                    ),
                  ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.title, style: AppText.title),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          StatusChip(
                              label: _statusLabel(c.status),
                              tone: _statusTone(c.status)),
                          if (c.category != null && c.category!.isNotEmpty)
                            StatusChip(label: c.category!),
                          if (c.priceLabel != null && c.priceLabel!.isNotEmpty)
                            StatusChip(label: c.priceLabel!),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (c.description != null && c.description!.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(c.description!.trim(), style: AppText.caption),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${_modules.length} modul · $totalMaterials materi · ${c.studentCount} peserta',
              style: AppText.small,
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: const Text(
                'Judul, kategori, harga, dan status kursus dikelola admin — '
                'perubahan info kursus bukan kewenangan instruktur. Di sini '
                'Anda menyusun modul dan materi kursus yang diampu.',
                style: AppText.caption,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _moduleActions(int index, CurriculumModule module) {
    Widget action(String label, VoidCallback? onPressed,
        {bool danger = false}) {
      return TextButton(
        onPressed: _busy ? null : onPressed,
        style: danger
            ? TextButton.styleFrom(foregroundColor: AppColors.rose)
            : null,
        child: Text(label),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.xs,
        children: [
          action('Tambah materi', () => _openMaterialForm(module: module)),
          action('Ubah modul', () => _addOrEditModule(existing: module)),
          action(
            'Pindah ke atas',
            index == 0 ? null : () => _moveModule(index, -1),
          ),
          action(
            'Pindah ke bawah',
            index == _modules.length - 1 ? null : () => _moveModule(index, 1),
          ),
          action('Hapus modul', () => _deleteModule(module), danger: true),
        ],
      ),
    );
  }

  Widget _materialRow(CurriculumModule module, int index, CurriculumMaterial mat) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: AppColors.primarySoft,
        child: Text('${index + 1}',
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary)),
      ),
      title: Text(mat.title,
          maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${_materialTypeLabel(mat.type)}'
        '${mat.duration != null && mat.duration!.isNotEmpty ? ' · ${mat.duration}' : ''}',
        style: AppText.small,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Pindah ke atas',
            onPressed: _busy || index == 0
                ? null
                : () => _moveMaterial(module, index, -1),
            icon: const Icon(Icons.arrow_upward, size: 18),
          ),
          IconButton(
            tooltip: 'Pindah ke bawah',
            onPressed: _busy || index == module.materials.length - 1
                ? null
                : () => _moveMaterial(module, index, 1),
            icon: const Icon(Icons.arrow_downward, size: 18),
          ),
          IconButton(
            tooltip: 'Hapus materi',
            onPressed: _busy ? null : () => _deleteMaterial(module, mat),
            icon: const Icon(Icons.delete_outline,
                size: 18, color: AppColors.rose),
          ),
        ],
      ),
      onTap: () => _openMaterialForm(module: module, material: mat),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Kurikulum')),
      body: _loading
          ? StateViews.loading('Memuat kurikulum…')
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: pagePadding(context),
                    children: [
                      _infoCard(),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Kurikulum (${_modules.length} modul)',
                              style: AppText.section,
                            ),
                          ),
                          FilledButton.icon(
                            onPressed:
                                _busy ? null : () => _addOrEditModule(),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Tambah modul'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'Susun modul di bawah; ketuk materi untuk mengubah isinya '
                        '(teks, foto, audio, video, kuis, atau tugas).',
                        style: AppText.small,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (_modules.isEmpty)
                        StateViews.empty(
                          'Belum ada modul',
                          'Tambah modul pertama, lalu isi materinya.',
                          icon: Icons.view_module_outlined,
                        )
                      else
                        for (var i = 0; i < _modules.length; i++) ...[
                          Card(
                            margin:
                                const EdgeInsets.only(bottom: AppSpacing.md),
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              initiallyExpanded: true,
                              title: Text('${i + 1}. ${_modules[i].title}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.bodyStrong),
                              subtitle: Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpacing.xs),
                                child: Wrap(
                                  spacing: AppSpacing.xs,
                                  runSpacing: AppSpacing.xs,
                                  children: [
                                    StatusChip(
                                        label:
                                            _moduleTypeLabel(_modules[i].type)),
                                    StatusChip(
                                        label:
                                            '${_modules[i].materials.length} materi'),
                                  ],
                                ),
                              ),
                              children: [
                                if ((_modules[i].description ?? '').isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        0,
                                        AppSpacing.md,
                                        AppSpacing.sm),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(_modules[i].description!,
                                          style: AppText.small),
                                    ),
                                  ),
                                _moduleActions(i, _modules[i]),
                                if (_modules[i].materials.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        0,
                                        AppSpacing.md,
                                        AppSpacing.md),
                                    child: Text('Belum ada materi di modul ini.',
                                        style: AppText.small),
                                  )
                                else
                                  for (var mi = 0;
                                      mi < _modules[i].materials.length;
                                      mi++)
                                    _materialRow(
                                        _modules[i], mi, _modules[i].materials[mi]),
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
    );
  }
}
