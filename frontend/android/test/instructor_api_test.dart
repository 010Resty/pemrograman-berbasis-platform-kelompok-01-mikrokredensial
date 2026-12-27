import 'dart:convert';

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

  group('InstCertificateSummary.fromJson (perCourse/recentlyEligible)', () {
    test('memetakan ringkasan per kursus + baru memenuhi syarat', () {
      final s = InstCertificateSummary.fromJson({
        'issuedActiveCount': 3,
        'eligibleCount': 5,
        'notEligibleCount': 7,
        'revokedCount': 1,
        'perCourse': [
          {
            'courseId': 29,
            'courseTitle': 'HTML Fundamentals',
            'eligibleCount': 4,
            'issuedActiveCount': 3,
            'notEligibleCount': 6,
            'revokedCount': 1,
          },
        ],
        'recentlyEligible': [
          {
            'eligibilityId': '29:12',
            'studentName': 'Budi',
            'studentAvatarUrl': '/api/v1/files/9/content',
            'courseTitle': 'HTML Fundamentals',
          },
        ],
      });
      expect(s.perCourse, hasLength(1));
      expect(s.perCourse.first.courseId, 29);
      expect(s.perCourse.first.issuedActiveCount, 3);
      expect(s.recentlyEligible.first.eligibilityId, '29:12');
      expect(s.recentlyEligible.first.studentAvatarUrl,
          '/api/v1/files/9/content');
    });

    test('payload lama tanpa perCourse aman (daftar kosong)', () {
      final s = InstCertificateSummary.fromJson({
        'issuedActiveCount': 1,
        'eligibleCount': 2,
        'notEligibleCount': 3,
        'revokedCount': 0,
      });
      expect(s.perCourse, isEmpty);
      expect(s.recentlyEligible, isEmpty);
    });
  });

  group('CourseCertificateStatus.fromJson', () {
    test('memetakan angka per kursus (issuedCount)', () {
      final s = CourseCertificateStatus.fromJson({
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'eligibleCount': 4,
        'issuedCount': 3,
        'notEligibleCount': 6,
        'revokedCount': 1,
      });
      expect(s.courseId, 29);
      expect(s.issuedCount, 3);
      expect(s.notEligibleCount, 6);
    });
  });

  group('EligibilityEntry/Detail.fromJson', () {
    test('memetakan baris kelayakan (id gabungan courseId:userId)', () {
      final e = EligibilityEntry.fromJson({
        'id': '29:12',
        'studentName': 'Budi Santoso',
        'nim': '2101020045',
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'materialDone': 8,
        'materialTotal': 10,
        'quizStatus': 'belum_lulus',
        'taskStatus': 'menunggu_penilaian',
        'status': 'belum_memenuhi',
      });
      expect(e.id, '29:12');
      expect(e.materialDone, 8);
      expect(e.quizStatus, 'belum_lulus');
      expect(e.status, 'belum_memenuhi');
    });

    test('memetakan detail: failReasons + rincian materi/kuis/tugas', () {
      final d = EligibilityDetail.fromJson({
        'id': '29:12',
        'studentName': 'Budi Santoso',
        'nim': null,
        'courseId': 29,
        'courseTitle': 'HTML Fundamentals',
        'materialDone': 9,
        'materialTotal': 10,
        'quizStatus': 'lulus',
        'taskStatus': 'menunggu_penilaian',
        'status': 'menunggu_penilaian',
        'certificateId': null,
        'failReasons': ['Modul 2: materi “Form” belum selesai'],
        'materials': [
          {'id': 51, 'title': 'Form', 'state': 'belum'},
          {'id': 50, 'title': 'Pengantar', 'state': 'selesai', 'extra': null},
        ],
        'quizzes': [
          {'id': 61, 'title': 'Kuis HTML', 'state': 'lulus', 'extra': '80'},
        ],
        'tasks': [
          {'id': 71, 'title': 'Tugas 1', 'state': 'menunggu'},
        ],
      });
      expect(d.failReasons, hasLength(1));
      expect(d.failReasons.first, contains('Form'));
      expect(d.materials.first.state, 'belum');
      expect(d.quizzes.first.state, 'lulus');
      expect(d.tasks.first.state, 'menunggu');
      expect(d.certificateId, isNull);
    });

    test('label status kelayakan (paritas web eligibilityLabel)', () {
      expect(eligibilityStatusLabel('memenuhi'), 'Memenuhi syarat');
      expect(eligibilityStatusLabel('sudah_terbit'),
          contains('diterbitkan'));
      expect(eligibilityStatusLabel('lain'), 'lain');
    });
  });

  group('CurriculumModule/CurriculumMaterial.fromJson', () {
    test('memetakan modul + materi langsung di bawahnya', () {
      final m = CurriculumModule.fromJson({
        'id': 5,
        'courseId': 29,
        'title': 'Dasar HTML',
        'description': 'Pengenalan',
        'type': 'materi',
        'position': 0,
        'materials': [
          {
            'id': 51,
            'moduleId': 5,
            'title': 'Pengantar',
            'type': 'video',
            'duration': '10 mnt',
            'content': '{"type":"doc","content":[]}',
            'contentSchemaVersion': 1,
            'passScore': 70,
            'position': 0,
            'updatedAt': '2026-12-20T00:00:00Z',
          },
        ],
      });
      expect(m.id, 5);
      expect(m.type, 'materi');
      expect(m.materials, hasLength(1));
      expect(m.materials.first.type, 'video');
      expect(m.materials.first.updatedAt, contains('2026-12-20'));
    });

    test('payload minimal aman (content null)', () {
      final mat = CurriculumMaterial.fromJson({'id': 1, 'moduleId': 2});
      expect(mat.content, isNull);
      expect(mat.passScore, isNull);
      expect(mat.contentSchemaVersion, 1);
    });
  });

  group('MaterialChangeRow.fromJson', () {
    test('memetakan metadata K-08 (changed/significance/reason)', () {
      final r = MaterialChangeRow.fromJson({
        'id': 99,
        'action': 'curriculum.material.update',
        'actorName': 'Instruktur Satu',
        'metadata': {
          'materialId': 51,
          'changed': ['content', 'passScore'],
          'significance': 'penting',
          'reason': 'Perbaiki kunci jawaban soal 3',
        },
        'createdAt': '2026-12-21T10:00:00Z',
      });
      expect(r.action, 'curriculum.material.update');
      expect(r.metadata!.significance, 'penting');
      expect(r.metadata!.changed, contains('content'));
      expect(r.metadata!.reason, contains('kunci jawaban'));
    });
  });

  group('ServerQuizQuestion.fromJson', () {
    test('soal ambil-peserta tanpa kunci tetap terbaca sebagai null', () {
      final q = ServerQuizQuestion.fromJson({
        'id': 7,
        'position': 0,
        'questionText': 'Ibu kota?',
        'imageUrl': '/api/v1/files/3/content',
        'options': [
          {'id': 1, 'position': 0, 'optionText': 'Jakarta'},
          {'id': 2, 'position': 1, 'optionText': 'Bandung'},
        ],
      });
      expect(q.questionText, 'Ibu kota?');
      expect(q.imageUrl, '/api/v1/files/3/content');
      expect(q.options.first.isCorrect, isNull);
    });
  });

  group('QuizDraftQuestion.toPayload (PUT quiz)', () {
    test('tepat satu kunci; explanation kosong menjadi null', () {
      final payload = QuizDraftQuestion(
        question: '  Ibu kota? ',
        options: ['Jakarta', 'Bandung', 'Surabaya', 'Medan'],
        answer: 0,
        imageUrl: '/api/v1/files/3/content',
      ).toPayload();
      expect(payload['questionText'], 'Ibu kota?');
      expect(payload['explanation'], isNull);
      expect(payload['imageUrl'], '/api/v1/files/3/content');
      expect(payload.containsKey('audioUrl'), isFalse);
      final options = payload['options'] as List;
      expect(options.where((o) => (o as Map)['isCorrect'] == true), hasLength(1));
      expect((options[0] as Map)['optionText'], 'Jakarta');
      // JSON-encodable persis badan PUT backend.
      expect(() => jsonEncode(payload), returnsNormally);
    });

    test('validasi meniru validateQuizDraft web', () {
      final questions = <QuizDraftQuestion>[
        QuizDraftQuestion(question: 'Q?', options: ['A', 'B'], answer: 1),
      ];
      expect(validateQuizQuestions(questions), isNull);
      expect(validateQuizQuestions(questions, passScore: '101'),
          contains('0–100'));
      questions[0] = QuizDraftQuestion(
          question: 'Q?', options: ['A', ''], answer: 0);
      expect(validateQuizQuestions(questions), contains('opsi B'));
      expect(validateQuizQuestions(const []), contains('minimal 1 soal'));
    });
  });

  group('normalizePassScore (paritas web)', () {
    test('default 70 + jepit 0–100', () {
      expect(normalizePassScore(null), 70);
      expect(normalizePassScore(''), 70);
      expect(normalizePassScore('85'), 85);
      expect(normalizePassScore(150), 100);
      expect(normalizePassScore(-5), 0);
      expect(normalizePassScore('abc'), 70);
    });
  });

  group('tiptapDocFromPlainText / plainTextFromTiptap', () {
    test('teks polos menjadi paragraf (bentuk cleanBrief web)', () {
      final doc = tiptapDocFromPlainText('Baris satu\n\nBaris dua');
      expect(doc['type'], 'doc');
      final content = doc['content'] as List;
      expect(content, hasLength(2));
      expect((content[0] as Map)['type'], 'paragraph');
      final inner = (content[0] as Map)['content'] as List;
      expect((inner[0] as Map)['text'], 'Baris satu');
    });

    test('teks kosong menjadi dokumen kosong satu paragraf (editor web)', () {
      final doc = tiptapDocFromPlainText('   ');
      final content = doc['content'] as List;
      expect(content, hasLength(1));
      expect((content[0] as Map)['type'], 'paragraph');
    });

    test('round-trip teks sederhana', () {
      final json = jsonEncode(tiptapDocFromPlainText('Satu\nDua'));
      expect(plainTextFromTiptap(json), 'Satu\nDua');
    });

    test('node media dilewati dari teks polos', () {
      final json = jsonEncode({
        'type': 'doc',
        'content': [
          {
            'type': 'paragraph',
            'content': [
              {'type': 'text', 'text': 'Lihat gambar ini'},
            ],
          },
          {
            'type': 'image',
            'attrs': {'src': '/api/v1/files/3/content'},
          },
        ],
      });
      expect(plainTextFromTiptap(json), 'Lihat gambar ini');
      final media = firstTiptapMedia(json);
      expect(media!.kind, 'image');
      expect(media.src, '/api/v1/files/3/content');
    });

    test('deteksi videoEmbed dari dokumen lama', () {
      final json = jsonEncode({
        'type': 'doc',
        'content': [
          {
            'type': 'videoEmbed',
            'attrs': {
              'src': 'https://www.youtube.com/embed/abc123XYZ',
              'title': 'Video materi',
            },
          },
        ],
      });
      final media = firstTiptapMedia(json);
      expect(media!.kind, 'video');
      expect(media.src, contains('youtube.com/embed'));
    });
  });

  group('tiptapTaskDoc / parseTaskBriefDoc', () {
    test('brief + tujuan (bullet) + langkah (ordered) round-trip', () {
      final doc = tiptapTaskDoc(
        brief: 'Kerjakan halaman HTML sederhana.',
        objectives: ['Memahami struktur HTML', '  '],
        steps: ['Buat berkas indeks', 'Kumpulkan PDF'],
      );
      final parts = parseTaskBriefDoc(jsonEncode(doc));
      expect(parts.brief, 'Kerjakan halaman HTML sederhana.');
      expect(parts.objectives, ['Memahami struktur HTML']);
      expect(parts.steps, ['Buat berkas indeks', 'Kumpulkan PDF']);
    });

    test('dokumen web lama tanpa penanda seluruhnya menjadi brief', () {
      final json = jsonEncode(tiptapDocFromPlainText('Brief lama saja'));
      final parts = parseTaskBriefDoc(json);
      expect(parts.brief, 'Brief lama saja');
      expect(parts.objectives, isEmpty);
      expect(parts.steps, isEmpty);
    });
  });
}
