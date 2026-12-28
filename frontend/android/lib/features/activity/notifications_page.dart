import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../core/notification_center.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../certificate/certificate_api.dart';
import '../certificate/certificates_page.dart';
import '../payment/payment_api.dart';
import '../payment/payment_history_page.dart';
import '../payment/payment_page.dart';
import '../promo/patungan_group_page.dart';
import '../promo/promo_api.dart';

/// Halaman Notifikasi peserta: pembayaran menunggu/ditolak + sertifikat
/// terbit, dimuat dari API yang sudah ada (tanpa Firebase/FCM).
///
/// Lencana BARU dihitung [NotificationCenter.check] (diff vs terakhir
/// dilihat, disimpan lokal) sebelum [NotificationCenter.markAllSeen]
/// menandai semuanya sudah dibaca. Selama halaman aktif, daftar
/// diperiksa ulang tiap 60 detik (polling seperti badge web) dan bisa
/// ditarik manual (pull-to-refresh).
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage>
    with WidgetsBindingObserver {
  List<MyPayment> _pending = [];
  List<MyPayment> _rejected = [];
  List<PatunganGroupSummary> _patunganInvites = [];
  List<MyCertificate> _certs = [];
  List<FreshAlert> _fresh = [];
  DateTime? _checkedAt;
  bool _loading = true;
  bool _inFlight = false;
  bool _resumed = true;
  String? _error;
  Timer? _timer;

  late final NotificationCenter _center = NotificationCenter(widget.api);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && _resumed) _load();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && mounted) _load();
  }

  Future<void> _load() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      final (pending, rejected, certs, patungan) = await (
        PaymentApi(widget.api).mineList(status: 'menunggu', limit: 50),
        PaymentApi(widget.api).mineList(status: 'ditolak', limit: 50),
        CertificateApi(widget.api).mine(),
        // Undangan patungan: kegagalan endpoint ini tidak menggagalkan
        // notifikasi pembayaran/sertifikat (fallback daftar kosong).
        PatunganApi(widget.api)
            .mine()
            .catchError((_) => <PatunganGroupSummary>[]),
      ).wait;

      final check = await _center.check(
        fetchPending: () async => [
          for (final p in pending.items)
            {
              'invoice': p.invoice,
              'subtitle':
                  '${p.courseTitle ?? 'Pembayaran'} · ${formatIDR(p.amountExpected)}',
            },
        ],
        fetchRejected: () async => [
          for (final p in rejected.items)
            {
              'invoice': p.invoice,
              'subtitle':
                  '${p.courseTitle ?? 'Pembayaran'} · ${formatIDR(p.amountExpected)}'
                  '${p.rejectReason != null ? ' · ${p.rejectReason}' : ''}',
            },
        ],
        fetchCerts: () async => [
          for (final c in certs)
            {
              'code': c.code,
              'subtitle': c.moduleTitle ?? c.courseTitle,
            },
        ],
      );

      if (!mounted) return;
      setState(() {
        _pending = pending.items;
        _rejected = rejected.items;
        _patunganInvites = patungan
            .where((g) => g.status == 'pending' && g.inviteStatus == 'pending')
            .toList();
        _certs = certs;
        _fresh = check.fresh;
        _checkedAt = check.checkedAt;
        _error = null;
      });

      // Setelah termuat & lencana BARU terhitung: tandai sudah dilihat.
      await _center.markAllSeen(
        pendingIds: pending.items.map((p) => p.invoice).toList(),
        rejectedIds: rejected.items.map((p) => p.invoice).toList(),
        certCodes: certs.map((c) => c.code).toList(),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      _inFlight = false;
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isFresh(String kind, String id) =>
      _fresh.any((a) => a.kind == kind && a.title.contains(id));

  void _openPayment(MyPayment p) {
    if (p.courseId != null) {
      Navigator.of(context).push(
        AppPageRoute(
          builder: (_) => PaymentPage(api: widget.api, courseId: p.courseId!),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      AppPageRoute(builder: (_) => PaymentHistoryPage(api: widget.api)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final empty = _pending.isEmpty &&
        _rejected.isEmpty &&
        _patunganInvites.isEmpty &&
        _certs.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: _loading
          ? StateViews.loading('Memuat notifikasi…')
          : _error != null && empty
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
                      if (_checkedAt != null)
                        Text(
                          'Diperiksa ${formatDateTime(_checkedAt!.toIso8601String())} · otomatis tiap 60 detik',
                          style: AppText.small,
                        ),
                      if (empty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        StateViews.empty(
                          'Tidak ada notifikasi',
                          'Pembayaran menunggu/ditolak, undangan patungan, dan sertifikat baru akan muncul di sini.',
                          icon: Icons.notifications_none_outlined,
                        ),
                      ],
                      if (_pending.isNotEmpty) ...[
                        _header('Pembayaran menunggu verifikasi'),
                        for (final p in _pending)
                          _paymentTile(p, 'pending', StatusTone.warning,
                              'Menunggu verifikasi'),
                      ],
                      if (_patunganInvites.isNotEmpty) ...[
                        _header('Undangan patungan'),
                        for (final g in _patunganInvites)
                          Padding(
                            padding:
                                const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Card(
                              margin: EdgeInsets.zero,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                side: BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                leading: const Icon(
                                    Icons.group_outlined,
                                    color: AppColors.warning),
                                title: Text(g.courseTitle ?? g.code),
                                subtitle: Text(
                                  '${g.code} · iuranmu ${formatIDR(g.myShare)}',
                                  style: AppText.small,
                                ),
                                trailing: const StatusChip(
                                    label: 'Menunggu jawaban',
                                    tone: StatusTone.warning),
                                onTap: () => Navigator.of(context).push(
                                  AppPageRoute(
                                    builder: (_) => PatunganGroupPage(
                                        api: widget.api, groupId: g.id),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (_rejected.isNotEmpty) ...[
                        _header('Pembayaran ditolak'),
                        for (final p in _rejected)
                          _paymentTile(
                              p, 'rejected', StatusTone.danger, 'Ditolak'),
                      ],
                      if (_certs.isNotEmpty) ...[
                        _header('Sertifikat terbit'),
                        for (final c in _certs)
                          Padding(
                            padding:
                                const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Card(
                              margin: EdgeInsets.zero,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                side: BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.verified,
                                    color: AppColors.success),
                                title: Text(c.moduleTitle ?? c.courseTitle),
                                subtitle: Text(
                                  '${c.code} · ${formatDateTime(c.issuedAt)}',
                                  style: AppText.small,
                                ),
                                trailing: _isFresh('certificate', c.code)
                                    ? const StatusChip(
                                        label: 'BARU', tone: StatusTone.info)
                                    : null,
                                onTap: () => Navigator.of(context).push(
                                  AppPageRoute(
                                    builder: (_) => CertificatesPage(
                                        api: widget.api),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _header(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          0, AppSpacing.md, 0, AppSpacing.sm),
      child: Text(label, style: AppText.section),
    );
  }

  Widget _paymentTile(
      MyPayment p, String kind, StatusTone tone, String statusLabel) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.border),
        ),
        child: ListTile(
          leading: Icon(
            kind == 'pending'
                ? Icons.hourglass_top_outlined
                : Icons.cancel_outlined,
            color: kind == 'pending' ? AppColors.warning : AppColors.rose,
          ),
          title: Text(p.invoice),
          subtitle: Text(
            '${p.courseTitle ?? 'Pembayaran'} · ${formatIDR(p.amountExpected)}'
            '${p.rejectReason != null ? ' · ${p.rejectReason}' : ''}',
            style: AppText.small,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusChip(label: statusLabel, tone: tone),
              if (_isFresh(kind, p.invoice)) ...[
                const SizedBox(width: AppSpacing.xs),
                const StatusChip(label: 'BARU', tone: StatusTone.info),
              ],
            ],
          ),
          onTap: () => _openPayment(p),
        ),
      ),
    );
  }
}
