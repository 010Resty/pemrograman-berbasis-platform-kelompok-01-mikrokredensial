import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import 'admin_api.dart';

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
  final _email = TextEditingController();
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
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

  Future<void> _create() async {
    if (_email.text.trim().isEmpty) return;
    try {
      final inv = await AdminApi(widget.api).createInvitation(
        email: _email.text.trim(),
        name: _name.text.trim().isEmpty ? null : _name.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Undangan dibuat.${inv.token != null ? ' Token: ${inv.token}' : ''}')));
      _email.clear();
      _name.clear();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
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
                      for (final r in _rows)
                        Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                            side:
                                BorderSide(color: AppColors.border),
                          ),
                          child: ListTile(
                            title: Text(r.email),
                            subtitle: Text('Status: ${r.status}',
                                style: AppText.small),
                            trailing: r.token == null
                                ? null
                                : IconButton(
                                    tooltip: 'Info token',
                                    icon: const Icon(Icons.key,
                                        color: AppColors.primary),
                                    onPressed: () =>
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(SnackBar(
                                                content: Text(
                                                    'Token: ${r.token}'))),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class AdminVouchersPage extends StatefulWidget {
  const AdminVouchersPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminVouchersPage> createState() => _AdminVouchersPageState();
}

class _AdminVouchersPageState extends State<AdminVouchersPage> {
  List<AdminVoucher> _rows = [];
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
      final rows = await AdminApi(widget.api).vouchers();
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
      appBar: AppBar(title: const Text('Voucher')),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Belum ada voucher',
                              'Buat voucher dari dasbor web bila diperlukan.')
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
                            final v = _rows[i];
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                side:
                                    BorderSide(color: AppColors.border),
                              ),
                              child: ListTile(
                                leading: const Icon(
                                    Icons.confirmation_number_outlined,
                                    color: AppColors.primary),
                                title: Text(v.code,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    '${v.kind} · kursus #${v.courseId} · ${v.status}',
                                    style: AppText.small),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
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
    ('berhasil', 'Berhasil'),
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
