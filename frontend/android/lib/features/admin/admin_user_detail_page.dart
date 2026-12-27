import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';

/// Detail peserta/instruktur (cermin web `admin/peserta/[pesertaId]` dan
/// `admin/instrukturs/[instrukturId]`): identitas + hitungan dari
/// `GET /admin/users/:id`, aktif/nonaktif cepat, kursus buatan instruktur
/// (`createdBy` dari daftar kursus admin), serta ubah nama/email/keahlian
/// lewat `PATCH /admin/users/:id` (cermin `updateAdminUser` web).
///
/// Peran hanya ditampilkan: kontrak PATCH tidak menerima field role.
/// Rincian nilai/progres per kursus peserta BELUM ada endpointnya di API,
/// jadi tidak ditampilkan — halaman menampilkan keterangan itu apa adanya.
/// Grant/revoke enrollment memakai kontrak §5 backend
/// (`POST /admin/courses/:id/grants*`); halaman web peserta/instruktur
/// tidak memakainya.
class AdminUserDetailPage extends StatefulWidget {
  const AdminUserDetailPage({
    super.key,
    required this.api,
    required this.userId,
    this.initialUser,
  });

  final ApiClient api;
  final int userId;

  /// Baris daftar tempat halaman ini dibuka (tampil segera saat memuat).
  final AdminUser? initialUser;

  @override
  State<AdminUserDetailPage> createState() => _AdminUserDetailPageState();
}

class _AdminUserDetailPageState extends State<AdminUserDetailPage> {
  AdminUser? _user;
  bool _loading = true;
  String? _error;
  bool _toggling = false;
  bool _saving = false;
  bool _grantBusy = false;

  List<AdminCourseOption> _allCourses = [];
  List<AdminCourseOption> _taught = [];
  bool _coursesLoading = false;
  String? _coursesError;

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _expertise = TextEditingController();
  final _grantReason = TextEditingController();
  AdminCourseOption? _grantCourse;

  @override
  void initState() {
    super.initState();
    _user = widget.initialUser;
    if (_user != null) _applyToForm(_user!);
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _expertise.dispose();
    _grantReason.dispose();
    super.dispose();
  }

  void _applyToForm(AdminUser u) {
    _name.text = u.name;
    _email.text = u.email;
    _expertise.text = u.expertise ?? '';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await AdminApi(widget.api).userDetail(widget.userId);
      if (!mounted) return;
      setState(() => _user = user);
      _applyToForm(user);
      await _loadCourses(user);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadCourses(AdminUser user) async {
    setState(() {
      _coursesLoading = true;
      _coursesError = null;
    });
    try {
      final all = await AdminApi(widget.api).adminCourses();
      if (!mounted) return;
      setState(() {
        _allCourses = all;
        _taught = user.role == 'teacher'
            ? all.where((c) => c.createdBy == user.id).toList()
            : [];
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _coursesError = e.message);
    } finally {
      if (mounted) setState(() => _coursesLoading = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _roleLabel(String role) => switch (role) {
        'teacher' => 'Instruktur',
        'admin' => 'Administrator',
        _ => 'Peserta',
      };

  Future<void> _toggleActive() async {
    final user = _user;
    if (user == null || _toggling) return;
    setState(() => _toggling = true);
    try {
      await AdminApi(widget.api).setUserActive(user.id, !user.isActive);
      if (!mounted) return;
      _snack(!user.isActive
          ? 'Akun diaktifkan kembali.'
          : 'Akun dinonaktifkan. Pengguna tidak dapat masuk sampai diaktifkan lagi.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  Future<void> _save() async {
    final user = _user;
    if (user == null || _saving) return;
    final name = _name.text.trim();
    final email = _email.text.trim().toLowerCase();
    if (name.length < 2) {
      _snack('Nama lengkap wajib diisi (minimal 2 karakter).');
      return;
    }
    if (email.isEmpty) {
      _snack('Email wajib diisi.');
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _snack('Format email tidak valid (contoh: nama@aristoteles.ac.id).');
      return;
    }
    final expertise = _expertise.text.trim();
    if (expertise.length > 100) {
      _snack('Keahlian maksimal 100 karakter.');
      return;
    }
    // PATCH minimal 1 field (cermin halaman ubah web): hanya kirim yang berubah.
    final patch = <String, Object?>{};
    if (name != user.name) patch['name'] = name;
    if (email != user.email.toLowerCase()) patch['email'] = email;
    if (expertise != (user.expertise ?? '')) patch['expertise'] = expertise;
    if (patch.isEmpty) {
      _snack('Tidak ada perubahan untuk disimpan.');
      return;
    }
    setState(() => _saving = true);
    try {
      await AdminApi(widget.api).updateUser(user.id, patch);
      if (!mounted) return;
      _snack('Perubahan disimpan.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickGrantCourse() async {
    if (_allCourses.isEmpty) {
      _snack(_coursesError ?? 'Daftar kursus belum dimuat.');
      return;
    }
    final picked = await pickSearchable<AdminCourseOption>(
      context,
      title: 'Pilih kursus',
      items: _allCourses,
      labelOf: (c) => c.title,
      subtitleOf: (c) => 'Kursus #${c.id}${c.status != null ? ' · ${c.status}' : ''}',
      valueOf: (c) => '${c.id}',
      selectedValue: _grantCourse?.id.toString(),
      searchHint: 'Cari kursus…',
    );
    if (picked != null) setState(() => _grantCourse = picked);
  }

  Future<void> _grantOrRevoke({required bool grant}) async {
    final user = _user;
    final course = _grantCourse;
    if (user == null || _grantBusy) return;
    if (course == null) {
      _snack('Pilih kursus dulu.');
      return;
    }
    final reason = _grantReason.text.trim();
    if (reason.length < 5 || reason.length > 500) {
      _snack('Alasan wajib 5–500 karakter.');
      return;
    }
    if (!grant) {
      final ok = await confirmDialog(
        context,
        title: 'Cabut akses kursus?',
        message:
            'Akses “${course.title}” untuk ${user.name} akan dicabut. Alasan: $reason',
        confirmText: 'Ya, cabut',
        danger: true,
      );
      if (ok != true) return;
    }
    setState(() => _grantBusy = true);
    try {
      final api = AdminApi(widget.api);
      if (grant) {
        await api.grantEnrollment(course.id,
            userId: user.id, reason: reason);
      } else {
        await api.revokeEnrollment(course.id, user.id, reason: reason);
      }
      if (!mounted) return;
      _snack(grant
          ? 'Akses kursus diberikan untuk ${user.name}.'
          : 'Akses kursus dicabut untuk ${user.name}.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _grantBusy = false);
    }
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 140, child: Text(label, style: AppText.small)),
          Expanded(child: Text(value, style: AppText.bodyStrong)),
        ],
      ),
    );
  }

  Widget _countCard(String label, int value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted)),
            const SizedBox(height: AppSpacing.xs),
            Text('$value', style: AppText.display),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Pengguna')),
      body: _loading && user == null
          ? StateViews.loading()
          : _error != null && user == null
              ? StateViews.error(_error!, _load)
              : user == null
                  ? StateViews.empty('Pengguna tidak ditemukan',
                      'ID pengguna ${widget.userId} tidak terdaftar.')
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
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 28,
                                      backgroundImage: resolveAvatarUrl(
                                                  user.avatarUrl,
                                                  widget.api.baseUrl) !=
                                              null
                                          ? ResizeImage(
                                              NetworkImage(resolveAvatarUrl(
                                                  user.avatarUrl,
                                                  widget.api.baseUrl)!),
                                              width: 112,
                                              height: 112)
                                          : null,
                                      onBackgroundImageError:
                                          resolveAvatarUrl(user.avatarUrl,
                                                      widget.api.baseUrl) !=
                                                  null
                                              ? (Object err,
                                                  StackTrace? stack) {}
                                              : null,
                                      child: resolveAvatarUrl(user.avatarUrl,
                                                  widget.api.baseUrl) ==
                                              null
                                          ? Text(user.name.isEmpty
                                              ? '?'
                                              : user.name[0].toUpperCase())
                                          : null,
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(user.name,
                                              style: AppText.title),
                                          Text(
                                              '${user.email} · ${_roleLabel(user.role)}',
                                              style: AppText.small),
                                          if (user.createdAt != null)
                                            Text(
                                                'Bergabung ${formatDateTime(user.createdAt)}',
                                                style: AppText.small),
                                          const SizedBox(
                                              height: AppSpacing.xs),
                                          StatusChip(
                                            label: user.isActive
                                                ? 'Aktif'
                                                : 'Nonaktif',
                                            tone: user.isActive
                                                ? StatusTone.success
                                                : StatusTone.neutral,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.md),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed:
                                        _toggling ? null : _toggleActive,
                                    icon: Icon(user.isActive
                                        ? Icons.block
                                        : Icons.check),
                                    label: Text(_toggling
                                        ? 'Menyimpan…'
                                        : user.isActive
                                            ? 'Nonaktifkan Akun'
                                            : 'Aktifkan Akun'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            _countCard('Kursus diikuti',
                                user.enrollmentCount),
                            const SizedBox(width: AppSpacing.sm),
                            _countCard(
                                'Sertifikat terbit', user.certificateCount),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('Informasi akun',
                                    style: AppText.section),
                                _infoRow('Nama lengkap', user.name),
                                _infoRow('Email', user.email),
                                _infoRow('Keahlian',
                                    user.expertise ?? '-'),
                                _infoRow(
                                    'Peran', _roleLabel(user.role)),
                                _infoRow(
                                    'Status',
                                    user.isActive
                                        ? 'Aktif'
                                        : 'Nonaktif'),
                                _infoRow(
                                    'Bergabung',
                                    user.createdAt != null
                                        ? formatDateTime(user.createdAt)
                                        : '-'),
                              ],
                            ),
                          ),
                        ),
                        if (user.role == 'teacher') ...[
                          const SizedBox(height: AppSpacing.md),
                          const SectionHeader(
                            title: 'Kursus yang dibuat',
                            subtitle:
                                'Kursus yang dibuat akun ini (bukan kursus lain tempat ia ditugaskan sebagai pengampu).',
                            icon: Icons.menu_book_outlined,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (_coursesLoading)
                            StateViews.loading('Memuat kursus…')
                          else if (_coursesError != null)
                            Card(
                              elevation: 0,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(_coursesError!,
                                        style: AppText.small),
                                    const SizedBox(height: AppSpacing.sm),
                                    OutlinedButton(
                                      onPressed: () => _loadCourses(user),
                                      child: const Text('Muat ulang kursus'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (_taught.isEmpty)
                            StateViews.empty('Belum ada kursus',
                                'Belum ada kursus yang dibuat ${user.name}.')
                          else
                            for (final c in _taught)
                              Card(
                                elevation: 0,
                                margin: EdgeInsets.only(
                                    bottom: AppSpacing.sm),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.md),
                                  side:
                                      BorderSide(color: AppColors.border),
                                ),
                                child: ListTile(
                                  leading: const Icon(
                                      Icons.menu_book_outlined,
                                      color: AppColors.primary),
                                  title: Text(c.title),
                                  subtitle: Text(
                                      '${c.category ?? 'Tanpa kategori'} · Kursus #${c.id}',
                                      style: AppText.small),
                                  trailing: StatusChip(
                                    label: switch (c.status) {
                                      'published' => 'Terbit',
                                      'archived' => 'Arsip',
                                      _ => 'Draft',
                                    },
                                    tone: switch (c.status) {
                                      'published' =>
                                        StatusTone.success,
                                      'archived' => StatusTone.neutral,
                                      _ => StatusTone.warning,
                                    },
                                  ),
                                ),
                              ),
                        ],
                        const SizedBox(height: AppSpacing.md),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('Cakupan data halaman ini',
                                    style: AppText.section),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  user.role == 'teacher'
                                      ? 'Menampilkan identitas, keahlian, dan status akun dari server, serta kursus yang dibuat akun ini. Kursus lain tempat ia ditugaskan sebagai pengampu (bukan pembuat) belum dapat dibedakan lewat endpoint daftar kursus, begitu pula peringkat.'
                                      : 'Menampilkan identitas dan status akun dari server. Rincian nilai dan progres per kursus belum tersedia di API sehingga tidak ditampilkan di sini.',
                                  style: AppText.small,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('Ubah akun', style: AppText.section),
                                const SizedBox(height: AppSpacing.xs),
                                const Text(
                                    'Peran ditampilkan saja — PATCH /admin/users/:id tidak menerima perubahan peran.',
                                    style: AppText.small),
                                const SizedBox(height: AppSpacing.sm),
                                TextField(
                                  controller: _name,
                                  decoration: const InputDecoration(
                                    labelText: 'Nama lengkap *',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextField(
                                  controller: _email,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(
                                    labelText: 'Email *',
                                    helperText:
                                        'Dipakai untuk masuk — pastikan alamat baru valid dan belum dipakai akun lain.',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextField(
                                  controller: _expertise,
                                  decoration: const InputDecoration(
                                    labelText: 'Keahlian (opsional)',
                                    hintText: 'cth. Sains Data & AI',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize:
                                        const Size.fromHeight(48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.md),
                                    ),
                                  ),
                                  onPressed: _saving ? null : _save,
                                  child: Text(_saving
                                      ? 'Menyimpan…'
                                      : 'Simpan Perubahan'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (user.role == 'student') ...[
                          const SizedBox(height: AppSpacing.md),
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
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  const Text('Akses kursus manual',
                                      style: AppText.section),
                                  const SizedBox(height: AppSpacing.xs),
                                  const Text(
                                      'Beri atau cabut akses peserta ke satu kursus (alasan wajib 5–500 karakter, tercatat audit). Status akses per kursus saat ini tidak tersedia dari detail pengguna.',
                                      style: AppText.small),
                                  const SizedBox(height: AppSpacing.sm),
                                  OutlinedButton.icon(
                                    onPressed: _pickGrantCourse,
                                    icon: const Icon(
                                        Icons.menu_book_outlined),
                                    label: Text(_grantCourse == null
                                        ? 'Pilih kursus'
                                        : 'Kursus: ${_grantCourse!.title} (#${_grantCourse!.id})'),
                                  ),
                                  if (_coursesError != null &&
                                      _allCourses.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                          top: AppSpacing.xs),
                                      child: Text(
                                          'Daftar kursus gagal dimuat: $_coursesError',
                                          style: AppText.small),
                                    ),
                                  const SizedBox(height: AppSpacing.sm),
                                  TextField(
                                    controller: _grantReason,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                      labelText: 'Alasan (5–500 karakter) *',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: _grantBusy
                                              ? null
                                              : () =>
                                                  _grantOrRevoke(grant: true),
                                          child: const Text('Beri akses'),
                                        ),
                                      ),
                                      const SizedBox(
                                          width: AppSpacing.sm),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _grantBusy
                                              ? null
                                              : () => _grantOrRevoke(
                                                  grant: false),
                                          style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  AppColors.rose),
                                          child: const Text('Cabut akses'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
    );
  }
}
