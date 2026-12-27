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
  });

  final int issuedActiveCount;
  final int eligibleCount;
  final int notEligibleCount;
  final int revokedCount;

  factory InstCertificateSummary.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return InstCertificateSummary(
      issuedActiveCount: asInt(m['issuedActiveCount']),
      eligibleCount: asInt(m['eligibleCount']),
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
      InstCertificateSummary.fromJson,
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
