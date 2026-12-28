import 'dart:convert';

import '../../core/api_client.dart';

class InstructorCourse {
  InstructorCourse({
    required this.id,
    required this.title,
    this.studentCount = 0,
    this.pendingCount = 0,
    this.image,
    this.category,
    this.status,
    this.priceLabel,
    this.priceNominal = 0,
    this.description,
  });

  final int id;
  final String title;
  final int studentCount;
  final int pendingCount;

  /// Field opsional dari baris kursus penuh (`select()` backend).
  final String? image;
  final String? category;
  final String? status;
  final String? priceLabel;
  final int priceNominal;
  final String? description;

  bool get isFree => priceNominal <= 0;

  factory InstructorCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return InstructorCourse(
      id: asInt(m['id']),
      title: '${m['title'] ?? ''}',
      studentCount: asInt(m['studentCount']),
      pendingCount: asInt(m['pendingCount']),
      image: m['image'] as String?,
      category: m['category'] as String?,
      status: m['status'] as String?,
      priceLabel: m['priceLabel'] as String?,
      priceNominal: asInt(m['priceNominal']),
      description: m['description'] as String?,
    );
  }
}

/// Baris riwayat pengajuan penerbitan milik instruktur
/// (cermin web `PublishRequest`; endpoint `publish.*` kontrak 1.8.0).
class InstructorPublishRequest {
  InstructorPublishRequest({
    required this.id,
    required this.courseId,
    this.courseTitle = '',
    this.courseStatus = '',
    this.note,
    this.status = 'pending',
    this.decidedNote,
    this.seenAt,
    this.createdAt,
    this.decidedAt,
  });

  final int id;
  final int courseId;
  final String courseTitle;
  final String courseStatus;
  final String? note;
  final String status;
  final String? decidedNote;
  final String? seenAt;
  final String? createdAt;
  final String? decidedAt;

  factory InstructorPublishRequest.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return InstructorPublishRequest(
      id: asInt(m['id']),
      courseId: asInt(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      courseStatus: '${m['courseStatus'] ?? ''}',
      note: m['note'] as String?,
      status: '${m['status'] ?? 'pending'}',
      decidedNote: m['decidedNote'] as String?,
      seenAt: m['seenAt'] as String?,
      createdAt: m['createdAt'] as String?,
      decidedAt: m['decidedAt'] as String?,
    );
  }
}

class DashboardTotals {
  DashboardTotals({
    required this.activeCourses,
    required this.pendingReviews,
    required this.totalStudents,
  });

  final int activeCourses;
  final int pendingReviews;
  final int totalStudents;

  factory DashboardTotals.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return DashboardTotals(
      activeCourses: asInt(m['activeCourses']),
      pendingReviews: asInt(m['pendingReviews']),
      totalStudents: asInt(m['totalStudents']),
    );
  }
}

class ReviewTask {
  ReviewTask({
    required this.materialId,
    required this.title,
    required this.pending,
    required this.total,
  });

  final int materialId;
  final String title;
  final int pending;
  final int total;

  factory ReviewTask.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return ReviewTask(
      materialId: asId(m['materialId']),
      title: '${m['title'] ?? ''}',
      pending: (m['pending'] is int) ? m['pending'] as int : int.tryParse('${m['pending'] ?? 0}') ?? 0,
      total: (m['total'] is int) ? m['total'] as int : int.tryParse('${m['total'] ?? 0}') ?? 0,
    );
  }
}

class ReviewQueueCourse {
  ReviewQueueCourse({
    required this.id,
    required this.title,
    required this.tasks,
  });

  final int id;
  final String title;
  final List<ReviewTask> tasks;

  factory ReviewQueueCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final tasks = m['tasks'];
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return ReviewQueueCourse(
      id: asId(m['id']),
      title: '${m['title'] ?? ''}',
      tasks: tasks is List ? tasks.map(ReviewTask.fromJson).toList() : [],
    );
  }
}

class MaterialSubmission {
  MaterialSubmission({
    required this.id,
    required this.status,
    this.score,
    this.studentName,
    this.studentAvatarUrl,
    this.studentNim,
    this.fileUrl,
    this.originalName,
    this.feedback,
    this.rubric,
    this.submittedAt,
  });

  final int id;
  final String status;
  final int? score;
  final String? studentName;
  /// Relatif backend (/api/v1/files/:id/content) atau null; publik.
  final String? studentAvatarUrl;
  final String? studentNim;
  final String? fileUrl;
  final String? originalName;
  final String? feedback;
  final Map<String, int>? rubric;
  final String? submittedAt;

  factory MaterialSubmission.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    Map<String, int>? rub;
    final r = m['rubricScores'];
    if (r is Map) {
      int v(Object? x) => x is int ? x : int.tryParse('$x') ?? 0;
      rub = {
        'kelengkapan': v(r['kelengkapan']),
        'ketepatan': v(r['ketepatan']),
        'kerapian': v(r['kerapian']),
      };
    }
    return MaterialSubmission(
      id: asId(m['id']),
      status: '${m['status'] ?? ''}',
      score: m['score'] is int
          ? m['score'] as int
          : int.tryParse('${m['score'] ?? ''}'),
      studentName: m['studentName'] as String?,
      studentAvatarUrl: m['studentAvatarUrl'] as String?,
      studentNim: m['studentNim'] as String?,
      fileUrl: m['fileUrl'] as String?,
      originalName: m['originalName'] as String?,
      feedback: m['feedback'] as String?,
      rubric: rub,
      submittedAt: m['submittedAt'] as String?,
    );
  }
}

class InstCertificateSummary {
  InstCertificateSummary({
    required this.issuedActiveCount,
    required this.eligibleCount,
    required this.notEligibleCount,
    required this.revokedCount,
    this.perCourse = const [],
    this.recentlyEligible = const [],
  });

  final int issuedActiveCount;
  final int eligibleCount;
  final int notEligibleCount;
  final int revokedCount;

  /// Ringkasan per kursus + peserta yang baru memenuhi syarat
  /// (cermin web `CertificateSummary.perCourse/recentlyEligible`).
  final List<CertSummaryPerCourse> perCourse;
  final List<RecentlyEligible> recentlyEligible;

  factory InstCertificateSummary.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    final per = m['perCourse'];
    final recent = m['recentlyEligible'];
    return InstCertificateSummary(
      issuedActiveCount: asInt(m['issuedActiveCount']),
      eligibleCount: asInt(m['eligibleCount']),
      notEligibleCount: asInt(m['notEligibleCount']),
      revokedCount: asInt(m['revokedCount']),
      perCourse: per is List
          ? per.map(CertSummaryPerCourse.fromJson).toList()
          : const [],
      recentlyEligible: recent is List
          ? recent.map(RecentlyEligible.fromJson).toList()
          : const [],
    );
  }
}

/// Satu baris ringkasan sertifikat per kursus (cermin web `SummaryCourseRow`).
class CertSummaryPerCourse {
  CertSummaryPerCourse({
    required this.courseId,
    required this.courseTitle,
    required this.eligibleCount,
    required this.issuedActiveCount,
    required this.notEligibleCount,
    required this.revokedCount,
  });

  final int courseId;
  final String courseTitle;
  final int eligibleCount;
  final int issuedActiveCount;
  final int notEligibleCount;
  final int revokedCount;

  factory CertSummaryPerCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return CertSummaryPerCourse(
      courseId: asInt(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      eligibleCount: asInt(m['eligibleCount']),
      issuedActiveCount: asInt(m['issuedActiveCount']),
      notEligibleCount: asInt(m['notEligibleCount']),
      revokedCount: asInt(m['revokedCount']),
    );
  }
}

/// Peserta yang baru memenuhi syarat (cermin web `RecentlyEligible`).
class RecentlyEligible {
  RecentlyEligible({
    required this.eligibilityId,
    required this.studentName,
    this.studentAvatarUrl,
    required this.courseTitle,
  });

  final Object eligibilityId;
  final String studentName;
  final String? studentAvatarUrl;
  final String courseTitle;

  factory RecentlyEligible.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return RecentlyEligible(
      eligibilityId: m['eligibilityId'] ?? '',
      studentName: '${m['studentName'] ?? ''}',
      studentAvatarUrl: m['studentAvatarUrl'] as String?,
      courseTitle: '${m['courseTitle'] ?? ''}',
    );
  }
}

/// Status sertifikat satu kursus (cermin web `CourseCertificateStatus`;
/// `issuedCount` = sudah diterbitkan, bukan `issuedActiveCount` ringkasan).
class CourseCertificateStatus {
  CourseCertificateStatus({
    required this.courseId,
    required this.courseTitle,
    required this.eligibleCount,
    required this.issuedCount,
    required this.notEligibleCount,
    required this.revokedCount,
  });

  final int courseId;
  final String courseTitle;
  final int eligibleCount;
  final int issuedCount;
  final int notEligibleCount;
  final int revokedCount;

  factory CourseCertificateStatus.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return CourseCertificateStatus(
      courseId: asInt(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      eligibleCount: asInt(m['eligibleCount']),
      issuedCount: asInt(m['issuedCount']),
      notEligibleCount: asInt(m['notEligibleCount']),
      revokedCount: asInt(m['revokedCount']),
    );
  }
}

class InstCertificateRecord {
  InstCertificateRecord({
    required this.id,
    required this.code,
    required this.studentName,
    this.studentAvatarUrl,
    required this.courseTitle,
    this.moduleTitle,
    required this.status,
    required this.issuedAt,
    this.revokeReason,
  });

  final Object id;
  final String code;
  final String studentName;
  /// Relatif backend (/api/v1/files/:id/content) atau null; publik.
  final String? studentAvatarUrl;
  final String courseTitle;
  final String? moduleTitle;
  final String status;
  final String issuedAt;
  final String? revokeReason;

  factory InstCertificateRecord.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return InstCertificateRecord(
      id: m['id'] ?? 0,
      code: '${m['code'] ?? ''}',
      studentName: '${m['studentName'] ?? m['recipientName'] ?? ''}',
      studentAvatarUrl: m['studentAvatarUrl'] as String?,
      courseTitle: '${m['courseTitle'] ?? ''}',
      moduleTitle: m['moduleTitle'] as String?,
      status: '${m['status'] ?? ''}',
      issuedAt: '${m['issuedAt'] ?? ''}',
      revokeReason: m['revokeReason'] as String?,
    );
  }
}

int _asIntValue(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;

/// Label Indonesia status kelayakan (cermin web `eligibilityLabel`).
String eligibilityStatusLabel(String status) => switch (status) {
      'belum_memenuhi' => 'Belum memenuhi syarat',
      'menunggu_penilaian' => 'Menunggu penilaian tugas',
      'memenuhi' => 'Memenuhi syarat',
      'sudah_terbit' => 'Sertifikat sudah diterbitkan',
      _ => status,
    };

/// Satu baris daftar kelayakan peserta (cermin web `EligibilityEntry`).
/// `id` gabungan `"courseId:userId"` dari backend.
class EligibilityEntry {
  EligibilityEntry({
    required this.id,
    required this.studentName,
    this.studentAvatarUrl,
    this.nim,
    required this.courseId,
    required this.courseTitle,
    required this.materialDone,
    required this.materialTotal,
    this.quizStatus = 'tidak_ada',
    this.taskStatus = 'tidak_ada',
    this.status = '',
  });

  final String id;
  final String studentName;
  final String? studentAvatarUrl;
  final String? nim;
  final int courseId;
  final String courseTitle;
  final int materialDone;
  final int materialTotal;
  final String quizStatus;
  final String taskStatus;
  final String status;

  factory EligibilityEntry.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return EligibilityEntry(
      id: '${m['id'] ?? ''}',
      studentName: '${m['studentName'] ?? ''}',
      studentAvatarUrl: m['studentAvatarUrl'] as String?,
      nim: m['nim'] as String?,
      courseId: _asIntValue(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      materialDone: _asIntValue(m['materialDone']),
      materialTotal: _asIntValue(m['materialTotal']),
      quizStatus: '${m['quizStatus'] ?? 'tidak_ada'}',
      taskStatus: '${m['taskStatus'] ?? 'tidak_ada'}',
      status: '${m['status'] ?? ''}',
    );
  }
}

/// Satu item persyaratan pada detail kelayakan
/// (cermin web `EligibilityRequirementItem`).
class EligibilityRequirementItem {
  EligibilityRequirementItem({
    required this.id,
    required this.title,
    required this.state,
    this.extra,
  });

  final Object id;
  final String title;

  /// `selesai|belum` (materi), `lulus|belum_lulus|menunggu` (kuis/tugas).
  final String state;
  final String? extra;

  factory EligibilityRequirementItem.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return EligibilityRequirementItem(
      id: m['id'] ?? 0,
      title: '${m['title'] ?? ''}',
      state: '${m['state'] ?? ''}',
      extra: m['extra'] as String?,
    );
  }
}

/// Rincian kelayakan satu peserta pada satu kursus
/// (cermin web `EligibilityDetail`): alasan belum memenuhi + rincian
/// materi/kuis/tugas wajib. Semua angka dari backend.
class EligibilityDetail extends EligibilityEntry {
  EligibilityDetail({
    required super.id,
    required super.studentName,
    super.studentAvatarUrl,
    super.nim,
    required super.courseId,
    required super.courseTitle,
    required super.materialDone,
    required super.materialTotal,
    super.quizStatus,
    super.taskStatus,
    super.status,
    this.certificateId,
    this.failReasons = const [],
    this.materials = const [],
    this.quizzes = const [],
    this.tasks = const [],
  });

  final Object? certificateId;
  final List<String> failReasons;
  final List<EligibilityRequirementItem> materials;
  final List<EligibilityRequirementItem> quizzes;
  final List<EligibilityRequirementItem> tasks;

  factory EligibilityDetail.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    List<EligibilityRequirementItem> items(Object? v) =>
        v is List ? v.map(EligibilityRequirementItem.fromJson).toList() : [];
    final reasons = m['failReasons'];
    return EligibilityDetail(
      id: '${m['id'] ?? ''}',
      studentName: '${m['studentName'] ?? ''}',
      studentAvatarUrl: m['studentAvatarUrl'] as String?,
      nim: m['nim'] as String?,
      courseId: _asIntValue(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      materialDone: _asIntValue(m['materialDone']),
      materialTotal: _asIntValue(m['materialTotal']),
      quizStatus: '${m['quizStatus'] ?? 'tidak_ada'}',
      taskStatus: '${m['taskStatus'] ?? 'tidak_ada'}',
      status: '${m['status'] ?? ''}',
      certificateId: m['certificateId'],
      failReasons:
          reasons is List ? reasons.map((e) => '$e').toList() : const [],
      materials: items(m['materials']),
      quizzes: items(m['quizzes']),
      tasks: items(m['tasks']),
    );
  }
}

/// Modul kurikulum untuk authoring (cermin web `BackendModule` +
/// materi langsung di bawahnya; backend `POST/PATCH /modules/*` hanya
/// untuk teacher/admin pengelola kursus).
class CurriculumModule {
  CurriculumModule({
    required this.id,
    required this.courseId,
    required this.title,
    this.description,
    this.type = 'materi',
    this.position = 0,
    this.materials = const [],
  });

  final int id;
  final int courseId;
  final String title;
  final String? description;

  /// `materi|tugas|kuis` (skema backend `moduleInputSchema`).
  final String type;
  final int position;
  final List<CurriculumMaterial> materials;

  CurriculumModule copyWith({List<CurriculumMaterial>? materials}) =>
      CurriculumModule(
        id: id,
        courseId: courseId,
        title: title,
        description: description,
        type: type,
        position: position,
        materials: materials ?? this.materials,
      );

  factory CurriculumModule.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final mats = m['materials'];
    return CurriculumModule(
      id: _asIntValue(m['id']),
      courseId: _asIntValue(m['courseId']),
      title: '${m['title'] ?? ''}',
      description: m['description'] as String?,
      type: '${m['type'] ?? 'materi'}',
      position: _asIntValue(m['position']),
      materials: mats is List
          ? mats.map(CurriculumMaterial.fromJson).toList()
          : const [],
    );
  }
}

/// Materi kurikulum untuk authoring (cermin web `BackendMaterial`).
/// `content` adalah string JSON dokumen Tiptap (≤1jt karakter di backend)
/// atau null bila peminta tanpa hak akses baca isi.
class CurriculumMaterial {
  CurriculumMaterial({
    required this.id,
    required this.moduleId,
    required this.title,
    required this.type,
    this.duration,
    this.content,
    this.contentSchemaVersion = 1,
    this.passScore,
    this.position = 0,
    this.updatedAt,
  });

  final int id;
  final int moduleId;
  final String title;

  /// Tipe backend: `materi|tugas|kuis|video|bacaan|audio|foto`.
  final String type;
  final String? duration;
  final String? content;
  final int contentSchemaVersion;
  final int? passScore;
  final int position;

  /// Cap waktu server (ISO) — dikirim balik sebagai `expectedUpdatedAt`
  /// saat PATCH (penjaga konflik K-08).
  final String? updatedAt;

  factory CurriculumMaterial.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int? asIntOrNull(Object? v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));
    return CurriculumMaterial(
      id: _asIntValue(m['id']),
      moduleId: _asIntValue(m['moduleId']),
      title: '${m['title'] ?? ''}',
      type: '${m['type'] ?? 'materi'}',
      duration: m['duration'] as String?,
      content: m['content'] as String?,
      contentSchemaVersion: asIntOrNull(m['contentSchemaVersion']) ?? 1,
      passScore: asIntOrNull(m['passScore']),
      position: _asIntValue(m['position']),
      updatedAt: m['updatedAt'] as String?,
    );
  }
}

/// Metadata audit perubahan materi (K-08; cermin web `MaterialChangeRow`).
class MaterialChangeMetadata {
  MaterialChangeMetadata({
    this.changed = const [],
    this.significance,
    this.reason,
  });

  final List<String> changed;

  /// `ringan|penting` bila dicatat pengirim perubahan.
  final String? significance;
  final String? reason;

  factory MaterialChangeMetadata.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final ch = m['changed'];
    return MaterialChangeMetadata(
      changed: ch is List ? ch.map((e) => '$e').toList() : const [],
      significance: m['significance'] as String?,
      reason: m['reason'] as String?,
    );
  }
}

/// Satu baris riwayat perubahan resmi materi dari audit backend
/// (`GET /materials/:id/changes`, K-08).
class MaterialChangeRow {
  MaterialChangeRow({
    required this.id,
    required this.action,
    this.actorName,
    this.metadata,
    this.createdAt,
  });

  final int id;
  final String action;
  final String? actorName;
  final MaterialChangeMetadata? metadata;
  final String? createdAt;

  factory MaterialChangeRow.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return MaterialChangeRow(
      id: _asIntValue(m['id']),
      action: '${m['action'] ?? ''}',
      actorName: m['actorName'] as String?,
      metadata: m['metadata'] is Map
          ? MaterialChangeMetadata.fromJson(m['metadata'])
          : null,
      createdAt: m['createdAt'] as String?,
    );
  }
}

/// Pilihan jawaban soal kuis dari server (bentuk ambil peserta:
/// tanpa `isCorrect`; bentuk keyed hanya muncul sesudah PUT).
class ServerQuizOption {
  ServerQuizOption({
    required this.id,
    required this.position,
    required this.optionText,
    this.isCorrect,
  });

  final int id;
  final int position;
  final String optionText;
  final bool? isCorrect;

  factory ServerQuizOption.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return ServerQuizOption(
      id: _asIntValue(m['id']),
      position: _asIntValue(m['position']),
      optionText: '${m['optionText'] ?? ''}',
      isCorrect: m['isCorrect'] is bool ? m['isCorrect'] as bool : null,
    );
  }
}

/// Soal kuis dari server (`GET /materials/:id/quiz`, tanpa kunci/pembahasan).
class ServerQuizQuestion {
  ServerQuizQuestion({
    required this.id,
    required this.position,
    required this.questionText,
    this.imageUrl,
    this.audioUrl,
    this.fileUrl,
    this.fileName,
    this.options = const [],
  });

  final int id;
  final int position;
  final String questionText;

  /// Lampiran soal: URL berkas server `/api/v1/files/...` atau null
  /// (backend menolak URL luar/data: untuk lampiran kuis).
  final String? imageUrl;
  final String? audioUrl;
  final String? fileUrl;
  final String? fileName;
  final List<ServerQuizOption> options;

  factory ServerQuizQuestion.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final opts = m['options'];
    return ServerQuizQuestion(
      id: _asIntValue(m['id']),
      position: _asIntValue(m['position']),
      questionText: '${m['questionText'] ?? ''}',
      imageUrl: m['imageUrl'] as String?,
      audioUrl: m['audioUrl'] as String?,
      fileUrl: m['fileUrl'] as String?,
      fileName: m['fileName'] as String?,
      options: opts is List
          ? opts.map(ServerQuizOption.fromJson).toList()
          : const [],
    );
  }
}

/// Satu draf soal di editor Android (cermin `QuizQuestion` web +
/// `quizDraftToPayload`): kunci adalah indeks opsi (`answer`).
class QuizDraftQuestion {
  QuizDraftQuestion({
    required this.question,
    required this.options,
    this.answer = 0,
    this.explanation = '',
    this.imageUrl,
    this.audioUrl,
    this.fileUrl,
    this.fileName,
  });

  final String question;
  final List<String> options;

  /// Indeks opsi kunci jawaban (0-based).
  final int answer;
  final String explanation;
  final String? imageUrl;
  final String? audioUrl;
  final String? fileUrl;
  final String? fileName;

  /// Bentuk payload `PUT /materials/:id/quiz` per soal (persis web:
  /// `explanation` null bila kosong; lampiran kosong dibuang agar
  /// backend menormalkannya menjadi tanpa lampiran).
  Map<String, Object?> toPayload() {
    String? nonEmpty(String? v) =>
        v == null || v.trim().isEmpty ? null : v.trim();
    return <String, Object?>{
      'questionText': question.trim(),
      'explanation': explanation.trim().isEmpty ? null : explanation.trim(),
      if (nonEmpty(imageUrl) != null) 'imageUrl': nonEmpty(imageUrl),
      if (nonEmpty(audioUrl) != null) 'audioUrl': nonEmpty(audioUrl),
      if (nonEmpty(fileUrl) != null) 'fileUrl': nonEmpty(fileUrl),
      if (nonEmpty(fileName) != null) 'fileName': nonEmpty(fileName),
      'options': [
        for (var i = 0; i < options.length; i++)
          {'optionText': options[i].trim(), 'isCorrect': i == answer},
      ],
    };
  }
}

/// Normalisasi ambang kelulusan (cermin web `normalizePassScore`:
/// default 70, dibulatkan, dijepit 0–100).
int normalizePassScore(Object? value) {
  if (value == null || value == '') return 70;
  final n = value is num ? value.toDouble() : double.tryParse('$value');
  if (n == null || !n.isFinite) return 70;
  return n.round().clamp(0, 100);
}

/// Validasi draf kuis untuk tombol simpan (cermin web
/// `validateQuizDraft`): pesan Indonesia pertama yang gagal, atau null
/// bila valid. Backend `PUT` juga menuntut tepat satu kunci per soal
/// dan 2–10 opsi (skema `quizQuestionInputSchema`).
String? validateQuizQuestions(
  List<QuizDraftQuestion> questions, {
  Object? passScore,
}) {
  final raw = passScore;
  if (!(raw == null || raw == '')) {
    final n = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (n == null || !n.isFinite || n < 0 || n > 100) {
      return 'Nilai minimum kelulusan harus 0–100.';
    }
  }
  if (questions.isEmpty) return 'Tambahkan minimal 1 soal.';
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    if (q.question.trim().isEmpty) return 'Soal ${i + 1} belum ada pertanyaan.';
    if (q.options.length < 2) {
      return 'Soal ${i + 1} harus punya minimal 2 opsi jawaban.';
    }
    for (var o = 0; o < q.options.length; o++) {
      if (q.options[o].trim().isEmpty) {
        return 'Soal ${i + 1} opsi ${String.fromCharCode(65 + o)} masih kosong.';
      }
    }
    if (q.answer < 0 || q.answer >= q.options.length) {
      return 'Soal ${i + 1} belum ada kunci jawaban.';
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Konversi teks polos <-> dokumen Tiptap JSON (bentuk yang sama dengan
// yang dihasilkan editor web untuk teks polos: `cleanBrief` di
// `task-drafts.ts` dan dokumen kosong `{type:paragraph}` dari editor).
// Editor Tiptap WYSIWYG tidak dibangun di Android (tanpa dependensi baru);
// node media memakai bentuk persis `MaterialEditor.svelte` web:
// image{src,alt}, videoEmbed{src,title} (URL sudah di-embed),
// audioEmbed{src,title}, pdfAttachment{name,url,size}.
// ---------------------------------------------------------------------------

Map<String, Object?> _tiptapParagraph(String text) => text.trim().isEmpty
    ? {'type': 'paragraph'}
    : {
        'type': 'paragraph',
        'content': [
          {'type': 'text', 'text': text},
        ],
      };

/// Paragraf-paragraf dari teks multi-baris (baris kosong = pemisah
/// paragraf; sama seperti mengetik paragraf lepas di editor web).
List<Map<String, Object?>> _tiptapParagraphsOf(String text) => [
      for (final line in text.split(RegExp(r'\n+')))
        if (line.trim().isNotEmpty) _tiptapParagraph(line.trim()),
    ];

/// Dokumen Tiptap dari teks polos (satu paragraf per baris non-kosong;
/// teks kosong = dokumen kosong satu paragraf, bentuk awal editor web).
Map<String, Object?> tiptapDocFromPlainText(String text) {
  final paragraphs = _tiptapParagraphsOf(text);
  return {
    'type': 'doc',
    'content': paragraphs.isEmpty
        ? [
            {'type': 'paragraph'}
          ]
        : paragraphs,
  };
}

/// Dokumen materi teks + satu node media (bentuk editor web: media
/// disisipkan sebagai bloknya sendiri setelah paragraf).
Map<String, Object?> tiptapDocWithMedia({
  required String text,
  required Map<String, Object?> mediaNode,
}) {
  return {
    'type': 'doc',
    'content': [..._tiptapParagraphsOf(text), mediaNode],
  };
}

Map<String, Object?> _tiptapListItem(String text) => {
      'type': 'listItem',
      'content': [_tiptapParagraph(text)],
    };

/// Dokumen brief tugas (cermin `TaskBriefBuilder` web: deskripsi +
/// tujuan + langkah). Web hanya mendorong `brief` ke kolom `content`
/// server (tujuan/langkah tertinggal di draf lokal web), tetapi di
/// Android tujuan & langkah ikut disematkan sebagai daftar dalam
/// dokumen yang sama agar ikut terbaca peserta dari server — dengan
/// penanda paragraf persis "Tujuan Penugasan"/"Langkah Pengerjaan"
/// yang dikenali [parseTaskBriefDoc] saat dibuka kembali.
Map<String, Object?> tiptapTaskDoc({
  required String brief,
  required List<String> objectives,
  required List<String> steps,
}) {
  final content = <Object?>[..._tiptapParagraphsOf(brief)];
  final objs = objectives.map((e) => e.trim()).where((e) => e.isNotEmpty);
  final stps = steps.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  if (objs.isNotEmpty) {
    content.add(_tiptapParagraph('Tujuan Penugasan'));
    content.add({
      'type': 'bulletList',
      'content': [for (final o in objs) _tiptapListItem(o)],
    });
  }
  if (stps.isNotEmpty) {
    content.add(_tiptapParagraph('Langkah Pengerjaan'));
    content.add({
      'type': 'orderedList',
      'content': [for (final s in stps) _tiptapListItem(s)],
    });
  }
  return {
    'type': 'doc',
    'content': content.isEmpty
        ? [
            {'type': 'paragraph'}
          ]
        : content,
  };
}

/// Hasil uraian brief tugas Android (lihat [tiptapTaskDoc]).
class TaskBriefParts {
  TaskBriefParts({
    required this.brief,
    required this.objectives,
    required this.steps,
  });

  final String brief;
  final List<String> objectives;
  final List<String> steps;
}

List<Object?> _tiptapBlocksOf(String? contentJson) {
  if (contentJson == null || contentJson.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(contentJson);
    if (decoded is Map && decoded['type'] == 'doc') {
      final content = decoded['content'];
      if (content is List) return content.cast<Object?>();
    }
  } catch (_) {
    // Bukan JSON dokumen: perlakukan sebagai teks polos (satu blok).
    return [
      {
        'type': 'paragraph',
        'content': [
          {'type': 'text', 'text': contentJson},
        ],
      },
    ];
  }
  return const [];
}

String _tiptapNodeText(Object? node) {
  final buf = StringBuffer();
  void walk(Object? n) {
    if (n is Map) {
      if (n['type'] == 'text') buf.write('${n['text'] ?? ''}');
      final c = n['content'];
      if (c is List) {
        for (final child in c) {
          walk(child);
        }
        if (n['type'] == 'paragraph' || n['type'] == 'codeBlock') {
          buf.write('\n');
        }
      }
    } else if (n is List) {
      for (final child in n) {
        walk(child);
      }
    }
  }

  walk(node);
  return buf.toString();
}

/// Teks polos dari dokumen Tiptap (paragraf/heading/daftar menjadi
/// baris; node media dilewati). String non-JSON dikembalikan apa adanya.
String plainTextFromTiptap(String? contentJson) {
  if (contentJson == null || contentJson.trim().isEmpty) return '';
  if (!contentJson.trim().startsWith('{')) return contentJson;
  final lines = <String>[];
  for (final raw in _tiptapBlocksOf(contentJson)) {
    if (raw is! Map) continue;
    final node = raw.cast<String, Object?>();
    final type = '${node['type'] ?? ''}';
    if (type == 'image' ||
        type == 'videoEmbed' ||
        type == 'audioEmbed' ||
        type == 'pdfAttachment') {
      continue;
    }
    if (type == 'bulletList' || type == 'orderedList') {
      final items = node['content'];
      if (items is List) {
        for (final item in items) {
          final text = _tiptapNodeText(item).trim();
          if (text.isNotEmpty) lines.add(text);
        }
      }
      continue;
    }
    final text = _tiptapNodeText(node).trim();
    if (text.isNotEmpty) lines.add(text);
  }
  return lines.join('\n').trim();
}

/// True bila menyimpan dokumen ini lewat editor teks polos Android akan
/// menghilangkan format: node non-paragraf (heading/list/kode/kutipan),
/// teks bermark (tebal/miring/tautan), atau media lebih dari satu.
/// Dipakai sebagai gerbang peringatan agar materi kaya dari web tidak
/// ter-rata diam-diam saat disunting dari Android.
bool tiptapDocLossyOnPlainTextSave(String? contentJson) {
  if (contentJson == null || !contentJson.trim().startsWith('{')) return false;
  var media = 0;
  var complex = false;
  void walk(Object? n) {
    if (complex) return;
    if (n is Map) {
      final type = '${n['type'] ?? ''}';
      if (type == 'image' ||
          type == 'videoEmbed' ||
          type == 'audioEmbed' ||
          type == 'pdfAttachment') {
        media++;
      }
      if (type == 'text') {
        final marks = n['marks'];
        if (marks is List && marks.isNotEmpty) complex = true;
      } else if (type.isNotEmpty &&
          type != 'doc' &&
          type != 'paragraph') {
        complex = true;
      }
      final c = n['content'];
      if (c is List) {
        for (final child in c) {
          walk(child);
        }
      }
    } else if (n is List) {
      for (final child in n) {
        walk(child);
      }
    }
  }

  for (final raw in _tiptapBlocksOf(contentJson)) {
    walk(raw);
  }
  return complex || media > 1;
}

/// Urai dokumen brief tugas Android kembali menjadi deskripsi +
/// tujuan + langkah berdasarkan penanda [tiptapTaskDoc]. Dokumen web
/// lama (hanya brief, tanpa penanda) seluruhnya menjadi deskripsi.
TaskBriefParts parseTaskBriefDoc(String? contentJson) {
  const objectivesMarker = 'Tujuan Penugasan';
  const stepsMarker = 'Langkah Pengerjaan';
  final briefLines = <String>[];
  final objectives = <String>[];
  final steps = <String>[];
  var mode = 'brief';
  for (final raw in _tiptapBlocksOf(contentJson)) {
    if (raw is! Map) continue;
    final node = raw.cast<String, Object?>();
    final type = '${node['type'] ?? ''}';
    if (type == 'bulletList' || type == 'orderedList') {
      final target = type == 'bulletList' && mode == 'objectives'
          ? objectives
          : type == 'orderedList' && mode == 'steps'
              ? steps
              : briefLines;
      final items = node['content'];
      if (items is List) {
        for (final item in items) {
          final text = _tiptapNodeText(item).trim();
          if (text.isNotEmpty) target.add(text);
        }
      }
      continue;
    }
    if (type == 'image' ||
        type == 'videoEmbed' ||
        type == 'audioEmbed' ||
        type == 'pdfAttachment') {
      continue;
    }
    final text = _tiptapNodeText(node).trim();
    if (text == objectivesMarker) {
      mode = 'objectives';
      continue;
    }
    if (text == stepsMarker) {
      mode = 'steps';
      continue;
    }
    if (text.isEmpty) continue;
    (mode == 'objectives'
            ? objectives
            : mode == 'steps'
                ? steps
                : briefLines)
        .add(text);
  }
  return TaskBriefParts(
    brief: briefLines.join('\n').trim(),
    objectives: objectives,
    steps: steps,
  );
}

/// Referensi media pertama dalam dokumen (untuk memulihkan jenis isi
/// materi lama `foto|audio|video` dari node Tiptap-nya saat diedit).
class TiptapMediaRef {
  TiptapMediaRef({required this.kind, required this.src, this.label = ''});

  /// `image|video|audio|pdf`.
  final String kind;
  final String src;
  final String label;
}

TiptapMediaRef? firstTiptapMedia(String? contentJson) {
  if (contentJson == null || !contentJson.trim().startsWith('{')) return null;
  for (final raw in _tiptapBlocksOf(contentJson)) {
    if (raw is! Map) continue;
    final node = raw.cast<String, Object?>();
    final type = '${node['type'] ?? ''}';
    final attrs = node['attrs'] is Map
        ? (node['attrs'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    if (type == 'image') {
      return TiptapMediaRef(
        kind: 'image',
        src: '${attrs['src'] ?? ''}',
        label: '${attrs['alt'] ?? attrs['title'] ?? ''}',
      );
    }
    if (type == 'videoEmbed') {
      return TiptapMediaRef(
        kind: 'video',
        src: '${attrs['src'] ?? ''}',
        label: '${attrs['title'] ?? ''}',
      );
    }
    if (type == 'audioEmbed') {
      return TiptapMediaRef(
        kind: 'audio',
        src: '${attrs['src'] ?? ''}',
        label: '${attrs['title'] ?? ''}',
      );
    }
    if (type == 'pdfAttachment') {
      return TiptapMediaRef(
        kind: 'pdf',
        src: '${attrs['url'] ?? ''}',
        label: '${attrs['name'] ?? ''}',
      );
    }
  }
  return null;
}

class InstructorApi {
  InstructorApi(this._api);

  final ApiClient _api;

  Future<DashboardTotals> dashboard() async {
    final data = await _api.get<Object?>(
      '/instructor/dashboard/',
      (json) => json,
    );
    final m = (data as Map?)?.cast<String, Object?>();
    final totals = m?['totals'];
    return DashboardTotals.fromJson(totals ?? data);
  }

  Future<List<InstructorCourse>> myCourses() async {
    final data = await _api.get<List<Object?>>(
      '/instructor/courses',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return apiList(m?['courses'] ?? json);
      },
    );
    return data.map(InstructorCourse.fromJson).toList();
  }

  /// Minta kursus draft yang saya ampu diterbitkan
  /// (`POST /instructor/courses/:id/publish-request`; catatan opsional).
  Future<InstructorPublishRequest> requestCoursePublish(
    int courseId, {
    String? note,
  }) {
    return _api.post<InstructorPublishRequest>(
      '/instructor/courses/$courseId/publish-request',
      body: note == null || note.isEmpty ? <String, Object?>{} : {'note': note},
      fromData: InstructorPublishRequest.fromJson,
    );
  }

  /// Riwayat pengajuan penerbitan milik sendiri
  /// (`GET /instructor/publish-requests`).
  Future<List<InstructorPublishRequest>> myPublishRequests() async {
    final data = await _api.get<List<Object?>>(
      '/instructor/publish-requests',
      apiList,
    );
    return data.map(InstructorPublishRequest.fromJson).toList();
  }

  /// Tandai semua keputusan penerbitan (approved/rejected) yang belum
  /// dibaca sebagai dibaca (`POST /instructor/publish-requests/seen`).
  Future<void> markPublishRequestsSeen() async {
    await _api.post<Object?>(
      '/instructor/publish-requests/seen',
      body: <String, Object?>{},
      fromData: (_) => null,
    );
  }

  Future<List<ReviewQueueCourse>> reviewQueue() async {
    final data = await _api.get<List<Object?>>(
      '/instructor/review-queue',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return apiList(m?['courses'] ?? json);
      },
    );
    return data.map(ReviewQueueCourse.fromJson).toList();
  }

  Future<List<MaterialSubmission>> submissions(int materialId) async {
    final data = await _api.get<Object?>(
      '/materials/$materialId/submissions',
      (json) => json,
    );
    final m = (data as Map?)?.cast<String, Object?>();
    final rows = m?['rows'];
    if (rows is! List) return [];
    return rows.map(MaterialSubmission.fromJson).toList();
  }

  Future<void> grade({
    required int materialId,
    required int submissionId,
    required int score,
    required String decision,
    String? feedback,
    Map<String, int>? rubric,
  }) async {
    final body = <String, Object?>{
      'score': score,
      'decision': decision,
    };
    if (feedback != null && feedback.isNotEmpty) body['feedback'] = feedback;
    if (rubric != null) body['rubric'] = rubric;
    await _api.post<Object?>(
      '/materials/$materialId/submissions/$submissionId/grade',
      body: body,
      fromData: (_) => null,
    );
  }

  Future<InstCertificateSummary> certSummary() {
    return _api.get<InstCertificateSummary>(
      '/instructor/certificates/summary',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return InstCertificateSummary.fromJson(m?['summary'] ?? json);
      },
    );
  }

  Future<List<InstCertificateRecord>> certificates({int limit = 50}) async {
    final data = await _api.get<Object?>(
      '/instructor/certificates?limit=$limit',
      (json) => json,
    );
    final m = (data as Map?)?.cast<String, Object?>();
    final items = m?['items'];
    if (items is! List) return [];
    return items.map(InstCertificateRecord.fromJson).toList();
  }

  Future<InstCertificateRecord> certificateDetail(Object id) {
    return _api.get<InstCertificateRecord>(
      '/instructor/certificates/$id',
      InstCertificateRecord.fromJson,
    );
  }

  Future<void> revokeCertificate(Object id, String reason) async {
    await _api.post<Object?>(
      '/instructor/certificates/$id/revoke',
      body: {'reason': reason},
      fromData: (_) => null,
    );
  }

  /// Tanda tangan milik sendiri (untuk blok tanda tangan PDF sertifikat).
  Future<InstructorSignature> mySignature() {
    return _api.get<InstructorSignature>(
      '/instructor/signature',
      InstructorSignature.fromJson,
    );
  }

  Future<InstructorSignatureResult> setSignature(int fileId) {
    return _api.post<InstructorSignatureResult>(
      '/instructor/signature',
      body: {'fileId': fileId},
      fromData: InstructorSignatureResult.fromJson,
    );
  }

  Future<void> removeSignature() {
    return _api.delete('/instructor/signature');
  }

  /// Ringkasan pendapatan milik instruktur (`GET /me/earnings`).
  Future<Earnings> earnings() {
    return _api.get<Earnings>('/me/earnings', Earnings.fromJson);
  }

  /// Riwayat penarikan milik instruktur (`GET /me/payouts`).
  Future<List<PayoutRow>> payouts({String? status, int limit = 50}) async {
    final q = status == null ? 'limit=$limit' : 'status=$status&limit=$limit';
    final data = await _api.get<Map<String, Object?>>(
      '/me/payouts?$q',
      (json) => (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final items = data['items'];
    if (items is! List) return [];
    return items.map(PayoutRow.fromJson).toList();
  }

  /// Ajukan penarikan dengan rekening (`POST /me/payouts`).
  Future<Map<String, Object?>> requestPayout({
    required int amount,
    required String bankName,
    required String accountNumber,
    required String accountName,
  }) {
    return _api.post<Map<String, Object?>>(
      '/me/payouts',
      body: {
        'amount': amount,
        'bankName': bankName,
        'accountNumber': accountNumber,
        'accountName': accountName,
      },
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
  }

  // -------------------------------------------------------------------------
  // Kelayakan sertifikat (cermin web `lib/api/certificates.ts` §9 kontrak).
  // Seluruh angka/status dari backend; tidak ada penerbitan manual.
  // -------------------------------------------------------------------------

  /// Status sertifikat satu kursus
  /// (`GET /instructor/courses/:courseId/certificate-status`).
  Future<CourseCertificateStatus> courseCertificateStatus(int courseId) {
    return _api.get<CourseCertificateStatus>(
      '/instructor/courses/$courseId/certificate-status',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CourseCertificateStatus.fromJson(m?['status'] ?? json);
      },
    );
  }

  /// Daftar kelayakan peserta (`GET /instructor/eligibility`).
  /// `status`: `belum_memenuhi|menunggu_penilaian|memenuhi|sudah_terbit`
  /// (null = semua status, sama seperti web melewatkan `semua`).
  Future<List<EligibilityEntry>> eligibility({
    int? courseId,
    String? status,
    String? q,
  }) async {
    final params = <String>[
      if (courseId != null) 'courseId=$courseId',
      if (status != null && status.isNotEmpty)
        'status=${Uri.encodeQueryComponent(status)}',
      if (q != null && q.trim().isNotEmpty)
        'q=${Uri.encodeQueryComponent(q.trim())}',
    ];
    final path = params.isEmpty
        ? '/instructor/eligibility'
        : '/instructor/eligibility?${params.join('&')}';
    final data = await _api.get<List<Object?>>(path, apiList);
    return data.map(EligibilityEntry.fromJson).toList();
  }

  /// Rincian kelayakan satu peserta pada satu kursus
  /// (`GET /instructor/eligibility/:id`, id = `courseId:userId`).
  Future<EligibilityDetail> eligibilityDetail(Object id) {
    return _api.get<EligibilityDetail>(
      '/instructor/eligibility/${Uri.encodeComponent('$id')}',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return EligibilityDetail.fromJson(m?['item'] ?? json);
      },
    );
  }

  // -------------------------------------------------------------------------
  // Authoring kurikulum kursus yang diampu (cermin web `lib/api/courses.ts`).
  // Backend: tulis kurikulum = teacher/admin + pengelola kursus
  // (`canManageCourse`); buat/ubah info kursus = admin saja, jadi halaman
  // ini TIDAK membuat tombol yang selalu 403 untuk teacher.
  // -------------------------------------------------------------------------

  /// Daftar modul satu kursus (`GET /courses/:courseId/modules`).
  Future<List<CurriculumModule>> modules(int courseId) async {
    final data = await _api.get<List<Object?>>(
      '/courses/$courseId/modules',
      (json) => apiList(json, 'modules'),
    );
    return data.map(CurriculumModule.fromJson).toList();
  }

  /// Daftar materi langsung di bawah modul
  /// (`GET /modules/:moduleId/materials`).
  Future<List<CurriculumMaterial>> moduleMaterials(int moduleId) async {
    final data = await _api.get<List<Object?>>(
      '/modules/$moduleId/materials',
      (json) => apiList(json, 'materials'),
    );
    return data.map(CurriculumMaterial.fromJson).toList();
  }

  /// Tambah modul (`POST /courses/:courseId/modules`).
  Future<CurriculumModule> createModule(
    int courseId, {
    required String title,
    String? description,
    String type = 'materi',
    required int position,
  }) {
    return _api.post<CurriculumModule>(
      '/courses/$courseId/modules',
      body: {
        'title': title,
        'description': description,
        'type': type,
        'position': position,
      },
      fromData: (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CurriculumModule.fromJson(m?['module'] ?? json);
      },
    );
  }

  /// Ubah modul parsial (`PATCH /modules/:id`); field null tidak dikirim.
  /// Urutan modul = PATCH `position` (web mendaftarkan ulang semua posisi).
  Future<CurriculumModule> updateModule(
    int moduleId, {
    String? title,
    String? description,
    String? type,
    int? position,
  }) {
    return _api.patch<CurriculumModule>(
      '/modules/$moduleId',
      body: {
        'title': ?title,
        'description': ?description,
        'type': ?type,
        'position': ?position,
      },
      fromData: (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CurriculumModule.fromJson(m?['module'] ?? json);
      },
    );
  }

  /// Hapus modul + seluruh materinya (`DELETE /modules/:id`, cascade backend).
  Future<void> deleteModule(int moduleId) {
    return _api.delete('/modules/$moduleId');
  }

  /// Detail satu materi (termasuk `updatedAt` + `passScore` server)
  /// (`GET /materials/:id`; respons dibungkus `material`).
  Future<CurriculumMaterial> materialDetail(int materialId) {
    return _api.get<CurriculumMaterial>(
      '/materials/$materialId',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CurriculumMaterial.fromJson(m?['material'] ?? json);
      },
    );
  }

  /// Buat materi langsung di bawah modul (`POST /modules/:mid/materials`).
  /// `content` = string JSON dokumen Tiptap (persis web).
  Future<CurriculumMaterial> createMaterial(
    int moduleId, {
    required String title,
    required String type,
    String? duration,
    required String content,
    int? passScore,
    required int position,
  }) {
    return _api.post<CurriculumMaterial>(
      '/modules/$moduleId/materials',
      body: {
        'title': title,
        'type': type,
        'duration': ?duration,
        'content': content,
        'passScore': ?passScore,
        'position': position,
      },
      fromData: (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CurriculumMaterial.fromJson(m?['material'] ?? json);
      },
    );
  }

  /// Ubah materi parsial (`PATCH /materials/:id`). Body disusun pemanggil
  /// dan wajib memuat `expectedUpdatedAt` dari detail yang dibuka plus
  /// `changeSignificance`/`changeReason` (K-08); backend menolak 409
  /// `MATERIAL_CONFLICT` bila materi berubah sejak dibuka — pesan
  /// `ApiException` ditampilkan apa adanya, progres tidak dihapus.
  Future<CurriculumMaterial> patchMaterial(
    int materialId,
    Map<String, Object?> body,
  ) {
    return _api.patch<CurriculumMaterial>(
      '/materials/$materialId',
      body: body,
      fromData: (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return CurriculumMaterial.fromJson(m?['material'] ?? json);
      },
    );
  }

  /// Hapus materi (`DELETE /materials/:id`).
  Future<void> deleteMaterial(int materialId) {
    return _api.delete('/materials/$materialId');
  }

  /// Riwayat perubahan resmi materi dari audit (K-08)
  /// (`GET /materials/:id/changes?limit=`; pengelola kursus saja).
  Future<List<MaterialChangeRow>> materialChanges(
    int materialId, {
    int limit = 20,
  }) async {
    final data = await _api.get<List<Object?>>(
      '/materials/$materialId/changes?limit=$limit',
      (json) => json is List ? json.cast<Object?>() : apiList(json),
    );
    return data.map(MaterialChangeRow.fromJson).toList();
  }

  /// Soal kuis materi (`GET /materials/:id/quiz`): TANPA kunci jawaban
  /// dan pembahasan (backend tidak pernah mengirimnya ke peramban) —
  /// editor wajib menandai ulang kunci sebelum menyimpan (paritas web).
  Future<List<ServerQuizQuestion>> quizQuestions(int materialId) async {
    final data = await _api.get<Object?>(
      '/materials/$materialId/quiz',
      (json) => json,
    );
    final m = (data as Map?)?.cast<String, Object?>();
    final questions = m?['questions'];
    if (questions is! List) return [];
    return questions.map(ServerQuizQuestion.fromJson).toList();
  }

  /// Ganti seluruh set soal kuis (`PUT /materials/:id/quiz`; teacher
  /// pengelola/admin). Ambang lulus disimpan terpisah lewat
  /// [patchMaterial] `passScore` (persis alur web `pushQuizToServer`).
  Future<void> saveQuizSet(
    int materialId,
    List<QuizDraftQuestion> questions,
  ) async {
    await _api.put<Object?>(
      '/materials/$materialId/quiz',
      body: {
        'questions': [for (final q in questions) q.toPayload()],
      },
      fromData: (_) => null,
    );
  }
}

/// Ringkasan pendapatan instruktur (cermin web `Earnings`).
class Earnings {
  Earnings({
    required this.totalEarned,
    required this.available,
    required this.pending,
    required this.paid,
    required this.percent,
    required this.minWithdrawal,
    this.courses = const [],
  });

  final int totalEarned;
  final int available;
  final int pending;
  final int paid;
  final int percent;
  final int minWithdrawal;
  final List<EarningsCourse> courses;

  factory Earnings.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    final cs = m['courses'];
    return Earnings(
      totalEarned: asInt(m['totalEarned']),
      available: asInt(m['available']),
      pending: asInt(m['pending']),
      paid: asInt(m['paid']),
      percent: asInt(m['percent']),
      minWithdrawal: asInt(m['minWithdrawal']),
      courses: cs is List ? cs.map(EarningsCourse.fromJson).toList() : const [],
    );
  }
}

class EarningsCourse {
  EarningsCourse({
    required this.courseId,
    required this.title,
    required this.earned,
    required this.payments,
  });

  final int courseId;
  final String title;
  final int earned;
  final int payments;

  factory EarningsCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return EarningsCourse(
      courseId: asInt(m['courseId']),
      title: '${m['title'] ?? ''}',
      earned: asInt(m['earned']),
      payments: asInt(m['payments']),
    );
  }
}

/// Satu baris penarikan (cermin web `PayoutRow`).
class PayoutRow {
  PayoutRow({
    required this.id,
    required this.amount,
    this.bankName = '',
    this.accountName = '',
    this.status = '',
    this.rejectReason,
    this.createdAt,
    this.decidedAt,
  });

  final int id;
  final int amount;
  final String bankName;
  final String accountName;
  final String status;
  final String? rejectReason;
  final String? createdAt;
  final String? decidedAt;

  factory PayoutRow.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return PayoutRow(
      id: asInt(m['id']),
      amount: asInt(m['amount']),
      bankName: '${m['bankName'] ?? ''}',
      accountName: '${m['accountName'] ?? ''}',
      status: '${m['status'] ?? ''}',
      rejectReason: m['rejectReason'] as String?,
      createdAt: m['createdAt'] as String?,
      decidedAt: m['decidedAt'] as String?,
    );
  }
}

/// Tanda tangan instruktur: fileId + path relatif backend (atau null).
class InstructorSignature {
  InstructorSignature({this.fileId, this.url});

  final int? fileId;
  final String? url;

  factory InstructorSignature.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final raw = m['fileId'];
    return InstructorSignature(
      fileId: raw is int ? raw : int.tryParse('$raw'),
      url: m['url'] as String?,
    );
  }
}

class InstructorSignatureResult {
  InstructorSignatureResult(
      {required this.fileId, required this.url, required this.clearedPdfs});

  final int fileId;
  final String url;
  final int clearedPdfs;

  factory InstructorSignatureResult.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return InstructorSignatureResult(
      fileId: asInt(m['fileId']),
      url: '${m['url'] ?? ''}',
      clearedPdfs: asInt(m['clearedPdfs']),
    );
  }
}
