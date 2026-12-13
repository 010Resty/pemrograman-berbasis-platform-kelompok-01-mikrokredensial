import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../payment/path_payment_page.dart';
import '../payment/payment_api.dart';
import 'path_api.dart';

/// Detail Learning Path: harga paket, status milik, enroll gratis / beli paket.
/// - Gratis (priceNominal 0): tombol Daftar → enroll.
/// - Berbayar + sudah dimiliki (pembayaran paket diverifikasi): sembunyikan tombol beli.
/// - Berbayar + belum dimiliki: tombol Beli paket → [PathPaymentPage].
/// Setelah kembali dari pembayaran, status dimuat ulang.
class PathDetailPage extends StatefulWidget {
  const PathDetailPage({super.key, required this.api, required this.pathId});

  final ApiClient api;
  final int pathId;

  @override
  State<PathDetailPage> createState() => _PathDetailPageState();
}

class _PathDetailPageState extends State<PathDetailPage> {
  Map<String, Object?>? _detail;
  bool _loading = true;
  String? _error;
  bool _enrolling = false;
  MyPayment? _pathPayment;

  String get _title => '${_detail?['title'] ?? 'Path #${widget.pathId}'}';
  int get _priceNominal {
    final v = _detail?['priceNominal'];
    if (v is int) return v;
    return int.tryParse('$v') ?? 0;
  }
  String get _priceLabel {
    final l = '${_detail?['priceLabel'] ?? ''}';
    if (l.isNotEmpty) return l;
    return _priceNominal <= 0 ? 'GRATIS' : formatIDR(_priceNominal);
  }
  String get _desc => '${_detail?['description'] ?? ''}';
  bool get _isFree => _priceNominal <= 0;
  bool get _owned => _pathPayment?.isVerified == true;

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
      final results = await Future.wait([
        PathApi(widget.api).detail(widget.pathId),
        PaymentApi(widget.api).minePath(widget.pathId),
      ]);
      if (!mounted) return;
      setState(() {
        _detail = results[0] as Map<String, Object?>;
        _pathPayment = results[1] as MyPayment?;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _enrollFree() async {
    setState(() => _enrolling = true);
    try {
      await PathApi(widget.api).enroll(widget.pathId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Berhasil mendaftar Path. Selamat belajar!')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _enrolling = false);
    }
  }

  Future<void> _openBuy() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PathPaymentPage(
          api: widget.api,
          pathId: widget.pathId,
          pathTitle: _title,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Learning Path')),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      Text(_title, style: AppText.title.copyWith(fontSize: 20)),
                      const SizedBox(height: AppSpacing.xs),
                      Text(_priceLabel,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _isFree ? AppColors.success : AppColors.ink,
                          )),
                      if (_desc.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(_desc, style: AppText.body),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      if (_owned) ...[
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(AppSpacing.lg),
                            child: Row(children: [
                              Icon(Icons.check_circle, color: AppColors.success),
                              SizedBox(width: AppSpacing.sm),
                              Expanded(child: Text('Anda memiliki paket ini. Semua Course ter-grant — ikuti sesuai prereq.')),
                            ]),
                          ),
                        ),
                      ] else if (_isFree) ...[
                        FilledButton.icon(
                          onPressed: _enrolling ? null : _enrollFree,
                          icon: const Icon(Icons.play_arrow),
                          label: Padding(
                            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                            child: Text(_enrolling ? 'Mendaftar…' : 'Daftar gratis & mulai belajar'),
                          ),
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        ),
                      ] else ...[
                        FilledButton.icon(
                          onPressed: _openBuy,
                          icon: const Icon(Icons.qr_code),
                          label: Padding(
                            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                            child: Text('Beli paket ($_priceLabel)'),
                          ),
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const Text(
                          'Satu transaksi untuk semua Course termasuk cabang. Prereq tetap berlaku.',
                          style: AppText.small,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}
