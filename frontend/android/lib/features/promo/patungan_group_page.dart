import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../core/uploads_api.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../catalog/catalog_detail_page.dart';
import '../payment/payment_api.dart';
import '../profile/profile_api.dart';
import 'promo_api.dart';

/// Detail grup patungan (cermin web `patungan/[groupId]`).
///
/// Bayar iuran mengikuti web persis: `createPayment(courseId,
/// {patunganGroupId})` tanpa gateway, lalu unggah bukti
/// (`kind: payment_proof`) dan tautkan lewat PATCH proof.
/// Backend menolak DOKU untuk patungan (`PATUNGAN_DOKU_PENDING`).
class PatunganGroupPage extends StatefulWidget {
  const PatunganGroupPage({super.key, required this.api, required this.groupId});

  final ApiClient api;
  final int groupId;

  @override
  State<PatunganGroupPage> createState() => _PatunganGroupPageState();
}

class _PatunganGroupPageState extends State<PatunganGroupPage> {
  PatunganGroupDetail? _group;
  String? _myUsername;
  bool _loading = true;
  String? _loadError;

  MyPayment? _myPayment;
  XFile? _proofFile;
  bool _payBusy = false;
  bool _uploading = false;
  String? _payError;

  bool _inviteBusy = false;
  String? _inviteError;

  final _cancelReason = TextEditingController();
  bool _cancelBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancelReason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final group = await PatunganApi(widget.api).detail(widget.groupId);
      String? username;
      try {
        final raw = await ProfileApi(widget.api).raw();
        username = raw['username'] as String?;
      } on ApiException {
        username = null;
      }
      if (!mounted) return;
      setState(() {
        _group = group;
        _myUsername = username;
        _myPayment = null;
        _proofFile = null;
        _payError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  PatunganMember? _mine(PatunganGroupDetail g) {
    final u = _myUsername;
    if (u != null && u.isNotEmpty) {
      for (final m in g.members) {
        if (m.username == u) return m;
      }
    }
    return null;
  }

  bool _canCancel(PatunganGroupDetail g, PatunganMember? me) =>
      g.status == 'pending' &&
      me != null &&
      me.isCreator &&
      g.members.every((m) => m.paymentStatus == 'unpaid');

  String _payLabel(String s) => switch (s) {
        'menunggu' => 'Menunggu verifikasi',
        'diverifikasi' => 'Lunas',
        'ditolak' => 'Ditolak',
        _ => 'Belum bayar',
      };

  StatusTone _payTone(String s) => switch (s) {
        'diverifikasi' => StatusTone.success,
        'ditolak' => StatusTone.danger,
        'menunggu' => StatusTone.warning,
        _ => StatusTone.neutral,
      };

  Future<void> _respondInvite(bool accept) async {
    final g = _group;
    if (g == null || _inviteBusy) return;
    setState(() {
      _inviteBusy = true;
      _inviteError = null;
    });
    try {
      if (accept) {
        final updated = await PatunganApi(widget.api).accept(g.id);
        if (!mounted) return;
        setState(() => _group = updated);
      } else {
        final res = await PatunganApi(widget.api).decline(g.id);
        if (!mounted) return;
        setState(() => _group = res.group);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = e.message);
    } finally {
      if (mounted) setState(() => _inviteBusy = false);
    }
  }

  Future<void> _startPay() async {
    final g = _group;
    if (g == null || _payBusy) return;
    setState(() {
      _payBusy = true;
      _payError = null;
    });
    try {
      final created =
          await PatunganApi(widget.api).createSharePayment(g.course.id, g.id);
      if (!mounted) return;
      setState(() => _myPayment = created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _payError = e.message);
    } finally {
      if (mounted) setState(() => _payBusy = false);
    }
  }

  Future<void> _pickProof() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _proofFile = picked;
      _payError = null;
    });
  }

  Future<void> _uploadProof() async {
    final payment = _myPayment;
    final proof = _proofFile;
    if (payment == null || proof == null || _uploading) {
      setState(() => _payError = 'Pilih foto bukti bayar dulu.');
      return;
    }
    setState(() {
      _uploading = true;
      _payError = null;
    });
    try {
      final bytes = await proof.readAsBytes();
      final mime = UploadsApi.mimeForFilename(proof.name);
      if (mime == null) throw ApiException('Pilih berkas gambar (JPG/PNG/WebP).');
      if (bytes.length > PatunganApi.proofMaxBytes) {
        throw ApiException('Ukuran gambar melebihi 5 MB.');
      }
      await PatunganApi(widget.api).uploadShareProof(
        paymentId: payment.id,
        filename: proof.name,
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bukti iuran terkirim. Menunggu verifikasi admin.')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _payError = e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _cancel() async {
    final g = _group;
    if (g == null || _cancelBusy) return;
    final yes = await confirmDialog(
      context,
      title: 'Batalkan grup?',
      message: 'Grup patungan ini akan dibatalkan'
          '${_cancelReason.text.trim().isNotEmpty ? ' dengan alasan: ${_cancelReason.text.trim()}' : ''}.',
      confirmText: 'Ya, batalkan grup',
      danger: true,
    );
    if (yes != true || !mounted) return;
    setState(() {
      _cancelBusy = true;
      _payError = null;
    });
    try {
      await PatunganApi(widget.api)
          .cancel(g.id, reason: _cancelReason.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Grup patungan dibatalkan.')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _payError = e.message);
    } finally {
      if (mounted) setState(() => _cancelBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    return Scaffold(
      appBar: AppBar(title: Text(g == null ? 'Grup Patungan' : 'Grup ${g.code}')),
      body: _loading
          ? StateViews.loading('Memuat grup…')
          : _loadError != null || g == null
              ? StateViews.error(_loadError ?? 'Grup tidak ditemukan.', _load)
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
                    children: _sections(g),
                  ),
                ),
    );
  }

  List<Widget> _sections(PatunganGroupDetail g) {
    final me = _mine(g);
    final pendingInvites =
        g.members.where((m) => m.inviteStatus == 'pending').length;
    final progress = g.memberCount > 0 ? g.paidCount / g.memberCount : 0.0;
    return [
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
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusChip(
                    label: switch (g.status) {
                      'complete' => 'Complete — akses dibuka',
                      'expired' => 'Kedaluwarsa',
                      'cancelled' => 'Dibatalkan',
                      _ => 'Pending · ${g.paidCount}/${g.memberCount} lunas',
                    },
                    tone: switch (g.status) {
                      'complete' => StatusTone.success,
                      'pending' => StatusTone.warning,
                      _ => StatusTone.neutral,
                    },
                  ),
                  if (g.campaignTitle != null)
                    StatusChip(label: g.campaignTitle!, tone: StatusTone.info),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(g.course.title, style: AppText.title),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Total ${formatIDR(g.priceNominal)} · ${g.memberCount} anggota · ${g.course.priceLabel}'
                '${g.expiresAt != null && g.status == 'pending' ? ' · s.d. ${formatDateTime(g.expiresAt)}' : ''}',
                style: AppText.small,
              ),
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: progress.clamp(0, 1).toDouble(),
                  minHeight: 8,
                  backgroundColor: AppColors.primarySoft,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('${g.paidCount} dari ${g.memberCount} anggota lunas',
                  style: AppText.small),
              if (g.status == 'complete') ...[
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, 48),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    AppPageRoute(
                      builder: (_) => CatalogDetailPage(
                          api: widget.api, courseId: g.course.id),
                    ),
                  ),
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Buka pelatihan'),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _banner(g, me, pendingInvites),
      if (g.status == 'pending' &&
          me != null &&
          me.inviteStatus == 'pending') ...[
        const SizedBox(height: AppSpacing.md),
        _inviteSection(g, me),
      ],
      const SizedBox(height: AppSpacing.md),
      Text('Anggota', style: AppText.section),
      const SizedBox(height: AppSpacing.sm),
      for (final m in g.members) ...[
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: AppColors.border),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.primarySoft,
              child: Text(
                m.username.isEmpty
                    ? '?'
                    : m.username[0].toUpperCase(),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.primary),
              ),
            ),
            title: Wrap(
              spacing: AppSpacing.xs,
              children: [
                Text('@${m.username}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (m.isCreator)
                  const StatusChip(label: 'Ketua', tone: StatusTone.info),
                if (me != null && m.userId == me.userId)
                  const StatusChip(label: 'Kamu', tone: StatusTone.success),
                if (m.inviteStatus == 'pending')
                  const StatusChip(label: 'Diundang', tone: StatusTone.warning),
                if (m.inviteStatus == 'declined')
                  const StatusChip(label: 'Menolak', tone: StatusTone.neutral),
              ],
            ),
            subtitle: Text(m.name, style: AppText.small),
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatIDR(m.shareAmount),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                StatusChip(
                    label: _payLabel(m.paymentStatus),
                    tone: _payTone(m.paymentStatus)),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      _paySection(g, me),
      if (_payError != null) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(_payError!,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.rose)),
      ],
      if (_canCancel(g, me)) ...[
        const SizedBox(height: AppSpacing.md),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: AppColors.rose.withValues(alpha: 0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Batalkan grup',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: AppColors.rose)),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _cancelReason,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Alasan (opsional)',
                    hintText: 'cth. anggota mengundurkan diri',
                    border: OutlineInputBorder(),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.rose,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _cancelBusy ? null : _cancel,
                  child: Text(_cancelBusy
                      ? 'Membatalkan…'
                      : 'Ya, batalkan grup'),
                ),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  Widget _banner(PatunganGroupDetail g, PatunganMember? me, int pendingInvites) {
    final String text;
    final Color bg;
    switch (g.status) {
      case 'complete':
        text = 'Semua anggota lunas — akses kursus sudah dibuka untuk semua.';
        bg = AppColors.successSoft;
      case 'cancelled':
        text =
            'Grup ini dibatalkan${g.cancelReason != null ? ': ${g.cancelReason}' : ''}. Iuran yang sudah diverifikasi ditangani manual oleh admin.';
        bg = AppColors.primarySoft;
      case 'expired':
        text =
            'Masa berlaku grup sudah habis (3 hari sejak dibuat). Buat grup baru atau ikuti grup lain untuk tetap patungan.';
        bg = AppColors.primarySoft;
      default:
        if (!g.locked) {
          text =
              'Menunggu $pendingInvites anggota menerima undangan — iuran dibuka setelah semua menerima${g.expiresAt != null ? ', paling lambat ${formatDateTime(g.expiresAt)}' : ''}. Belum ada akses kursus sebelum lengkap.';
        } else {
          text =
              'Menunggu pelunasan semua anggota (${g.paidCount}/${g.memberCount}). Belum ada akses kursus sebelum lengkap.';
        }
        bg = AppColors.warningSoft;
    }
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(text, style: AppText.small),
    );
  }

  Widget _inviteSection(PatunganGroupDetail g, PatunganMember me) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: AppColors.primaryBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kamu diundang ke grup ini', style: AppText.section),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Terima undangan untuk ikut patungan ${g.course.title} — iuranmu ${formatIDR(me.shareAmount)}. Menolak mengeluarkanmu dari grup dan iuran anggota lain dihitung ulang.',
              style: AppText.small,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _inviteBusy ? null : () => _respondInvite(true),
                    icon: const Icon(Icons.check),
                    label: const Text('Terima undangan'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed:
                        _inviteBusy ? null : () => _respondInvite(false),
                    child: const Text('Tolak'),
                  ),
                ),
              ],
            ),
            if (_inviteBusy)
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.sm),
                child: LinearProgressIndicator(),
              ),
            if (_inviteError != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(_inviteError!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.rose)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _paySection(PatunganGroupDetail g, PatunganMember? me) {
    if (g.status != 'pending' || me == null) return const SizedBox.shrink();
    if (me.inviteStatus == 'declined') {
      return _infoBox(
          'Kamu menolak undangan grup ini — iuran tidak diperlukan.');
    }
    if (me.inviteStatus != 'accepted') {
      return _infoBox(
          'Terima undangan grup di atas dulu untuk membuka pembayaran iuranmu.');
    }
    if (!g.locked) {
      final pending =
          g.members.where((m) => m.inviteStatus == 'pending').length;
      return _infoBox(
          'Pembayaran dibuka setelah semua anggota menerima undangan ($pending tersisa).');
    }
    if (me.paymentStatus == 'menunggu') {
      return _infoBox(
          'Iuranmu menunggu verifikasi admin. Kamu akan mendapat akses bersamaan saat semua anggota lunas.');
    }
    if (me.paymentStatus != 'unpaid' && me.paymentStatus != 'ditolak') {
      return const SizedBox.shrink();
    }
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: AppColors.primaryBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Bayar iuranmu: ${formatIDR(me.shareAmount)}',
                style: AppText.section),
            if (me.paymentStatus == 'ditolak') ...[
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Bukti sebelumnya ditolak — unggah ulang bukti yang benar.',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.rose),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Transfer via QRIS sesuai nominal iuranmu, lalu unggah buktinya. Tanpa voucher/promo.',
              style: AppText.small,
            ),
            if (_myPayment == null) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _payBusy ? null : _startPay,
                icon: _payBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.qr_code_2),
                label: Text(_payBusy ? 'Membuat…' : 'Buat Tagihan Iuran'),
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_myPayment!.invoice,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13)),
                    Text(formatIDR(_myPayment!.amountExpected),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: AppSpacing.sm),
                    const Text('Bukti bayar (gambar ≤ 5 MB)',
                        style: AppText.small),
                    const SizedBox(height: AppSpacing.xs),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(64, 48),
                      ),
                      onPressed: _uploading ? null : _pickProof,
                      icon: const Icon(Icons.image_outlined),
                      label: Text(_proofFile == null
                          ? 'Pilih bukti bayar'
                          : _proofFile!.name),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: AppColors.ink,
                      ),
                      onPressed:
                          _uploading || _proofFile == null ? null : _uploadProof,
                      icon: _uploading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.upload),
                      label: Text(
                          _uploading ? 'Mengunggah…' : 'Unggah Bukti'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoBox(String text) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(text, style: AppText.small),
    );
  }
}
