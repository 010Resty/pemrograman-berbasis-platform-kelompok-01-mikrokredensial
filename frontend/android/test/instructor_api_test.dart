import 'package:aristoteles_app/features/instructor/instructor_api.dart';
import 'package:aristoteles_app/features/promo/promo_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Earnings.fromJson', () {
    test('memetakan ringkasan + per kursus', () {
      final e = Earnings.fromJson({
        'totalEarned': 1500000,
        'available': 1200000,
        'pending': 100000,
        'paid': 200000,
        'percent': 70,
        'minWithdrawal': 50000,
        'courses': [
          {'courseId': 29, 'title': 'HTML Fundamentals', 'earned': 900000, 'payments': 12},
          {'courseId': 31, 'title': 'JavaScript', 'earned': 600000, 'payments': 8},
        ],
      });
      expect(e.totalEarned, 1500000);
      expect(e.available, 1200000);
      expect(e.percent, 70);
      expect(e.minWithdrawal, 50000);
      expect(e.courses, hasLength(2));
      expect(e.courses.first.title, 'HTML Fundamentals');
      expect(e.courses.first.earned, 900000);
    });

    test('payload kosong aman (default 0)', () {
      final e = Earnings.fromJson({});
      expect(e.totalEarned, 0);
      expect(e.courses, isEmpty);
    });
  });

  group('PayoutRow.fromJson', () {
    test('memetakan baris penarikan', () {
      final p = PayoutRow.fromJson({
        'id': 5,
        'amount': 500000,
        'bankName': 'BCA',
        'accountNumber': '1234567890',
        'accountName': 'Budi',
        'status': 'diajukan',
        'rejectReason': null,
        'createdAt': '2026-12-01T00:00:00Z',
        'decidedAt': null,
      });
      expect(p.amount, 500000);
      expect(p.bankName, 'BCA');
      expect(p.status, 'diajukan');
      expect(p.rejectReason, isNull);
    });
  });

  group('PromoProposal.fromJson', () {
    test('memetakan pengajuan + status', () {
      final p = PromoProposal.fromJson({
        'id': 9,
        'campaignSlug': 'promo-akhir-tahun',
        'campaignTitle': 'Promo Akhir Tahun',
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'customBadge': 'Promo Minggu Ini',
        'patunganPrice': null,
        'note': 'Mohon dipertimbangkan',
        'status': 'approved',
        'decidedNote': 'Disetujui',
        'createdAt': '2026-12-01T00:00:00Z',
      });
      expect(p.campaignSlug, 'promo-akhir-tahun');
      expect(p.status, 'approved');
      expect(p.customBadge, 'Promo Minggu Ini');
    });
  });

  group('InstructorPublishRequest.fromJson', () {
    test('memetakan pengajuan pending + catatan', () {
      final r = InstructorPublishRequest.fromJson({
        'id': 7,
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'courseStatus': 'draft',
        'note': '5 modul sudah lengkap, siap direview.',
        'status': 'pending',
        'decidedNote': null,
        'seenAt': null,
        'createdAt': '2026-12-20T00:00:00Z',
        'decidedAt': null,
      });
      expect(r.id, 7);
      expect(r.courseId, 29);
      expect(r.courseStatus, 'draft');
      expect(r.status, 'pending');
      expect(r.note, contains('siap direview'));
      expect(r.seenAt, isNull);
    });

    test('memetakan keputusan ditolak + alasan admin', () {
      final r = InstructorPublishRequest.fromJson({
        'id': 8,
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'courseStatus': 'draft',
        'status': 'rejected',
        'decidedNote': 'Modul 3 belum ada kuis penutup, lengkapi dulu.',
        'seenAt': '2026-12-21T00:00:00Z',
      });
      expect(r.status, 'rejected');
      expect(r.decidedNote, contains('kuis penutup'));
      expect(r.seenAt, isNotNull);
      expect(r.note, isNull);
    });

    test('payload kosong aman (default pending)', () {
      final r = InstructorPublishRequest.fromJson({});
      expect(r.id, 0);
      expect(r.status, 'pending');
    });
  });

  group('InstructorCourse.fromJson', () {
    test('field opsional sampul/kategori/status terbaca bila ada', () {
      final c = InstructorCourse.fromJson({
        'id': 29,
        'title': 'HTML Fundamentals',
        'image': '/api/v1/files/3/content',
        'category': 'Pengembangan Web',
        'status': 'published',
        'priceLabel': 'GRATIS',
        'priceNominal': 0,
      });
      expect(c.image, '/api/v1/files/3/content');
      expect(c.category, 'Pengembangan Web');
      expect(c.status, 'published');
      expect(c.isFree, isTrue);
    });

    test('payload minimal tetap aman', () {
      final c = InstructorCourse.fromJson({'id': 1, 'title': 'X'});
      expect(c.image, isNull);
      expect(c.studentCount, 0);
    });
  });
}
