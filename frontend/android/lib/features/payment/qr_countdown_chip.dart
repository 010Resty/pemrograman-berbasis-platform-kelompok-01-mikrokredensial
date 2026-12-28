import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';

/// Chip hitung mundur QR dengan timer lokalnya sendiri — halaman bayar
/// tidak ikut ter-rebuild tiap detik hanya untuk memperbarui angka ini.
/// Memanggil [onExpired] sekali saat waktu habis agar induk mengganti
/// tampilannya ke keadaan kedaluwarsa.
class QrCountdownChip extends StatefulWidget {
  const QrCountdownChip({
    super.key,
    required this.expiresAt,
    required this.onExpired,
  });

  final DateTime expiresAt;
  final VoidCallback onExpired;

  @override
  State<QrCountdownChip> createState() => _QrCountdownChipState();
}

class _QrCountdownChipState extends State<QrCountdownChip> {
  Timer? _timer;
  late Duration _left;
  bool _notified = false;

  @override
  void initState() {
    super.initState();
    _left = _remaining();
    _arm();
  }

  @override
  void didUpdateWidget(QrCountdownChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _timer?.cancel();
      _notified = false;
      _left = _remaining();
      _arm();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Duration _remaining() {
    final left = widget.expiresAt.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _arm() {
    if (_left <= Duration.zero) {
      _notifyExpired();
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left = _remaining());
      if (_left <= Duration.zero) {
        _timer?.cancel();
        _notifyExpired();
      }
    });
  }

  void _notifyExpired() {
    if (_notified) return;
    _notified = true;
    widget.onExpired();
  }

  String get _label {
    final s = _left.inSeconds;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final rest = (s % 60).toString().padLeft(2, '0');
    return '$m:$rest';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.primaryContainer),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        'QR berlaku $_label',
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.primary),
      ),
    );
  }
}
