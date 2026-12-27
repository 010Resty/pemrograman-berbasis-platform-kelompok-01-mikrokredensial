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

  group('AdminVoucher.fromJson', () {
    test('memetakan jenis/kursus/penggunaan/diskon + penerima', () {
      final v = AdminVoucher.fromJson({
        'code': 'HEMAT-2026',
        'courseId': 7,
        'courseTitle': 'Flutter Dasar',
        'kind': 'diskon',
        'status': 'available',
        'maxUses': 10,
        'usedCount': 3,
        'remaining': 7,
        'assignedEmail': 'peserta@uji.id',
        'expiresAt': '2026-12-31T23:59:59.000Z',
        'discountType': 'percent',
        'discountValue': 20,
      });
      expect(v.courseTitle, 'Flutter Dasar');
      expect(v.usedCount, 3);
      expect(v.remaining, 7);
      expect(v.discountType, 'percent');
      expect(v.discountValue, 20);
      expect(v.assignedEmail, 'peserta@uji.id');
    });

    test('detail memetakan riwayat penukaran', () {
      final v = AdminVoucher.fromJson({
        'code': 'HEMAT-2026',
        'courseId': 7,
        'kind': 'umum',
        'status': 'redeemed',
        'maxUses': 1,
        'usedCount': 1,
        'redemptionCount': 1,
        'redemptions': [
          {
            'id': 11,
            'userId': 5,
            'userEmail': 'peserta@uji.id',
            'userName': 'Sari',
            'courseId': 7,
            'redeemedAt': '2026-12-01T00:00:00Z',
          }
        ],
      });
      expect(v.redemptionCount, 1);
      expect(v.redemptions.single.userName, 'Sari');
      expect(v.redemptions.single.userEmail, 'peserta@uji.id');
    });
  });

  group('AdminVoucherStats.fromJson', () {
    test('memetakan hitungan grup status server', () {
      final s = AdminVoucherStats.fromJson({
        'total': 12,
        'aktif': 5,
        'habis': 4,
        'kedaluarsa': 2,
        'batal': 1,
      });
      expect(s.total, 12);
      expect(s.aktif, 5);
      expect(s.habis, 4);
      expect(s.kedaluarsa, 2);
      expect(s.batal, 1);
    });
  });

  group('AdminUser.fromJson (detail)', () {
    test('memetakan keahlian + hitungan detail', () {
      final u = AdminUser.fromJson({
        'id': 9,
        'name': 'Kevin',
        'email': 'kevin@uji.id',
        'role': 'teacher',
        'isActive': true,
        'expertise': 'Flutter',
        'createdAt': '2026-01-01T00:00:00Z',
        'enrollmentCount': 2,
        'certificateCount': 1,
      });
      expect(u.expertise, 'Flutter');
      expect(u.enrollmentCount, 2);
      expect(u.certificateCount, 1);
    });
  });

  group('AdminInvitation.fromJson', () {
    test('memetakan nama/catatan/kedaluwarsa + emailSent sekali-tampil', () {
      final inv = AdminInvitation.fromJson({
        'id': 4,
        'email': 'guru@uji.id',
        'name': 'Guru Baru',
        'note': 'Gelombang 2',
        'status': 'pending',
        'expiresAt': '2026-12-08T00:00:00Z',
        'createdAt': '2026-12-01T00:00:00Z',
        'token': 'abc123',
        'emailSent': false,
      });
      expect(inv.name, 'Guru Baru');
      expect(inv.note, 'Gelombang 2');
      expect(inv.token, 'abc123');
      expect(inv.emailSent, isFalse);
    });
  });

  group('AdminCourseOption.fromJson', () {
    test('memetakan createdBy untuk saringan kursus instruktur', () {
      final c = AdminCourseOption.fromJson({
        'id': 7,
        'title': 'Flutter Dasar',
        'status': 'published',
        'category': 'Pemrograman',
        'createdBy': 9,
        'priceNominal': 150000,
      });
      expect(c.createdBy, 9);
      expect(c.status, 'published');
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

    test('detail memetakan badge/sampul/tanggal + kursus anggota', () {
      final c = AdminPromoCampaign.fromJson({
        'slug': 'promo-akhir-tahun',
        'title': 'Promo Akhir Tahun',
        'badgeLabel': 'Hemat',
        'coverImage': '/api/v1/files/3/content',
        'type': 'patungan',
        'discountPercent': null,
        'status': 'active',
        'startsAt': '2026-12-01T00:00:00Z',
        'endsAt': '2026-12-31T00:00:00Z',
        'courses': [
          {
            'courseId': 7,
            'position': 1,
            'customBadge': 'Best Seller',
            'title': 'Flutter Dasar',
            'status': 'published',
            'priceNominal': 150000,
            'patunganPrice': 300000,
          }
        ],
      });
      expect(c.badgeLabel, 'Hemat');
      expect(c.coverImage, '/api/v1/files/3/content');
      expect(c.members.single.courseId, 7);
      expect(c.members.single.patunganPrice, 300000);
      expect(c.courseCount, 1);
    });
  });
}
