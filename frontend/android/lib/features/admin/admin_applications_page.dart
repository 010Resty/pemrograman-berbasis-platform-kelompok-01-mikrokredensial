import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Pengajuan instruktur (admin): filtro status, detail pelamar,
/// tinjau (ditandai/undang/tolak), undang (token sekali tampil), hapus.
class AdminApplicationsPage extends StatefulWidget {
  const AdminApplicationsPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminApplicationsPage> createState() => _AdminApplicationsPageState();
}

class _AdminApplicationsPageState extends State<AdminApplicationsPage> {
  List<InstructorApplication> _rows = [];
  bool _loading = true;
  String? _error;
  String _filter = 'submitted';
  final Set<int> _busy = {};

  static const _filters = [
    ('submitted', 'Baru'),
    ('under_review', 'Ditinjau'),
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
      final res = await AdminApi(widget.api).applications(
          status: _filter == 'all' ? null : _filter, limit: 100);
      if (!mounted) return;
      setState(() => _rows = res.items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  StatusTone _tone(String s) => switch (s) {
        'approved' => StatusTone.success,
        'rejected' => StatusTone.danger,
        'under_review' => StatusTone.info,
        _ => StatusTone.warning,
      };

  String _label(String s) => switch (s) {
        'approved' => 'Disetujui',
        'rejected' => 'Ditolak',
        'under_review' => 'Ditinjau',
        _ => 'Baru',
      };

  Future<void> _act(InstructorApplication a, String action) async {
    setState(() => _busy.add(a.id));
    try {
      final api = AdminApi(widget.api);
      switch (action) {
        case 'review':
          await api.reviewApplication(a.id, 'under_review', null);
        case 'reject':
          final note = await _askNote();
          if (note == null) return;
          await api.reviewApplication(a.id, 'rejected', note);
        case 'invite':
          final res = await api.inviteApplication(a.id);
          if (!mounted) return;
          final inv = res['invitation'] is Map
              ? (res['invitation'] as Map).cast<String, Object?>()
              : res;
          final token = '${inv['token'] ?? ''}';
          final url = '${inv['inviteUrl'] ?? ''}';
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Undangan dibuat'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                        'Token sekali tampil — salin sekarang, tidak dapat dilihat lagi.'),
                    const SizedBox(height: AppSpacing.md),
                    SelectableText('Token: $token'),
                    const SizedBox(height: AppSpacing.sm),
                    SelectableText('Tautan: $url'),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: url.isNotEmpty ? url : token));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Salin tautan'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          );
        case 'delete':
          await api.deleteApplication(a.id);
      }
      if (!mounted) return;
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  Future<String?> _askNote() async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tolak pengajuan'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return note;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pengajuan Instruktur')),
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
                        for (final a in _rows)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.md),
                            child: ExpansionTile(
                              title: Text(
                                  a.nama.isEmpty ? a.email : a.nama,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              subtitle: Text(
                                '${a.email}${a.createdAt != null ? ' · ${formatDateTime(a.createdAt)}' : ''}',
                                style: AppText.small,
                              ),
                              trailing: StatusChip(
                                  label: _label(a.status), tone: _tone(a.status)),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (a.tentang.isNotEmpty)
                                        Text(a.tentang),
                                      if (a.skill.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.xs),
                                        Text('Keahlian: ${a.skill}',
                                            style: AppText.small),
                                      ],
                                      if (a.reviewNote != null &&
                                          a.reviewNote!.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.xs),
                                        Text('Catatan tinjauan: ${a.reviewNote}',
                                            style: AppText.small),
                                      ],
                                      const SizedBox(height: AppSpacing.md),
                                      Wrap(
                                        spacing: AppSpacing.xs,
                                        runSpacing: AppSpacing.xs,
                                        children: [
                                          if (a.status == 'submitted')
                                            ActionChip(
                                              label: const Text('Tandai ditinjau'),
                                              onPressed: _busy.contains(a.id)
                                                  ? null
                                                  : () => _act(a, 'review'),
                                            ),
                                          if (a.status == 'submitted' ||
                                              a.status == 'under_review') ...[
                                            ActionChip(
                                              label: const Text('Undang'),
                                              onPressed: _busy.contains(a.id)
                                                  ? null
                                                  : () => _act(a, 'invite'),
                                            ),
                                            ActionChip(
                                              label: const Text('Tolak'),
                                              onPressed: _busy.contains(a.id)
                                                  ? null
                                                  : () => _act(a, 'reject'),
                                            ),
                                          ],
                                          ActionChip(
                                            label: const Text('Hapus'),
                                            onPressed: _busy.contains(a.id)
                                                ? null
                                                : () => _act(a, 'delete'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}
