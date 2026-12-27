import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';
import '../catalog/catalog_api.dart';
import '../learning/submission_api.dart';
import '../path/path_api.dart';
import '../path/path_layers.dart';
import '../path/path_models.dart';
import '../path/path_roadmap_view.dart';

/// Learning Path admin: daftar semua status, buat Path (sampul via
/// unggahan langsung), publish/arsip/pulihkan/hapus, dan detail roadmap
/// interaktif (tambah node course).
class AdminPathsPage extends StatefulWidget {
  const AdminPathsPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminPathsPage> createState() => _AdminPathsPageState();
}

class _AdminPathsPageState extends State<AdminPathsPage> {
  List<PathSummary> _paths = [];
  bool _loading = true;
  String? _error;
  final Set<int> _busy = {};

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
      final rows = await PathApi(widget.api).list();
      if (!mounted) return;
      setState(() => _paths = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  StatusTone _tone(String s) => switch (s) {
        'published' => StatusTone.success,
        'archived' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  String _label(String s) => switch (s) {
        'published' => 'Terbit',
        'archived' => 'Arsip',
        _ => 'Draf',
      };

  Future<void> _act(PathSummary p, String action) async {
    setState(() => _busy.add(p.id));
    try {
      final api = PathApi(widget.api);
      switch (action) {
        case 'publish':
          await api.publishPath(p.id);
        case 'archive':
          await api.archivePath(p.id);
        case 'unarchive':
          await api.unarchivePath(p.id);
        case 'delete':
          await api.deletePath(p.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Path "${p.title}" diperbarui.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(p.id));
    }
  }

  Future<void> _confirmDelete(PathSummary p) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus permanen Path?',
      message:
          '“${p.title}” dan seluruh node-nya akan dihapus permanen. Hanya draf/arsip tanpa enrollment yang bisa dihapus.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok == true) _act(p, 'delete');
  }

  Future<void> _confirmArchive(PathSummary p) async {
    final ok = await confirmDialog(
      context,
      title: 'Arsipkan Path?',
      message:
          '“${p.title}” tidak tampil di katalog, tapi progres dan sertifikat peserta tetap utuh.',
      confirmText: 'Ya, arsipkan',
    );
    if (ok == true) _act(p, 'archive');
  }

  Future<void> _confirmUnarchive(PathSummary p) async {
    final ok = await confirmDialog(
      context,
      title: 'Pulihkan Path dari Arsip?',
      message:
          '“${p.title}” kembali menjadi draft dan tidak tampil di katalog peserta sampai diterbitkan ulang. Perubahan struktur setelah ini berlaku juga untuk peserta yang sudah terdaftar.',
      confirmText: 'Ya, pulihkan ke draft',
    );
    if (ok == true) _act(p, 'unarchive');
  }

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final slugCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    XFile? cover;
    var submitting = false;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Learning Path'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul Path'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: slugCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Slug URL',
                    hintText: 'cth. fullstack-web',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Deskripsi (opsional)'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Harga paket (0 = gratis)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: submitting
                      ? null
                      : () async {
                          final picked = await ImagePicker()
                              .pickImage(source: ImageSource.gallery);
                          if (picked != null) {
                            setDialogState(() => cover = picked);
                          }
                        },
                  icon: const Icon(Icons.image_outlined),
                  label: Text(cover == null
                      ? 'Pilih sampul (opsional)'
                      : 'Sampul: ${cover!.name}'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      final slug = slugCtrl.text.trim();
                      if (title.isEmpty || slug.isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Judul dan slug wajib diisi.')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        String? coverUrl;
                        final picked = cover;
                        if (picked != null) {
                          final bytes = await picked.readAsBytes();
                          final up = await SubmissionApi(widget.api).upload(
                            filename: picked.name,
                            mimeType: picked.mimeType ?? 'image/png',
                            kind: 'cover',
                            bytes: bytes,
                          );
                          coverUrl = up.url;
                        }
                        final id = await PathApi(widget.api).createPath(
                          title: title,
                          slug: slug,
                          description:
                              descCtrl.text.trim().isEmpty
                                  ? null
                                  : descCtrl.text.trim(),
                          coverImage: coverUrl,
                          priceNominal: int.tryParse(priceCtrl.text
                                  .replaceAll(RegExp(r'[^0-9]'), '')) ??
                              0,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(id > 0);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Buat Path'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    slugCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
    if (done == true && mounted) await _load();
  }

  Future<void> _openDetail(PathSummary p) async {
    await Navigator.of(context).push(
      AppPageRoute(
          builder: (_) => AdminPathDetailPage(api: widget.api, pathId: p.id)),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Learning Path')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Buat Path'),
      ),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _paths.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Belum ada Path',
                              'Buat Path pertama lewat tombol Buat Path.')
                        ])
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md +
                                MediaQuery.of(context).padding.bottom +
                                72,
                          ),
                          itemCount: _paths.length,
                          itemBuilder: (context, i) {
                            final p = _paths[i];
                            final busy = _busy.contains(p.id);
                            return Card(
                              margin:
                                  const EdgeInsets.only(bottom: AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  InkWell(
                                    onTap: () => _openDetail(p),
                                    child: Padding(
                                      padding: const EdgeInsets.all(AppSpacing.md),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(p.title,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.w800)),
                                                const SizedBox(
                                                    height: AppSpacing.xs),
                                                Text(
                                                    p.isFree
                                                        ? 'GRATIS'
                                                        : p.priceLabel,
                                                    style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: p.isFree
                                                            ? AppColors.success
                                                            : AppColors.ink)),
                                              ],
                                            ),
                                          ),
                                          StatusChip(
                                              label: _label(p.status),
                                              tone: _tone(p.status)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        0,
                                        AppSpacing.md,
                                        AppSpacing.md),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: busy
                                                ? null
                                                : () => _openDetail(p),
                                            icon: const Icon(Icons.route_outlined,
                                                size: 18),
                                            label: const Text('Buka Roadmap'),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        PopupMenuButton<String>(
                                          tooltip: 'Aksi Path',
                                          enabled: !busy,
                                          onSelected: (v) {
                                            if (v == 'delete') {
                                              _confirmDelete(p);
                                            } else if (v == 'archive') {
                                              _confirmArchive(p);
                                            } else if (v == 'unarchive') {
                                              _confirmUnarchive(p);
                                            } else {
                                              _act(p, v);
                                            }
                                          },
                                          itemBuilder: (ctx) => [
                                            if (p.status != 'published')
                                              const PopupMenuItem(
                                                  value: 'publish',
                                                  child: Text('Terbitkan')),
                                            if (p.status == 'published')
                                              const PopupMenuItem(
                                                  value: 'archive',
                                                  child: Text('Arsipkan')),
                                            if (p.status == 'archived')
                                              const PopupMenuItem(
                                                  value: 'unarchive',
                                                  child: Text('Pulihkan ke Draf')),
                                            const PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Hapus permanen',
                                                  style: TextStyle(
                                                      color: AppColors.rose)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

/// Detail Path admin: roadmap analitik (paritas web) + tambah node dengan
/// alur yang sama seperti builder web — intent dulu (lanjutan biasa yang
/// menyisip ke rantai / kursus pilihan / titik gabung), mode buat baru
/// (judul + instruktur searchable + harga + deskripsi) atau pakai yang
/// ada (pemilih kursus searchable), lalu sambungkan relasinya.
class AdminPathDetailPage extends StatefulWidget {
  const AdminPathDetailPage({super.key, required this.api, required this.pathId});

  final ApiClient api;
  final int pathId;

  @override
  State<AdminPathDetailPage> createState() => _AdminPathDetailPageState();
}

class _AdminPathDetailPageState extends State<AdminPathDetailPage> {
  PathDetailData? _detail;
  Map<int, String> _titles = {};
  List<PublicCourse> _pool = [];
  bool _loading = true;
  String? _error;
  bool _busy = false;
  int? _selectedNodeId;
  List<AdminUser> _teachers = [];
  bool _teachersLoaded = false;
  Map<int, List<AdminUser>> _courseTeachers = {};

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
      final results = await Future.wait<dynamic>([
        PathApi(widget.api).detail(widget.pathId),
        CatalogApi(widget.api).list().catchError((_) => <PublicCourse>[]),
      ]);
      if (!mounted) return;
      final pool = results[1] as List<PublicCourse>;
      final detail = results[0] as PathDetailData;
      // Instruktur aktif per course (paritas `refreshTeachers` web) untuk
      // checklist publish + panel instruktur node; gagal muat → kosong.
      final teachers = <int, List<AdminUser>>{};
      final courseIds = detail.nodes.map((n) => n.courseId).toSet();
      await Future.wait(courseIds.map((cid) async {
        try {
          teachers[cid] = await AdminApi(widget.api).courseInstructors(cid);
        } catch (_) {
          teachers[cid] = const [];
        }
      }));
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _pool = pool;
        _courseTeachers = teachers;
        _titles = {for (final c in pool) c.id: c.title};
        if (_selectedNodeId != null &&
            !detail.nodes.any((n) => n.id == _selectedNodeId)) {
          _selectedNodeId = null;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _titleOf(int courseId) => _titles[courseId] ?? 'Course #$courseId';

  List<AdminUser> _teachersOf(int courseId) =>
      _courseTeachers[courseId] ?? const [];

  PublicCourse? _courseOf(int courseId) {
    for (final c in _pool) {
      if (c.id == courseId) return c;
    }
    return null;
  }

  String _optionsLabel(PathDetailData d, int groupId) {
    final titles = d.options
        .where((o) => o.groupId == groupId)
        .map((o) => o.title)
        .join(' · ');
    return titles.isEmpty ? 'Belum ada opsi' : titles;
  }

  PathNode? _nodeById(PathDetailData detail, int id) {
    for (final n in detail.nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Future<List<AdminUser>> _ensureTeachers() async {
    if (_teachersLoaded) return _teachers;
    try {
      _teachers =
          await AdminApi(widget.api).users(role: 'teacher', limit: 200);
    } catch (_) {
      _teachers = [];
    }
    _teachersLoaded = true;
    return _teachers;
  }

  /// Nama pendek node otomatis dari judul (paritas `autoNodeKey` web).
  String _autoNodeKey(String title, List<PathNode> nodes) {
    final words = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .split('-')
        .where((p) => p.isNotEmpty)
        .take(3)
        .join('-');
    var base = words.isEmpty ? 'node' : words;
    if (base.length > 20) base = base.substring(0, 20);
    final used = nodes.map((n) => n.nodeKey.toLowerCase()).toSet();
    var key = base;
    var suffix = 2;
    while (used.contains(key)) {
      key = '$base-${suffix++}';
    }
    return key;
  }

  int? _resolveSplitter(PathDetailData detail, int groupId, PathNode? from) {
    final opts = detail.options.where((o) => o.groupId == groupId).toList();
    if (opts.isNotEmpty) return opts.first.fromNodeId;
    if (from != null) return from.id;
    final starts = detail.nodes.where((n) => n.isStart).toList();
    if (starts.isNotEmpty) return starts.first.id;
    return detail.nodes.isNotEmpty ? detail.nodes.first.id : null;
  }

  Future<void> _connectBranch(
    PathApi api,
    PathDetailData detail,
    int fromId,
    int newNodeId,
    String optionTitle,
  ) async {
    final fromNode = _nodeById(detail, fromId);
    final fromKey = fromNode?.nodeKey ?? 'node';
    var base = 'pilihan-$fromKey'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (base.length > 64) base = base.substring(0, 64);
    var key = base;
    var suffix = 2;
    while (detail.groups.any((g) => g.key == key)) {
      key = '$base-${suffix++}';
    }
    final gid = await api.createBranchGroup(
      widget.pathId,
      key: key,
      title:
          'Pilihan setelah ${fromNode != null ? _titleOf(fromNode.courseId) : fromKey}',
    );
    await api.addPathEdge(
      widget.pathId,
      fromNodeId: fromId,
      toNodeId: newNodeId,
      kind: 'branch',
      dependency: 'ANY',
      branchGroupId: gid,
    );
    await api.createBranchOption(
      widget.pathId,
      gid,
      fromNodeId: fromId,
      entryNodeId: newNodeId,
      title: optionTitle,
    );
  }

  Future<void> _onNodeTap(PathNode node) async {
    setState(() => _selectedNodeId = node.id);
    final detail = _detail;
    if (detail == null) return;
    final isDraft = detail.summary.status == 'draft';
    final nodeOptions =
        detail.options.where((o) => o.entryNodeId == node.id).toList();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_titleOf(node.courseId), style: AppText.section),
              const SizedBox(height: AppSpacing.xs),
              Text(node.isRequired ? 'Wajib diselesaikan' : 'Opsional',
                  style: AppText.small),
              const SizedBox(height: AppSpacing.sm),
              if (isDraft) ...[
                ListTile(
                  leading: const Icon(Icons.add_circle_outline,
                      color: AppColors.primary),
                  title: const Text('Tambah setelah node ini'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _addNode(fromNode: node);
                  },
                ),
                if (nodeOptions.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.call_split,
                        color: Color(0xFF8B5CF6)),
                    title: Text(
                        'Tambah pilihan ke grup “${detail.groups.where((g) => g.id == nodeOptions.first.groupId).map((g) => g.title).firstOrNull ?? ''}”'),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _addNode(
                          fromNode: node,
                          groupId: nodeOptions.first.groupId);
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined,
                      color: AppColors.primary),
                  title: const Text('Ubah node'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _editNode(node);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline,
                      color: AppColors.rose),
                  title: const Text('Hapus node',
                      style: TextStyle(color: AppColors.rose)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _deleteNode(node);
                  },
                ),
              ] else
                const Text(
                  'Struktur dikunci (Path sudah terbit/diarsip) — perubahan hanya lewat Path draf.',
                  style: AppText.small,
                ),
              ListTile(
                leading: const Icon(Icons.person_outline,
                    color: AppColors.primary),
                title: const Text('Kelola instruktur'),
                subtitle: Text(
                    _teachersOf(node.courseId).isEmpty
                        ? 'Belum ada instruktur aktif'
                        : _teachersOf(node.courseId)
                            .map((t) => t.name)
                            .join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _manageInstructor(node);
                },
              ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Tutup'),
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteNode(PathNode node) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus node?',
      message:
          'Node “${_titleOf(node.courseId)}” dihapus beserta relasinya. Course aslinya tidak ikut terhapus; progres peserta pada Course tersebut tetap utuh.',
      confirmText: 'Ya, hapus node',
      danger: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await PathApi(widget.api).removePathNode(widget.pathId, node.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Node “${_titleOf(node.courseId)}” dihapus beserta relasinya.')));
      setState(() => _selectedNodeId = null);
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Ubah info Path (paritas web `handleSaveInfo`): judul ≥10, deskripsi,
  /// URL sampul, harga 0–100000000; slug tidak dapat diubah. Hanya draft.
  Future<void> _editInfo() async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final summary = detail.summary;
    final titleCtrl = TextEditingController(text: summary.title);
    final descCtrl = TextEditingController(text: summary.description ?? '');
    final coverCtrl = TextEditingController(text: summary.coverImage ?? '');
    final priceCtrl = TextEditingController(text: '${summary.priceNominal}');
    var submitting = false;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ubah info Path'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Slug: /${summary.slug} — slug tidak dapat diubah.',
                    style: AppText.small),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Path *',
                    helperText: 'Minimal 10 karakter.',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Deskripsi'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: coverCtrl,
                  decoration: const InputDecoration(
                    labelText: 'URL sampul (opsional)',
                    hintText: 'https://… atau /api/v1/files/…/content',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Harga paket (Rp)',
                    prefixText: 'Rp ',
                    helperText: '0 = gratis, peserta cukup mendaftar.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      if (title.length < 10) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Nama Learning Path minimal 10 karakter.')));
                        return;
                      }
                      final digits = priceCtrl.text
                          .replaceAll(RegExp(r'[^0-9]'), '');
                      final price = digits.isEmpty ? 0 : int.tryParse(digits);
                      if (price == null || price > 100000000) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text(
                                'Harga paket harus bilangan bulat, minimal 0 (0 = gratis).')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        await PathApi(widget.api).patchPath(
                          widget.pathId,
                          title: title,
                          description:
                              descCtrl.text.trim().isEmpty
                                  ? null
                                  : descCtrl.text.trim(),
                          coverImage:
                              coverCtrl.text.trim().isEmpty
                                  ? null
                                  : coverCtrl.text.trim(),
                          priceNominal: price,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Simpan perubahan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    coverCtrl.dispose();
    priceCtrl.dispose();
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Informasi Path disimpan sebagai draft.')));
      await _load();
    }
  }

  /// Ubah node + isi course-nya (paritas panel konfigurasi web
  /// `handleEditNode`): patch node hanya field yang berubah
  /// (nodeKey/isStart/isRequired/position), lalu patch course hanya
  /// field yang berubah (judul/deskripsi/harga) bila datanya termuat.
  Future<void> _editNode(PathNode node) async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final course = _courseOf(node.courseId);
    final incoming =
        detail.edges.where((e) => e.toNodeId == node.id).toList();
    String incomingLabel(PathEdge e) {
      final from = _nodeById(detail, e.fromNodeId);
      final name =
          from == null ? 'Node #${e.fromNodeId}' : _titleOf(from.courseId);
      final kind = e.kind == 'branch'
          ? 'dari titik pilihan'
          : e.kind == 'converge'
              ? 'titik gabung'
              : 'prasyarat';
      final dep =
          e.dependency == 'ANY' ? 'cukup salah satu' : 'semua bersyarat';
      return '$name · $kind · $dep';
    }

    final titleCtrl =
        TextEditingController(text: course?.title ?? _titleOf(node.courseId));
    final descCtrl = TextEditingController(text: course?.description ?? '');
    final priceCtrl =
        TextEditingController(text: '${course?.priceNominal ?? 0}');
    final keyCtrl = TextEditingController(text: node.nodeKey);
    final posCtrl = TextEditingController(text: '${node.position}');
    var isStart = node.isStart;
    var isRequired = node.isRequired;
    var submitting = false;
    var savedTitle = _titleOf(node.courseId);

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ubah node'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (course == null)
                  const Text(
                      'Data kursus tidak termuat di daftar — isi kursus tidak diubah di sini.',
                      style: AppText.small),
                if (course != null) ...[
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama kursus *',
                      helperText: 'Minimal 10 karakter.',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Ringkasan kursus *',
                      helperText: 'Minimal 30 karakter.',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Harga individual (Rp)',
                      prefixText: 'Rp ',
                      helperText: '0 = gratis.',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: keyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kunci node (nodeKey)',
                    helperText: '1–64 karakter, unik dalam Path.',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: posCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Urutan tampil',
                    helperText: '0–10000, kecil tampil dulu dalam satu lapisan.',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Wajib diselesaikan'),
                  subtitle: const Text('Peserta wajib menuntaskan sebelum lanjut'),
                  value: isRequired,
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => isRequired = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Node awal (START)'),
                  subtitle:
                      const Text('Terbuka langsung saat peserta mendaftar'),
                  value: isStart,
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => isStart = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text('Prasyarat (relasi masuk)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.xs),
                if (incoming.isEmpty)
                  const Text('Tanpa prasyarat — node bebas / awal.',
                      style: AppText.small)
                else
                  for (final e in incoming)
                    Text('• ${incomingLabel(e)}', style: AppText.small),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      final desc = descCtrl.text.trim();
                      final digits = priceCtrl.text
                          .replaceAll(RegExp(r'[^0-9]'), '');
                      final price = digits.isEmpty ? 0 : int.tryParse(digits);
                      final pos = int.tryParse(posCtrl.text.trim());
                      final key = keyCtrl.text.trim();
                      String? err;
                      if (course != null && title.length < 10) {
                        err = 'Nama kursus minimal 10 karakter.';
                      } else if (course != null && desc.length < 30) {
                        err = 'Deskripsi kursus minimal 30 karakter.';
                      } else if (course != null &&
                          (price == null || price > 100000000)) {
                        err =
                            'Harga kursus harus bilangan bulat ≥ 0 (0 = gratis).';
                      } else if (pos == null || pos < 0 || pos > 10000) {
                        err = 'Urutan tampil harus bilangan bulat 0–10000.';
                      } else if (key.isEmpty || key.length > 64) {
                        err = 'Kunci node harus 1–64 karakter.';
                      }
                      if (err != null) {
                        ScaffoldMessenger.of(ctx)
                            .showSnackBar(SnackBar(content: Text(err)));
                        return;
                      }
                      savedTitle =
                          course != null ? title : _titleOf(node.courseId);
                      setDialogState(() => submitting = true);
                      try {
                        if (key != node.nodeKey ||
                            isStart != node.isStart ||
                            isRequired != node.isRequired ||
                            pos != node.position) {
                          await PathApi(widget.api).patchPathNode(
                            widget.pathId,
                            node.id,
                            nodeKey: key != node.nodeKey ? key : null,
                            isStart:
                                isStart != node.isStart ? isStart : null,
                            isRequired: isRequired != node.isRequired
                                ? isRequired
                                : null,
                            position: pos != node.position ? pos : null,
                          );
                        }
                        if (course != null) {
                          final patch = <String, Object?>{};
                          if (title != course.title) patch['title'] = title;
                          if (desc != (course.description ?? '')) {
                            patch['description'] = desc;
                          }
                          if (price != course.priceNominal) {
                            patch['priceNominal'] = price;
                          }
                          if (patch.isNotEmpty) {
                            await AdminApi(widget.api)
                                .updateCourse(node.courseId, patch);
                          }
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Simpan perubahan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
    keyCtrl.dispose();
    posCtrl.dispose();
    if (done == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Kursus “$savedTitle” diperbarui.')));
      await _load();
    }
  }

  /// Kelola instruktur course pada node: tampilkan instruktur aktif,
  /// lepas (unassign), atau tetapkan/ganti (assign menggantikan yang
  /// aktif — satu instruktur aktif per course). Cermin endpoint web
  /// `assignCourseInstructor`/`unassignCourseInstructor` (`lib/api/admin.ts`).
  Future<void> _manageInstructor(PathNode node) async {
    if (_busy) return;
    final teachers = await _ensureTeachers();
    if (!mounted) return;
    Future<List<AdminUser>> fetch() =>
        AdminApi(widget.api).courseInstructors(node.courseId);
    var future = fetch();
    var busyDialog = false;
    var changed = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDlg) => AlertDialog(
          title: const Text('Kelola instruktur'),
          content: FutureBuilder<List<AdminUser>>(
            future: future,
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting &&
                  !snap.hasData) {
                return const Text('Memuat instruktur…', style: AppText.small);
              }
              if (snap.hasError) {
                return const Text('Gagal memuat instruktur.',
                    style: AppText.small);
              }
              final list = snap.data ?? const <AdminUser>[];
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_titleOf(node.courseId), style: AppText.section),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    list.isEmpty
                        ? 'Belum ada instruktur — Path mensyaratkan tepat satu instruktur aktif per kursus.'
                        : list.length > 1
                            ? 'Ada ${list.length} instruktur — Path mensyaratkan tepat satu. Sisakan satu.'
                            : 'Satu instruktur aktif untuk kursus ini.',
                    style: AppText.small,
                  ),
                  for (final t in list) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(t.email, style: AppText.small),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Lepas instruktur',
                          icon: const Icon(Icons.person_remove_outlined,
                              color: AppColors.rose),
                          onPressed: busyDialog
                              ? null
                              : () async {
                                  final ok = await confirmDialog(
                                    ctx,
                                    title: 'Lepas instruktur?',
                                    message:
                                        '“${t.name}” dilepas dari kursus “${_titleOf(node.courseId)}”. Riwayat penugasan tetap disimpan; kursus tidak punya instruktur aktif sampai ditetapkan lagi.',
                                    confirmText: 'Ya, lepas',
                                    danger: true,
                                  );
                                  if (ok != true || !dialogCtx.mounted) return;
                                  setDlg(() => busyDialog = true);
                                  try {
                                    await PathApi(widget.api)
                                        .unassignCourseInstructor(
                                            node.courseId, t.id);
                                    changed = true;
                                    if (dialogCtx.mounted) {
                                      ScaffoldMessenger.of(dialogCtx)
                                          .showSnackBar(SnackBar(
                                              content: Text(
                                                  'Instruktur “${t.name}” dilepas.')));
                                      setDlg(() {
                                        future = fetch();
                                        busyDialog = false;
                                      });
                                    }
                                  } on ApiException catch (e) {
                                    if (dialogCtx.mounted) {
                                      ScaffoldMessenger.of(dialogCtx)
                                          .showSnackBar(
                                              SnackBar(content: Text(e.message)));
                                      setDlg(() => busyDialog = false);
                                    }
                                  }
                                },
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: busyDialog
                        ? null
                        : () async {
                            final picked =
                                await pickSearchable<AdminUser>(
                              ctx,
                              title: 'Instruktur',
                              items: teachers,
                              labelOf: (t) => t.name,
                              subtitleOf: (t) => t.email,
                              valueOf: (t) => t.id.toString(),
                              selectedValue:
                                  list.isEmpty ? null : list.first.id,
                              searchHint: 'Cari instruktur…',
                              emptyText:
                                  'Tidak ada instruktur yang cocok.',
                            );
                            if (picked == null || !dialogCtx.mounted) return;
                            setDlg(() => busyDialog = true);
                            try {
                              await AdminApi(widget.api)
                                  .assignCourseInstructor(node.courseId,
                                      userId: picked.id);
                              changed = true;
                              if (dialogCtx.mounted) {
                                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            'Instruktur “${picked.name}” ditetapkan.')));
                                setDlg(() {
                                  future = fetch();
                                  busyDialog = false;
                                });
                              }
                            } on ApiException catch (e) {
                              if (dialogCtx.mounted) {
                                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                    SnackBar(content: Text(e.message)));
                                setDlg(() => busyDialog = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.person_add_outlined),
                    label: Text(list.isEmpty
                        ? 'Tetapkan instruktur'
                        : 'Ganti instruktur'),
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: busyDialog
                  ? null
                  : () => Navigator.of(dialogCtx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
    if (changed && mounted) await _load();
  }

  /// Ubah judul grup cabang (PATCH .../groups/:groupId; judul 3–200).
  Future<void> _editGroupTitle(PathGroup group) async {
    if (_busy) return;
    final titleCtrl = TextEditingController(text: group.title);
    var submitting = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ubah judul grup cabang'),
          content: TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Judul grup',
              helperText: '3–200 karakter.',
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      if (title.length < 3 || title.length > 200) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Judul grup harus 3–200 karakter.')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        await PathApi(widget.api).updateBranchGroup(
                            widget.pathId, group.id,
                            title: title);
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Simpan perubahan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Judul grup cabang diperbarui.')));
      await _load();
    }
  }

  /// Hapus grup cabang: node anggota (entry tiap opsi) dihapus dulu satu
  /// per satu oleh klien, lalu grup kosongnya dihapus — urutan backend
  /// `removeBranchGroup`. Kursus master tidak ikut terhapus.
  Future<void> _deleteGroup(PathGroup group) async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final memberIds = detail.options
        .where((o) => o.groupId == group.id)
        .map((o) => o.entryNodeId)
        .toSet();
    final titles = <String>[];
    for (final id in memberIds) {
      final n = _nodeById(detail, id);
      titles.add(n == null ? 'Node #$id' : _titleOf(n.courseId));
    }
    final ok = await confirmDialog(
      context,
      title: 'Hapus grup cabang?',
      message: memberIds.isEmpty
          ? 'Grup “${group.title}” tidak punya opsi dan akan dihapus. Kursus aslinya tidak ikut terhapus.'
          : 'Grup “${group.title}” beserta node anggotanya (${titles.join(', ')}) akan dihapus. Kursus aslinya tidak ikut terhapus; progres peserta pada Course tersebut tetap utuh.',
      confirmText: 'Ya, hapus grup',
      danger: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final api = PathApi(widget.api);
      for (final id in memberIds) {
        await api.removePathNode(widget.pathId, id);
      }
      await api.removeBranchGroup(widget.pathId, group.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Grup cabang “${group.title}” beserta node anggotanya dihapus.')));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _confirmArchivePath() async {
    if (_busy) return;
    final ok = await confirmDialog(
      context,
      title: 'Arsipkan Path?',
      message:
          'Path tidak tampil di katalog, tapi progres dan sertifikat peserta tetap utuh.',
      confirmText: 'Ya, arsipkan',
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await PathApi(widget.api).archivePath(widget.pathId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Path diarsipkan. Progres dan sertifikat peserta tetap utuh.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmUnarchivePath() async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final count = detail.enrollmentCount ?? 0;
    final ok = await confirmDialog(
      context,
      title: 'Pulihkan Path dari Arsip?',
      message:
          'Path kembali menjadi draft dan tidak tampil di katalog peserta sampai diterbitkan ulang.${count > 0 ? ' Path ini punya $count peserta terdaftar — perubahan struktur setelah ini berlaku juga untuk mereka.' : ''}',
      confirmText: 'Ya, pulihkan ke draft',
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await PathApi(widget.api).unarchivePath(widget.pathId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Path dipulihkan ke draft. Edit bila perlu, lalu publish ulang agar tampil lagi di katalog.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addNode({PathNode? fromNode, int? groupId}) async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final isFirst = detail.nodes.isEmpty;
    PathNode? from = fromNode;
    if (from == null && !isFirst) {
      final starts = detail.nodes.where((n) => n.isStart).toList();
      from = starts.isNotEmpty
          ? starts.first
          : (detail.nodes.isNotEmpty ? detail.nodes.first : null);
    }
    final teachers = await _ensureTeachers();
    if (!mounted) return;

    var intent = 'next'; // next | choice | merge
    var mode = 'create'; // create | select
    PublicCourse? pickedCourse;
    AdminUser? pickedTeacher;
    AdminUser? pickedExistingTeacher;
    List<AdminUser>? courseTeachers;
    var courseTeachersLoading = false;
    var courseTeachersLoaded = false;
    var dep = 'ANY';
    final mergeSources = <int>{if (from != null) from.id};
    var submitting = false;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');

    final groupTitle = groupId == null
        ? null
        : detail.groups
            .where((g) => g.id == groupId)
            .map((g) => g.title)
            .firstOrNull;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final candidates = _pool
              .where((c) => !detail.nodes.any((n) => n.courseId == c.id))
              .toList();

          Future<void> loadTeachersFor(PublicCourse c) async {
            setSheet(() {
              courseTeachersLoading = true;
              courseTeachersLoaded = false;
              courseTeachers = null;
              pickedExistingTeacher = null;
            });
            List<AdminUser> list;
            try {
              list = await AdminApi(widget.api).courseInstructors(c.id);
            } catch (_) {
              list = [];
            }
            if (!ctx.mounted) return;
            setSheet(() {
              courseTeachers = list;
              courseTeachersLoaded = true;
              courseTeachersLoading = false;
            });
          }

          Widget intentTile(
              String value, String label, String desc, IconData icon) {
            final selected = intent == value;
            return InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: submitting ? null : () => setSheet(() => intent = value),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                      color: selected
                          ? AppColors.primary
                          : AppColors.border),
                  color: selected ? AppColors.primarySoft : null,
                ),
                child: Row(
                  children: [
                    Icon(selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                        color: AppColors.primary),
                    const SizedBox(width: AppSpacing.md),
                    Icon(icon, color: AppColors.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          Text(desc, style: AppText.small),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          Widget pickerButton({
            required String label,
            required bool hasValue,
            required VoidCallback? onTap,
          }) {
            return OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: hasValue ? AppColors.ink : AppColors.muted)),
                  ),
                  const Icon(Icons.arrow_drop_down, color: AppColors.muted),
                ],
              ),
            );
          }

          Future<void> submit() async {
            String? err;
            var courseId = 0;
            var courseTitle = '';
            if (mode == 'create') {
              courseTitle = titleCtrl.text.trim();
              if (courseTitle.length < 10 || courseTitle.length > 120) {
                err = 'Judul kursus harus 10–120 karakter.';
              } else if (pickedTeacher == null) {
                err = 'Pilih instrukturnya dulu.';
              } else if (descCtrl.text.trim().length < 30) {
                err = 'Deskripsi minimal 30 karakter.';
              }
            } else {
              if (pickedCourse == null) {
                err = 'Pilih dulu kursus yang akan dipasang.';
              } else if (detail.nodes
                  .any((n) => n.courseId == pickedCourse!.id)) {
                err =
                    'Course ini sudah ada di Path ini — pilih kursus lain atau ubah node yang ada.';
              } else if (courseTeachersLoaded &&
                  (courseTeachers?.isEmpty ?? false) &&
                  pickedExistingTeacher == null) {
                err =
                    'Kursus ini belum punya instruktur — pilih instrukturnya.';
              } else if (intent == 'merge' &&
                  groupId == null &&
                  mergeSources.isEmpty) {
                err = 'Pilih minimal satu node sumber penggabungan.';
              }
              courseTitle = pickedCourse?.title ?? '';
            }
            if (err != null) {
              ScaffoldMessenger.of(ctx)
                  .showSnackBar(SnackBar(content: Text(err)));
              return;
            }
            setSheet(() => submitting = true);
            try {
              final api = PathApi(widget.api);
              if (mode == 'create') {
                final price = int.tryParse(
                        priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                    0;
                final created =
                    await AdminApi(widget.api).createCourse({
                  'title': courseTitle,
                  'description': descCtrl.text.trim(),
                  'priceNominal': price,
                });
                final rawId = created['id'];
                courseId =
                    rawId is int ? rawId : int.tryParse('$rawId') ?? 0;
                await AdminApi(widget.api)
                    .assignCourseInstructor(courseId, userId: pickedTeacher!.id);
              } else {
                courseId = pickedCourse!.id;
                if (courseTeachersLoaded &&
                    (courseTeachers?.isEmpty ?? false) &&
                    pickedExistingTeacher != null) {
                  await AdminApi(widget.api).assignCourseInstructor(courseId,
                      userId: pickedExistingTeacher!.id);
                }
              }
              final nodeKey = _autoNodeKey(courseTitle, detail.nodes);
              final newNodeId = await api.addCourseNode(
                widget.pathId,
                courseId: courseId,
                nodeKey: nodeKey,
                isStart: isFirst,
                position: detail.nodes.length,
              );
              if (!isFirst && from != null) {
                if (groupId != null) {
                  final splitter =
                      _resolveSplitter(detail, groupId, from);
                  if (splitter != null) {
                    await api.addPathEdge(
                      widget.pathId,
                      fromNodeId: splitter,
                      toNodeId: newNodeId,
                      kind: 'branch',
                      dependency: 'ANY',
                    );
                    await api.createBranchOption(
                      widget.pathId,
                      groupId,
                      fromNodeId: splitter,
                      entryNodeId: newNodeId,
                      title: courseTitle,
                    );
                  }
                } else if (intent == 'choice') {
                  await _connectBranch(
                      api, detail, from.id, newNodeId, courseTitle);
                } else if (intent == 'merge') {
                  final sources =
                      mergeSources.isEmpty ? [from.id] : mergeSources.toList();
                  for (final s in sources) {
                    await api.addPathEdge(
                      widget.pathId,
                      fromNodeId: s,
                      toNodeId: newNodeId,
                      kind: 'converge',
                      dependency: dep,
                    );
                  }
                } else {
                  // Lanjutan biasa menyisip: anak requires lama disambung
                  // ulang melewati node baru (paritas web).
                  final existing = detail.edges
                      .where((e) =>
                          e.fromNodeId == from!.id &&
                          e.kind == 'requires' &&
                          e.toNodeId != newNodeId)
                      .toList();
                  await api.addPathEdge(
                    widget.pathId,
                    fromNodeId: from.id,
                    toNodeId: newNodeId,
                    kind: 'requires',
                    dependency: 'ANY',
                  );
                  for (final e in existing) {
                    await api.addPathEdge(
                      widget.pathId,
                      fromNodeId: newNodeId,
                      toNodeId: e.toNodeId,
                      kind: 'requires',
                      dependency: e.dependency,
                    );
                    await api.removePathEdge(widget.pathId, e.id);
                  }
                }
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) {
                setState(() => _selectedNodeId = newNodeId);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content:
                        Text('Kursus “$courseTitle” ditambahkan ke peta.')));
                await _load();
              }
            } on ApiException catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx)
                    .showSnackBar(SnackBar(content: Text(e.message)));
                setSheet(() => submitting = false);
              }
            }
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      groupId != null
                          ? 'Tambah pilihan ke grup “${groupTitle ?? ''}”'
                          : isFirst
                              ? 'Tambah kursus pertama'
                              : 'Tambah setelah “${from != null ? _titleOf(from.courseId) : ''}”',
                      style: AppText.section,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      groupId != null
                          ? 'Satu form untuk pilihan baru di grup ini.'
                          : isFirst
                              ? 'Node pertama otomatis menjadi titik awal (START).'
                              : intent == 'choice'
                                  ? 'Pilihan pertama di grup baru — pilihan lain ditambahkan dari node ini setelah tersimpan.'
                                  : intent == 'merge'
                                      ? 'Pilih sumber penggabungannya, lalu isi kursusnya.'
                                      : 'Menyisip sesudah node ini — lanjutan berikutnya tersambung melewati kursus baru ini.',
                      style: AppText.small,
                    ),
                    if (!isFirst && groupId == null) ...[
                      const SizedBox(height: AppSpacing.md),
                      intentTile(
                          'next',
                          'Lanjutan biasa',
                          'Menyisip di rantai sesudah node ini.',
                          Icons.arrow_forward),
                      const SizedBox(height: AppSpacing.sm),
                      intentTile(
                          'choice',
                          'Kursus pilihan (cabang)',
                          'Peserta memilih di antaranya.',
                          Icons.call_split),
                      const SizedBox(height: AppSpacing.sm),
                      intentTile(
                          'merge',
                          'Titik gabung',
                          'Beberapa cabang bertemu di kursus ini.',
                          Icons.merge_type),
                    ],
                    if (intent == 'merge' && groupId == null && !isFirst) ...[
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: dep,
                        decoration: const InputDecoration(
                            labelText: 'Kapan node terbuka?'),
                        items: const [
                          DropdownMenuItem(
                              value: 'ANY',
                              child:
                                  Text('Cukup SALAH SATU cabang selesai')),
                          DropdownMenuItem(
                              value: 'ALL',
                              child: Text(
                                  'Wajib SEMUA cabang yang dipilih selesai')),
                        ],
                        onChanged: submitting
                            ? null
                            : (v) => setSheet(() => dep = v ?? 'ANY'),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const Text('Gabungkan dari node-node ini:',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      for (final n in detail.nodes)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(_titleOf(n.courseId),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          value: mergeSources.contains(n.id),
                          onChanged: submitting
                              ? null
                              : (v) => setSheet(() {
                                    if (v == true) {
                                      mergeSources.add(n.id);
                                    } else {
                                      mergeSources.remove(n.id);
                                    }
                                  }),
                        ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                            value: 'create',
                            label: Text('Buat baru'),
                            icon: Icon(Icons.add)),
                        ButtonSegment(
                            value: 'select',
                            label: Text('Pakai yang ada'),
                            icon: Icon(Icons.checklist)),
                      ],
                      selected: {mode},
                      onSelectionChanged: submitting
                          ? null
                          : (s) => setSheet(() => mode = s.first),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (mode == 'create') ...[
                      TextField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama kursus *',
                          hintText: '10–120 karakter',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const Text('Instruktur *',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: AppSpacing.xs),
                      pickerButton(
                        label: pickedTeacher == null
                            ? 'Pilih instruktur…'
                            : '${pickedTeacher!.name} — ${pickedTeacher!.email}',
                        hasValue: pickedTeacher != null,
                        onTap: submitting
                            ? null
                            : () async {
                                final picked =
                                    await pickSearchable<AdminUser>(
                                  ctx,
                                  title: 'Instruktur',
                                  items: teachers,
                                  labelOf: (t) => t.name,
                                  subtitleOf: (t) => t.email,
                                  valueOf: (t) => t.id.toString(),
                                  selectedValue: pickedTeacher?.id,
                                  searchHint: 'Cari instruktur…',
                                  emptyText:
                                      'Tidak ada instruktur yang cocok.',
                                );
                                if (picked != null) {
                                  setSheet(() => pickedTeacher = picked);
                                }
                              },
                      ),
                      if (teachers.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: AppSpacing.xs),
                          child: Text(
                            'Belum ada akun instruktur — undang dulu via Admin > Undangan.',
                            style: TextStyle(
                                color: AppColors.warning, fontSize: 11),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga (Rp)',
                          hintText: '0 = gratis',
                          prefixText: 'Rp ',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Deskripsi singkat *',
                          hintText: 'Minimal 30 karakter',
                        ),
                      ),
                    ] else ...[
                      const Text('Kursus *',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: AppSpacing.xs),
                      pickerButton(
                        label: pickedCourse == null
                            ? '— Pilih kursus —'
                            : '${pickedCourse!.title} · ${pickedCourse!.isFree ? 'GRATIS' : pickedCourse!.priceLabel}',
                        hasValue: pickedCourse != null,
                        onTap: submitting
                            ? null
                            : () async {
                                final picked =
                                    await pickSearchable<PublicCourse>(
                                  ctx,
                                  title: 'Kursus',
                                  items: candidates,
                                  labelOf: (c) => c.title,
                                  subtitleOf: (c) =>
                                      c.isFree ? 'GRATIS' : c.priceLabel,
                                  valueOf: (c) => c.id.toString(),
                                  selectedValue: pickedCourse?.id,
                                  searchHint: 'Cari kursus…',
                                  emptyText:
                                      'Tidak ada kursus yang cocok. Kursus yang sudah ada di Path disembunyikan agar tidak duplikat.',
                                );
                                if (picked != null) {
                                  setSheet(() => pickedCourse = picked);
                                  await loadTeachersFor(picked);
                                }
                              },
                      ),
                      if (pickedCourse != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(pickedCourse!.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                  pickedCourse!.isFree
                                      ? 'GRATIS'
                                      : pickedCourse!.priceLabel,
                                  style: AppText.small),
                              if ((pickedCourse!.description ?? '')
                                  .isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(pickedCourse!.description!,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.small),
                              ],
                              const SizedBox(height: AppSpacing.xs),
                              if (courseTeachersLoading)
                                const Text('Memuat instruktur…',
                                    style: AppText.small)
                              else if (courseTeachersLoaded &&
                                  (courseTeachers?.isEmpty ?? false)) ...[
                                const Text(
                                  'Belum ada instruktur — wajib pilih sebelum dipasang:',
                                  style: TextStyle(
                                      color: AppColors.warning,
                                      fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                pickerButton(
                                  label: pickedExistingTeacher == null
                                      ? 'Pilih instruktur…'
                                      : '${pickedExistingTeacher!.name} — ${pickedExistingTeacher!.email}',
                                  hasValue: pickedExistingTeacher != null,
                                  onTap: submitting
                                      ? null
                                      : () async {
                                          final picked =
                                              await pickSearchable<AdminUser>(
                                            ctx,
                                            title: 'Instruktur',
                                            items: teachers,
                                            labelOf: (t) => t.name,
                                            subtitleOf: (t) => t.email,
                                            valueOf: (t) =>
                                                t.id.toString(),
                                            selectedValue:
                                                pickedExistingTeacher?.id,
                                            searchHint: 'Cari instruktur…',
                                            emptyText:
                                                'Tidak ada instruktur yang cocok.',
                                          );
                                          if (picked != null) {
                                            setSheet(() =>
                                                pickedExistingTeacher =
                                                    picked);
                                          }
                                        },
                                ),
                              ] else if (courseTeachersLoaded &&
                                  (courseTeachers?.isNotEmpty ?? false))
                                Text(
                                    'Instruktur: ${courseTeachers!.map((t) => t.name).join(', ')}',
                                    style: AppText.small),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: submitting
                                ? null
                                : () => Navigator.of(ctx).pop(),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: FilledButton(
                            onPressed: submitting ? null : submit,
                            child: Text(submitting
                                ? 'Menyimpan…'
                                : groupId != null
                                    ? 'Tambah Pilihan'
                                    : mode == 'create'
                                        ? 'Buat dan Pasang'
                                        : 'Pasang Kursus'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
  }

  List<(bool, String, String)> _checks(PathDetailData d) {
    final outgoing = <int, List<int>>{};
    for (final e in d.edges) {
      (outgoing[e.fromNodeId] ??= []).add(e.toNodeId);
    }
    final reachable = <int>{};
    final stack = d.nodes.where((n) => n.isStart).map((n) => n.id).toList();
    while (stack.isNotEmpty) {
      final u = stack.removeLast();
      if (!reachable.add(u)) continue;
      for (final v in outgoing[u] ?? const <int>[]) {
        stack.add(v);
      }
    }
    final orphans = d.nodes
        .where((n) => !n.isStart && !reachable.contains(n.id))
        .toList();
    final groupsOk =
        d.groups.every((g) => d.options.any((o) => o.groupId == g.id));
    final missingTeacher = <String>[];
    final multiTeacher = <String>[];
    for (final n in d.nodes) {
      final count = _teachersOf(n.courseId).length;
      if (count == 0) missingTeacher.add(_titleOf(n.courseId));
      if (count > 1) multiTeacher.add(_titleOf(n.courseId));
    }
    final teacherOk = missingTeacher.isEmpty && multiTeacher.isEmpty;
    final teacherDetail = d.nodes.isEmpty
        ? 'belum ada node'
        : teacherOk
            ? 'semua Course sudah ada instrukturnya'
            : [
                if (missingTeacher.isNotEmpty)
                  'belum ada instruktur: ${missingTeacher.join(', ')} — tetapkan lewat Kelola instruktur pada node terkait',
                if (multiTeacher.isNotEmpty)
                  'kelebihan instruktur: ${multiTeacher.join(', ')} — sisakan satu lewat Kelola instruktur pada node terkait',
              ].join(' · ');
    return [
      (
        d.nodes.isNotEmpty,
        'Minimal 1 Course dalam Path',
        '${d.nodes.length} node'
      ),
      (
        d.nodes.any((n) => n.isStart),
        'Minimal 1 node awal (START)',
        d.nodes.any((n) => n.isStart)
            ? 'ada'
            : 'belum ada — tandai satu node sebagai awal'
      ),
      (
        orphans.isEmpty,
        'Semua node terjangkau dari awal',
        orphans.isEmpty
            ? 'tidak ada orphan'
            : '${orphans.length} orphan: ${orphans.map((n) => _titleOf(n.courseId)).join(', ')}'
      ),
      (
        d.groups.isEmpty || groupsOk,
        'Setiap titik pilihan punya opsi',
        d.groups.isEmpty
            ? 'belum ada titik pilihan'
            : groupsOk
                ? '${d.groups.length} titik valid'
                : 'ada titik pilihan tanpa opsi'
      ),
      (
        teacherOk,
        'Setiap Course punya satu Instruktur',
        teacherDetail,
      ),
    ];
  }

  Future<void> _publish() async {
    // Cermin guard web `handlePublish`: gagal pertama dilaporkan apa adanya.
    final current = _detail;
    if (current != null) {
      for (final c in _checks(current)) {
        if (!c.$1) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Belum bisa publish: ${c.$2}. ${c.$3}')));
          return;
        }
      }
    }
    setState(() => _busy = true);
    try {
      await PathApi(widget.api).publishPath(widget.pathId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Path diterbitkan.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return Scaffold(
      appBar: AppBar(title: Text(detail?.summary.title ?? 'Learning Path')),
      body: _loading
          ? StateViews.loading()
          : _error != null || detail == null
              ? StateViews.error(_error ?? 'Path tidak ditemukan', _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md +
                          MediaQuery.of(context).padding.bottom +
                          AppSpacing.sm,
                    ),
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(detail.summary.title,
                                style:
                                    AppText.display.copyWith(fontSize: 22)),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          StatusChip(
                            label: detail.summary.status == 'published'
                                ? 'Terbit'
                                : detail.summary.status == 'archived'
                                    ? 'Arsip'
                                    : 'Draf',
                            tone: detail.summary.status == 'published'
                                ? StatusTone.success
                                : detail.summary.status == 'archived'
                                    ? StatusTone.neutral
                                    : StatusTone.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text('/${detail.summary.slug} · versi ${detail.summary.version}',
                          style: AppText.small),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        detail.summary.isFree
                            ? 'GRATIS'
                            : detail.summary.priceLabel,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: detail.summary.isFree
                                ? AppColors.success
                                : AppColors.ink),
                      ),
                      if (detail.summary.description != null &&
                          detail.summary.description!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(detail.summary.description!,
                            style: AppText.body),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      if (detail.summary.status == 'draft') ...[
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _editInfo,
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Ubah info'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LoadingButton(
                          label: 'Terbitkan Path',
                          icon: Icons.rocket_launch_outlined,
                          loading: _busy,
                          loadingLabel: 'Menerbitkan…',
                          onPressed: _publish,
                        ),
                      ],
                      if (detail.summary.status == 'published')
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _confirmArchivePath,
                          icon: const Icon(Icons.archive_outlined),
                          label: const Text('Arsipkan Path'),
                        ),
                      if (detail.summary.status == 'archived')
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _confirmUnarchivePath,
                          icon: const Icon(Icons.unarchive_outlined),
                          label: const Text('Pulihkan ke Draf'),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      const Text('Roadmap', style: AppText.section),
                      const SizedBox(height: AppSpacing.sm),
                      PathRoadmapView(
                        layers: computePathLayers(detail.nodes, detail.edges),
                        edges: detail.edges,
                        courseTitleOf: (id) => _titles[id] ?? 'Course #$id',
                        stateOf: (_) => PathCourseState.preview,
                        selectedCourseId: _selectedNodeId == null
                            ? null
                            : _nodeById(detail, _selectedNodeId!)?.courseId,
                        onNodeTap: _onNodeTap,
                      ),
                      if (detail.groups.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Grup cabang',
                                    style: AppText.section),
                                const SizedBox(height: AppSpacing.sm),
                                for (final g in detail.groups) ...[
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(g.title,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700)),
                                            Text(_optionsLabel(detail, g.id),
                                                style: AppText.small),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Ubah judul grup',
                                        icon: const Icon(
                                            Icons.edit_outlined),
                                        onPressed:
                                            detail.summary.status ==
                                                        'draft' &&
                                                    !_busy
                                                ? () => _editGroupTitle(g)
                                                : null,
                                      ),
                                      IconButton(
                                        tooltip: 'Hapus grup',
                                        icon: const Icon(
                                            Icons.delete_outline,
                                            color: AppColors.rose),
                                        onPressed:
                                            detail.summary.status ==
                                                        'draft' &&
                                                    !_busy
                                                ? () => _deleteGroup(g)
                                                : null,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Kesiapan publish',
                                  style: AppText.section),
                              const SizedBox(height: AppSpacing.sm),
                              for (final c in _checks(detail))
                                Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: AppSpacing.xs),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                          c.$1
                                              ? Icons.check_circle
                                              : Icons.cancel,
                                          size: 18,
                                          color: c.$1
                                              ? AppColors.success
                                              : AppColors.rose),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(c.$2,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700)),
                                            Text(c.$3, style: AppText.small),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (detail.summary.status == 'draft')
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _addNode(),
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text('Tambah Course sebagai Node'),
                        ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        detail.summary.status == 'draft'
                            ? 'Ketuk node untuk menambah lanjutan, pilihan grup, mengubah node, mengelola instruktur, atau menghapusnya. Judul dan penghapusan grup cabang ada di kartu Grup cabang. Lanjutan biasa menyisip ke rantai yang ada; penyusunan cabang yang rumit tetap bisa dari builder web.'
                            : 'Struktur dikunci (Path sudah terbit/diarsip) — perubahan hanya lewat Path draf.',
                        style: AppText.small,
                      ),
                    ],
                  ),
                ),
    );
  }
}
