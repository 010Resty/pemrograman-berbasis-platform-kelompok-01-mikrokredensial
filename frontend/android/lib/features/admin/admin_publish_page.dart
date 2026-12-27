import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../catalog/catalog_api.dart';
import 'admin_api.dart';

/// Publikasi Kursus (admin): antrean pengajuan penerbitan dari instruktur.
/// Admin dapat membuka pratinjau isi kursus (modul → materi, tanpa kunci)
/// sebelum menyetujui penerbitan atau menolak dengan alasan.
class AdminPublishPage extends StatefulWidget {
  const AdminPublishPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminPublishPage> createState() => _AdminPublishPageState();
}

class _AdminPublishPageState extends State<AdminPublishPage> {
  List<PublishRequestRow> _rows = [];
  bool _loading = true;
  String? _error;
  String _filter = 'pending';
  final Set<int> _busy = {};
  final Set<int> _previewLoading = {};
  final Map<int, List<TreeModule>> _previews = {};

  static const _filters = [
    ('pending', 'Menunggu'),
    ('approved', 'Disetujui'),
    ('rejected', 'Ditolak'),
    ('all', 'Semua'),
  ];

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
      final rows = await AdminApi(widget.api)
          .publishRequests(status: _filter == 'all' ? null : _filter);
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _togglePreview(PublishRequestRow r) async {
    if (_previews.containsKey(r.id)) {
      setState(() => _previews.remove(r.id));
      return;
    }
    setState(() => _previewLoading.add(r.id));
    try {
      final tree = await CatalogApi(widget.api).tree(r.courseId);
      if (!mounted) return;
      setState(() => _previews[r.id] = tree);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _previewLoading.remove(r.id));
    }
  }

  Future<void> _approve(PublishRequestRow r) async {
    final ok = await confirmDialog(
      context,
      title: 'Setujui penerbitan?',
      message:
          'Kursus “${r.courseTitle}” akan langsung terbit dan tampil di katalog. Pastikan materinya sudah layak.',
      confirmText: 'Ya, terbitkan',
    );
    if (ok != true) return;
    setState(() => _busy.add(r.id));
    try {
      await AdminApi(widget.api).approvePublishRequest(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pengajuan disetujui, kursus diterbitkan.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  Future<void> _reject(PublishRequestRow r) async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tolak pengajuan?'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan (wajib)',
            hintText: 'cth. Modul 3 belum ada kuis penutup, lengkapi dulu.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.length < 3) return;
              Navigator.of(ctx).pop(v);
            },
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (note == null) return;
    setState(() => _busy.add(r.id));
    try {
      await AdminApi(widget.api).rejectPublishRequest(r.id, note);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Pengajuan ditolak.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  StatusTone _tone(String s) => switch (s) {
        'approved' => StatusTone.success,
        'rejected' => StatusTone.danger,
        _ => StatusTone.warning,
      };

  String _label(String s) => switch (s) {
        'approved' => 'Disetujui — terbit',
        'rejected' => 'Ditolak',
        _ => 'Menunggu',
      };

  Widget _preview(PublishRequestRow r) {
    if (_previewLoading.contains(r.id)) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final tree = _previews[r.id];
    if (tree == null) return const SizedBox.shrink();
    if (tree.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Text('Kursus ini belum memiliki modul/materi.',
            style: AppText.small),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var mi = 0; mi < tree.length; mi++) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text('Modul ${mi + 1}: ${tree[mi].title}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ),
            for (final mat in tree[mi].materials)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.article_outlined,
                    size: 18, color: AppColors.primary),
                title: Text(mat.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(mat.type, style: AppText.small),
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Publikasi Kursus')),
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
                          AppSpacing.sm,
                    ),
                    children: [
                      Wrap(
                        spacing: AppSpacing.xs,
                        children: [
                          for (final f in _filters)
                            ChoiceChip(
                              label: Text(f.$2),
                              selected: _filter == f.$1,
                              onSelected: (_) {
                                setState(() => _filter = f.$1);
                                _load();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (_rows.isEmpty)
                        StateViews.empty('Tidak ada pengajuan',
                            'Pengajuan pada filter ini akan tampil di sini.')
                      else
                        for (final r in _rows)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ListTile(
                                  title: Text(r.courseTitle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  subtitle: Text(
                                    'Diajukan oleh ${r.requesterName ?? 'instruktur'}'
                                    '${r.createdAt != null ? ' · ${formatDateTime(r.createdAt)}' : ''}'
                                    '${r.note != null ? '\nCatatan: “${r.note}”' : ''}'
                                    '${r.decidedNote != null ? '\nKeputusan: ${r.decidedNote}' : ''}',
                                    style: AppText.small,
                                  ),
                                  trailing: StatusChip(
                                      label: _label(r.status),
                                      tone: _tone(r.status)),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: _busy.contains(r.id)
                                              ? null
                                              : () => _togglePreview(r),
                                          icon: Icon(_previews.containsKey(r.id)
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined),
                                          label: Text(_previews.containsKey(r.id)
                                              ? 'Tutup pratinjau'
                                              : 'Lihat isi kursus'),
                                        ),
                                      ),
                                      if (r.status == 'pending') ...[
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: FilledButton(
                                            onPressed: _busy.contains(r.id)
                                                ? null
                                                : () => _approve(r),
                                            child: const Text('Setujui'),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: _busy.contains(r.id)
                                                ? null
                                                : () => _reject(r),
                                            style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    AppColors.rose),
                                            child: const Text('Tolak'),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (_previews.containsKey(r.id) ||
                                    _previewLoading.contains(r.id))
                                  _preview(r),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}
