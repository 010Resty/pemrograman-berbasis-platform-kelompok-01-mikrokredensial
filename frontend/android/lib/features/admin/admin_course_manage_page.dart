import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/status_chip.dart';
import '../instructor/instructor_api.dart';
import 'admin_api.dart';

/// Kelola kursus admin (`/admin/kursus`): daftar semua status, cari,
/// ubah status terbit/draf/arsip, hapus permanen, dan buat kursus cepat.
class AdminCourseManagePage extends StatefulWidget {
  const AdminCourseManagePage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminCourseManagePage> createState() => _AdminCourseManagePageState();
}

class _AdminCourseManagePageState extends State<AdminCourseManagePage> {
  List<InstructorCourse> _courses = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _filter = 'all';
  final Set<int> _busy = {};

  List<InstructorCourse> get _filtered {
    var rows = _courses;
    if (_filter != 'all') rows = rows.where((c) => c.status == _filter).toList();
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      rows = rows.where((c) => c.title.toLowerCase().contains(q)).toList();
    }
    return rows;
  }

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
      // Admin memakai endpoint yang sama (/instructor/courses = semua).
      final rows = await InstructorApi(widget.api).myCourses();
      if (!mounted) return;
      setState(() => _courses = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(InstructorCourse c, String status) async {
    setState(() => _busy.add(c.id));
    try {
      await AdminApi(widget.api).updateCourse(c.id, {'status': status});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Kursus "${c.title}" kini ${_statusLabel(status)}.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  Future<void> _delete(InstructorCourse c) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus kursus?',
      message:
          '“${c.title}” akan dihapus permanen beserta modul dan materinya. Tindakan ini tidak bisa dibatalkan.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(c.id));
    try {
      await AdminApi(widget.api).deleteCourse(c.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kursus "${c.title}" dihapus permanen.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  String _statusLabel(String? s) => switch (s) {
        'published' => 'Terbit',
        'archived' => 'Diarsipkan',
        _ => 'Draf',
      };

  StatusTone _statusTone(String? s) => switch (s) {
        'published' => StatusTone.success,
        'archived' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    var submitting = false;
    AdminUser? teacher;
    String? assignError;
    String? createdTitle;

    // Daftar instruktur untuk pemilih searchable (selaras builder web).
    final teachers = await AdminApi(widget.api)
        .users(role: 'teacher', limit: 200)
        .catchError((_) => <AdminUser>[]);
    if (!mounted) return;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Kursus'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judul kursus *',
                    hintText: '10–120 karakter',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text('Instruktur *',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          final picked = await pickSearchable<AdminUser>(
                            ctx,
                            title: 'Instruktur',
                            items: teachers,
                            labelOf: (t) => t.name,
                            subtitleOf: (t) => t.email,
                            valueOf: (t) => t.id.toString(),
                            selectedValue: teacher?.id,
                            searchHint: 'Cari instruktur…',
                            emptyText: 'Tidak ada instruktur yang cocok.',
                          );
                          if (picked != null) {
                            setDialogState(() => teacher = picked);
                          }
                        },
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
                        child: Text(
                          teacher == null
                              ? 'Pilih instruktur…'
                              : '${teacher!.name} — ${teacher!.email}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: teacher == null
                                  ? AppColors.muted
                                  : AppColors.ink),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down,
                          color: AppColors.muted),
                    ],
                  ),
                ),
                if (teachers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'Belum ada akun instruktur — undang dulu via Admin > Undangan.',
                      style: TextStyle(color: AppColors.warning, fontSize: 11),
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
                    labelText: 'Deskripsi *',
                    hintText: 'Minimal 30 karakter',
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
                      final desc = descCtrl.text.trim();
                      final price = int.tryParse(
                              priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0;
                      if (title.length < 10 || title.length > 120) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Judul kursus harus 10–120 karakter.')));
                        return;
                      }
                      if (teacher == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Pilih instrukturnya dulu.')));
                        return;
                      }
                      if (desc.length < 30 || desc.length > 5000) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Deskripsi harus 30–5000 karakter.')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        final created = await AdminApi(widget.api).createCourse({
                          'title': title,
                          'description': desc,
                          'priceNominal': price,
                        });
                        createdTitle = title;
                        final rawId = created['id'];
                        final newId =
                            rawId is int ? rawId : int.tryParse('$rawId') ?? 0;
                        if (newId > 0) {
                          try {
                            await AdminApi(widget.api).assignCourseInstructor(
                                newId,
                                userId: teacher!.id);
                          } on ApiException catch (e) {
                            assignError = e.message;
                          }
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Buat Kursus'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    priceCtrl.dispose();
    if (!mounted) return;
    if (done == true) {
      if (assignError != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Kursus “$createdTitle” dibuat, tetapi penetapan instruktur gagal: $assignError Tetapkan lewat Ubah.')));
      } else if (createdTitle != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Kursus “$createdTitle” dibuat sebagai Draf. Instruktur sudah ditetapkan.')));
      }
      await _load();
    }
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
          : Image.network(url,
              fit: BoxFit.cover,
              cacheWidth: 128,
              cacheHeight: 128,
              errorBuilder: (ctx, err, stack) => const Icon(
                  Icons.school_outlined,
                  color: AppColors.primary,
                  size: 30)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Kursus')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Buat Kursus'),
      ),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md +
                          MediaQuery.of(context).padding.bottom +
                          72,
                    ),
                    children: [
                      TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Cari judul kursus…',
                          prefixIcon: const Icon(Icons.search),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.lg),
                            borderSide:
                                BorderSide(color: AppColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.lg),
                            borderSide:
                                BorderSide(color: AppColors.border),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        children: [
                          for (final f in [
                            ('all', 'Semua'),
                            ('published', 'Terbit'),
                            ('draft', 'Draf'),
                            ('archived', 'Arsip'),
                          ])
                            ChoiceChip(
                              label: Text(f.$2),
                              selected: _filter == f.$1,
                              onSelected: (_) =>
                                  setState(() => _filter = f.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (rows.isEmpty)
                        StateViews.empty('Belum ada kursus',
                            'Kursus yang cocok dengan filter akan tampil di sini.')
                      else
                        for (final c in rows)
                          Card(
                            margin:
                                const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: ListTile(
                              leading: _cover(c),
                              title: Text(c.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpacing.xs),
                                child: Wrap(
                                  spacing: AppSpacing.xs,
                                  runSpacing: AppSpacing.xs,
                                  children: [
                                    StatusChip(
                                      label: _statusLabel(c.status),
                                      tone: _statusTone(c.status),
                                    ),
                                    StatusChip(
                                        label: c.isFree
                                            ? 'GRATIS'
                                            : (c.priceLabel ?? '')),
                                    if (c.category != null &&
                                        c.category!.isNotEmpty)
                                      StatusChip(label: c.category!),
                                  ],
                                ),
                              ),
                              trailing: _busy.contains(c.id)
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : PopupMenuButton<String>(
                                      tooltip: 'Aksi kursus',
                                      onSelected: (v) {
                                        if (v == 'delete') {
                                          _delete(c);
                                        } else {
                                          _setStatus(c, v);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        if (c.status != 'published')
                                          const PopupMenuItem(
                                              value: 'published',
                                              child: Text('Terbitkan')),
                                        if (c.status != 'draft')
                                          const PopupMenuItem(
                                              value: 'draft',
                                              child: Text('Jadikan Draf')),
                                        if (c.status != 'archived')
                                          const PopupMenuItem(
                                              value: 'archived',
                                              child: Text('Arsipkan')),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Hapus permanen',
                                              style: TextStyle(
                                                  color: AppColors.rose)),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}
