import 'path_models.dart';

/// Peran visual sebuah node dalam roadmap (paritas web `nodeRoleOf`).
enum PathNodeRole { start, branchEntry, converge, plain }

/// Lapisan visual: jalur terpanjang dari node awal (fixpoint, graf
/// asiklik) — port dari `computeLayers` web agar urutan baris identik.
/// Node tak terjangkau dari start masuk lapisan 0.
List<List<PathNode>> computePathLayers(
    List<PathNode> nodes, List<PathEdge> edges) {
  final depth = <int, int>{
    for (final n in nodes) n.id: n.isStart ? 0 : -1,
  };
  var changed = true;
  var guard = 0;
  while (changed && guard < nodes.length + 2) {
    changed = false;
    guard++;
    for (final e in edges) {
      final d = depth[e.fromNodeId] ?? -1;
      if (d >= 0 && (depth[e.toNodeId] ?? -1) < d + 1) {
        depth[e.toNodeId] = d + 1;
        changed = true;
      }
    }
  }
  final maxDepth =
      depth.values.isEmpty ? 0 : depth.values.reduce((a, b) => a > b ? a : b);
  final out = List<List<PathNode>>.generate(
      (maxDepth < 0 ? 0 : maxDepth) + 1, (_) => <PathNode>[]);
  for (final n in nodes) {
    final d = depth[n.id] ?? 0;
    out[d < 0 ? 0 : d].add(n);
  }
  for (final layer in out) {
    layer.sort((a, b) => a.position != b.position
        ? a.position.compareTo(b.position)
        : a.id.compareTo(b.id));
  }
  return out.where((l) => l.isNotEmpty).toList();
}

/// Peran visual node dari edge masuknya (paritas web `nodeRoleOf`).
PathNodeRole pathNodeRole(PathNode node, List<PathEdge> incoming) {
  if (node.isStart) return PathNodeRole.start;
  if (incoming.any((e) => e.kind == 'branch')) {
    return PathNodeRole.branchEntry;
  }
  if (incoming.any((e) => e.kind == 'converge')) {
    return PathNodeRole.converge;
  }
  return PathNodeRole.plain;
}

/// Peta edge masuk per node id (helper tampilan roadmap).
Map<int, List<PathEdge>> incomingEdgesByNode(List<PathEdge> edges) {
  final map = <int, List<PathEdge>>{};
  for (final e in edges) {
    map.putIfAbsent(e.toNodeId, () => []).add(e);
  }
  return map;
}
