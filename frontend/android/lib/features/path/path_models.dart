// Model bertipe Learning Path (Graf) — cermin kontrak web
// `lib/api/learning-paths.ts`. Dipakai katalog, detail, dan roadmap peserta.

Map<String, Object?> _asMap(Object? json) =>
    (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{};

int _int(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;

/// Ringkasan Path untuk katalog (GET /learning-paths).
class PathSummary {
  const PathSummary({
    required this.id,
    required this.slug,
    required this.title,
    required this.status,
    this.description,
    this.coverImage,
    this.priceNominal = 0,
    this.priceLabel = 'GRATIS',
    this.version = 1,
  });

  final int id;
  final String slug;
  final String title;
  final String status;
  final String? description;
  final String? coverImage;
  final int priceNominal;
  final String priceLabel;
  final int version;

  bool get isFree => priceNominal <= 0;

  factory PathSummary.fromJson(Object? j) {
    final m = _asMap(j);
    final price = _int(m['priceNominal']);
    final label = '${m['priceLabel'] ?? ''}';
    return PathSummary(
      id: _int(m['id']),
      slug: '${m['slug'] ?? ''}',
      title: '${m['title'] ?? ''}',
      status: '${m['status'] ?? ''}',
      description: m['description'] as String?,
      coverImage: m['coverImage'] as String?,
      priceNominal: price,
      priceLabel: label.isNotEmpty ? label : (price == 0 ? 'GRATIS' : ''),
      version: _int(m['version']) == 0 ? 1 : _int(m['version']),
    );
  }
}

/// Satu course sebagai node Graf dalam Path.
class PathNode {
  const PathNode({
    required this.id,
    required this.pathId,
    required this.courseId,
    required this.nodeKey,
    this.isStart = false,
    this.isRequired = true,
    this.position = 0,
  });

  final int id;
  final int pathId;
  final int courseId;
  final String nodeKey;
  final bool isStart;
  final bool isRequired;
  final int position;

  factory PathNode.fromJson(Object? j) {
    final m = _asMap(j);
    return PathNode(
      id: _int(m['id']),
      pathId: _int(m['pathId']),
      courseId: _int(m['courseId']),
      nodeKey: '${m['nodeKey'] ?? ''}',
      isStart: m['isStart'] == true,
      isRequired: m['isRequired'] != false,
      position: _int(m['position']),
    );
  }
}

/// Relasi antar-node: requires (lanjutan biasa), branch (pintu cabang),
/// converge (titik gabung). `dependency` = ALL | ANY.
class PathEdge {
  const PathEdge({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    this.kind = 'requires',
    this.dependency = 'ALL',
    this.branchGroupId,
  });

  final int id;
  final int fromNodeId;
  final int toNodeId;
  final String kind;
  final String dependency;
  final int? branchGroupId;

  factory PathEdge.fromJson(Object? j) {
    final m = _asMap(j);
    return PathEdge(
      id: _int(m['id']),
      fromNodeId: _int(m['fromNodeId']),
      toNodeId: _int(m['toNodeId']),
      kind: '${m['kind'] ?? 'requires'}',
      dependency: '${m['dependency'] ?? 'ALL'}',
      branchGroupId: m['branchGroupId'] == null
          ? null
          : _int(m['branchGroupId']),
    );
  }
}

/// Grup pilihan cabang.
class PathGroup {
  const PathGroup({
    required this.id,
    required this.title,
    this.key = '',
    this.description,
  });

  final int id;
  final String title;
  final String key;
  final String? description;

  factory PathGroup.fromJson(Object? j) {
    final m = _asMap(j);
    return PathGroup(
      id: _int(m['id']),
      title: '${m['title'] ?? ''}',
      key: '${m['key'] ?? ''}',
      description: m['description'] as String?,
    );
  }
}

/// Satu pilihan dalam grup cabang (entryNodeId = course pertama opsi).
class PathOption {
  const PathOption({
    required this.id,
    required this.groupId,
    required this.fromNodeId,
    required this.entryNodeId,
    required this.title,
    this.position = 0,
  });

  final int id;
  final int groupId;
  final int fromNodeId;
  final int entryNodeId;
  final String title;
  final int position;

  factory PathOption.fromJson(Object? j) {
    final m = _asMap(j);
    return PathOption(
      id: _int(m['id']),
      groupId: _int(m['groupId']),
      fromNodeId: _int(m['fromNodeId']),
      entryNodeId: _int(m['entryNodeId']),
      title: '${m['title'] ?? ''}',
      position: _int(m['position']),
    );
  }
}

/// Detail Path lengkap (GET /learning-paths/:id).
class PathDetailData {
  const PathDetailData({
    required this.summary,
    required this.nodes,
    required this.edges,
    required this.groups,
    required this.options,
    this.enrollmentCount,
  });

  final PathSummary summary;
  final List<PathNode> nodes;
  final List<PathEdge> edges;
  final List<PathGroup> groups;
  final List<PathOption> options;
  final int? enrollmentCount;

  factory PathDetailData.fromJson(Object? j) {
    final m = _asMap(j);
    final nodesRaw = m['nodes'];
    final edgesRaw = m['edges'];
    final groupsRaw = m['groups'];
    final optionsRaw = m['options'];
    return PathDetailData(
      summary: PathSummary.fromJson(m['path'] ?? m),
      nodes: nodesRaw is List
          ? nodesRaw.map(PathNode.fromJson).toList()
          : const [],
      edges: edgesRaw is List
          ? edgesRaw.map(PathEdge.fromJson).toList()
          : const [],
      groups: groupsRaw is List
          ? groupsRaw.map(PathGroup.fromJson).toList()
          : const [],
      options: optionsRaw is List
          ? optionsRaw.map(PathOption.fromJson).toList()
          : const [],
      enrollmentCount:
          m['enrollmentCount'] == null ? null : _int(m['enrollmentCount']),
    );
  }
}

/// Enrollment Path milik sendiri (GET /me/path-enrollments).
class MyPathEnrollment {
  const MyPathEnrollment(
      {required this.id, required this.pathId, required this.status});

  final int id;
  final int pathId;
  final String status;

  bool get isActive => status == 'active';

  factory MyPathEnrollment.fromJson(Object? j) {
    final m = _asMap(j);
    return MyPathEnrollment(
      id: _int(m['id']),
      pathId: _int(m['pathId']),
      status: '${m['status'] ?? ''}',
    );
  }
}

/// Hasil GET /paths/:id/access.
class PathAccess {
  const PathAccess({
    required this.hasAccess,
    this.enrollmentId,
    this.enrollmentStatus,
    this.unlockedCourseIds = const [],
  });

  final bool hasAccess;
  final int? enrollmentId;
  final String? enrollmentStatus;
  final List<int> unlockedCourseIds;

  factory PathAccess.fromJson(Object? j) {
    final m = _asMap(j);
    final e = m['enrollment'] is Map
        ? (m['enrollment'] as Map).cast<String, Object?>()
        : null;
    final unlocked = m['unlockedCourseIds'];
    return PathAccess(
      hasAccess: m['hasAccess'] == true,
      enrollmentId: e == null ? null : _int(e['id']),
      enrollmentStatus: e?['status'] as String?,
      unlockedCourseIds: unlocked is List
          ? unlocked.map((v) => _int(v)).toList()
          : const [],
    );
  }
}

/// Progres satu course dalam Path (baris `progresses`).
class PathCourseProgressRow {
  const PathCourseProgressRow({
    this.nodeId,
    required this.courseId,
    required this.status,
    required this.percent,
  });

  final int? nodeId;
  final int courseId;
  final String status;
  final double percent;

  bool get completed => status == 'completed' || percent >= 100;

  factory PathCourseProgressRow.fromJson(Object? j) {
    final m = _asMap(j);
    final p = m['progressPercent'];
    return PathCourseProgressRow(
      nodeId: m['nodeId'] == null ? null : _int(m['nodeId']),
      courseId: _int(m['courseId']),
      status: '${m['status'] ?? ''}',
      percent: p is num ? p.toDouble() / 100 : 0,
    );
  }
}

/// Hasil GET /paths/:id/progress.
class PathProgressData {
  const PathProgressData({
    this.enrollmentId,
    this.total = 0,
    this.completed = 0,
    this.percent = 0,
    this.progresses = const [],
    this.selectionOptionIds = const [],
  });

  final int? enrollmentId;
  final int total;
  final int completed;

  /// 0.0–1.0.
  final double percent;
  final List<PathCourseProgressRow> progresses;
  final List<int> selectionOptionIds;

  factory PathProgressData.fromJson(Object? j) {
    final m = _asMap(j);
    final e = m['enrollment'] is Map
        ? (m['enrollment'] as Map).cast<String, Object?>()
        : null;
    final progressesRaw = m['progresses'];
    final selectionsRaw = m['selections'];
    final pct = m['percent'];
    return PathProgressData(
      enrollmentId: e == null ? null : _int(e['id']),
      total: _int(m['total']),
      completed: _int(m['completed']),
      percent: pct is num ? pct.toDouble() / 100 : 0,
      progresses: progressesRaw is List
          ? progressesRaw.map(PathCourseProgressRow.fromJson).toList()
          : const [],
      selectionOptionIds: selectionsRaw is List
          ? selectionsRaw
              .map((s) => _int(_asMap(s)['optionId']))
              .toList()
          : const [],
    );
  }
}
