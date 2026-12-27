import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Kategori kursus (admin): daftar + hitungan pemakaian, tambah, ubah
/// nama/status aktif, hapus permanen (ditolak bila masih dipakai kursus).
class AdminCategoriesPage extends StatefulWidget {
  const AdminCategoriesPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminCategoriesPage> createState() => _AdminCategoriesPageState();
}

class _AdminCategoriesPageState extends State<AdminCategoriesPage> {
  List<AdminCategory> _rows = [];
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
      final rows = await AdminApi(widget.api).categories();
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(AdminCategory c) async {
    setState(() => _busy.add(c.id));
    try {
      await AdminApi(widget.api)
          .patchCategory(c.id, {'isActive': !c.isActive});
      if (!mounted) return;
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

  Future<void> _delete(AdminCategory c) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus kategori?',
      message:
          'Kategori “${c.name}” akan dihapus permanen. Bila masih dipakai kursus, server akan menolak.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(c.id));
    try {
      await AdminApi(widget.api).deleteCategory(c.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Kategori dihapus.')));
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

  Future<void> _add() async {
    final ctrl = TextEditingController();
    var submitting = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tambah Kategori'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nama kategori'),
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
                      final name = ctrl.text.trim();
                      if (name.isEmpty) return;
                      setDialogState(() => submitting = true);
                      try {
                        await AdminApi(widget.api).createCategory(name: name);
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Tambah'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (done == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kategori')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Kategori'),
      ),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Belum ada kategori',
                              'Tambahkan kategori resmi pertama Anda.')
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
                          itemCount: _rows.length,
                          itemBuilder: (context, i) {
                            final c = _rows[i];
                            final busy = _busy.contains(c.id);
                            return Card(
                              margin:
                                  const EdgeInsets.only(bottom: AppSpacing.sm),
                              child: ListTile(
                                leading: const Icon(Icons.category_outlined,
                                    color: AppColors.primary),
                                title: Text(c.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                    '${c.courseCount} kursus memakai · urutan ${c.sortOrder}',
                                    style: AppText.small),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    StatusChip(
                                      label: c.isActive ? 'Aktif' : 'Nonaktif',
                                      tone: c.isActive
                                          ? StatusTone.success
                                          : StatusTone.neutral,
                                    ),
                                    if (busy)
                                      const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                    else
                                      PopupMenuButton<String>(
                                        tooltip: 'Aksi kategori',
                                        onSelected: (v) {
                                          if (v == 'toggle') {
                                            _toggle(c);
                                          } else {
                                            _delete(c);
                                          }
                                        },
                                        itemBuilder: (ctx) => [
                                          PopupMenuItem(
                                            value: 'toggle',
                                            child: Text(c.isActive
                                                ? 'Nonaktifkan'
                                                : 'Aktifkan'),
                                          ),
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
                            );
                          },
                        ),
                ),
    );
  }
}
