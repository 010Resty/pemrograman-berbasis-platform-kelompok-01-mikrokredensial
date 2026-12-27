import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/searchable_picker.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';
import '../learning/submission_api.dart';
import 'admin_api.dart';

/// Promo admin: kampanye (daftar + buat + ubah PATCH + hapus, kelola kursus
/// anggota) dan antrean pengajuan instruktur (setujui/tolak).
/// Cermin `/admin/promos` web.
class AdminPromoPage extends StatefulWidget {
  const AdminPromoPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminPromoPage> createState() => _AdminPromoPageState();
}

class _AdminPromoPageState extends State<AdminPromoPage> {
  List<AdminPromoCampaign> _campaigns = [];
  List<PromoProposalAdmin> _proposals = [];
  List<AdminCourseOption> _allCourses = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  // Kelola anggota kampanye yang sedang terbuka (cermin web openSlug).
  String? _openSlug;
  List<AdminPromoMember> _members = [];
  bool _membersLoading = false;
  String? _memberError;
  AdminCourseOption? _memberCourse;
  final _memberPosition = TextEditingController(text: '0');
  final _memberBadge = TextEditingController();
  final _memberPatungan = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _memberPosition.dispose();
    _memberBadge.dispose();
    _memberPatungan.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = AdminApi(widget.api);
      final results = await Future.wait<dynamic>([
        api.adminPromos(),
        api.adminProposals(status: 'pending').catchError((_) => <PromoProposalAdmin>[]),
        api.adminCourses().catchError((_) => <AdminCourseOption>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _campaigns = results[0] as List<AdminPromoCampaign>;
        _proposals = results[1] as List<PromoProposalAdmin>;
        _allCourses = results[2] as List<AdminCourseOption>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteCampaign(AdminPromoCampaign c) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus kampanye?',
      message: 'Kampanye “${c.title}” akan dihapus permanen beserta anggotanya.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(c.slug));
    try {
      await AdminApi(widget.api).deletePromo(c.slug);
      if (!mounted) return;
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(c.slug));
    }
  }

  String _statusLabel(String s) => switch (s) {
        'active' => 'Aktif',
        'draft' => 'Draft',
        'archived' => 'Arsip',
        _ => s.isEmpty ? 'Aktif' : s,
      };

  StatusTone _statusTone(String s) => switch (s) {
        'active' => StatusTone.success,
        'archived' => StatusTone.neutral,
        _ => StatusTone.warning,
      };

  DateTime? _parseDate(String? iso) =>
      iso == null || iso.isEmpty ? null : DateTime.tryParse(iso)?.toLocal();

  String _dateLabel(DateTime? d) =>
      d == null ? '-' : formatDateTime(d.toIso8601String());

  Future<void> _editCampaign(AdminPromoCampaign c) async {
    // Muat detail dulu agar sampul/tanggal/badge terisi dari server
    // (baris daftar hanya memuat field ringkas).
    AdminPromoCampaign full = c;
    try {
      full = await AdminApi(widget.api).promoDetail(c.slug);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;

    final titleCtrl = TextEditingController(text: full.title);
    final badgeCtrl = TextEditingController(text: full.badgeLabel ?? '');
    var type = full.type.isEmpty ? 'diskon' : full.type;
    final discountCtrl =
        TextEditingController(text: '${full.discountPercent ?? ''}');
    var status = full.status.isEmpty ? 'draft' : full.status;
    DateTime? startsAt = _parseDate(full.startsAt);
    DateTime? endsAt = _parseDate(full.endsAt);
    XFile? pickedCover;
    var coverCleared = false;
    var submitting = false;

    Future<void> pickDate(StateSetter setDialogState, bool isStart) async {
      final initial = (isStart ? startsAt : endsAt) ?? DateTime.now();
      final date = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
        helpText: isStart ? 'Mulai' : 'Berakhir',
      );
      if (date == null || !context.mounted) return;
      if (!mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(initial),
        helpText: isStart ? 'Mulai' : 'Berakhir',
      );
      if (time == null || !context.mounted) return;
      setDialogState(() {
        final picked = DateTime(
            date.year, date.month, date.day, time.hour, time.minute);
        if (isStart) {
          startsAt = picked;
        } else {
          endsAt = picked;
        }
      });
    }

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ubah Kampanye Promo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Badge (kosongkan untuk hapus)'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: submitting
                      ? null
                      : () async {
                          final picked = await ImagePicker()
                              .pickImage(source: ImageSource.gallery);
                          if (picked != null) {
                            setDialogState(() {
                              pickedCover = picked;
                              coverCleared = false;
                            });
                          }
                        },
                  icon: const Icon(Icons.image_outlined),
                  label: Text(pickedCover != null
                      ? 'Sampul baru: ${pickedCover!.name}'
                      : coverCleared
                          ? 'Sampul akan dihapus'
                          : (full.coverImage != null &&
                                  full.coverImage!.isNotEmpty
                              ? 'Sampul terisi — pilih untuk mengganti'
                              : 'Pilih sampul (opsional)')),
                ),
                if (!coverCleared &&
                    (full.coverImage != null && full.coverImage!.isNotEmpty ||
                        pickedCover != null))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: submitting
                          ? null
                          : () => setDialogState(() {
                                pickedCover = null;
                                coverCleared = true;
                              }),
                      child: const Text('Hapus sampul'),
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Jenis'),
                  items: const [
                    DropdownMenuItem(value: 'diskon', child: Text('Diskon %')),
                    DropdownMenuItem(value: 'kurasi', child: Text('Kurasi')),
                    DropdownMenuItem(
                        value: 'patungan', child: Text('Patungan')),
                  ],
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => type = v ?? 'diskon'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: discountCtrl,
                  enabled: type == 'diskon' && !submitting,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Diskon % (1–90)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('Draft')),
                    DropdownMenuItem(value: 'active', child: Text('Aktif')),
                    DropdownMenuItem(
                        value: 'archived', child: Text('Arsip')),
                  ],
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => status = v ?? 'draft'),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            submitting ? null : () => pickDate(setDialogState, true),
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 18),
                        label: Text('Mulai: ${_dateLabel(startsAt)}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    if (startsAt != null)
                      IconButton(
                        tooltip: 'Hapus mulai',
                        onPressed: submitting
                            ? null
                            : () => setDialogState(() => startsAt = null),
                        icon: const Icon(Icons.clear),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            submitting ? null : () => pickDate(setDialogState, false),
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 18),
                        label: Text('Berakhir: ${_dateLabel(endsAt)}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    if (endsAt != null)
                      IconButton(
                        tooltip: 'Hapus berakhir',
                        onPressed: submitting
                            ? null
                            : () => setDialogState(() => endsAt = null),
                        icon: const Icon(Icons.clear),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                    'Kontrak promo tidak memiliki field deskripsi, jadi tidak ada deskripsi yang dikirim.',
                    style: AppText.small),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      if (title.length < 3) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Judul minimal 3 karakter.')));
                        return;
                      }
                      int? percent;
                      if (type == 'diskon') {
                        final raw = discountCtrl.text
                            .replaceAll(RegExp(r'[^0-9]'), '');
                        percent = int.tryParse(raw);
                        if (percent == null || percent < 1 || percent > 90) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text('Diskon persen 1–90.')));
                          return;
                        }
                      }
                      if (startsAt != null &&
                          endsAt != null &&
                          startsAt!.isAfter(endsAt!)) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text(
                                'Waktu mulai harus sebelum atau sama dengan waktu berakhir.')));
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        String? coverImage;
                        final picked = pickedCover;
                        if (picked != null) {
                          final bytes = await picked.readAsBytes();
                          if (bytes.length > 4 * 1024 * 1024) {
                            throw ApiException(
                                'Ukuran gambar maksimal 4 MB.');
                          }
                          final mime = picked.mimeType ?? '';
                          if (mime.isNotEmpty &&
                              !mime.startsWith('image/')) {
                            throw ApiException(
                                'Sampul harus berupa gambar (JPG/PNG/WebP).');
                          }
                          final up = await SubmissionApi(widget.api).upload(
                            filename: picked.name,
                            mimeType: mime.isEmpty ? 'image/png' : mime,
                            kind: 'cover',
                            bytes: bytes,
                          );
                          coverImage = up.url;
                        } else if (coverCleared) {
                          coverImage = null;
                        } else {
                          coverImage = full.coverImage;
                        }
                        await AdminApi(widget.api).patchPromo(full.slug, {
                          'title': title,
                          'badgeLabel': badgeCtrl.text.trim().isEmpty
                              ? null
                              : badgeCtrl.text.trim(),
                          'coverImage': coverImage,
                          'type': type,
                          'discountPercent': percent,
                          'status': status,
                          'startsAt': startsAt?.toIso8601String(),
                          'endsAt': endsAt?.toIso8601String(),
                        });
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Simpan Perubahan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    badgeCtrl.dispose();
    discountCtrl.dispose();
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Promo "${full.slug}" diperbarui.')));
      await _load();
    }
  }

  Future<void> _toggleMembers(AdminPromoCampaign c) async {
    if (_openSlug == c.slug) {
      setState(() {
        _openSlug = null;
        _members = [];
        _memberError = null;
        _memberCourse = null;
      });
      return;
    }
    setState(() {
      _openSlug = c.slug;
      _members = [];
      _memberError = null;
      _memberCourse = null;
      _memberPosition.text = '0';
      _memberBadge.clear();
      _memberPatungan.clear();
      _membersLoading = true;
    });
    try {
      final detail = await AdminApi(widget.api).promoDetail(c.slug);
      if (!mounted || _openSlug != c.slug) return;
      setState(() => _members = detail.members);
    } on ApiException catch (e) {
      if (mounted) setState(() => _memberError = e.message);
    } finally {
      if (mounted && _openSlug == c.slug) {
        setState(() => _membersLoading = false);
      }
    }
  }

  Future<void> _refreshMembers(String slug) async {
    try {
      final detail = await AdminApi(widget.api).promoDetail(slug);
      if (!mounted || _openSlug != slug) return;
      setState(() {
        _members = detail.members;
        _memberError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _memberError = e.message);
    }
  }

  Future<void> _pickMemberCourse() async {
    if (_allCourses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Daftar kursus belum dimuat. Muat ulang halaman.')));
      return;
    }
    final picked = await pickSearchable<AdminCourseOption>(
      context,
      title: 'Tambah kursus ke promo',
      items: _allCourses,
      labelOf: (c) => c.title,
      subtitleOf: (c) =>
          'Kursus #${c.id}${c.status != null ? ' · ${c.status}' : ''}',
      valueOf: (c) => '${c.id}',
      selectedValue: _memberCourse?.id.toString(),
      searchHint: 'Cari kursus…',
    );
    if (picked != null) setState(() => _memberCourse = picked);
  }

  Future<void> _addMember(AdminPromoCampaign c) async {
    final course = _memberCourse;
    if (course == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pilih kursus dulu.')));
      return;
    }
    int? patunganPrice;
    if (_memberPatungan.text.trim().isNotEmpty) {
      if (c.type != 'patungan') {
        setState(() => _memberError =
            'Harga patungan hanya untuk promo bertipe patungan.');
        return;
      }
      patunganPrice = int.tryParse(
          _memberPatungan.text.replaceAll(RegExp(r'[^0-9]'), ''));
      if (patunganPrice == null || patunganPrice <= 0) {
        setState(() => _memberError =
            'Harga patungan harus angka rupiah > 0.');
        return;
      }
    }
    final key = 'member-${c.slug}';
    setState(() {
      _busy.add(key);
      _memberError = null;
    });
    try {
      await AdminApi(widget.api).addCourseToPromo(
        c.slug,
        courseId: course.id,
        position: int.tryParse(_memberPosition.text.trim()) ?? 0,
        customBadge: _memberBadge.text.trim().isEmpty
            ? null
            : _memberBadge.text.trim(),
        patunganPrice: patunganPrice,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Kursus #${course.id} ditambahkan ke "${c.slug}".')));
      setState(() {
        _memberCourse = null;
        _memberBadge.clear();
        _memberPatungan.clear();
        _memberPosition.text = '0';
      });
      await _load();
      if (mounted) await _refreshMembers(c.slug);
    } on ApiException catch (e) {
      if (mounted) setState(() => _memberError = e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _removeMember(AdminPromoCampaign c, AdminPromoMember m) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus kursus dari promo?',
      message:
          'Kursus #${m.courseId} dikeluarkan dari "${c.slug}". Promo lain dan data kursus tidak berubah.',
      confirmText: 'Ya, hapus',
      danger: true,
    );
    if (ok != true) return;
    final key = 'member-${c.slug}';
    setState(() {
      _busy.add(key);
      _memberError = null;
    });
    try {
      await AdminApi(widget.api).removeCourseFromPromo(c.slug, m.courseId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Kursus #${m.courseId} dihapus dari "${c.slug}".')));
      await _load();
      if (mounted) await _refreshMembers(c.slug);
    } on ApiException catch (e) {
      if (mounted) setState(() => _memberError = e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _decideProposal(PromoProposalAdmin p, bool approve) async {
    String? note;
    if (!approve) {
      final ctrl = TextEditingController();
      note = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tolak pengajuan'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Alasan penolakan (opsional)'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Tolak'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (note == null) return;
    }
    final key = 'prop-${p.id}';
    setState(() => _busy.add(key));
    try {
      final api = AdminApi(widget.api);
      if (approve) {
        await api.approveProposal(p.id);
      } else {
        await api.rejectProposal(p.id, note);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(approve
              ? 'Pengajuan disetujui.'
              : 'Pengajuan ditolak.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final slugCtrl = TextEditingController();
    final badgeCtrl = TextEditingController();
    final discountCtrl = TextEditingController();
    var type = 'diskon';
    var submitting = false;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Kampanye Promo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul kampanye'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: slugCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Slug URL',
                    hintText: 'cth. promo-akhir-tahun',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipe'),
                  items: const [
                    DropdownMenuItem(value: 'diskon', child: Text('Diskon')),
                    DropdownMenuItem(value: 'kurasi', child: Text('Kurasi')),
                    DropdownMenuItem(value: 'patungan', child: Text('Patungan')),
                  ],
                  onChanged: submitting
                      ? null
                      : (v) => setDialogState(() => type = v ?? 'diskon'),
                ),
                if (type == 'diskon') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: discountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Diskon persen (1–90)',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Label badge (opsional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      final slug =
                          slugCtrl.text.trim().toLowerCase();
                      if (title.isEmpty || slug.isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Judul dan slug wajib diisi.')));
                        return;
                      }
                      if (!RegExp(r'^[a-z0-9-]{3,100}$').hasMatch(slug)) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text(
                                'Slug 3–100 karakter (huruf kecil, angka, tanda -).')));
                        return;
                      }
                      if (title.length < 3) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content:
                                Text('Judul minimal 3 karakter.')));
                        return;
                      }
                      if (type == 'diskon') {
                        final p = int.tryParse(discountCtrl.text
                            .replaceAll(RegExp(r'[^0-9]'), ''));
                        if (p == null || p < 1 || p > 90) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text('Diskon persen 1–90.')));
                          return;
                        }
                      }
                      setDialogState(() => submitting = true);
                      try {
                        await AdminApi(widget.api).createPromo({
                          'slug': slug,
                          'title': title,
                          'type': type,
                          if (badgeCtrl.text.trim().isNotEmpty)
                            'badgeLabel': badgeCtrl.text.trim(),
                          if (type == 'diskon' &&
                              discountCtrl.text.trim().isNotEmpty)
                            'discountPercent': int.tryParse(
                                discountCtrl.text
                                    .replaceAll(RegExp(r'[^0-9]'), '')),
                          'status': 'active',
                        });
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(e.message)));
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: Text(submitting ? 'Menyimpan…' : 'Buat Kampanye'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    slugCtrl.dispose();
    badgeCtrl.dispose();
    discountCtrl.dispose();
    if (done == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Promo')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Buat Kampanye'),
      ),
      body: _loading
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
                        title: 'Pengajuan Instruktur',
                        subtitle: 'Menunggu keputusan admin.',
                        icon: Icons.rate_review_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_proposals.isEmpty)
                        StateViews.empty('Tidak ada pengajuan menunggu',
                            'Pengajuan instruktur akan tampil di sini.')
                      else
                        for (final p in _proposals)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(p.courseTitle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${p.campaignTitle}'
                                    '${p.proposerName != null ? ' · oleh ${p.proposerName}' : ''}'
                                    '${p.note != null && p.note!.isNotEmpty ? '\nCatatan: ${p.note}' : ''}',
                                    style: AppText.small,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: _busy.contains('prop-${p.id}')
                                              ? null
                                              : () => _decideProposal(p, true),
                                          child: const Text('Setujui'),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _busy.contains('prop-${p.id}')
                                              ? null
                                              : () => _decideProposal(p, false),
                                          style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.rose),
                                          child: const Text('Tolak'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      const SizedBox(height: AppSpacing.md),
                      const SectionHeader(
                        title: 'Kampanye',
                        icon: Icons.campaign_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_campaigns.isEmpty)
                        StateViews.empty('Belum ada kampanye',
                            'Buat kampanye promo pertama Anda.')
                      else
                        for (final c in _campaigns)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ListTile(
                                  leading: const Icon(
                                      Icons.local_offer_outlined,
                                      color: AppColors.primary),
                                  title: Text(c.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  subtitle: Text(
                                    '${c.type} · ${c.courseCount} kursus'
                                    '${c.discountPercent != null ? ' · diskon ${c.discountPercent}%' : ''}'
                                    '${c.badgeLabel != null && c.badgeLabel!.isNotEmpty ? ' · ${c.badgeLabel}' : ''}'
                                    '${c.startsAt != null ? ' · mulai ${formatDateTime(c.startsAt)}' : ''}'
                                    '${c.endsAt != null ? ' · berakhir ${formatDateTime(c.endsAt)}' : ''}',
                                    style: AppText.small,
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      StatusChip(
                                        label: _statusLabel(c.status),
                                        tone: _statusTone(c.status),
                                      ),
                                      IconButton(
                                        tooltip: 'Ubah kampanye',
                                        icon: const Icon(Icons.edit_outlined,
                                            color: AppColors.primary),
                                        onPressed: _busy.contains(c.slug) ||
                                                _busy.contains(
                                                    'member-${c.slug}')
                                            ? null
                                            : () => _editCampaign(c),
                                      ),
                                      IconButton(
                                        tooltip: 'Kelola kursus',
                                        icon: Icon(
                                            _openSlug == c.slug
                                                ? Icons.expand_less
                                                : Icons.list_outlined,
                                            color: AppColors.primary),
                                        onPressed: _busy.contains(
                                                    'member-${c.slug}')
                                                ? null
                                                : () => _toggleMembers(c),
                                      ),
                                      IconButton(
                                        tooltip: 'Hapus kampanye',
                                        icon: const Icon(
                                            Icons.delete_outline,
                                            color: AppColors.rose),
                                        onPressed: _busy.contains(c.slug)
                                            ? null
                                            : () => _deleteCampaign(c),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_openSlug == c.slug)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        0,
                                        AppSpacing.md,
                                        AppSpacing.md),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        const Divider(),
                                        Text(
                                            _openSlug == c.slug &&
                                                    _members.isEmpty &&
                                                    !_membersLoading
                                                ? 'Belum ada kursus anggota. Tambahkan lewat formulir di bawah.'
                                                : 'Kursus anggota (${_members.length})',
                                            style: AppText.small),
                                        const SizedBox(
                                            height: AppSpacing.sm),
                                        if (_membersLoading)
                                          const Center(
                                              child:
                                                  CircularProgressIndicator())
                                        else
                                          for (final m in _members)
                                            ListTile(
                                              dense: true,
                                              contentPadding: EdgeInsets.zero,
                                              leading: const Icon(
                                                  Icons.menu_book_outlined,
                                                  size: 18,
                                                  color: AppColors.primary),
                                              title: Text(
                                                  m.title.isNotEmpty
                                                      ? m.title
                                                      : 'Kursus #${m.courseId}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                              subtitle: Text(
                                                  '#${m.courseId}'
                                                  '${m.customBadge != null ? ' · ${m.customBadge}' : ''}'
                                                  '${m.patunganPrice != null ? ' · patungan ${formatIDR(m.patunganPrice!)}' : ''}'
                                                  '${m.status.isNotEmpty ? ' · ${m.status}' : ''}',
                                                  style: AppText.small),
                                              trailing: TextButton(
                                                onPressed: _busy.contains(
                                                            'member-${c.slug}')
                                                    ? null
                                                    : () => _removeMember(c, m),
                                                style: TextButton.styleFrom(
                                                    foregroundColor:
                                                        AppColors.rose),
                                                child: const Text('Hapus'),
                                              ),
                                            ),
                                        if (_memberError != null) ...[
                                          const SizedBox(
                                              height: AppSpacing.xs),
                                          Text(_memberError!,
                                              style: const TextStyle(
                                                  color: AppColors.rose,
                                                  fontSize: 12)),
                                        ],
                                        const SizedBox(
                                            height: AppSpacing.sm),
                                        OutlinedButton.icon(
                                          onPressed: _busy.contains(
                                                      'member-${c.slug}')
                                              ? null
                                              : _pickMemberCourse,
                                          icon: const Icon(
                                              Icons.menu_book_outlined,
                                              size: 18),
                                          label: Text(_memberCourse == null
                                              ? 'Pilih kursus'
                                              : 'Kursus: ${_memberCourse!.title} (#${_memberCourse!.id})'),
                                        ),
                                        const SizedBox(
                                            height: AppSpacing.sm),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: _memberPosition,
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration:
                                                    const InputDecoration(
                                                  labelText: 'Urutan',
                                                  border:
                                                      OutlineInputBorder(),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(
                                                width: AppSpacing.sm),
                                            Expanded(
                                              child: TextField(
                                                controller: _memberBadge,
                                                decoration:
                                                    const InputDecoration(
                                                  labelText:
                                                      'Badge khusus (opsional)',
                                                  border:
                                                      OutlineInputBorder(),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (c.type == 'patungan') ...[
                                          const SizedBox(
                                              height: AppSpacing.sm),
                                          TextField(
                                            controller: _memberPatungan,
                                            keyboardType:
                                                TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText:
                                                  'Harga patungan (total grup, opsional)',
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(
                                            height: AppSpacing.sm),
                                        FilledButton.icon(
                                          onPressed: _busy.contains(
                                                      'member-${c.slug}')
                                              ? null
                                              : () => _addMember(c),
                                          icon: const Icon(Icons.add,
                                              size: 18),
                                          label: const Text('Tambah kursus'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}
