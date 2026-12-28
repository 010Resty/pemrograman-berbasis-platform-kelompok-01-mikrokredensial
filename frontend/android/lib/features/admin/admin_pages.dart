import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_page_route.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import 'admin_api.dart';
import 'admin_user_detail_page.dart';
import 'admin_voucher_page.dart';

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage(
      {super.key, required this.api, this.initialRole = 'student'});

  final ApiClient api;

  /// Peran awal daftar: 'student' (peserta) atau 'teacher' (instruktur).
  final String initialRole;

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  List<AdminUser> _rows = [];
  bool _loading = true;
  String? _error;
  late String _role;

  @override
  void initState() {
    super.initState();
    _role = widget.initialRole;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows =
          await AdminApi(widget.api).users(role: _role);
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_role == 'teacher' ? 'Instruktur' : 'Peserta'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'student', label: Text('Peserta')),
                ButtonSegment(value: 'teacher', label: Text('Instruktur')),
              ],
              selected: {_role},
              onSelectionChanged: (sel) {
                setState(() => _role = sel.first);
                _load();
              },
            ),
          ),
        ),
      ),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Belum ada peserta',
                              'Belum ada akun peserta terdaftar.')
                        ])
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md +
                                MediaQuery.of(context).padding.bottom +
                                AppSpacing.sm,
                          ),
                          itemCount: _rows.length,
                          itemBuilder: (context, i) {
                            final u = _rows[i];
                            final avatar =
                                resolveAvatarUrl(u.avatarUrl, widget.api.baseUrl);
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                side:
                                    BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    AppPageRoute(
                                      builder: (_) => AdminUserDetailPage(
                                        api: widget.api,
                                        userId: u.id,
                                        initialUser: u,
                                      ),
                                    ),
                                  );
                                  if (mounted) _load();
                                },
                                trailing: const Icon(
                                    Icons.chevron_right,
                                    color: AppColors.muted),
                                leading: CircleAvatar(
                                    backgroundImage: avatar != null
                                        // R5: decode secukupnya.
                                        ? ResizeImage(NetworkImage(avatar),
                                            width: 96, height: 96)
                                        : null,
                                    onBackgroundImageError: avatar != null
                                        ? (Object err, StackTrace? stack) {}
                                        : null,
                                    child: avatar != null
                                        ? null
                                        : Text(u.name.isEmpty
                                            ? '?'
                                            : u.name[0].toUpperCase())),
                                title: Text(u.name),
                                subtitle: Text(
                                    '${u.email} · ${u.isActive ? 'aktif' : 'nonaktif'}',
                                    style: AppText.small),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

class AdminInvitationsPage extends StatefulWidget {
  const AdminInvitationsPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminInvitationsPage> createState() => _AdminInvitationsPageState();
}

class _AdminInvitationsPageState extends State<AdminInvitationsPage> {
  List<AdminInvitation> _rows = [];
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  final Set<int> _busy = {};
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _note = TextEditingController();

  static const _filters = [
    ('all', 'Semua'),
    ('pending', 'Menunggu'),
    ('accepted', 'Diterima'),
    ('expired', 'Kedaluarsa'),
    ('revoked', 'Dibatalkan'),
  ];

  /// Status tampil web: pending yang lewat expiresAt = Kedaluarsa.
  String _uiStatus(AdminInvitation inv) {
    if (inv.status == 'accepted') return 'Diterima';
    if (inv.status == 'revoked') return 'Dibatalkan';
    if (inv.status == 'expired') return 'Kedaluarsa';
    final exp =
        inv.expiresAt == null ? null : DateTime.tryParse(inv.expiresAt!);
    if (exp != null && !exp.isAfter(DateTime.now())) return 'Kedaluarsa';
    return 'Menunggu';
  }

  StatusTone _tone(String ui) => switch (ui) {
        'Menunggu' => StatusTone.warning,
        'Diterima' => StatusTone.success,
        'Dibatalkan' => StatusTone.danger,
        _ => StatusTone.neutral,
      };

  bool _matches(AdminInvitation inv) {
    if (_filter == 'all') return true;
    if (_filter == 'pending') return _uiStatus(inv) == 'Menunggu';
    if (_filter == 'accepted') return inv.status == 'accepted';
    if (_filter == 'revoked') return inv.status == 'revoked';
    return _uiStatus(inv) == 'Kedaluarsa';
  }

  List<AdminInvitation> get _filtered =>
      _rows.where(_matches).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AdminApi(widget.api).invitations();
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Token/tautan sekali-tampil (pola dialog existing): hanya dikembalikan
  /// saat buat/terbit-ulang, salin sekarang sebelum dialog ditutup.
  Future<void> _showFreshToken(AdminInvitation inv, {required bool reissue}) async {
    final token = inv.token ?? '';
    final url = inv.inviteUrl ?? '';
    if (token.isEmpty && url.isEmpty) {
      _snack(reissue
          ? 'Undangan diterbitkan ulang untuk ${inv.email}.'
          : 'Undangan dibuat untuk ${inv.email}.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(reissue ? 'Undangan diterbitkan ulang' : 'Undangan dibuat'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(inv.emailSent == false
                  ? 'Undangan dibuat, tetapi email gagal terkirim — kirim tautan ini manual. Token sekali tampil — salin sekarang, tidak dapat dilihat lagi.'
                  : 'Token sekali tampil — salin sekarang, tidak dapat dilihat lagi.${reissue ? ' Token lama hangus.' : ''}'),
              const SizedBox(height: AppSpacing.md),
              if (token.isNotEmpty) SelectableText('Token: $token'),
              if (url.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                SelectableText('Tautan: $url'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                  ClipboardData(text: url.isNotEmpty ? url : token));
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Salin tautan'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _create() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      _snack('Email wajib diisi.');
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _snack('Format email tidak valid (contoh: nama@aristoteles.ac.id).');
      return;
    }
    final note = _note.text.trim();
    if (note.length > 200) {
      _snack('Catatan maksimal 200 karakter.');
      return;
    }
    try {
      final inv = await AdminApi(widget.api).createInvitation(
        email: email,
        name: _name.text.trim().isEmpty ? null : _name.text.trim(),
        note: note.isEmpty ? null : note,
      );
      if (!mounted) return;
      _email.clear();
      _name.clear();
      _note.clear();
      await _showFreshToken(inv, reissue: false);
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      _snack(e.message);
    }
  }

  /// Kirim ulang: token baru + email baru (token lama hangus) — web
  /// `reissueBackendInvitation`.
  Future<void> _reissue(AdminInvitation inv) async {
    if (_busy.contains(inv.id)) return;
    setState(() => _busy.add(inv.id));
    try {
      final fresh = await AdminApi(widget.api).reissueInvitation(inv.id);
      if (!mounted) return;
      await _showFreshToken(fresh, reissue: true);
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(inv.id));
    }
  }

  /// Batalkan undangan yang masih menunggu (web `revokeBackendInvitation`).
  Future<void> _revoke(AdminInvitation inv) async {
    if (_busy.contains(inv.id)) return;
    final ok = await confirmDialog(
      context,
      title: 'Batalkan undangan?',
      message:
          'Undangan untuk ${inv.email} tidak akan bisa dipakai lagi.',
      confirmText: 'Ya, batalkan',
      danger: true,
    );
    if (ok != true) return;
    setState(() => _busy.add(inv.id));
    try {
      await AdminApi(widget.api).revokeInvitation(inv.id);
      if (!mounted) return;
      _snack('Undangan untuk ${inv.email} dibatalkan.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(inv.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Undangan Instruktur')),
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
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text('Undang instruktur baru',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: _name,
                                decoration: const InputDecoration(
                                  labelText: 'Nama (opsional)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: _note,
                                decoration: const InputDecoration(
                                  labelText: 'Catatan (opsional)',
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
                                  onPressed: _create,
                                  child: const Text('Buat undangan')),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final f in _filters)
                            ChoiceChip(
                              label: Text(f.$2),
                              selected: _filter == f.$1,
                              onSelected: (_) =>
                                  setState(() => _filter = f.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_filtered.isEmpty)
                        StateViews.empty('Tidak ada undangan',
                            'Tidak ada undangan pada filter ini.')
                      else
                        for (final r in _filtered)
                        Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                            side:
                                BorderSide(color: AppColors.border),
                          ),
                          child: ListTile(
                            title: Text(
                                r.name != null && r.name!.isNotEmpty
                                    ? r.name!
                                    : r.email),
                            subtitle: Text(
                                '${r.email} · ${_uiStatus(r)}'
                                '${r.expiresAt != null ? ' · s.d. ${formatDateTime(r.expiresAt)}' : ''}'
                                '${r.note != null && r.note!.isNotEmpty ? '\n${r.note}' : ''}',
                                style: AppText.small),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusChip(
                                    label: _uiStatus(r),
                                    tone: _tone(_uiStatus(r))),
                                if (r.token != null)
                                  IconButton(
                                    tooltip: 'Info token',
                                    icon: const Icon(Icons.key,
                                        color: AppColors.primary),
                                    onPressed: () =>
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(SnackBar(
                                                content: Text(
                                                    'Token: ${r.token}'))),
                                  ),
                                if (_uiStatus(r) == 'Menunggu' ||
                                    _uiStatus(r) == 'Kedaluarsa')
                                  IconButton(
                                    tooltip: 'Kirim ulang undangan',
                                    icon: Icon(Icons.send_outlined,
                                        color: _busy.contains(r.id)
                                            ? AppColors.muted
                                            : AppColors.primary),
                                    onPressed: _busy.contains(r.id)
                                        ? null
                                        : () => _reissue(r),
                                  ),
                                if (_uiStatus(r) == 'Menunggu')
                                  IconButton(
                                    tooltip: 'Batalkan undangan',
                                    icon: Icon(Icons.cancel_outlined,
                                        color: _busy.contains(r.id)
                                            ? AppColors.muted
                                            : AppColors.rose),
                                    onPressed: _busy.contains(r.id)
                                        ? null
                                        : () => _revoke(r),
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

/// Voucher admin: membuka halaman kelola penuh di `admin_voucher_page.dart`
/// (buat/statistik/detail/riwayat/disable-enable). Nama kelas dipertahankan
/// agar pemanggil lama (`role_homes`) tidak berubah.
class AdminVouchersPage extends StatelessWidget {
  const AdminVouchersPage({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) => AdminVoucherManagePage(api: api);
}

class AdminPaymentsPage extends StatefulWidget {
  const AdminPaymentsPage({super.key, required this.api, this.showAppBar = true});

  final ApiClient api;
  final bool showAppBar;

  @override
  State<AdminPaymentsPage> createState() => _AdminPaymentsPageState();
}

class _AdminPaymentsPageState extends State<AdminPaymentsPage> {
  List<AdminPaymentRow> _rows = [];
  bool _loading = true;
  bool _acting = false;
  String? _error;
  String _filter = 'menunggu';

  static const _filters = [
    ('menunggu', 'Menunggu'),
    ('diverifikasi', 'Diverifikasi'),
    ('ditolak', 'Ditolak'),
    ('all', 'Semua'),
  ];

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
      final rows = await AdminApi(widget.api).payments(
          status: _filter == 'all' ? null : _filter);
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verify(AdminPaymentRow r, bool accept) async {
    int? amount;
    String? reason;
    if (accept) {
      amount = r.amountExpected;
    } else {
      reason = await _askReason();
      if (reason == null) return;
    }
    setState(() => _acting = true);
    try {
      await AdminApi(widget.api).verifyPayment(
        paymentId: r.id,
        accept: accept,
        amountPaid: amount,
        reason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(accept ? 'Pembayaran diterima.' : 'Pembayaran ditolak.')));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<String?> _askReason() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tolak pembayaran'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan (wajib)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.of(ctx)
                .pop(ctrl.text.trim().isEmpty ? null : ctrl.text.trim()),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    return res;
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in _filters) ...[
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    onSelected: (_) {
                      setState(() => _filter = f.$1);
                      _load();
                    },
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Tidak ada pembayaran',
                              'Tidak ada pembayaran pada filter ini.')
                        ])
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md +
                                MediaQuery.of(context).padding.bottom +
                                AppSpacing.sm,
                          ),
                          itemCount: _rows.length,
                          itemBuilder: (context, i) {
                            final r = _rows[i];
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                side:
                                    BorderSide(color: AppColors.border),
                              ),
                              margin: const EdgeInsets.only(
                                  bottom: AppSpacing.md),
                              child: Padding(
                                padding:
                                    const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(r.invoice,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontFamily: 'monospace')),
                                    Text(
                                        '${r.userName} · ${r.courseTitle}'),
                                    Text(
                                        'Tagihan: ${formatIDR(r.amountExpected)}'),
                                    const SizedBox(height: AppSpacing.sm),
                                    if (r.status == 'menunggu')
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FilledButton(
                                            style: FilledButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        AppRadius.md),
                                              ),
                                            ),
                                            onPressed: _acting
                                                ? null
                                                : () => _verify(r, true),
                                            child: const Text('Terima'),
                                          ),
                                        ),
                                        const SizedBox(
                                            width: AppSpacing.sm),
                                        Expanded(
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(48),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        AppRadius.md),
                                              ),
                                            ),
                                            onPressed: _acting
                                                ? null
                                                : () => _verify(r, false),
                                            child: const Text('Tolak'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
    if (widget.showAppBar) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pembayaran')),
        body: body,
      );
    }
    return body;
  }
}
