import '../../core/api_client.dart';
import 'path_models.dart';

export 'path_models.dart' show PathSummary;

/// API Learning Path untuk peserta (cermin web `lib/api/learning-paths.ts`
/// bagian peserta). Model bertipe di `path_models.dart`.
class PathApi {
  PathApi(this._api);

  final ApiClient _api;

  Future<List<PathSummary>> list() async {
    final data = await _api.get<List<Object?>>(
      '/learning-paths',
      (json) => _listOf(json, const ['paths', 'data']),
    );
    return data.map(PathSummary.fromJson).toList();
  }

  Future<PathDetailData> detail(int id) {
    return _api.get<PathDetailData>(
      '/learning-paths/$id',
      PathDetailData.fromJson,
    );
  }

  /// Enrollment Path milik sendiri (GET /me/path-enrollments).
  Future<List<MyPathEnrollment>> myEnrollments() async {
    final data = await _api.get<List<Object?>>(
      '/me/path-enrollments',
      (json) => _listOf(json, const ['enrollments', 'paths', 'data']),
    );
    return data.map(MyPathEnrollment.fromJson).toList();
  }

  Future<Map<String, Object?>> enroll(int id) async {
    return _api.post<Map<String, Object?>>(
      '/paths/$id/enroll',
      body: <String, Object?>{},
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
  }

  Future<PathAccess> access(int id) {
    return _api.get<PathAccess>('/paths/$id/access', PathAccess.fromJson);
  }

  Future<PathProgressData> progress(int id) {
    return _api.get<PathProgressData>(
      '/paths/$id/progress',
      PathProgressData.fromJson,
    );
  }

  /// Akses course dalam enrollment Path: available (DAG terbuka) +
  /// eligible sertifikat per-course.
  Future<({bool available, bool eligible})> courseAccess(
      int pathId, int enrollmentId, int courseId) async {
    final data = await _api.get<Map<String, Object?>>(
      '/paths/$pathId/enrollments/$enrollmentId/courses/$courseId/access',
      (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final completion = data['completion'] is Map
        ? (data['completion'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    return (
      available: data['available'] == true,
      eligible: completion['eligible'] == true,
    );
  }

  Future<void> selectBranch(int pathId, int enrollmentId, int optionId) async {
    await _api.post<Object?>(
      '/paths/$pathId/enrollments/$enrollmentId/branches/select',
      body: <String, Object?>{'optionId': optionId},
      fromData: (_) => null,
    );
  }

  Future<void> leaveBranch(int pathId, int enrollmentId, int optionId) async {
    await _api.post<Object?>(
      '/paths/$pathId/enrollments/$enrollmentId/branches/leave',
      body: <String, Object?>{'optionId': optionId},
      fromData: (_) => null,
    );
  }

  /// Id opsi cabang yang sedang dipilih peserta.
  Future<Set<int>> selections(int pathId, int enrollmentId) async {
    final data = await _api.get<List<Object?>>(
      '/paths/$pathId/enrollments/$enrollmentId/branches/selections',
      (json) => _listOf(json, const ['selections', 'data']),
    );
    return data
        .map((e) => (e as Map?)?.cast<String, Object?>())
        .where((m) => m != null)
        .map((m) {
          final v = m!['optionId'];
          return v is int ? v : int.tryParse('$v') ?? 0;
        })
        .where((id) => id > 0)
        .toSet();
  }

  Future<Map<String, Object?>> claimCertificate(
      int pathId, int enrollmentId, int courseId) async {
    return _api.post<Map<String, Object?>>(
      '/paths/$pathId/enrollments/$enrollmentId/courses/$courseId/certificate',
      body: <String, Object?>{},
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
  }

  static List<Object?> _listOf(Object? json, List<String> keys) {
    if (json is List) return json.cast<Object?>();
    final m = (json as Map?)?.cast<String, Object?>();
    if (m == null) return const [];
    for (final k in keys) {
      final v = m[k];
      if (v is List) return v.cast<Object?>();
    }
    return const [];
  }
}
