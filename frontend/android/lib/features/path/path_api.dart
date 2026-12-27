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

  // ---------- Admin (builder) ----------

  Future<int> createPath({
    required String title,
    required String slug,
    String? description,
    String? coverImage,
    int priceNominal = 0,
  }) async {
    final data = await _api.post<Map<String, Object?>>(
      '/admin/paths',
      body: {
        'slug': slug,
        'title': title,
        if (description != null && description.isNotEmpty)
          'description': description,
        if (coverImage != null && coverImage.isNotEmpty)
          'coverImage': coverImage,
        'priceNominal': priceNominal,
        'builderMode': 'legacy',
      },
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final v = data['id'];
    return v is int ? v : int.tryParse('$v') ?? 0;
  }

  Future<void> publishPath(int id) async {
    await _api.post<Object?>('/admin/paths/$id/publish',
        body: <String, Object?>{}, fromData: (_) => null);
  }

  Future<void> archivePath(int id) async {
    await _api.post<Object?>('/admin/paths/$id/archive',
        body: <String, Object?>{}, fromData: (_) => null);
  }

  Future<void> unarchivePath(int id) async {
    await _api.post<Object?>('/admin/paths/$id/unarchive',
        body: <String, Object?>{}, fromData: (_) => null);
  }

  Future<void> deletePath(int id) => _api.delete('/admin/paths/$id');

  Future<int> addCourseNode(
    int pathId, {
    required int courseId,
    required String nodeKey,
    bool isStart = false,
    bool isRequired = true,
    int? position,
  }) async {
    final data = await _api.post<Map<String, Object?>>(
      '/admin/paths/$pathId/courses',
      body: {
        'courseId': courseId,
        'nodeKey': nodeKey,
        'isStart': isStart,
        'isRequired': isRequired,
        'position': ?position,
      },
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final v = data['id'];
    return v is int ? v : int.tryParse('$v') ?? 0;
  }

  Future<int> addPathEdge(
    int pathId, {
    required int fromNodeId,
    required int toNodeId,
    String kind = 'requires',
    String dependency = 'ALL',
    int? branchGroupId,
  }) async {
    final data = await _api.post<Map<String, Object?>>(
      '/admin/paths/$pathId/graph/edges',
      body: {
        'fromNodeId': fromNodeId,
        'toNodeId': toNodeId,
        'kind': kind,
        'dependency': dependency,
        'branchGroupId': ?branchGroupId,
      },
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final v = data['id'];
    return v is int ? v : int.tryParse('$v') ?? 0;
  }

  Future<void> removePathEdge(int pathId, int edgeId) =>
      _api.delete('/admin/paths/$pathId/graph/edges/$edgeId');

  Future<void> removePathNode(int pathId, int nodeId) =>
      _api.delete('/admin/paths/$pathId/nodes/$nodeId');

  Future<int> createBranchGroup(
    int pathId, {
    required String key,
    required String title,
  }) async {
    final data = await _api.post<Map<String, Object?>>(
      '/admin/paths/$pathId/branches/groups',
      body: {'key': key, 'title': title},
      fromData: (json) =>
          (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{},
    );
    final v = data['id'];
    return v is int ? v : int.tryParse('$v') ?? 0;
  }

  Future<void> createBranchOption(
    int pathId,
    int groupId, {
    required int fromNodeId,
    required int entryNodeId,
    required String title,
  }) async {
    await _api.post<Object?>(
      '/admin/paths/$pathId/branches/groups/$groupId/options',
      body: {
        'fromNodeId': fromNodeId,
        'entryNodeId': entryNodeId,
        'title': title,
      },
      fromData: (_) => null,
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
