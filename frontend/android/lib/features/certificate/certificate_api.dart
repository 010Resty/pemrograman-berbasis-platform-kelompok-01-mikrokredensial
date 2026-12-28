import '../../core/api_client.dart';

class MyCertificate {
  MyCertificate({
    required this.id,
    required this.code,
    required this.courseTitle,
    this.moduleTitle,
    required this.status,
    required this.issuedAt,
  });

  final int id;
  final String code;
  final String courseTitle;
  final String? moduleTitle;
  final String status;
  final String issuedAt;

  factory MyCertificate.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return MyCertificate(
      id: asId(m['id']),
      code: '${m['code'] ?? ''}',
      courseTitle: '${m['courseTitle'] ?? ''}',
      moduleTitle: m['moduleTitle'] as String?,
      status: '${m['status'] ?? ''}',
      issuedAt: '${m['issuedAt'] ?? ''}',
    );
  }
}

class VerifyResult {
  VerifyResult({
    required this.code,
    required this.recipientName,
    required this.courseTitle,
    this.moduleTitle,
    required this.status,
    this.revokedAt,
  });

  final String code;
  final String recipientName;
  final String courseTitle;
  final String? moduleTitle;
  final String status;
  final String? revokedAt;

  factory VerifyResult.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return VerifyResult(
      code: '${m['code'] ?? ''}',
      recipientName: '${m['recipientName'] ?? ''}',
      courseTitle: '${m['courseTitle'] ?? ''}',
      moduleTitle: m['moduleTitle'] as String?,
      status: '${m['status'] ?? ''}',
      revokedAt: m['revokedAt'] as String?,
    );
  }
}

class CourseModuleProgress {
  CourseModuleProgress({required this.moduleId, required this.eligible});

  final int moduleId;
  final bool eligible;

  factory CourseModuleProgress.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return CourseModuleProgress(
      moduleId: asId(m['moduleId']),
      eligible: m['eligible'] == true,
    );
  }
}

class CourseCertStatus {
  CourseCertStatus({
    required this.eligible,
    required this.failReasons,
    this.certificateCode,
    this.modules = const [],
  });

  final bool eligible;
  final List<String> failReasons;
  final String? certificateCode;
  final List<CourseModuleProgress> modules;

  factory CourseCertStatus.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final fr = m['failReasons'];
    final cert = (m['certificate'] as Map?)?.cast<String, Object?>();
    final mods = m['modules'];
    return CourseCertStatus(
      eligible: m['eligible'] == true,
      failReasons: fr is List ? fr.map((e) => '$e').toList() : [],
      certificateCode: cert?['code'] as String?,
      modules: mods is List
          ? mods.map((e) => CourseModuleProgress.fromJson(e)).toList()
          : [],
    );
  }

  bool moduleEligible(String moduleId) {
    final id = int.tryParse(moduleId) ?? -1;
    for (final m in modules) {
      if (m.moduleId == id) return m.eligible;
    }
    return false;
  }
}

class CertificateApi {
  CertificateApi(this._api);

  final ApiClient _api;

  Future<List<MyCertificate>> mine() async {
    try {
      final data = await _api.get<List<Object?>>(
        '/me/certificates',
        apiList,
      );
      return data.map(MyCertificate.fromJson).toList();
    } on ApiException {
      return [];
    }
  }

  Future<List<int>> downloadPdf(int id) {
    return _api.downloadBytes('/me/certificates/$id/download');
  }

  Future<VerifyResult> verify(String code) {
    return _api.get<VerifyResult>(
      '/certificates/verify/${Uri.encodeComponent(code.trim())}',
      VerifyResult.fromJson,
    );
  }

  /// Klaim sertifikat kursus yang sudah tuntas (idempoten di server;
  /// auto-issue backend biasanya sudah menerbitkannya — endpoint ini
  /// jaring pengaman bila belum terbit, mis. lolos dari pemicu otomatis).
  Future<Map<String, Object?>> claimCourseCertificate(int courseId) {
    return _api.post<Map<String, Object?>>(
      '/courses/$courseId/certificate',
      body: <String, Object?>{},
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
  }

  Future<CourseCertStatus?> courseStatus(int courseId) async {
    try {
      final data = await _api.get<Object?>(
        '/me/courses/$courseId/certificate-status',
        (json) => json,
      );
      return CourseCertStatus.fromJson(data);
    } on ApiException {
      return null;
    }
  }
}
