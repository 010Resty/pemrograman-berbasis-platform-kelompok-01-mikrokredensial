import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import '../promo/promo_api.dart';
import 'instructor_api.dart';

/// Ajukan Promo (instruktur): riwayat pengajuan + ajukan kursus milikku ke
/// kampanye aktif. Keputusan tetap di admin (approve/reject di web).
class InstructorPromoPage extends StatefulWidget {
  const InstructorPromoPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<InstructorPromoPage> createState() => _InstructorPromoPageState();
}

class _InstructorPromoPageState extends State<InstructorPromoPage> {
  List<PromoCampaign> _campaigns = [];
  List<PromoProposal> _proposals = [];
  List<InstructorCourse> _myCourses = [];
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
      final promoApi = PromoApi(widget.api);
      final results = await Future.wait<dynamic>([
        promoApi.list(),
        promoApi.myProposals().catchError((_) => <PromoProposal>[]),
        InstructorApi(widget.api)
            .myCourses()
            .catchError((_) => <InstructorCourse>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _campaigns = results[0] as List<PromoCampaign>;
        _proposals = results[1] as List<PromoProposal>;
        _myCourses = results[2] as List<InstructorCourse>;
      });
      // Keputusan atas pengajuan lama ditandai sudah dibaca.
      promoApi.markProposalsSeen().catchError((_) {});
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _propose(PromoCampaign campaign) async {
    if (_myCourses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Anda belum menjadi pengampu kursus apa pun.')));
      return;
    }
    int? pickedCourseId = _myCourses.first.id;
    final badgeCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final patunganCtrl = TextEditingController();
    var submitting = false;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Ajukan ke ${campaign.title}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: pickedCourseId,
                  decoration:
                      const InputDecoration(labelText: 'Kursus saya'),
                  items: [
                    for (final c in _myCourses)
                      DropdownMenuItem(value: c.id, child: Text(c.title)),
                  ],
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => pickedCourseId = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Badge khusus (opsional)',
                    hintText: 'cth. Promo Minggu Ini',
                  ),
                ),
                if (campaign.type == 'patungan') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: patunganCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Harga patungan total (Rp)',
                      prefixText: 'Rp ',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan untuk admin (opsional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting
                  ? null
                  : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting || pickedCourseId == null
                  ? null
                  : () async {
                      setDialogState(() => submitting = true);
                      try {
                        await PromoApi(widget.api).propose(
                          campaign.slug,
                          courseId: pickedCourseId!,
                          customBadge: badgeCtrl.text.trim().isEmpty
                              ? null
                              : badgeCtrl.text.trim(),
                          patunganPrice: campaign.type == 'patungan'
                              ? int.tryParse(patunganCtrl.text
                                  .replaceAll(RegExp(r'[^0-9]'), ''))
                              : null,
                          note: noteCtrl.text.trim().isEmpty
                              ? null
                              : noteCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Mengirim…' : 'Ajukan'),
            ),
          ],
        ),
      ),
    );
    badgeCtrl.dispose();
    noteCtrl.dispose();
    patunganCtrl.dispose();
    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pengajuan terkirim. Menunggu keputusan admin.')));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return StateViews.loading('Memuat promo…');
    if (_error != null) return StateViews.error(_error!, _load);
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
          const SectionHeader(
            title: 'Pengajuan Saya',
            icon: Icons.rate_review_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_proposals.isEmpty)
            StateViews.empty('Belum ada pengajuan',
                'Pengajuan kursus Anda ke kampanye promo akan tampil di sini.')
          else
            for (final p in _proposals)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  leading: const Icon(Icons.local_offer_outlined,
                      color: AppColors.primary),
                  title: Text(p.courseTitle.isEmpty
                      ? 'Kursus #${p.courseId}'
                      : p.courseTitle),
                  subtitle: Text(
                    '${p.campaignTitle}'
                    '${p.createdAt != null ? ' · ${formatDateTime(p.createdAt)}' : ''}'
                    '${p.decidedNote != null ? '\n${p.decidedNote}' : ''}',
                    style: AppText.small,
                  ),
                  trailing: StatusChip(
                    label: proposalStatusLabel(p.status),
                    tone: proposalTone(p.status),
                  ),
                ),
              ),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(
            title: 'Kampanye Aktif',
            subtitle: 'Ajukan kursus Anda untuk masuk ke kampanye.',
            icon: Icons.campaign_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_campaigns.isEmpty)
            StateViews.empty('Belum ada kampanye aktif',
                'Kampanye promo yang dibuka admin akan tampil di sini.')
          else
            for (final c in _campaigns)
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
                            child: Text(c.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ),
                          StatusChip(
                            label: c.typeLabel,
                            tone: StatusTone.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${c.courses.length} kursus tergabung'
                        '${c.endsAt != null ? ' · berakhir ${formatDateTime(c.endsAt)}' : ''}',
                        style: AppText.small,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: () => _propose(c),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Ajukan Kursus Saya'),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
