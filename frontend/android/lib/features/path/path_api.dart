import '../../core/api_client.dart';

Map<String, Object?> _asMap(Object? json) =>
    (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{};

List<Object?> _asList(Object? json) {
  if (json is List) return json.cast<Object?>();
  final m = (json as Map?)?.cast<String, Object?>();
  final v = m?['paths'] ?? m?['data'] ?? m;
  if (v is List) return v.cast<Object?>();
  return <Object?>[];
}

class PathSummary {
  final int id;
  final String slug;
  final String title;
  final String status;
  final int priceNominal;
  final String priceLabel;
  PathSummary({required this.id, required this.slug, required this.title, required this.status, this.priceNominal = 0, this.priceLabel = 'GRATIS'});
  factory PathSummary.fromJson(Object? j) {
    final m = _asMap(j);
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return PathSummary(
      id: (m['id'] as num).toInt(),
      slug: '${m['slug'] ?? ''}',
      title: '${m['title'] ?? ''}',
      status: '${m['status'] ?? ''}',
      priceNominal: asInt(m['priceNominal']),
      priceLabel: '${m['priceLabel'] ?? (asInt(m['priceNominal']) == 0 ? 'GRATIS' : '')}',
    );
  }
}

class PathApi {
  PathApi(this._api);
  final ApiClient _api;

  Future<List<PathSummary>> list() async {
    final data = await _api.get<List<Object?>>('/learning-paths', _asList);
    return data.map(PathSummary.fromJson).toList();
  }

  Future<Map<String, Object?>> detail(int id) async {
    return _api.get<Map<String, Object?>>('/learning-paths/$id', _asMap);
  }

  Future<Map<String, Object?>> enroll(int id) async {
    return _api.post<Map<String, Object?>>('/paths/$id/enroll', body: <String, Object?>{}, fromData: _asMap);
  }

  Future<Map<String, Object?>> access(int id) async {
    return _api.get<Map<String, Object?>>('/paths/$id/access', _asMap);
  }

  Future<Map<String, Object?>> progress(int id) async {
    return _api.get<Map<String, Object?>>('/paths/$id/progress', _asMap);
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

  Future<Map<String, Object?>> claimCertificate(int pathId, int enrollmentId, int courseId) async {
    return _api.post<Map<String, Object?>>(
      '/paths/$pathId/enrollments/$enrollmentId/courses/$courseId/certificate',
      body: <String, Object?>{},
      fromData: _asMap,
    );
  }
}
