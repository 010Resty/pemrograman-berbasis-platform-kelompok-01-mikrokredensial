import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_progress_bar.dart';
import '../../widgets/loading_button.dart';
import '../catalog/catalog_api.dart';
import '../catalog/course_detail_page.dart';
import '../payment/path_payment_page.dart';
import '../payment/payment_api.dart';
import 'branch_choices.dart';
import 'path_api.dart';
import 'path_layers.dart';
import 'path_models.dart';
import 'path_roadmap_view.dart';

/// Detail Learning Path peserta: ringkasan + progres + roadmap berlapis
/// (paritas web `/user/paths/[pathId]`) + pilihan cabang + lanjut ke
/// course dalam konteks Path + klaim sertifikat per course.
///
/// - Gratis & belum terdaftar: enroll otomatis saat halaman dimuat
///   (seperti web) agar roadmap langsung terbuka.
/// - Berbayar: beli paket lewat [PathPaymentPage]; kepemilikan dari
///   pembayaran terverifikasi juga membuka akses.
class PathDetailPage extends StatefulWidget {
  const PathDetailPage({super.key, required this.api, required this.pathId});

  final ApiClient api;
  final int pathId;

  @override
  State<PathDetailPage> createState() => _PathDetailPageState();
}

class _PathDetailPageState extends State<PathDetailPage> {
  PathDetailData? _detail;
  Map<int, String> _titles = {};
  PathAccess? _access;
  int? _enrollmentId;
  PathProgressData? _progress;
  Set<int> _selections = {};
  MyPayment? _pathPayment;
  bool _loading = true;
  String? _error;
  bool _enrolling = false;
  int? _busyOptionId;
  int? _claimingCourseId;
  int? _selectedCourseId;

  bool get _enrolled => _enrollmentId != null;
  bool get _ownedPaid => _pathPayment?.isVerified == true;
  int get _effectiveEnrollmentId => _enrollmentId ?? _access?.enrollmentId ?? 0;

  String _titleOf(int courseId) => _titles[courseId] ?? 'Course #$courseId';

  PathCourseState _stateOf(PathNode node) {
    if (!_enrolled && !_ownedPaid) return PathCourseState.preview;
    final row = _progress?.progresses
        .where((p) => p.courseId == node.courseId)
        .firstOrNull;
    if (row != null && row.completed) return PathCourseState.done;
    final unlocked = _access?.unlockedCourseIds ?? const [];
    if (unlocked.contains(node.courseId)) return PathCourseState.open;
    // Tanpa data akses eksplisit (mis. kepemilikan dari pembayaran),
    // course pertama mengikuti urutan progres yang belum selesai.
    if (row != null) return PathCourseState.locked;
    return PathCourseState.locked;
  }

  String _stateText(PathCourseState s) => switch (s) {
        PathCourseState.done => 'Selesai',
        PathCourseState.open => 'Terbuka — lanjutkan belajarmu',
        PathCourseState.locked => 'Terkunci — selesaikan tahap sebelumnya',
        PathCourseState.preview => 'Pratinjau — daftar untuk membuka',
      };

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
      final api = PathApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.detail(widget.pathId),
        CatalogApi(widget.api).list().catchError((_) => <PublicCourse>[]),
        PaymentApi(widget.api).minePath(widget.pathId).catchError((_) => null),
      ]);
      final detail = results[0] as PathDetailData;
      final courses = results[1] as List<PublicCourse>;
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _titles = {for (final c in courses) c.id: c.title};
        _pathPayment = results[2] as MyPayment?;
      });

      // Akses + enrollment (gratis: enroll otomatis seperti web).
      PathAccess? access;
      int? enrollmentId = _enrollmentId;
      try {
        access = await api.access(widget.pathId);
        enrollmentId = access.enrollmentId;
        if (!access.hasAccess || enrollmentId == null) {
          if (_isFree || _ownedPaid) {
            try {
              final out = await api.enroll(widget.pathId);
              enrollmentId = _asInt(out['enrollmentId'] ?? out['id']);
              access = await api.access(widget.pathId);
              enrollmentId = access.enrollmentId ?? enrollmentId;
            } catch (_) {
              // Berbayar belum dibeli / backend menolak: tetap tampilkan
              // pratinjau roadmap tanpa akses.
            }
          }
        }
      } catch (_) {
        access = null;
      }
      if (!mounted) return;
      setState(() {
        _access = access;
        _enrollmentId = enrollmentId;
      });

      if (enrollmentId != null && enrollmentId > 0) {
        try {
          final results2 = await Future.wait<dynamic>([
            api.progress(widget.pathId),
            api.selections(widget.pathId, enrollmentId),
          ]);
          if (!mounted) return;
          setState(() {
            _progress = results2[0] as PathProgressData;
            _selections = (results2[1] as Set<int>);
          });
        } catch (_) {
          // Progres gagal dimuat: roadmap tetap tampil apa adanya.
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static int _asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;

  bool get _isFree => (_detail?.summary.priceNominal ?? 0) <= 0;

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
      AppPageRoute(
        builder: (_) => PathPaymentPage(
          api: widget.api,
          pathId: widget.pathId,
          pathTitle: _detail?.summary.title ?? 'Path #${widget.pathId}',
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _pick(int optionId) async {
    final eid = _effectiveEnrollmentId;
    if (eid == 0) return;
    setState(() => _busyOptionId = optionId);
    try {
      await PathApi(widget.api).selectBranch(widget.pathId, eid, optionId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pilihan ditambahkan. Kamu boleh memilih lebih dari satu.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyOptionId = null);
    }
  }

  Future<void> _leave(int optionId) async {
    final eid = _effectiveEnrollmentId;
    if (eid == 0) return;
    setState(() => _busyOptionId = optionId);
    try {
      await PathApi(widget.api).leaveBranch(widget.pathId, eid, optionId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Pilihan dibatalkan. Progres yang sudah ada tetap tersimpan.')));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      final locked = e.message.contains('PATH_LOCKED') ||
          e.message.toLowerCase().contains('completed') ||
          e.message.contains('BRANCH_LOCKED');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(locked
              ? 'Tidak bisa dibatalkan: sudah ada kursus yang selesai di pilihan ini.'
              : e.message)));
    } finally {
      if (mounted) setState(() => _busyOptionId = null);
    }
  }

  Future<void> _claim(int courseId) async {
    final eid = _effectiveEnrollmentId;
    if (eid == 0) return;
    setState(() => _claimingCourseId = courseId);
    try {
      final out = await PathApi(widget.api)
          .claimCertificate(widget.pathId, eid, courseId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              out['created'] == true ? 'Sertifikat kursus diterbitkan' : 'Sertifikat sudah ada')));
    } on ApiException catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Belum memenuhi syarat sertifikat')));
      }
    } finally {
      if (mounted) setState(() => _claimingCourseId = null);
    }
  }

  Future<void> _openNode(PathNode node) async {
    setState(() => _selectedCourseId = node.courseId);
    final eid = _effectiveEnrollmentId;
    final state = _stateOf(node);
    final incoming = incomingEdgesByNode(_detail?.edges ?? const [])
            [node.id] ??
        const [];
    final role = pathNodeRole(node, incoming);
    final roleText = switch (role) {
      PathNodeRole.start => 'Node awal',
      PathNodeRole.branchEntry => 'Pintu cabang',
      PathNodeRole.converge => 'Titik gabung',
      PathNodeRole.plain => 'Lanjutan biasa',
    };

    // Cek eligibility sertifikat untuk course ini (bila terdaftar).
    var eligible = false;
    if (eid > 0) {
      try {
        final ca = await PathApi(widget.api)
            .courseAccess(widget.pathId, eid, node.courseId);
        eligible = ca.eligible;
      } catch (_) {}
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.of(ctx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_titleOf(node.courseId), style: AppText.title),
            const SizedBox(height: AppSpacing.xs),
            Text(_stateText(state), style: AppText.caption),
            Text(
                '$roleText · ${node.isRequired ? 'Wajib diselesaikan' : 'Opsional'}',
                style: AppText.small),
            const SizedBox(height: AppSpacing.md),
            if (state == PathCourseState.open ||
                state == PathCourseState.done) ...[
              LoadingButton(
                label: 'Buka Course',
                icon: Icons.play_arrow,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _openCourse(node.courseId);
                },
              ),
              if (eligible) ...[
                const SizedBox(height: AppSpacing.sm),
                LoadingButton(
                  label: 'Klaim Sertifikat Course',
                  icon: Icons.verified_outlined,
                  loading: _claimingCourseId == node.courseId,
                  loadingLabel: 'Menerbitkan…',
                  onPressed: () => _claim(node.courseId),
                ),
              ],
            ] else if (!_enrolled && !_ownedPaid)
              const Text(
                'Daftar atau beli paket Path ini untuk membuka course.',
                style: AppText.small,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCourse(int courseId) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => CourseDetailPage(
          api: widget.api,
          courseId: courseId,
          pathId: widget.pathId,
          pathEnrollmentId: _enrolled ? _effectiveEnrollmentId : null,
        ),
      ),
    );
    if (mounted) _load();
  }

  List<BranchChoiceItem> _itemsForGroup(PathGroup g) {
    final detail = _detail!;
    final nodeById = {for (final n in detail.nodes) n.id: n};
    return detail.options
        .where((o) => o.groupId == g.id)
        .map((o) {
          final nd = nodeById[o.entryNodeId];
          final cid = nd?.courseId ?? -1;
          return BranchChoiceItem(
            option: o,
            courseLabel:
                nd != null ? '${nd.nodeKey} — ${_titleOf(cid)}' : 'Course #$cid',
            courseStateText: nd != null
                ? _stateText(_stateOf(nd))
                : '—',
            selected: _selections.contains(o.id),
          );
        })
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final coverUrl = (detail == null ||
            detail.summary.coverImage == null ||
            detail.summary.coverImage!.isEmpty)
        ? null
        : resolveAvatarUrl(detail.summary.coverImage, widget.api.baseUrl);
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Learning Path')),
      body: _loading
          ? StateViews.loading()
          : _error != null || detail == null
              ? StateViews.error(_error ?? 'Path tidak ditemukan', _load)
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
                      if (coverUrl != null && coverUrl.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius:
                              BorderRadius.circular(AppRadius.lg),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Image.network(
                              coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (ctx, err, stack) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      Text(detail.summary.title,
                          style: AppText.display.copyWith(fontSize: 22)),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        detail.summary.isFree
                            ? 'GRATIS'
                            : detail.summary.priceLabel,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: detail.summary.isFree
                              ? AppColors.success
                              : AppColors.ink,
                        ),
                      ),
                      if (detail.summary.description != null &&
                          detail.summary.description!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(detail.summary.description!,
                            style: AppText.body),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      if (_enrolled || _ownedPaid) ...[
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.check_circle,
                                        color: AppColors.success, size: 20),
                                    SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        'Anda terdaftar di Path ini. Ikuti course sesuai prasyarat.',
                                        style: AppText.bodyStrong,
                                      ),
                                    ),
                                  ],
                                ),
                                if (_progress != null) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  AppProgressBar(
                                    value: _progress!.percent,
                                    label:
                                        '${_progress!.completed}/${_progress!.total} course selesai',
                                    showPercent: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ] else if (_isFree)
                        LoadingButton(
                          label: 'Daftar gratis & mulai belajar',
                          icon: Icons.play_arrow,
                          loading: _enrolling,
                          loadingLabel: 'Mendaftar…',
                          onPressed: _enrollFree,
                        )
                      else ...[
                        LoadingButton(
                          label: 'Beli paket (${detail.summary.priceLabel})',
                          icon: Icons.qr_code,
                          onPressed: _openBuy,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const Text(
                          'Satu transaksi untuk semua Course termasuk cabang. Prasyarat tetap berlaku.',
                          style: AppText.small,
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      const Text('Roadmap Path', style: AppText.section),
                      const SizedBox(height: AppSpacing.sm),
                      PathRoadmapView(
                        layers: computePathLayers(
                            detail.nodes, detail.edges),
                        edges: detail.edges,
                        courseTitleOf: _titleOf,
                        stateOf: _stateOf,
                        selectedCourseId: _selectedCourseId,
                        onNodeTap: _openNode,
                      ),
                      if (_enrolled && detail.groups.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        const Text('Pilihan Cabang', style: AppText.section),
                        const SizedBox(height: AppSpacing.sm),
                        for (final g in detail.groups) ...[
                          BranchChoices(
                            group: g,
                            items: _itemsForGroup(g),
                            busyOptionId: _busyOptionId,
                            onPick: _pick,
                            onLeave: _leave,
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ],
                    ],
                  ),
                ),
    );
  }
}
