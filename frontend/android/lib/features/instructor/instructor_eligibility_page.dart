import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_page_route.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/searchable_picker.dart';
import 'instructor_api.dart';

/// Kelayakan sertifikat instruktur (paritas web tab `kelayakan` di
/// `/instruktur/sertifikat` + halaman detail `kelayakan/[id]`):
/// ringkasan per kursus, daftar peserta eligible/belum + filter
/// kursus/status/nama, dan rincian persyaratan dengan `failReasons`.
/// Seluruh angka/status dari backend; tidak ada penerbitan manual.
class InstructorEligibilityPage extends StatefulWidget {
  const InstructorEligibilityPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<InstructorEligibilityPage> createState() =>
      _InstructorEligibilityPageState();
}

class _CourseChoice {
  const _CourseChoice(this.id, this.title);

  final int? id;
  final String title;
}

class _StatusChoice {
  const _StatusChoice(this.value, this.label);

  /// Nilai query backend; null = semua status (web melewatkan `semua`).
  final String? value;
  final String label;
}

const _statusChoices = [
  _StatusChoice(null, 'Semua status'),
  _StatusChoice('belum_memenuhi', 'Belum memenuhi syarat'),
  _StatusChoice('menunggu_penilaian', 'Menunggu penilaian tugas'),
  _StatusChoice('memenuhi', 'Memenuhi syarat'),
  _StatusChoice('sudah_terbit', 'Sertifikat sudah diterbitkan'),
];

class _InstructorEligibilityPageState extends State<InstructorEligibilityPage> {
  List<InstructorCourse> _courses = [];
  List<CertSummaryPerCourse> _perCourse = [];
  List<RecentlyEligible> _recently = [];
  List<EligibilityEntry> _rows = [];
  int? _courseId;
  String? _status;
  final _queryCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String? _summaryError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  InstructorApi get _inst => InstructorApi(widget.api);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _summaryError = null;
    });
    try {
      final courses = await _inst.myCourses();
      if (!mounted) return;
      setState(() => _courses = courses);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      return;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    // Ringkasan per kursus bersifat pendamping: gagalnya tidak
    // menggagalkan daftar kelayakan (pesan tetap ditampilkan jujur).
    try {
      final summary = await _inst.certSummary();
      if (!mounted) return;
      setState(() {
        _perCourse = summary.perCourse;
        _recently = summary.recentlyEligible;
        _summaryError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _summaryError = e.message);
    }
    await _loadEligibility();
  }

  Future<void> _loadEligibility() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _inst.eligibility(
        courseId: _courseId,
        status: _status,
        q: _queryCtrl.text,
      );
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _courseLabel {
    if (_courseId == null) return 'Semua kursus saya';
    for (final c in _courses) {
      if (c.id == _courseId) return c.title;
    }
    return 'Kursus $_courseId';
  }

  String get _statusLabel {
    for (final s in _statusChoices) {
      if (s.value == _status) return s.label;
    }
    return 'Semua status';
  }

  Future<void> _pickCourse() async {
    final choices = [
      const _CourseChoice(null, 'Semua kursus saya'),
      for (final c in _courses) _CourseChoice(c.id, c.title),
    ];
    final picked = await pickSearchable<_CourseChoice>(
      context,
      title: 'Pilih kursus',
      items: choices,
      labelOf: (c) => c.title,
      valueOf: (c) => '${c.id ?? 'semua'}',
      selectedValue: '${_courseId ?? 'semua'}',
      searchHint: 'Cari kursus…',
      emptyText: 'Belum ada kursus yang Anda ampu.',
    );
    if (picked == null || !mounted) return;
    setState(() => _courseId = picked.id);
    await _loadEligibility();
  }

  Future<void> _pickStatus() async {
    final picked = await pickSearchable<_StatusChoice>(
      context,
      title: 'Status kelayakan',
      items: _statusChoices,
      labelOf: (s) => s.label,
      valueOf: (s) => s.value ?? 'semua',
      selectedValue: _status ?? 'semua',
    );
    if (picked == null || !mounted) return;
    setState(() => _status = picked.value);
    await _loadEligibility();
  }

  Future<void> _reset() async {
    setState(() {
      _courseId = null;
      _status = null;
      _queryCtrl.clear();
    });
    await _loadEligibility();
  }

  /// Ketuk baris ringkasan per kursus = filter kelayakan kursus itu
  /// (paritas `gotoEligibility` web).
  Future<void> _filterByCourse(int courseId) async {
    setState(() => _courseId = courseId);
    await _loadEligibility();
  }

  Widget _filterButton({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          isDense: true,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body),
            ),
            const Icon(Icons.arrow_drop_down, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Widget _perCourseSection() {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
            child: Text('Ringkasan per kursus', style: AppText.section),
          ),
          if (_summaryError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Text('Ringkasan belum dapat dimuat: $_summaryError',
                  style: const TextStyle(color: AppColors.rose, fontSize: 12)),
            )
          else if (_perCourse.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Text(
                  'Belum ada data kursus. Pastikan Anda tercatat sebagai pengampu kursus.',
                  style: AppText.small),
            )
          else
            for (final row in _perCourse)
              ListTile(
                dense: true,
                title: Text(row.courseTitle,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${row.eligibleCount} memenuhi · ${row.issuedActiveCount} aktif · '
                    '${row.notEligibleCount} belum · ${row.revokedCount} dicabut',
                    style: AppText.small),
                trailing: const Icon(Icons.arrow_forward_ios,
                    size: 14, color: AppColors.muted),
                onTap: () => _filterByCourse(row.courseId),
              ),
        ],
      ),
    );
  }

  Widget _recentlySection() {
    if (_recently.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
            child: Text('Baru memenuhi syarat', style: AppText.section),
          ),
          for (final r in _recently)
            ListTile(
              dense: true,
              leading: _avatar(r.studentName, r.studentAvatarUrl),
              title: Text(r.studentName, maxLines: 1),
              subtitle:
                  Text(r.courseTitle, maxLines: 1, style: AppText.small),
            ),
        ],
      ),
    );
  }

  Widget _avatar(String name, String? url) {
    final resolved = resolveAvatarUrl(url, widget.api.baseUrl);
    if (resolved != null) {
      return CircleAvatar(
        backgroundImage: ResizeImage(NetworkImage(resolved), width: 96, height: 96),
        onBackgroundImageError: (Object err, StackTrace? stack) {},
        child: const Icon(Icons.person_outline, size: 18),
      );
    }
    return CircleAvatar(
      backgroundColor: AppColors.primarySoft,
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
        style: const TextStyle(
            color: AppColors.primary, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_loading && _rows.isEmpty && _perCourse.isEmpty) {
      body = StateViews.loading('Memuat kelayakan…');
    } else if (_error != null && _rows.isEmpty) {
      body = StateViews.error(_error!, _load);
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: pagePadding(context),
          children: [
            const Text(
              'Sertifikat terbit otomatis bila seluruh syarat kursus tuntas — '
              'tidak ada penerbitan manual. Halaman ini membaca status kelayakan peserta.',
              style: AppText.caption,
            ),
            const SizedBox(height: AppSpacing.md),
            _perCourseSection(),
            const SizedBox(height: AppSpacing.md),
            _recentlySection(),
            if (_recently.isNotEmpty) const SizedBox(height: AppSpacing.md),
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: AppColors.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Filter kelayakan peserta',
                        style: AppText.section),
                    const SizedBox(height: AppSpacing.md),
                    _filterButton(
                      label: 'Kursus',
                      value: _courseLabel,
                      onTap: _pickCourse,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _filterButton(
                      label: 'Status',
                      value: _statusLabel,
                      onTap: _pickStatus,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _queryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama peserta',
                        hintText: 'Cari nama…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _loadEligibility(),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _loading ? null : _loadEligibility,
                            icon: const Icon(Icons.search, size: 18),
                            label: const Text('Terapkan'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        OutlinedButton(
                          onPressed: _loading ? null : _reset,
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                    if (_loading) ...[
                      const SizedBox(height: AppSpacing.sm),
                      const LinearProgressIndicator(),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(_error!,
                          style: const TextStyle(
                              color: AppColors.rose, fontSize: 12)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!_loading && _rows.isEmpty)
              StateViews.empty(
                'Tidak ada data kelayakan',
                'Tidak ada peserta yang cocok dengan filter. Ubah filter atau pastikan peserta sudah terdaftar di kursus Anda.',
                icon: Icons.how_to_reg_outlined,
              )
            else
              for (final row in _rows)
                Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    side: BorderSide(color: AppColors.border),
                  ),
                  child: ListTile(
                    leading: _avatar(row.studentName, row.studentAvatarUrl),
                    title: Text(row.studentName,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${row.nim ?? '—'} · ${row.courseTitle}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.small),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                              'Materi ${row.materialDone}/${row.materialTotal} · '
                              'Kuis ${_quizLabel(row.quizStatus)} · '
                              'Tugas ${_taskLabel(row.taskStatus)}',
                              style: AppText.small),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              StatusChip(
                                label: eligibilityStatusLabel(row.status),
                                tone: _eligibilityTone(row.status),
                              ),
                              StatusChip(
                                  label: 'Kuis: ${_quizLabel(row.quizStatus)}',
                                  tone: _quizTone(row.quizStatus)),
                              StatusChip(
                                  label:
                                      'Tugas: ${_taskLabel(row.taskStatus)}',
                                  tone: _taskTone(row.taskStatus)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios,
                        size: 16, color: AppColors.muted),
                    onTap: () {
                      Navigator.of(context).push(
                        AppPageRoute(
                          builder: (_) => _EligibilityDetailPage(
                            api: widget.api,
                            eligibilityId: row.id,
                          ),
                        ),
                      );
                    },
                  ),
                ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Kelayakan Sertifikat')),
      body: body,
    );
  }
}

StatusTone _eligibilityTone(String status) => switch (status) {
      'memenuhi' || 'sudah_terbit' => StatusTone.success,
      'menunggu_penilaian' => StatusTone.warning,
      _ => StatusTone.neutral,
    };

String _quizLabel(String s) => switch (s) {
      'lulus' => 'Lulus',
      'belum_lulus' => 'Belum lulus',
      _ => 'Tidak ada kuis',
    };

StatusTone _quizTone(String s) => switch (s) {
      'lulus' => StatusTone.success,
      'belum_lulus' => StatusTone.danger,
      _ => StatusTone.neutral,
    };

String _taskLabel(String s) => switch (s) {
      'lulus' => 'Lulus',
      'menunggu_penilaian' => 'Menunggu penilaian',
      'belum_lulus' => 'Belum lulus',
      _ => 'Tidak ada tugas',
    };

StatusTone _taskTone(String s) => switch (s) {
      'lulus' => StatusTone.success,
      'menunggu_penilaian' => StatusTone.warning,
      'belum_lulus' => StatusTone.danger,
      _ => StatusTone.neutral,
    };

String _itemLabel(String state) => switch (state) {
      'selesai' => 'Selesai',
      'belum' => 'Belum selesai',
      'lulus' => 'Lulus',
      'menunggu' => 'Menunggu penilaian',
      _ => 'Belum lulus',
    };

StatusTone _itemTone(String state) => switch (state) {
      'selesai' || 'lulus' => StatusTone.success,
      'menunggu' => StatusTone.warning,
      'belum_lulus' => StatusTone.danger,
      _ => StatusTone.neutral,
    };

/// Detail kelayakan satu peserta pada satu kursus (paritas web
/// `sertifikat/kelayakan/[id]`): alasan belum memenuhi + rincian
/// materi/kuis/tugas wajib dari backend.
class _EligibilityDetailPage extends StatefulWidget {
  const _EligibilityDetailPage({
    required this.api,
    required this.eligibilityId,
  });

  final ApiClient api;
  final String eligibilityId;

  @override
  State<_EligibilityDetailPage> createState() => _EligibilityDetailPageState();
}

class _EligibilityDetailPageState extends State<_EligibilityDetailPage> {
  EligibilityDetail? _detail;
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
      final detail =
          await InstructorApi(widget.api).eligibilityDetail(widget.eligibilityId);
      if (!mounted) return;
      setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _group(String title, List<EligibilityRequirementItem> items) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(title, style: AppText.section),
          ),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Text('Tidak ada item wajib pada kursus ini.',
                  style: AppText.small),
            )
          else
            for (final item in items)
              ListTile(
                dense: true,
                title: Text(item.title, maxLines: 2),
                subtitle: item.extra == null || item.extra!.isEmpty
                    ? null
                    : Text(item.extra!, style: AppText.small),
                trailing: StatusChip(
                  label: _itemLabel(item.state),
                  tone: _itemTone(item.state),
                ),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Kelayakan')),
      body: _loading
          ? StateViews.loading('Memuat detail kelayakan…')
          : _error != null
              ? StateViews.error(_error!, _load)
              : d == null
                  ? StateViews.empty(
                      'Tidak ditemukan', 'Detail kelayakan tidak tersedia.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: pagePadding(context),
                        children: [
                          Card(
                            margin: EdgeInsets.zero,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              side: BorderSide(color: AppColors.border),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                        radius: 22,
                                        backgroundColor: AppColors.primarySoft,
                                        child: Text(
                                          d.studentName.isEmpty
                                              ? '?'
                                              : d.studentName
                                                  .substring(0, 1)
                                                  .toUpperCase(),
                                          style: const TextStyle(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(d.studentName,
                                                style: AppText.title),
                                            Text(
                                                '${d.nim ?? '—'} · ${d.courseTitle}',
                                                style: AppText.small),
                                            Text(
                                                'Materi wajib ${d.materialDone}/${d.materialTotal} selesai',
                                                style: AppText.small),
                                          ],
                                        ),
                                      ),
                                      StatusChip(
                                        label: eligibilityStatusLabel(d.status),
                                        tone: _eligibilityTone(d.status),
                                      ),
                                    ],
                                  ),
                                  if (d.failReasons.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.md),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(
                                          AppSpacing.md),
                                      decoration: BoxDecoration(
                                        color: AppColors.warningSoft,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.md),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                              'Alasan belum memenuhi syarat:',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.warning)),
                                          const SizedBox(
                                              height: AppSpacing.xs),
                                          for (final reason in d.failReasons)
                                            Text('• $reason',
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AppColors.warning)),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (d.certificateId != null) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      children: [
                                        const Icon(Icons.verified,
                                            size: 16,
                                            color: AppColors.success),
                                        const SizedBox(width: AppSpacing.xs),
                                        Expanded(
                                          child: Text(
                                              'Sertifikat sudah terbit (ID ${d.certificateId}).',
                                              style: AppText.small),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: AppSpacing.sm),
                                  const Text(
                                    'Penilaian tugas tetap dilakukan di halaman Penilaian — halaman ini hanya membaca statusnya.',
                                    style: AppText.small,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _group('Materi wajib', d.materials),
                          _group('Kuis wajib', d.quizzes),
                          _group('Tugas wajib', d.tasks),
                        ],
                      ),
                    ),
    );
  }
}
