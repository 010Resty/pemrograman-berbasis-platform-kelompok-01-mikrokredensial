import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import 'instructor_api.dart';

/// Pendapatan instruktur: ringkasan (total, tersedia, tertunda, dibayar),
/// pendapatan per kursus, riwayat penarikan, dan form ajukan penarikan.
/// Sumber: `GET /me/earnings`, `GET/POST /me/payouts` (paritas web).
class InstructorRevenuePage extends StatefulWidget {
  const InstructorRevenuePage({super.key, required this.api});

  final ApiClient api;

  @override
  State<InstructorRevenuePage> createState() => _InstructorRevenuePageState();
}

class _InstructorRevenuePageState extends State<InstructorRevenuePage> {
  Earnings? _earnings;
  List<PayoutRow> _payouts = [];
  bool _loading = true;
  String? _error;
  bool _submitting = false;

  final _amountCtrl = TextEditingController();
  final _bankCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _bankCtrl.dispose();
    _accountCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = InstructorApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.earnings(),
        api.payouts().catchError((_) => <PayoutRow>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _earnings = results[0] as Earnings;
        _payouts = results[1] as List<PayoutRow>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitPayout() async {
    final amount = int.tryParse(_amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final min = _earnings?.minWithdrawal ?? 0;
    final available = _earnings?.available ?? 0;
    String? err;
    if (amount == null || amount <= 0) {
      err = 'Isi nominal penarikan yang valid.';
    } else if (min > 0 && amount < min) {
      err = 'Nominal minimal penarikan ${formatIDR(min)}.';
    } else if (amount > available) {
      err = 'Nominal melebihi saldo tersedia (${formatIDR(available)}).';
    } else if (_bankCtrl.text.trim().isEmpty) {
      err = 'Isi nama bank.';
    } else if (_accountCtrl.text.trim().isEmpty) {
      err = 'Isi nomor rekening.';
    } else if (_nameCtrl.text.trim().isEmpty) {
      err = 'Isi nama pemilik rekening.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await InstructorApi(widget.api).requestPayout(
        amount: amount!,
        bankName: _bankCtrl.text.trim(),
        accountNumber: _accountCtrl.text.trim(),
        accountName: _nameCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pengajuan penarikan terkirim. Menunggu proses admin.')));
      _amountCtrl.clear();
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return StateViews.loading('Memuat pendapatan…');
    if (_error != null && _earnings == null) {
      return StateViews.error(_error!, _load);
    }
    final e = _earnings;
    final maxEarned =
        e == null || e.courses.isEmpty ? 1 : e.courses.map((c) => c.earned).reduce((a, b) => a > b ? a : b);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md + MediaQuery.of(context).padding.bottom + AppSpacing.sm,
        ),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AuthErrorInlineRevenue(message: _error!),
            ),
          if (e != null) ...[
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.payments_outlined,
                            size: 18, color: AppColors.primary),
                        SizedBox(width: AppSpacing.sm),
                        Text('Total Pendapatan', style: AppText.caption),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(formatIDR(e.totalEarned),
                        style: AppText.display.copyWith(fontSize: 26)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                        'Bagi hasil ${e.percent}% · minimal penarikan ${formatIDR(e.minWithdrawal)}',
                        style: AppText.small),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        MetricTile(
                            value: formatIDR(e.available),
                            label: 'Tersedia',
                            color: AppColors.success),
                        const SizedBox(width: AppSpacing.sm),
                        MetricTile(
                            value: formatIDR(e.pending),
                            label: 'Tertunda',
                            color: AppColors.warning),
                        const SizedBox(width: AppSpacing.sm),
                        MetricTile(
                            value: formatIDR(e.paid),
                            label: 'Sudah Dibayar',
                            color: AppColors.primaryContainer),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(
              title: 'Pendapatan per Kursus',
              icon: Icons.bar_chart_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (e.courses.isEmpty)
              StateViews.empty('Belum ada pendapatan',
                  'Pendapatan per kursus akan tampil setelah ada pembayaran terverifikasi.')
            else
              for (final c in e.courses)
                Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(c.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ),
                            Text(formatIDR(c.earned),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary)),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text('${c.payments} pembayaran terverifikasi',
                            style: AppText.small),
                        const SizedBox(height: AppSpacing.xs),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: LinearProgressIndicator(
                            value: maxEarned <= 0
                                ? 0
                                : (c.earned / maxEarned).clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: AppColors.primarySoft,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.primaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(
              title: 'Ajukan Penarikan',
              icon: Icons.account_balance_wallet_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Nominal penarikan (Rp)',
                        prefixText: 'Rp ',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _bankCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama bank',
                        hintText: 'cth. BCA, Mandiri, BRI',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _accountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Nomor rekening',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama pemilik rekening',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    LoadingButton(
                      label: 'Ajukan Penarikan',
                      icon: Icons.send_outlined,
                      loading: _submitting,
                      loadingLabel: 'Mengirim…',
                      onPressed: _submitPayout,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(
            title: 'Riwayat Penarikan',
            icon: Icons.receipt_long_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_payouts.isEmpty)
            StateViews.empty('Belum ada penarikan',
                'Riwayat pengajuan penarikan akan tampil di sini.')
          else
            for (final p in _payouts)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  leading: const Icon(Icons.account_balance_outlined,
                      color: AppColors.primary),
                  title: Text(formatIDR(p.amount),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    '${p.bankName} · ${p.accountName}'
                    '${p.createdAt != null ? ' · ${formatDateTime(p.createdAt)}' : ''}'
                    '${p.rejectReason != null ? '\nDitolak: ${p.rejectReason}' : ''}',
                    style: AppText.small,
                  ),
                  trailing: StatusChip(
                    label: payoutStatusLabel(p.status),
                    tone: payoutTone(p.status),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// Banner galat inline (menghindari ketergantungan pada AuthErrorInline).
class AuthErrorInlineRevenue extends StatelessWidget {
  const AuthErrorInlineRevenue({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.red.shade300),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(message,
          style: const TextStyle(fontSize: 12, color: AppColors.rose)),
    );
  }
}
