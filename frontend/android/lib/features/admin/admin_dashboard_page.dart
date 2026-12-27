import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/section_header.dart';
import 'admin_api.dart';
import 'admin_applications_page.dart';
import 'admin_publish_page.dart';

/// Beranda Admin: ringkasan platform + pekerjaan yang membutuhkan
/// tindakan (pembayaran menunggu, pengajuan instruktur, publikasi kursus)
/// di bagian atas, lalu pintasan ke semua area kelola.
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage(
      {super.key, required this.api, this.showAppBar = true, this.onOpenTab});

  final ApiClient api;
  final bool showAppBar;

  /// Pindah tab bawah (1=Kursus, 2=Pengguna, 3=Pembayaran, 4=Lainnya).
  final void Function(int index)? onOpenTab;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  AdminOverview? _data;
  int _pendingPayments = 0;
  int _pendingApplications = 0;
  int _pendingPublish = 0;
  bool _loading = true;
  String? _error;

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
        api.overview(),
        api.payments(status: 'menunggu', limit: 100).catchError((_) => <AdminPaymentRow>[]),
        api
            .applications(status: 'submitted', limit: 1)
            .then<({List<InstructorApplication> items, int total})?>((v) => v)
            .catchError((_) => null),
        api
            .publishRequests(status: 'pending')
            .catchError((_) => <PublishRequestRow>[]),
      ]);
      if (!mounted) return;
      final apps = results[2]
          as ({List<InstructorApplication> items, int total})?;
      setState(() {
        _data = results[0] as AdminOverview;
        _pendingPayments = (results[1] as List<AdminPaymentRow>).length;
        _pendingApplications = apps?.total ?? 0;
        _pendingPublish = (results[3] as List<PublishRequestRow>).length;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goTab(int i) => widget.onOpenTab?.call(i);

  Future<void> _go(Widget page) async {
    await Navigator.of(context)
        .push(AppPageRoute(builder: (_) => page));
    if (mounted) _load();
  }

  Widget _attention({
    required IconData icon,
    required String title,
    required String desc,
    required int count,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.warningSoft,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, color: AppColors.warning, size: 22),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(desc, style: AppText.small),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (count > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text('$count',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
            const SizedBox(width: AppSpacing.xs),
            const Icon(Icons.arrow_forward_ios,
                size: 16, color: AppColors.muted),
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _shortcut(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.primary, size: 22),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = _loading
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
                    const SectionHeader(
                      title: 'Ringkasan Platform',
                      icon: Icons.dashboard_outlined,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        MetricTile(
                            value: '${_data?.totalStudents ?? 0}',
                            label: 'Peserta'),
                        const SizedBox(width: AppSpacing.sm),
                        MetricTile(
                            value: '${_data?.totalTeachers ?? 0}',
                            label: 'Instruktur'),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        MetricTile(
                            value: '${_data?.totalCourses ?? 0}',
                            label: 'Total Kursus',
                            color: AppColors.primaryContainer),
                        const SizedBox(width: AppSpacing.sm),
                        MetricTile(
                            value: '${_data?.totalCertificates ?? 0}',
                            label: 'Sertifikat',
                            color: AppColors.success),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const SectionHeader(
                      title: 'Perlu Tindakan',
                      subtitle: 'Pekerjaan yang menunggu keputusan Anda.',
                      icon: Icons.priority_high,
                      iconColor: AppColors.warning,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _attention(
                      icon: Icons.payments_outlined,
                      title: 'Verifikasi Pembayaran',
                      desc: 'Pembayaran manual yang menunggu verifikasi.',
                      count: _pendingPayments,
                      onTap: () => _goTab(3),
                    ),
                    _attention(
                      icon: Icons.rate_review_outlined,
                      title: 'Pengajuan Instruktur',
                      desc: 'Permohonan menjadi instruktur yang baru masuk.',
                      count: _pendingApplications,
                      onTap: () => _go(AdminApplicationsPage(api: widget.api)),
                    ),
                    _attention(
                      icon: Icons.rocket_launch_outlined,
                      title: 'Publikasi Kursus',
                      desc: 'Pengajuan penerbitan kursus dari instruktur.',
                      count: _pendingPublish,
                      onTap: () => _go(AdminPublishPage(api: widget.api)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const SectionHeader(
                      title: 'Pintasan',
                      icon: Icons.grid_view_outlined,
                      iconColor: AppColors.purple,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final tileWidth = (constraints.maxWidth - 24) / 3;
                        final tiles = [
                          _shortcut(Icons.menu_book_outlined, 'Kursus',
                              () => _goTab(1)),
                          _shortcut(Icons.people_outline, 'Pengguna',
                              () => _goTab(2)),
                          _shortcut(Icons.payments_outlined, 'Pembayaran',
                              () => _goTab(3)),
                          _shortcut(Icons.local_offer_outlined, 'Promo',
                              () => _goTab(4)),
                          _shortcut(Icons.confirmation_number_outlined,
                              'Voucher', () => _goTab(4)),
                          _shortcut(Icons.bar_chart_outlined, 'Laporan',
                              () => _goTab(4)),
                        ];
                        return Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.md,
                          children: [
                            for (final t in tiles)
                              SizedBox(
                                width: tileWidth,
                                child: t,
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              );
    if (widget.showAppBar) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dasbor Admin')),
        body: body,
      );
    }
    return body;
  }
}
