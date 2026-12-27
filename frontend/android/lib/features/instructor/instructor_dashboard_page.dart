import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/section_header.dart';
import 'instructor_api.dart';

/// Beranda Instruktur: sapaan, ringkasan mengajar (kursus/peserta/menunggu),
/// pintasan, antrean penilaian teratas, dan kursus terbaru. Semua angka
/// dari server (`/instructor/dashboard`, kursusku, antrean, sertifikat).
class InstructorDashboardPage extends StatefulWidget {
  const InstructorDashboardPage({
    super.key,
    required this.api,
    required this.user,
    this.onOpenTab,
  });

  final ApiClient api;
  final AppUser user;

  /// Pindah tab (1=Kursusku, 2=Penilaian, 3=Sertifikat, 4=Lainnya).
  final void Function(int index)? onOpenTab;

  @override
  State<InstructorDashboardPage> createState() =>
      _InstructorDashboardPageState();
}

class _InstructorDashboardPageState extends State<InstructorDashboardPage> {
  DashboardTotals? _totals;
  InstCertificateSummary? _cert;
  List<InstructorCourse> _courses = [];
  List<ReviewQueueCourse> _queue = [];
  bool _loading = true;
  String? _error;

  String get _firstName {
    final parts = widget.user.name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? 'Instruktur' : parts.first;
  }

  int get _pendingReviews {
    var n = _totals?.pendingReviews ?? 0;
    if (n == 0) {
      for (final c in _queue) {
        for (final t in c.tasks) {
          n += t.pending;
        }
      }
    }
    return n;
  }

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
      final api = InstructorApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.dashboard().then<DashboardTotals?>((v) => v).catchError((_) => null),
        api.myCourses().catchError((_) => <InstructorCourse>[]),
        api.reviewQueue().catchError((_) => <ReviewQueueCourse>[]),
        api.certSummary()
            .then<InstCertificateSummary?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      final totals = results[0] as DashboardTotals?;
      final courses = results[1] as List<InstructorCourse>;
      final queue = results[2] as List<ReviewQueueCourse>;
      if (totals == null && courses.isEmpty && queue.isEmpty) {
        setState(() => _error = 'Gagal memuat beranda instruktur.');
        return;
      }
      setState(() {
        _totals = totals;
        _courses = courses;
        _queue = queue;
        _cert = results[3] as InstCertificateSummary?;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goTab(int i) {
    final go = widget.onOpenTab;
    if (go != null) go(i);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return StateViews.loading('Memuat beranda…');
    if (_error != null) return StateViews.error(_error!, _load);
    final pending = _pendingReviews;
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
          Text('Halo, $_firstName', style: AppText.display),
          const SizedBox(height: AppSpacing.xs),
          const Text('Selamat datang kembali di portal instruktur.',
              style: AppText.small),
          const SizedBox(height: AppSpacing.lg),
          _summaryCard(),
          const SizedBox(height: AppSpacing.lg),
          if (pending > 0) ...[
            SectionHeader(
              title: 'Perlu Dinilai',
              subtitle: '$pending pengumpulan menunggu penilaian Anda.',
              icon: Icons.fact_check_outlined,
              iconColor: AppColors.warning,
              actionLabel: 'Nilai',
              onAction: () => _goTab(2),
            ),
            const SizedBox(height: AppSpacing.sm),
            _pendingCard(pending),
            const SizedBox(height: AppSpacing.lg),
          ],
          const SectionHeader(
            title: 'Pintasan',
            icon: Icons.grid_view_outlined,
            iconColor: AppColors.purple,
          ),
          const SizedBox(height: AppSpacing.sm),
          _shortcuts(),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: 'Kursus Terakhir',
            icon: Icons.menu_book_outlined,
            actionLabel: 'Semua',
            onAction: () => _goTab(1),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_courses.isEmpty)
            StateViews.empty('Belum ada kursus',
                'Kursus yang Anda ampu akan tampil di sini.')
          else
            for (final c in _courses.take(3))
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  leading: const Icon(Icons.school_outlined,
                      color: AppColors.primary),
                  title: Text(c.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${c.studentCount} peserta'
                    '${c.pendingCount > 0 ? ' · ${c.pendingCount} menunggu dinilai' : ''}',
                    style: AppText.small,
                  ),
                  trailing: const Icon(Icons.chevron_right,
                      size: 18, color: AppColors.muted),
                  onTap: () => _goTab(1),
                ),
              ),
        ],
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, AppColors.heroEnd],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.hero,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('RINGKASAN MENGAJAR',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: AppColors.muted)),
                      SizedBox(height: AppSpacing.xs),
                      Text('Aktivitas Instruktur', style: AppText.section),
                    ],
                  ),
                ),
                IconButton(
                 tooltip: 'Muat ulang',
                  icon: const Icon(Icons.refresh, color: AppColors.primary),
                  onPressed: _load,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                MetricTile(
                  value: '${_totals?.activeCourses ?? _courses.length}',
                  label: 'Kursus Aktif',
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                MetricTile(
                  value: '${_totals?.totalStudents ?? 0}',
                  label: 'Total Peserta',
                  color: AppColors.primaryContainer,
                ),
                const SizedBox(width: AppSpacing.sm),
                MetricTile(
                  value: '${_cert?.issuedActiveCount ?? 0}',
                  label: 'Sertifikat Aktif',
                  color: AppColors.success,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pendingCard(int pending) {
    final rows = <Widget>[];
    for (final c in _queue) {
      for (final t in c.tasks.where((t) => t.pending > 0)) {
        rows.add(ListTile(
          dense: true,
          leading: const Icon(Icons.assignment_outlined,
              color: AppColors.warning),
          title: Text(t.title,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${c.title} · ${t.pending} menunggu',
              style: AppText.small),
          trailing: const Icon(Icons.chevron_right,
              size: 18, color: AppColors.muted),
          onTap: () => _goTab(2),
        ));
        if (rows.length >= 3) break;
      }
      if (rows.length >= 3) break;
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.fact_check_outlined,
                color: AppColors.warning),
            title: Text('$pending pengumpulan menunggu penilaian'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => _goTab(2),
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _shortcuts() {
    final tiles = [
      _tile(Icons.menu_book_outlined, 'Kursusku', AppColors.primarySoft,
          AppColors.primary, () => _goTab(1)),
      _tile(Icons.fact_check_outlined, 'Penilaian', AppColors.warningSoft,
          AppColors.warning, () => _goTab(2)),
      _tile(Icons.workspace_premium_outlined, 'Sertifikat',
          AppColors.successSoft, AppColors.success, () => _goTab(3)),
      _tile(Icons.payments_outlined, 'Pendapatan', AppColors.infoSoft,
          AppColors.info, () => _goTab(4)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - 24) / 3;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final t in tiles)
              SizedBox(
                width: tileWidth,
                child: InkWell(
                  onTap: t.$4,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md),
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
                          decoration: BoxDecoration(
                            color: t.$2,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(t.$1, color: t.$3, size: 22),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(t.$5,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  (IconData, Color, Color, VoidCallback, String) _tile(
          IconData icon, String label, Color bg, Color fg, VoidCallback onTap) =>
      (icon, bg, fg, onTap, label);
}
