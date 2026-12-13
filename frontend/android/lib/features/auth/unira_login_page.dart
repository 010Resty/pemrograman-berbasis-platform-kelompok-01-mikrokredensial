import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../theme/app_tokens.dart';
import 'auth_scaffold.dart';
import 'auth_widgets.dart';

/// Masuk dengan akun SIMAT UNIRA (NIM + password kampus).
/// Backend menukar kredensial ke token UNIRA server-side lalu menerbitkan
/// sesi Aristoteles biasa — aplikasi tidak pernah memanggil api.unira.ac.id.
class UniraLoginPage extends StatefulWidget {
  const UniraLoginPage(
      {super.key, required this.session, required this.onBack});

  final SessionManager session;
  final VoidCallback onBack;

  @override
  State<UniraLoginPage> createState() => _UniraLoginPageState();
}

class _UniraLoginPageState extends State<UniraLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _nim = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _nim.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Normalisasi NIM: buang semua spasi (copy-paste sering membawa spasi).
  String get _cleanNim => _nim.text.replaceAll(RegExp(r'\s+'), '');

  String? _validateNim(String? value) {
    final nim = (value ?? '').replaceAll(RegExp(r'\s+'), '');
    if (nim.isEmpty) return 'NIM wajib diisi.';
    if (!RegExp(r'^[0-9]+$').hasMatch(nim)) {
      return 'NIM hanya boleh berisi angka 0–9 tanpa spasi atau huruf.';
    }
    if (nim.length < 8 || nim.length > 15) {
      return 'NIM harus 8–15 digit angka. Cek lagi NIM kamu.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'NIM dan kata sandi wajib diisi.');
      return;
    }
    setState(() => _error = null);
    try {
      await widget.session.loginWithUnira(
        username: _cleanNim,
        password: _password.text,
      );
    } on ApiException catch (e) {
      setState(() => _error = friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      badge: 'Portal UNIRA',
      title: 'Masuk dengan NIM',
      subtitle: 'Gunakan NIM dan kata sandi akademik UNIRA Anda.',
      children: [
        if (_error != null) ...[
          AuthErrorBanner(message: _error!, onRetry: _submit),
          const SizedBox(height: AppSpacing.lg),
        ],
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _nim,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9\s]')),
                  LengthLimitingTextInputFormatter(15),
                ],
                autofillHints: const [AutofillHints.username],
                decoration: authFieldDecoration(
                  label: 'NIM (Nomor Induk Mahasiswa)',
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                validator: _validateNim,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                decoration: authFieldDecoration(
                  label: 'Kata Sandi',
                  prefixIcon: const Icon(Icons.lock_outlined),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Tampilkan' : 'Sembunyikan',
                    icon: Icon(_obscure
                        ? Icons.visibility
                        : Icons.visibility_off),
                    onPressed: () =>
                        setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Kata sandi wajib diisi.' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.md),
              AnimatedBuilder(
                animation: widget.session,
                builder: (context, _) => AuthPrimaryButton(
                  label: 'Masuk ke Portal UNIRA',
                  busy: widget.session.busy,
                  onPressed: _submit,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(child: Divider(color: AppColors.divider)),
                  const Padding(
                    padding:
                        EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: Text('ATAU',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                            color: AppColors.muted)),
                  ),
                  Expanded(child: Divider(color: AppColors.divider)),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: widget.session.busy ? null : widget.onBack,
                icon: const Icon(Icons.mail_outlined,
                    color: AppColors.primary),
                label: const Text('Masuk dengan Email / Akun Aristoteles'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: Colors.black87,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_user_outlined,
                size: 14, color: AppColors.primary),
            SizedBox(width: AppSpacing.xs),
            Text('Koneksi Terenkripsi 256-bit SSL',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
      ],
    );
  }
}
