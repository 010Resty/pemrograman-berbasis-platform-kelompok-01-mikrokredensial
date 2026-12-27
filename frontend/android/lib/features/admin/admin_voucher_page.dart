import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_page_route.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Kelola voucher admin penuh (cermin web `admin/vouchers` + K-03):
/// statistik server, buat voucher (personal/umum/diskon), nonaktifkan/
/// aktifkan lagi, serta detail + riwayat penukaran.
class AdminVoucherManagePage extends StatefulWidget {
  const AdminVoucherManagePage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminVoucherManagePage> createState() => _AdminVoucherManagePageState();
}

class _AdminVoucherManagePageState extends State<AdminVoucherManagePage> {
  List<AdminVoucher> _rows = [];
  int _total = 0;
  AdminVoucherStats? _stats;
  String? _statsError;
  List<AdminCourseOption> _courses = [];
  bool _loading = true;
  String? _error;
  String _kind = 'all';
  String _status = 'all';
  int? _courseId;
  final _search = TextEditingController();
  final Set<String> _busy = {};

  static const _statusFilters = [
    ('all', 'Semua status'),
    ('active', 'Aktif'),
    ('redeemed', 'Habis digunakan'),
    ('expired', 'Kedaluarsa'),
    ('revoked', 'Dibatalkan'),
  ];
  static const _kindFilters = [
    ('all', 'Semua jenis'),
    ('personal', 'Personal'),
    ('umum', 'Umum'),
    ('diskon', 'Diskon'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = AdminApi(widget.api);
    final q = _search.text.trim().isEmpty ? null : _search.text.trim();
    final kind = _kind == 'all' ? null : _kind;
    try {
      final page = await api.vouchersPage(
        courseId: _courseId,
        status: _status == 'all' ? null : _status,
        kind: kind,
        q: q,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        _rows = page.items;
        _total = page.total;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
    // Statistik + daftar kursus bersifat pendamping: gagalnya tidak
    // menggagalkan daftar, tapi pesannya ditampilkan apa adanya.
    try {
      final stats =
          await api.voucherStats(courseId: _courseId, kind: kind, q: q);
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _statsError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _statsError = e.message);
    }
    try {
      final courses = await api.adminCourses();
      if (!mounted) return;
      setState(() => _courses = courses);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _kindLabel(String kind) => switch (kind) {
        'personal' => 'Personal',
        'diskon' => 'Diskon',
        _ => 'Umum',
      };

  /// Status tampil web: Aktif = available/assigned belum lewat tanggal;
  /// redeemed = Habis digunakan; expired/lewat tanggal = Kedaluarsa;
  /// revoked = Dibatalkan.
  String _uiStatus(AdminVoucher v) {
    if (v.status == 'revoked') return 'Dibatalkan';
    if (v.status == 'redeemed') return 'Habis digunakan';
    if (v.status == 'expired') return 'Kedaluarsa';
    final exp = v.expiresAt == null ? null : DateTime.tryParse(v.expiresAt!);
    if (exp != null && !exp.isAfter(DateTime.now())) return 'Kedaluarsa';
    return 'Aktif';
  }

  StatusTone _tone(String ui) => switch (ui) {
        'Aktif' => StatusTone.success,
        'Kedaluarsa' => StatusTone.warning,
        'Dibatalkan' => StatusTone.danger,
        _ => StatusTone.neutral,
      };

  String _courseLabel(AdminVoucher v) =>
      v.courseTitle != null && v.courseTitle!.isNotEmpty
          ? v.courseTitle!
          : (v.courseId > 0 ? 'Kursus #${v.courseId}' : '-');

  String _discountLabel(AdminVoucher v) {
    if (v.kind != 'diskon') return '';
    if (v.discountType == 'percent') return ' · diskon ${v.discountValue ?? 0}%';
    if (v.discountType == 'nominal') {
      return ' · diskon ${formatIDR(v.discountValue ?? 0)}';
    }
    return '';
  }

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<bool>(
      AppPageRoute(
        builder: (_) =>
            _AdminVoucherCreatePage(api: widget.api, courses: _courses),
      ),
    );
    if (created == true && mounted) await _load();
  }

  Future<void> _openDetail(AdminVoucher v) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => AdminVoucherDetailPage(api: widget.api, code: v.code),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _disable(AdminVoucher v) async {
    final ok = await confirmDialog(
      context,
      title: 'Nonaktifkan voucher?',
      message:
          'Voucher ${v.code} tidak akan bisa ditukarkan lagi. Riwayat penukaran (${v.usedCount}x) tetap tersimpan.',
      confirmText: 'Ya, nonaktifkan',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(v.code));
    try {
      await AdminApi(widget.api).disableVoucher(v.code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Voucher ${v.code} dinonaktifkan.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(v.code));
    }
  }

  Future<void> _enable(AdminVoucher v) async {
    setState(() => _busy.add(v.code));
    try {
      await AdminApi(widget.api).enableVoucher(v.code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Voucher ${v.code} diaktifkan kembali.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(v.code));
    }
  }

  Future<void> _pickCourseFilter() async {
    if (_courses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Daftar kursus belum dimuat. Muat ulang halaman.')));
      return;
    }
    final picked = await pickSearchable<AdminCourseOption>(
      context,
      title: 'Filter kursus',
      items: _courses,
      labelOf: (c) => c.title,
      subtitleOf: (c) => 'Kursus #${c.id}',
      valueOf: (c) => '${c.id}',
      selectedValue: _courseId?.toString(),
      searchHint: 'Cari kursus…',
    );
    if (picked == null || !mounted) return;
    setState(() => _courseId = picked.id);
    _load();
  }

  Widget _statCard(String label, int? value) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted)),
          const SizedBox(height: AppSpacing.xs),
          Text(value == null ? '-' : '$value', style: AppText.display),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final courseFilterLabel = _courseId == null
        ? 'Semua kursus'
        : (_courses
                .where((c) => c.id == _courseId)
                .firstOrNull
                ?.title ??
            'Kursus #$_courseId');
    return Scaffold(
      appBar: AppBar(title: const Text('Voucher')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Voucher'),
      ),
      body: _loading && _rows.isEmpty && _error == null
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
                          72,
                    ),
                    children: [
                      const SectionHeader(
                        title: 'Manajemen Voucher',
                        subtitle:
                            'Voucher resmi backend: 1 voucher = 1 kursus, anti-race server.',
                        icon: Icons.confirmation_number_outlined,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        childAspectRatio: 1.35,
                        children: [
                          _statCard('Total', _stats?.total),
                          _statCard('Aktif', _stats?.aktif),
                          _statCard('Habis', _stats?.habis),
                          _statCard('Kedaluarsa', _stats?.kedaluarsa),
                          _statCard('Dibatalkan', _stats?.batal),
                        ],
                      ),
                      if (_statsError != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text('Statistik tidak dimuat: $_statsError',
                            style: AppText.small),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Cari kode atau kursus…',
                          prefixIcon: const Icon(Icons.search),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: 'Cari',
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: _load,
                          ),
                        ),
                        onSubmitted: (_) => _load(),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final f in _kindFilters)
                            ChoiceChip(
                              label: Text(f.$2),
                              selected: _kind == f.$1,
                              onSelected: (_) {
                                setState(() => _kind = f.$1);
                                _load();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pickCourseFilter,
                            icon: const Icon(Icons.menu_book_outlined, size: 18),
                            label: Text(courseFilterLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                          if (_courseId != null)
                            TextButton(
                              onPressed: () {
                                setState(() => _courseId = null);
                                _load();
                              },
                              child: const Text('Hapus filter kursus'),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final f in _statusFilters)
                            ChoiceChip(
                              label: Text(f.$2),
                              selected: _status == f.$1,
                              onSelected: (_) {
                                setState(() => _status = f.$1);
                                _load();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text('Menampilkan ${_rows.length} dari $_total voucher',
                          style: AppText.small),
                      const SizedBox(height: AppSpacing.sm),
                      if (_loading)
                        StateViews.loading('Memuat voucher…')
                      else if (_rows.isEmpty)
                        StateViews.empty(
                          'Belum ada voucher',
                          _total == 0
                              ? 'Buat voucher pertama lewat tombol Tambah Voucher.'
                              : 'Tidak ada voucher yang cocok dengan pencarian atau filter.',
                          icon: Icons.confirmation_number_outlined,
                        )
                      else
                        for (final v in _rows)
                          Card(
                            elevation: 0,
                            margin:
                                const EdgeInsets.only(bottom: AppSpacing.sm),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md),
                              side: BorderSide(color: AppColors.border),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(v.code,
                                            style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontWeight: FontWeight.bold)),
                                      ),
                                      StatusChip(
                                          label: _uiStatus(v),
                                          tone: _tone(_uiStatus(v))),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${_courseLabel(v)} · ${_kindLabel(v.kind)}${_discountLabel(v)}',
                                    style: AppText.small,
                                  ),
                                  Text(
                                    'Terpakai ${v.usedCount}/${v.maxUses}'
                                    '${v.assignedEmail != null ? ' · penerima ${v.assignedEmail}' : ''}'
                                    ' · ${v.expiresAt != null ? 's.d. ${formatDateTime(v.expiresAt)}' : 'tanpa batas waktu'}',
                                    style: AppText.small,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: _busy.contains(v.code)
                                              ? null
                                              : () => _openDetail(v),
                                          icon: const Icon(
                                              Icons.visibility_outlined,
                                              size: 18),
                                          label: const Text('Detail'),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () async {
                                            await Clipboard.setData(
                                                ClipboardData(text: v.code));
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content: Text(
                                                          'Kode ${v.code} disalin.')));
                                            }
                                          },
                                          icon: const Icon(Icons.copy,
                                              size: 18),
                                          label: const Text('Salin'),
                                        ),
                                      ),
                                      if (_uiStatus(v) == 'Aktif') ...[
                                        const SizedBox(
                                            width: AppSpacing.sm),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed:
                                                _busy.contains(v.code)
                                                    ? null
                                                    : () => _disable(v),
                                            icon: const Icon(Icons.block,
                                                size: 18),
                                            label: const Text('Nonaktif'),
                                            style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    AppColors.rose),
                                          ),
                                        ),
                                      ] else if (_uiStatus(v) ==
                                          'Dibatalkan') ...[
                                        const SizedBox(
                                            width: AppSpacing.sm),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed:
                                                _busy.contains(v.code)
                                                    ? null
                                                    : () => _enable(v),
                                            icon: const Icon(
                                                Icons.replay, size: 18),
                                            label: const Text('Aktifkan'),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}

/// Detail voucher + riwayat penukaran (`GET /admin/vouchers/:code`).
class AdminVoucherDetailPage extends StatefulWidget {
  const AdminVoucherDetailPage({super.key, required this.api, required this.code});

  final ApiClient api;
  final String code;

  @override
  State<AdminVoucherDetailPage> createState() => _AdminVoucherDetailPageState();
}

class _AdminVoucherDetailPageState extends State<AdminVoucherDetailPage> {
  AdminVoucher? _detail;
  bool _loading = true;
  String? _error;
  bool _busy = false;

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
      final detail = await AdminApi(widget.api).voucherDetail(widget.code);
      if (!mounted) return;
      setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _kindLabel(String kind) => switch (kind) {
        'personal' => 'Personal',
        'diskon' => 'Diskon',
        _ => 'Umum',
      };

  String _uiStatus(AdminVoucher v) {
    if (v.status == 'revoked') return 'Dibatalkan';
    if (v.status == 'redeemed') return 'Habis digunakan';
    if (v.status == 'expired') return 'Kedaluarsa';
    final exp = v.expiresAt == null ? null : DateTime.tryParse(v.expiresAt!);
    if (exp != null && !exp.isAfter(DateTime.now())) return 'Kedaluarsa';
    return 'Aktif';
  }

  Future<void> _disable() async {
    final d = _detail;
    if (d == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Nonaktifkan voucher?',
      message:
          'Voucher ${d.code} tidak akan bisa ditukarkan lagi. Riwayat penukaran (${d.usedCount}x) tetap tersimpan.',
      confirmText: 'Ya, nonaktifkan',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await AdminApi(widget.api).disableVoucher(d.code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Voucher ${d.code} dinonaktifkan.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enable() async {
    final d = _detail;
    if (d == null) return;
    setState(() => _busy = true);
    try {
      await AdminApi(widget.api).enableVoucher(d.code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Voucher ${d.code} diaktifkan kembali.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(label, style: AppText.small)),
          Expanded(child: Text(value, style: AppText.bodyStrong)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Voucher')),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : d == null
                  ? StateViews.empty('Voucher tidak ditemukan',
                      'Kode ${widget.code} tidak terdaftar.')
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md +
                            MediaQuery.of(context).padding.bottom +
                            AppSpacing.sm,
                      ),
                      children: [
                        Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                            side: BorderSide(color: AppColors.border),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(d.code,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: AppSpacing.xs),
                                StatusChip(
                                    label: _uiStatus(d),
                                    tone: _uiStatus(d) == 'Aktif'
                                        ? StatusTone.success
                                        : _uiStatus(d) == 'Dibatalkan'
                                            ? StatusTone.danger
                                            : _uiStatus(d) == 'Kedaluarsa'
                                                ? StatusTone.warning
                                                : StatusTone.neutral),
                                const SizedBox(height: AppSpacing.sm),
                                _row(
                                    'Jenis',
                                    d.kind == 'diskon'
                                        ? '${_kindLabel(d.kind)} · ${d.discountType == 'nominal' ? formatIDR(d.discountValue ?? 0) : '${d.discountValue ?? 0}%'}'
                                        : _kindLabel(d.kind)),
                                _row('Kursus',
                                    d.courseTitle ?? 'Kursus #${d.courseId}'),
                                _row('Penerima', d.assignedEmail ?? '-'),
                                _row(
                                    'Berlaku s.d.',
                                    d.expiresAt != null
                                        ? formatDateTime(d.expiresAt)
                                        : 'Tanpa batas waktu'),
                                _row('Penggunaan',
                                    '${d.usedCount}/${d.maxUses}'),
                                _row('Status server', d.status),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        const SectionHeader(
                          title: 'Riwayat penukaran',
                          icon: Icons.history,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text('Total ${d.redemptionCount} penukaran',
                            style: AppText.small),
                        const SizedBox(height: AppSpacing.sm),
                        if (d.redemptions.isEmpty)
                          StateViews.empty('Belum ada penukaran',
                              'Belum ada peserta yang menukarkan voucher ini.')
                        else
                          for (final r in d.redemptions)
                            Card(
                              elevation: 0,
                              margin: EdgeInsets.only(bottom: AppSpacing.sm),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                side: BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.person_outline,
                                    color: AppColors.primary),
                                title: Text(
                                    '${r.userName.isEmpty ? 'Pengguna #${r.userId}' : r.userName} · ${r.userEmail}'),
                                subtitle: Text(formatDateTime(r.redeemedAt),
                                    style: AppText.small),
                              ),
                            ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: d.code));
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(
                                            content: Text(
                                                'Kode ${d.code} disalin.')));
                                  }
                                },
                                icon: const Icon(Icons.copy, size: 18),
                                label: const Text('Salin kode'),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _uiStatus(d) == 'Dibatalkan'
                                  ? FilledButton(
                                      onPressed: _busy ? null : _enable,
                                      child: const Text('Aktifkan kembali'),
                                    )
                                  : OutlinedButton(
                                      onPressed: _busy ||
                                              _uiStatus(d) != 'Aktif'
                                          ? null
                                          : _disable,
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.rose),
                                      child: const Text('Nonaktifkan'),
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
    );
  }
}

/// Formulir buat voucher (cermin validasi web: personal wajib email
/// terdaftar, diskon wajib jenis+nilai, kode khusus 4–32, expiry masa depan).
class _AdminVoucherCreatePage extends StatefulWidget {
  const _AdminVoucherCreatePage({required this.api, required this.courses});

  final ApiClient api;
  final List<AdminCourseOption> courses;

  @override
  State<_AdminVoucherCreatePage> createState() =>
      _AdminVoucherCreatePageState();
}

class _AdminVoucherCreatePageState extends State<_AdminVoucherCreatePage> {
  String _kind = 'personal';
  AdminCourseOption? _course;
  String _discountType = 'percent';
  final _assignee = TextEditingController();
  final _code = TextEditingController();
  final _maxUses = TextEditingController(text: '10');
  final _discountValue = TextEditingController();
  bool _useExpiry = false;
  DateTime? _expiry;
  bool _submitting = false;

  @override
  void dispose() {
    _assignee.dispose();
    _code.dispose();
    _maxUses.dispose();
    _discountValue.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickCourse() async {
    if (widget.courses.isEmpty) {
      _snack('Daftar kursus belum dimuat. Kembali lalu muat ulang daftar.');
      return;
    }
    final picked = await pickSearchable<AdminCourseOption>(
      context,
      title: 'Kursus tujuan',
      items: widget.courses,
      labelOf: (c) => c.title,
      subtitleOf: (c) => 'Kursus #${c.id}${c.status != null ? ' · ${c.status}' : ''}',
      valueOf: (c) => '${c.id}',
      selectedValue: _course?.id.toString(),
      searchHint: 'Cari kursus…',
    );
    if (picked != null) setState(() => _course = picked);
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ??
          DateTime(now.year, now.month, now.day).add(const Duration(days: 7)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
      helpText: 'Berlaku sampai',
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final course = _course;
    if (course == null) {
      _snack('Pilih kursus tujuan. Satu voucher hanya berlaku untuk satu kursus.');
      return;
    }
    final emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
    String? assignedEmail;
    if (_kind == 'personal') {
      assignedEmail = _assignee.text.trim().toLowerCase();
      if (assignedEmail.isEmpty) {
        _snack('Voucher Personal wajib menentukan email penerima terdaftar.');
        return;
      }
      if (!emailRe.hasMatch(assignedEmail)) {
        _snack('Format email penerima tidak valid.');
        return;
      }
    } else if (_kind == 'diskon' && _assignee.text.trim().isNotEmpty) {
      assignedEmail = _assignee.text.trim().toLowerCase();
      if (!emailRe.hasMatch(assignedEmail)) {
        _snack('Format email penerima tidak valid.');
        return;
      }
    }

    var maxUses = 1;
    if (_kind == 'umum' || _kind == 'diskon') {
      final raw = _maxUses.text.trim();
      if (!RegExp(r'^\d+$').hasMatch(raw)) {
        _snack('Batas penggunaan harus bilangan bulat positif tanpa desimal (contoh: 20).');
        return;
      }
      maxUses = int.tryParse(raw) ?? 0;
      if (maxUses < 1) {
        _snack('Batas penggunaan minimal 1.');
        return;
      }
    }

    String? discountType;
    int? discountValue;
    if (_kind == 'diskon') {
      discountType = _discountType;
      final rawVal = _discountValue.text.trim();
      if (!RegExp(r'^\d+$').hasMatch(rawVal)) {
        _snack('Nilai diskon harus bilangan bulat (contoh: 20 untuk 20% atau 25000 untuk Rp25.000).');
        return;
      }
      discountValue = int.tryParse(rawVal);
      if (discountValue == null) return;
      if (discountType == 'percent' && (discountValue < 1 || discountValue > 100)) {
        _snack('Diskon persen 1–100.');
        return;
      }
      if (discountType == 'nominal' && discountValue < 1) {
        _snack('Nominal diskon minimal Rp1.');
        return;
      }
    }

    String? expiresAt;
    if (_useExpiry) {
      final exp = _expiry;
      if (exp == null) {
        _snack('Tanggal kedaluwarsa wajib diisi karena masa berlaku diaktifkan.');
        return;
      }
      final today = DateTime.now();
      final todayKey = DateTime(today.year, today.month, today.day);
      final expKey = DateTime(exp.year, exp.month, exp.day);
      if (expKey.isBefore(todayKey)) {
        _snack('Tanggal kedaluwarsa tidak boleh sebelum hari ini.');
        return;
      }
      expiresAt = DateTime(exp.year, exp.month, exp.day, 23, 59, 59)
          .toUtc()
          .toIso8601String();
    }

    String? code;
    if (_code.text.trim().isNotEmpty) {
      code = _code.text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
      if (!RegExp(r'^[A-Z0-9-]{4,32}$').hasMatch(code)) {
        _snack('Kode khusus 4–32 karakter (huruf, angka, tanda -). Kosongkan untuk otomatis.');
        return;
      }
    }

    setState(() => _submitting = true);
    try {
      final created = await AdminApi(widget.api).createVoucher(
        code: code,
        courseId: course.id,
        kind: _kind,
        maxUses: maxUses,
        assignedEmail: assignedEmail,
        expiresAt: expiresAt,
        discountType: discountType,
        discountValue: discountValue,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Voucher ${created.code} dibuat (status ${created.status}).')));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tambah Voucher')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md +
              MediaQuery.of(context).padding.bottom +
              AppSpacing.sm,
        ),
        children: [
          const Text(
              'Satu voucher hanya untuk satu kursus. Personal terikat satu akun terdaftar (1x pakai).',
              style: AppText.small),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(
                labelText: 'Jenis voucher', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'personal', child: Text('Personal')),
              DropdownMenuItem(value: 'umum', child: Text('Umum')),
              DropdownMenuItem(value: 'diskon', child: Text('Diskon')),
            ],
            onChanged: (v) => setState(() => _kind = v ?? 'personal'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: _pickCourse,
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(_course == null
                ? 'Pilih kursus tujuan'
                : 'Kursus: ${_course!.title} (#${_course!.id})'),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_kind == 'personal') ...[
            TextField(
              controller: _assignee,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email penerima *',
                hintText: 'peserta@anda.com (harus terdaftar)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_kind == 'diskon') ...[
            DropdownButtonFormField<String>(
              initialValue: _discountType,
              decoration: const InputDecoration(
                  labelText: 'Jenis potongan *',
                  border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(
                    value: 'percent', child: Text('Persen (%) — maks 100')),
                DropdownMenuItem(
                    value: 'nominal', child: Text('Nominal (Rp)')),
              ],
              onChanged: (v) =>
                  setState(() => _discountType = v ?? 'percent'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _discountValue,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Besar potongan *',
                hintText: _discountType == 'percent'
                    ? 'cth. 20 (= 20%)'
                    : 'cth. 25000 (= Rp25.000)',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _assignee,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Batasi ke email tertentu (opsional)',
                hintText: 'kosongkan = siapa saja boleh pakai',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_kind == 'umum' || _kind == 'diskon') ...[
            TextField(
              controller: _maxUses,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Batas penggunaan',
                hintText: 'cth. 20',
                helperText:
                    'Bilangan bulat minimal 1. Setelah batas tercapai voucher tidak dapat ditukarkan lagi.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          TextField(
            controller: _code,
            decoration: const InputDecoration(
              labelText: 'Kode khusus (opsional — otomatis bila kosong)',
              hintText: 'cth. HEMAT-2026',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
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
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aktifkan tanggal kedaluwarsa'),
                    value: _useExpiry,
                    onChanged: (v) => setState(() => _useExpiry = v),
                  ),
                  if (_useExpiry)
                    OutlinedButton.icon(
                      onPressed: _pickExpiry,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(_expiry == null
                          ? 'Pilih tanggal kedaluwarsa'
                          : 'Berlaku sampai ${formatDateTime(_expiry!.toIso8601String())}'),
                    )
                  else
                    const Text(
                        'Tanpa centang ini voucher tidak memiliki batas waktu.',
                        style: AppText.small),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: Text(_submitting ? 'Menyimpan…' : 'Buat Voucher'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
