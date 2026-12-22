import 'package:flutter/material.dart';

/// Tombol utama satu lebar-penuh dengan state sibuk (spinner) — dipakai
/// enroll/beli paket, submit kuis, dan aksi utama lain agar tidak ada
/// tombol ganda pola loading di tiap halaman.
class LoadingButton extends StatelessWidget {
  const LoadingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.loadingLabel,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final String? loadingLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : icon != null
                ? Icon(icon, size: 18)
                : const SizedBox.shrink(),
        label: Text(loading ? (loadingLabel ?? label) : label),
        style: FilledButton.styleFrom(
          minimumSize: Size.fromHeight(height),
        ),
      ),
    );
  }
}
