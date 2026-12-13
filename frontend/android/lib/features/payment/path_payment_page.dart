import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import 'payment_api.dart';

/// Beli paket Learning Path (Tahap 1): satu transaksi untuk semua Course.
/// Entitlement seluruh Course termasuk cabang; prereq tetap berlaku.
/// DOKU QRIS dinamis + polling + batal — konsisten dengan halaman Course.
class PathPaymentPage extends StatefulWidget {
  const PathPaymentPage({super.key, required this.api, required this.pathId, this.pathTitle});

  final ApiClient api;
  final int pathId;
  final String? pathTitle;

  @override
  State<PathPaymentPage> createState() => _PathPaymentPageState();
}

class _PathPaymentPageState extends State<PathPaymentPage>
    with WidgetsBindingObserver {
  MyPayment? _payment;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  Timer? _poll;
  Timer? _ticker;
  int _pollAttempt = 0;
  bool _checking = false;
  String? _pollError;

  Uint8List? _qrBytes;
  bool _qrLoading = false;
  String? _qrError;
  bool _refreshing = false;

  static const _backoff = [5, 10, 15];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final p = _payment;
    if (p == null || !p.isPending) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _schedulePoll();
        _startTicker();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _poll?.cancel();
        _ticker?.cancel();
        break;
    }
  }

  Future<void> _restore() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final existing = await PaymentApi(widget.api).minePath(widget.pathId);
      if (!mounted) return;
      setState(() {
        _payment = existing;
        _qrBytes = null;
        _qrError = null;
      });
      if (existing != null && !existing.isVerified && !existing.isRejected) {
        _loadQr();
        _startPolling();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startPolling() {
    _pollAttempt = 0;
    _pollError = null;
    _schedulePoll();
    _startTicker();
  }

  void _stopPolling() {
    _poll?.cancel();
    _ticker?.cancel();
  }

  void _schedulePoll() {
    _poll?.cancel();
    final secs = _backoff[_pollAttempt.clamp(0, _backoff.length - 1)];
    _poll = Timer(Duration(seconds: secs), () async {
      await _check(false);
      if (!mounted) return;
      final p = _payment;
      if (p != null && p.isPending) {
        _pollAttempt = (_pollAttempt + 1).clamp(0, _backoff.length - 1);
        _schedulePoll();
      }
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    final p = _payment;
    if (p == null || !p.isPending || _qrRemaining == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final cur = _payment;
      if (cur == null || !cur.isPending) {
        _ticker?.cancel();
        return;
      }
      setState(() {});
    });
  }

  Future<void> _check(bool manual) async {
    if (_checking) return;
    final current = _payment;
    if (current == null) return;
    _checking = true;
    try {
      final latest = await PaymentApi(widget.api).minePath(widget.pathId);
      if (!mounted || latest == null || latest.id != current.id) return;
      setState(() {
        _payment = latest;
        _pollError = null;
      });
      if (latest.isVerified) {
        _stopPolling();
      }
    } on ApiException catch (e) {
      _pollError = e.message;
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      _checking = false;
    }
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final created = await PaymentApi(widget.api).createPath(widget.pathId);
      if (!mounted) return;
      setState(() {
        _payment = created;
        _qrBytes = null;
        _qrError = null;
      });
      _loadQr();
      _startPolling();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadQr() async {
    final id = _payment?.id;
    if (id == null) return;
    setState(() {
      _qrLoading = true;
      _qrError = null;
    });
    try {
      final bytes = await PaymentApi(widget.api).qrBytes(id);
      if (!mounted) return;
      setState(() => _qrBytes = Uint8List.fromList(bytes));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _qrError = e.message);
    } finally {
      if (mounted) setState(() => _qrLoading = false);
    }
  }

  Future<void> _refreshQr() async {
    final id = _payment?.id;
    if (id == null || _refreshing) return;
    setState(() {
      _refreshing = true;
      _qrError = null;
    });
    try {
      final updated = await PaymentApi(widget.api).refreshDoku(id);
      if (!mounted) return;
      setState(() => _payment = updated);
      await _loadQr();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _qrError = e.message);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Duration? get _qrRemaining {
    final exp = _payment?.dokuExpiresAt;
    if (exp == null || exp.isEmpty) return null;
    final end = DateTime.tryParse(exp);
    if (end == null) return null;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  bool get _qrExpired {
    final r = _qrRemaining;
    return r != null && r == Duration.zero;
  }

  String get _qrCountdown {
    final r = _qrRemaining;
    if (r == null) return '';
    final s = r.inSeconds;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final rest = (s % 60).toString().padLeft(2, '0');
    return '$m:$rest';
  }

  Future<void> _confirmCancel() async {
    final current = _payment;
    if (current == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan pengajuan?'),
        content: Text('Antrean ${current.invoice} (${formatIDR(current.amountExpected)}) akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Tidak')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Ya, batalkan')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await PaymentApi(widget.api).cancel(current.id);
      if (!mounted) return;
      _stopPolling();
      setState(() {
        _payment = null;
        _qrBytes = null;
        _qrError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.pathTitle ?? 'Paket Learning Path')),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _restore)
              : _payment == null
                  ? _checkout()
                  : _statusSection(),
    );
  }

  Widget _checkout() {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg, AppSpacing.lg, AppSpacing.lg,
        AppSpacing.lg + MediaQuery.of(context).padding.bottom + AppSpacing.sm,
      ),
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Text(
                'Satu transaksi untuk seluruh Course termasuk semua cabang. Prereq tetap berlaku — Course terkunci tidak langsung terbuka. Tanpa voucher/promo di versi ini.'),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: _busy ? null : _create,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(_busy ? 'Memproses…' : 'Beli paket (QRIS)'),
        ),
      ],
    );
  }

  Widget _statusSection() {
    final p = _payment!;
    return RefreshIndicator(
      onRefresh: () => _check(true),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg,
          AppSpacing.lg + MediaQuery.of(context).padding.bottom + AppSpacing.sm,
        ),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Invoice ${p.invoice}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: AppSpacing.sm),
                  Text('Tagihan: ${formatIDR(p.amountExpected)}',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: p.isVerified ? Colors.green : p.isRejected ? Colors.red : Colors.amber.shade800,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(_statusLabel(p.status),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: p.isVerified ? Colors.green.shade700 : p.isRejected ? Colors.red.shade700 : Colors.amber.shade800)),
                  ),
                  if (p.isRejected && p.rejectReason != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text('Alasan: ${p.rejectReason}'),
                    ),
                ],
              ),
            ),
          ),
          if (p.isPending) ...[
            const SizedBox(height: AppSpacing.sm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  children: [
                    if (_qrLoading)
                      const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()))
                    else if (_qrBytes != null)
                      Image.memory(_qrBytes!, width: 220, height: 220, fit: BoxFit.contain)
                    else ...[
                      const Icon(Icons.qr_code_2, size: 64, color: Colors.grey),
                      const SizedBox(height: AppSpacing.sm),
                      Text(_qrError ?? 'QR belum tersedia.', textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.sm),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
                        onPressed: _loadQr,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Muat ulang QR'),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    const Text('Pindai dengan m-banking / e-wallet apa pun — nominal tampil otomatis.',
                        textAlign: TextAlign.center),
                    if (_qrRemaining != null && !_qrExpired) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: AppColors.primaryContainer),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text('QR berlaku $_qrCountdown',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                      ),
                    ],
                    if (_qrExpired) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: AppColors.rose),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: const Text('QR kedaluwarsa',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.rose)),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                        onPressed: _refreshing ? null : _refreshQr,
                        icon: _refreshing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.refresh),
                        label: Text(_refreshing ? 'Memperbarui…' : 'Buat QR baru'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _pollError == null
                  ? 'Status diperiksa otomatis. Tarik ke bawah untuk periksa manual.'
                  : 'Refresh terakhir gagal ($_pollError). Tarik ke bawah untuk periksa manual.',
              style: AppText.small),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
              onPressed: _busy ? null : _confirmCancel,
              icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
              label: const Text('Batalkan pengajuan ini', style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
          ],
          if (p.isVerified)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('Pembayaran paket terkonfirmasi. Seluruh Course ter-grant — lanjutkan belajar sesuai prereq di halaman Path.'),
              ),
            ),
        ],
      ),
    );
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'diverifikasi':
        return 'Terkonfirmasi';
      case 'ditolak':
        return 'Gagal';
      default:
        return 'Menunggu pembayaran';
    }
  }
}
