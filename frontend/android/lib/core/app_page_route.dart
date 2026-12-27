import 'package:flutter/material.dart';

/// Route halaman bersama dengan transisi masuk/keluar yang halus:
/// halaman masuk sedikit bergeser dari kanan sambil memudar masuk,
/// halaman di bawahnya sedikit mengecil-memudar (parallax ringan).
///
/// Menghormati reduced-motion sistem (`disableAnimations`): transisi
/// dimatikan total dan halaman tampil langsung.
class AppPageRoute<T> extends MaterialPageRoute<T> {
  AppPageRoute({
    required super.builder,
    super.settings,
    super.maintainState = true,
    super.fullscreenDialog = false,
    super.allowSnapshotting = true,
  });

  static const Duration _duration = Duration(milliseconds: 280);

  @override
  Duration get transitionDuration => _duration;

  @override
  Duration get reverseTransitionDuration => _duration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.of(context).disableAnimations) return child;

    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    // Masuk: geser halus dari kanan + fade in.
    final slide = Tween<Offset>(
      begin: const Offset(0.06, 0),
      end: Offset.zero,
    ).animate(curved);
    final fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(curved);

    // Keluar (tertutup halaman baru): redup + mengecil sangat ringan.
    final fadeOut = Tween<double>(begin: 1.0, end: 0.92)
        .animate(CurvedAnimation(
            parent: secondaryAnimation, curve: Curves.easeInOut));
    final scaleOut = Tween<double>(begin: 1.0, end: 0.98)
        .animate(CurvedAnimation(
            parent: secondaryAnimation, curve: Curves.easeInOut));

    return AnimatedBuilder(
      animation: Listenable.merge([curved, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        return Opacity(
          opacity: fadeIn.value * fadeOut.value,
          child: Transform.translate(
            offset: slide.value * MediaQuery.sizeOf(context).width,
            child: Transform.scale(
              scale: scaleOut.value,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Helper ringkas untuk push halaman dengan transisi bersama.
MaterialPageRoute<T> appPushRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder);
