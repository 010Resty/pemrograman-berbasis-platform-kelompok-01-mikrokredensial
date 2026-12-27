import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import 'patungan_group_page.dart';
import 'promo_api.dart';

/// Buat grup patungan untuk satu kursus (cermin web
/// `patungan/setup/[courseId]`): jumlah anggota 2–15 termasuk pembuat,
/// username anggota lain divalidasi ke server, harga iuran dari server.
class PatunganSetupPage extends StatefulWidget {
  const PatunganSetupPage({
    super.key,
    required this.api,
    required this.courseId,
    this.courseTitle = '',
    this.priceLabel = '',
    this.patunganPrice,
    this.campaignTitle = '',
  });

  final ApiClient api;
  final int courseId;
  final String courseTitle;
  final String priceLabel;
  final int? patunganPrice;
  final String campaignTitle;

  @override
  State<PatunganSetupPage> createState() => _PatunganSetupPageState();
}

class _PatunganSetupPageState extends State<PatunganSetupPage> {
  int _anggota = patunganMinAnggota;
  final List<TextEditingController> _usernames = [];
  ValidateMembersResult? _result;
  String? _formMessage;
  bool _checking = false;
  bool _submitting = false;
  Timer? _debounce;
  int _checkSeq = 0;

  static const _codeMessage = <String, String>{
    'USER_NOT_FOUND': 'Ada username yang belum terdaftar. Minta mereka daftar dulu.',
    'ALREADY_HAS_ACCESS': 'Ada username yang sudah punya akses kursus ini.',
    'PAYMENT_QUEUE_OPEN':
        'Ada anggota yang masih punya pembayaran menunggu di kursus ini.',
    'GROUP_ALREADY_PENDING':
        'Ada anggota yang masih terikat grup patungan pending di kursus ini.',
    'MEMBER_DUPLICATE': 'Ada username yang ditulis dua kali.',
    'MEMBER_COUNT_INVALID':
        'Jumlah anggota harus 2–15 orang termasuk kamu.',
    'SELF_INCLUDED':
        'Usernamemu sendiri tidak perlu ditulis — kamu otomatis anggota #1.',
    'USERNAME_INVALID':
        'Ada username yang formatnya salah (3–30 karakter: huruf kecil, angka, titik, _, -).',
    'COURSE_NOT_ELIGIBLE': 'Kursus ini tidak masuk promo patungan aktif.',
    'COURSE_FREE': 'Patungan hanya untuk kursus berbayar.',
    'COURSE_NOT_FOUND': 'Kursus tidak ditemukan.',
    'ENROLLMENT_CLOSED': 'Pendaftaran kursus ini sudah ditutup.',
  };

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in _usernames) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    final need = _anggota - 1;
    while (_usernames.length < need) {
      _usernames.add(TextEditingController());
    }
    while (_usernames.length > need) {
      _usernames.removeLast().dispose();
    }
  }

  void _setAnggota(int n) {
    setState(() {
      _anggota =
          n.clamp(patunganMinAnggota, patunganMaxAnggota).toInt();
      _syncControllers();
      _result = null;
    });
    _scheduleCheck();
  }

  List<String> get _values =>
      _usernames.map((c) => c.text.trim()).toList();

  bool get _allFilled =>
      _values.isNotEmpty && _values.every((u) => u.isNotEmpty);

  void _scheduleCheck() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _checkNow);
  }

  Future<void> _checkNow() async {
    final my = ++_checkSeq;
    if (!_allFilled) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _formMessage = null;
      });
      return;
    }
    setState(() => _checking = true);
    try {
      final res =
          await PatunganApi(widget.api).validate(widget.courseId, _values);
      if (!mounted || my != _checkSeq) return;
      setState(() {
        _result = res;
        _formMessage = res.ready
            ? null
            : (_codeMessage[res.errorCode] ??
                res.errorMessage ??
                'Belum bisa dibuat.');
      });
    } on ApiException catch (e) {
      if (!mounted || my != _checkSeq) return;
      setState(() {
        _result = null;
        _formMessage = _codeMessage[e.code] ?? e.message;
      });
    } finally {
      if (mounted && my == _checkSeq) setState(() => _checking = false);
    }
  }

  Future<void> _submit() async {
    if (_result?.ready != true || _submitting) return;
    setState(() {
      _submitting = true;
      _formMessage = null;
    });
    try {
      final group =
          await PatunganApi(widget.api).create(widget.courseId, _values);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        AppPageRoute(
          builder: (_) =>
              PatunganGroupPage(api: widget.api, groupId: group.id),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _formMessage = _codeMessage[e.code] ?? e.message);
      await _checkNow();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  ValidateMemberRow? _rowFor(String username) {
    final rows = _result?.members;
    if (rows == null || username.isEmpty) return null;
    final key = username.toLowerCase();
    for (final r in rows) {
      if (r.username.toLowerCase() == key) return r;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final res = _result;
    final ready = res?.ready == true;
    final course = res?.course;
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Grup Patungan')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md + MediaQuery.of(context).padding.bottom + AppSpacing.sm,
        ),
        children: [
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: BorderSide(color: AppColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.courseTitle.isEmpty
                        ? 'Kursus #${widget.courseId}'
                        : widget.courseTitle,
                    style: AppText.section,
                  ),
                  if (widget.priceLabel.isNotEmpty)
                    Text(widget.priceLabel, style: AppText.small),
                  if (widget.campaignTitle.isNotEmpty)
                    Text('Promo: ${widget.campaignTitle}',
                        style: AppText.small),
                  if (course?.patunganPrice != null)
                    Text(
                      'Harga khusus patungan: ${formatIDR(course!.patunganPrice!)} total grup (bukan harga satuan)',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.warning),
                    )
                  else if (widget.patunganPrice != null)
                    Text(
                      'Harga patungan: ${formatIDR(widget.patunganPrice!)} total grup',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.warning),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'Anggota yang kamu tulis mendapat undangan dan harus menerimanya — iuran dibuka setelah semua menerima. Komposisi grup final saat dibuat; grup kedaluwarsa 3 hari bila tidak lengkap.',
                    style: AppText.small,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Jumlah anggota ($patunganMinAnggota–$patunganMaxAnggota, termasuk kamu)',
              style: AppText.section),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Kurangi anggota',
                onPressed: _anggota <= patunganMinAnggota
                    ? null
                    : () => _setAnggota(_anggota - 1),
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: AppSpacing.md),
              Text('$_anggota orang',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(width: AppSpacing.md),
              IconButton.filledTonal(
                tooltip: 'Tambah anggota',
                onPressed: _anggota >= patunganMaxAnggota
                    ? null
                    : () => _setAnggota(_anggota + 1),
                icon: const Icon(Icons.add),
              ),
              const Spacer(),
              if (ready && res?.total != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Total ${formatIDR(res!.total!)}',
                        style: AppText.small),
                    Text('Iuranmu ${formatIDR(res.creatorShare ?? 0)}',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Text('1',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary)),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Kamu (anggota #1, otomatis)',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      Text('Tidak perlu mengetik usernamemu sendiri.',
                          style: AppText.small),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Username anggota lain', style: AppText.section),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < _usernames.length; i++) ...[
            Builder(builder: (context) {
              final uname = _usernames[i].text.trim();
              final row = _rowFor(uname);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _usernames[i],
                    maxLength: 30,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Username anggota ${i + 2}',
                      prefixIcon: const Icon(Icons.alternate_email, size: 18),
                      suffixIcon: _checking
                          ? const Padding(
                              padding: EdgeInsets.all(AppSpacing.md),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : row == null
                              ? null
                              : Icon(
                                  row.exists
                                      ? Icons.check_circle
                                      : Icons.cancel,
                                  color: row.exists
                                      ? AppColors.success
                                      : AppColors.rose,
                                ),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setState(() {});
                      _scheduleCheck();
                    },
                  ),
                  if (row != null && uname.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                          top: AppSpacing.xs, bottom: AppSpacing.sm),
                      child: Text(
                        row.exists
                            ? '${row.displayName ?? row.username} · iuran ${formatIDR(res?.shares[row.username] ?? res?.shares[row.username.toLowerCase()] ?? 0)}'
                            : 'Username belum terdaftar — minta mereka daftar dulu.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: row.exists
                              ? FontWeight.w500
                              : FontWeight.w700,
                          color: row.exists
                              ? AppColors.muted
                              : AppColors.rose,
                        ),
                      ),
                    ),
                ],
              );
            }),
          ],
          if (_formMessage != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.4)),
              ),
              child: Text(_formMessage!,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning)),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            onPressed: ready && !_submitting ? _submit : null,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.people_outline),
            label: Text(_submitting ? 'Membuat grup…' : 'Buat Grup Patungan'),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Grup tersimpan sebagai pending. Tiap anggota membayar iurannya sendiri; akses dibuka setelah semua lunas.',
            textAlign: TextAlign.center,
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}
