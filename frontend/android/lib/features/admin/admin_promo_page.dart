import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Promo admin: kampanye (daftar + buat + hapus) dan antrean pengajuan
/// instruktur (setujui/tolak). Cermin `/admin/promos` web.
class AdminPromoPage extends StatefulWidget {
  const AdminPromoPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminPromoPage> createState() => _AdminPromoPageState();
}

class _AdminPromoPageState extends State<AdminPromoPage> {
  List<AdminPromoCampaign> _campaigns = [];
  List<PromoProposalAdmin> _proposals = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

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
      final api = AdminApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.adminPromos(),
        api.adminProposals(status: 'pending').catchError((_) => <PromoProposalAdmin>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _campaigns = results[0] as List<AdminPromoCampaign>;
        _proposals = results[1] as List<PromoProposalAdmin>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteCampaign(AdminPromoCampaign c) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus kampanye?',
      message: 'Kampanye “${c.title}” akan dihapus permanen beserta anggotanya.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(c.slug));
    try {
      await AdminApi(widget.api).deletePromo(c.slug);
      if (!mounted) return;
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(c.slug));
    }
  }

  Future<void> _decideProposal(PromoProposalAdmin p, bool approve) async {
    String? note;
    if (!approve) {
      final ctrl = TextEditingController();
      note = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tolak pengajuan'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Alasan penolakan (opsional)'),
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
      if (note == null) return;
    }
    final key = 'prop-${p.id}';
    setState(() => _busy.add(key));
    try {
      final api = AdminApi(widget.api);
      if (approve) {
        await api.approveProposal(p.id);
      } else {
        await api.rejectProposal(p.id, note);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(approve
              ? 'Pengajuan disetujui.'
              : 'Pengajuan ditolak.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final slugCtrl = TextEditingController();
    final badgeCtrl = TextEditingController();
    final discountCtrl = TextEditingController();
    var type = 'diskon';
    var submitting = false;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Kampanye Promo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul kampanye'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: slugCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Slug URL',
                    hintText: 'cth. promo-akhir-tahun',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipe'),
                  items: const [
                    DropdownMenuItem(value: 'diskon', child: Text('Diskon')),
                    DropdownMenuItem(value: 'kurasi', child: Text('Kurasi')),
                    DropdownMenuItem(value: 'patungan', child: Text('Patungan')),
                  ],
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => type = v ?? 'diskon'),
                ),
                if (type == 'diskon') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: discountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Diskon persen (1–100)',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Label badge (opsional)'),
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
                            content: Text('Judul dan slug wajib diisi.')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        await AdminApi(widget.api).createPromo({
                          'slug': slug,
                          'title': title,
                          'type': type,
                          if (badgeCtrl.text.trim().isNotEmpty)
                            'badgeLabel': badgeCtrl.text.trim(),
                          if (type == 'diskon' &&
                              discountCtrl.text.trim().isNotEmpty)
                            'discountPercent': int.tryParse(
                                discountCtrl.text
                                    .replaceAll(RegExp(r'[^0-9]'), '')),
                          'status': 'active',
                        });
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Buat Kampanye'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    slugCtrl.dispose();
    badgeCtrl.dispose();
    discountCtrl.dispose();
    if (done == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Promo')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Buat Kampanye'),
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
                      const SectionHeader(
                        title: 'Pengajuan Instruktur',
                        subtitle: 'Menunggu keputusan admin.',
                        icon: Icons.rate_review_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_proposals.isEmpty)
                        StateViews.empty('Tidak ada pengajuan menunggu',
                            'Pengajuan instruktur akan tampil di sini.')
                      else
                        for (final p in _proposals)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(p.courseTitle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${p.campaignTitle}'
                                    '${p.proposerName != null ? ' · oleh ${p.proposerName}' : ''}'
                                    '${p.note != null && p.note!.isNotEmpty ? '\nCatatan: ${p.note}' : ''}',
                                    style: AppText.small,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: _busy.contains('prop-${p.id}')
                                              ? null
                                              : () => _decideProposal(p, true),
                                          child: const Text('Setujui'),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _busy.contains('prop-${p.id}')
                                              ? null
                                              : () => _decideProposal(p, false),
                                          style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.rose),
                                          child: const Text('Tolak'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      const SizedBox(height: AppSpacing.md),
                      const SectionHeader(
                        title: 'Kampanye',
                        icon: Icons.campaign_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_campaigns.isEmpty)
                        StateViews.empty('Belum ada kampanye',
                            'Buat kampanye promo pertama Anda.')
                      else
                        for (final c in _campaigns)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: ListTile(
                              leading: const Icon(Icons.local_offer_outlined,
                                  color: AppColors.primary),
                              title: Text(c.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${c.type} · ${c.courseCount} kursus'
                                '${c.discountPercent != null ? ' · diskon ${c.discountPercent}%' : ''}'
                                '${c.endsAt != null ? ' · berakhir ${formatDateTime(c.endsAt)}' : ''}',
                                style: AppText.small,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  StatusChip(
                                    label: c.status.isEmpty
                                        ? 'Aktif'
                                        : payoutStatusLabel(c.status),
                                    tone: StatusTone.info,
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus kampanye',
                                    icon: const Icon(Icons.delete_outline,
                                        color: AppColors.rose),
                                    onPressed: _busy.contains(c.slug)
                                        ? null
                                        : () => _deleteCampaign(c),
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
