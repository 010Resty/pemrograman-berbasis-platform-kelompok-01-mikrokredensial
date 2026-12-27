import 'package:aristoteles_app/features/admin/admin_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdminCategory.fromJson', () {
    test('memetakan nama/status/hitungan kursus', () {
      final c = AdminCategory.fromJson({
        'id': 3,
        'slug': 'pengembangan-web',
        'name': 'Pengembangan Web',
        'isActive': false,
        'sortOrder': 2,
        'courseCount': 12,
      });
      expect(c.name, 'Pengembangan Web');
      expect(c.isActive, isFalse);
      expect(c.courseCount, 12);
    });
  });

  group('PublishRequestRow.fromJson', () {
    test('memetakan antrean publikasi', () {
      final r = PublishRequestRow.fromJson({
        'id': 8,
        'courseId': 31,
        'courseTitle': 'JavaScript',
        'requesterName': 'Kevin',
        'note': 'Sudah lengkap',
        'status': 'pending',
        'createdAt': '2026-12-01T00:00:00Z',
      });
      expect(r.courseTitle, 'JavaScript');
      expect(r.status, 'pending');
      expect(r.requesterName, 'Kevin');
    });
  });

  group('InstructorApplication.fromJson', () {
    test('memetakan pelamar + status', () {
      final a = InstructorApplication.fromJson({
        'id': 4,
        'code': 'APP-4',
        'nama': 'Sari',
        'email': 'sari@uji.id',
        'tentang': 'Guru SMK',
        'skill': 'Flutter',
        'status': 'submitted',
      });
      expect(a.nama, 'Sari');
      expect(a.status, 'submitted');
    });
  });

  group('AdminPayoutRow.fromJson', () {
    test('memetakan antrean penarikan', () {
      final p = AdminPayoutRow.fromJson({
        'id': 6,
        'amount': 750000,
        'instructorName': 'Kevin',
        'bankName': 'BCA',
        'accountName': 'Kevin P',
        'status': 'diajukan',
      });
      expect(p.amount, 750000);
      expect(p.instructorName, 'Kevin');
    });
  });

  group('AdminPromoCampaign.fromJson', () {
    test('memetakan kampanye ringkas', () {
      final c = AdminPromoCampaign.fromJson({
        'slug': 'promo-akhir-tahun',
        'title': 'Promo Akhir Tahun',
        'type': 'diskon',
        'discountPercent': 25,
        'status': 'active',
        'courseCount': 4,
      });
      expect(c.type, 'diskon');
      expect(c.discountPercent, 25);
      expect(c.courseCount, 4);
    });
  });
}
