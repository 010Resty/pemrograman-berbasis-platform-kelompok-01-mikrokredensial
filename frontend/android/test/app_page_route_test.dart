import 'package:aristoteles_app/core/app_page_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({required bool reducedMotion}) {
  return MaterialApp(
    home: Builder(
      builder: (context) {
        final mq =
            MediaQuery.of(context).copyWith(disableAnimations: reducedMotion);
        return MediaQuery(
          data: mq,
          child: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  AppPageRoute(
                    builder: (_) => const Scaffold(
                      body: Center(child: Text('Halaman Dua')),
                    ),
                  ),
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  testWidgets('push halaman dengan transisi AppPageRoute berjalan',
      (tester) async {
    await tester.pumpWidget(_app(reducedMotion: false));
    await tester.tap(find.text('Buka'));
    // Di tengah animasi masuk halaman kedua sudah mulai tampil.
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Halaman Dua', skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Halaman Dua'), findsOneWidget);

    // Kembali juga berjalan lewat reverse transition route yang sama.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Buka'), findsOneWidget);
  });

  testWidgets('reduced-motion: halaman tampil tanpa animasi', (tester) async {
    await tester.pumpWidget(_app(reducedMotion: true));
    await tester.tap(find.text('Buka'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Halaman Dua', skipOffstage: false), findsOneWidget);
  });

  test('route helpers memakai durasi transisi bersama', () {
    // AppPageRoute bukan MaterialPageRoute polos: durasi 280ms.
    final route = AppPageRoute<void>(
      builder: (_) => const SizedBox(),
    );
    expect(route.transitionDuration, const Duration(milliseconds: 280));
    expect(route.reverseTransitionDuration,
        const Duration(milliseconds: 280));
  });
}
