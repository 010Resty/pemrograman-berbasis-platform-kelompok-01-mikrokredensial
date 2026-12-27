import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import 'patungan_group_page.dart';
import 'promo_api.dart';

/// Grup patungan saya (cermin web `patungan/saya`).
class PatunganMinePage extends StatefulWidget {
  const PatunganMinePage({super.key, required this.api});

  final ApiClient api;

  @override
  State<PatunganMinePage> createState() => _PatunganMinePageState();
}

class _PatunganMinePageState extends State<PatunganMinePage> {
  List<PatunganGroupSummary> _groups = [];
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
      final rows = await PatunganApi(widget.api).mine();
      if (!mounted) return;
      setState(() => _groups = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  (String, StatusTone) _status(PatunganGroupSummary g) => switch (g.status) {
        'complete' => ('Complete', StatusTone.success),
        'expired' => ('Kedaluwarsa', StatusTone.neutral),
        'cancelled' => ('Dibatalkan', StatusTone.neutral),
        _ => ('Pending · ${g.paidCount}/${g.memberCount}', StatusTone.warning),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Grup Patunganku')),
      body: _loading
          ? StateViews.loading('Memuat grup…')
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _groups.isEmpty
                      ? ListView(children: [
                          StateViews.empty(
                            'Belum ada grup patungan',
                            'Buat grup baru dari halaman promo patungan.',
                            icon: Icons.people_outline,
                          ),
                        ])
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md +
                                MediaQuery.of(context).padding.bottom +
                                AppSpacing.sm,
                          ),
                          itemCount: _groups.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, i) {
                            final g = _groups[i];
                            final (label, tone) = _status(g);
                            return Card(
                              margin: EdgeInsets.zero,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                side: BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.sm),
                                title: Row(
                                  children: [
                                    Text(g.code,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary)),
                                    const SizedBox(width: AppSpacing.sm),
                                    StatusChip(label: label, tone: tone),
                                    if (g.inviteStatus == 'pending' &&
                                        g.status == 'pending') ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      const StatusChip(
                                          label: 'Undangan — perlu jawaban',
                                          tone: StatusTone.info),
                                    ],
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      g.courseTitle ??
                                          'Kursus #${g.courseId}',
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      'Total ${formatIDR(g.priceNominal)} · ${g.memberCount} anggota · iuranmu ${formatIDR(g.myShare)}',
                                      style: AppText.small,
                                    ),
                                    if (g.expiresAt != null &&
                                        g.status == 'pending')
                                      Text(
                                        'Berlaku s.d. ${formatDateTime(g.expiresAt)}',
                                        style: AppText.small,
                                      ),
                                  ],
                                ),
                                trailing: const Icon(Icons.chevron_right,
                                    color: AppColors.muted),
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    AppPageRoute(
                                      builder: (_) => PatunganGroupPage(
                                          api: widget.api, groupId: g.id),
                                    ),
                                  );
                                  if (mounted) await _load();
                                },
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
