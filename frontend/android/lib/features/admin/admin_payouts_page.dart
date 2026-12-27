import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Bagi Hasil admin: pengaturan persen/minimal + antrean penarikan
/// (setujui / tolak / tandai ditransfer). Cermin `/admin/bagi-hasil` web.
class AdminPayoutsPage extends StatefulWidget {
  const AdminPayoutsPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminPayoutsPage> createState() => _AdminPayoutsPageState();
}

class _AdminPayoutsPageState extends State<AdminPayoutsPage> {
  List<AdminPayoutRow> _rows = [];
  int _percent = 0;
  int _minWithdrawal = 0;
  bool _loading = true;
  String? _error;
  String _filter = 'diajukan';
  final Set<int> _busy = {};
  bool _savingSettings = false;

  final _percentCtrl = TextEditingController();
  final _minCtrl = TextEditingController();

  static const _filters = [
    ('diajukan', 'Diajukan'),
    ('diproses', 'Diproses'),
    ('berhasil', 'Berhasil'),
    ('ditolak', 'Ditolak'),
    ('all', 'Semua'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _percentCtrl.dispose();
    _minCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = AdminApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.adminPayouts(status: _filter == 'all' ? null : _filter),
        api
            .revenueSettings()
            .then<({int percent, int minWithdrawal})?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      final settings = results[1] as ({int percent, int minWithdrawal})?;
      setState(() {
        _rows = results[0] as List<AdminPayoutRow>;
        if (settings != null) {
          _percent = settings.percent;
          _minWithdrawal = settings.minWithdrawal;
          _percentCtrl.text = '$_percent';
          _minCtrl.text = '$_minWithdrawal';
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    final percent =
        int.tryParse(_percentCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final min =
        int.tryParse(_minCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (percent == null || percent < 0 || percent > 100 || min == null || min < 0) {
      setState(() => _error = 'Persen 0–100 dan minimal penarikan ≥ 0 wajib valid.');
      return;
    }
    setState(() {
      _savingSettings = true;
      _error = null;
    });
    try {
      await AdminApi(widget.api)
          .updateRevenueSettings(percent: percent, minWithdrawal: min);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengaturan bagi hasil tersimpan.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _process(AdminPayoutRow p, String action) async {
    String? reason;
    if (action == 'tolak') {
      final ctrl = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tolak penarikan'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Alasan penolakan'),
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
      if (reason == null || !mounted) return;
    }
    final labels = {
      'setujui': 'setujui penarikan ini?',
      'tolak': 'tolak penarikan ini?',
      'tandai-ditransfer': 'tandai penarikan ini sudah ditransfer?',
    };
    final ok = await confirmDialog(
      context,
      title: 'Proses penarikan',
      message: 'Yakin ${labels[action]}',
      confirmText: 'Ya, proses',
      danger: action == 'tolak',
    );
    if (ok != true) return;
    setState(() => _busy.add(p.id));
    try {
      await AdminApi(widget.api).processPayout(p.id, action, reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Penarikan diproses.')));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bagi Hasil')),
      body: _loading
          ? StateViews.loading()
          : _error != null && _rows.isEmpty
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
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Text(_error!,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.rose)),
                        ),
                      const SectionHeader(
                        title: 'Pengaturan Bagi Hasil',
                        icon: Icons.settings_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  MetricTile(
                                      value: '$_percent%',
                                      label: 'Persentase Instruktur'),
                                  const SizedBox(width: AppSpacing.sm),
                                  MetricTile(
                                      value: formatIDR(_minWithdrawal),
                                      label: 'Minimal Penarikan'),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              TextField(
                                controller: _percentCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Persentase instruktur (%)',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: _minCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Minimal penarikan (Rp)',
                                  prefixText: 'Rp ',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              LoadingButton(
                                label: 'Simpan Pengaturan',
                                icon: Icons.save_outlined,
                                loading: _savingSettings,
                                loadingLabel: 'Menyimpan…',
                                onPressed: _saveSettings,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const SectionHeader(
                        title: 'Antrean Penarikan',
                        icon: Icons.receipt_long_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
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
                        StateViews.empty('Tidak ada penarikan',
                            'Penarikan pada filter ini akan tampil di sini.')
                      else
                        for (final p in _rows)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                            p.instructorName.isEmpty
                                                ? p.instructorEmail
                                                : p.instructorName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800)),
                                      ),
                                      StatusChip(
                                        label: payoutStatusLabel(p.status),
                                        tone: payoutTone(p.status),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(formatIDR(p.amount),
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary)),
                                  Text(
                                    '${p.bankName} · ${p.accountName}'
                                    '${p.createdAt != null ? ' · ${formatDateTime(p.createdAt)}' : ''}'
                                    '${p.rejectReason != null ? '\nDitolak: ${p.rejectReason}' : ''}',
                                    style: AppText.small,
                                  ),
                                  if (p.status == 'diajukan' ||
                                      p.status == 'diproses') ...[
                                    const SizedBox(height: AppSpacing.md),
                                    Wrap(
                                      spacing: AppSpacing.xs,
                                      runSpacing: AppSpacing.xs,
                                      children: [
                                        ActionChip(
                                          label: const Text('Setujui'),
                                          onPressed: _busy.contains(p.id)
                                              ? null
                                              : () => _process(p, 'setujui'),
                                        ),
                                        ActionChip(
                                          label: const Text('Tolak'),
                                          onPressed: _busy.contains(p.id)
                                              ? null
                                              : () => _process(p, 'tolak'),
                                        ),
                                        ActionChip(
                                          label:
                                              const Text('Tandai ditransfer'),
                                          onPressed: _busy.contains(p.id)
                                              ? null
                                              : () => _process(
                                                  p, 'tandai-ditransfer'),
                                        ),
                                      ],
                                    ),
                                  ],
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
