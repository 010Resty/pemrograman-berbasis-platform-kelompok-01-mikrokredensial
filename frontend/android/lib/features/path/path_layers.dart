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

/// Ukuran kartu node roadmap (tetap agar layout analitik deterministik).
const double roadmapCardW = 176;
const double roadmapCardH = 104;

/// Jarak vertikal antar-lapisan roadmap.
const double roadmapLayerGap = 44;

/// Hasil layout analitik roadmap: pusat horizontal tiap node + ukuran kanvas.
class RoadmapLayout {
  const RoadmapLayout({
    required this.centers,
    required this.width,
    required this.height,
    required this.layerTops,
  });

  /// Pusat-x tiap node id (sudah dinormalisasi >= margin).
  final Map<int, double> centers;
  final double width;
  final double height;

  /// Y atas tiap lapisan (sejajar indeks `layers`).
  final List<double> layerTops;
}

class _RoadmapItem {
  _RoadmapItem(this.node, this.reqW, this.desired);
  final PathNode node;

  /// Lebar alokasi subtree node ini (termasuk semua cabang di bawahnya).
  final double reqW;
  double desired;
  bool pinned = false;
}

/// Layout analitik pusat node — port dari algoritma web `PathRoadmap`
/// (`computeNodeShifts`): dihitung berantai dari atas ke bawah memakai
/// pusat efektif induk; kelompok saudara dipusatkan simetris berdasarkan
/// jumlah anak (anak tengah ganjil & anak tunggal berjangkar lurus di
/// bawah induk); jarak minimum antar-tetangga memakai lebar alokasi
/// subtree rekursif dengan basis gap yang sama, diselesaikan lewat
/// relaksasi dua arah. Lebar kartu tetap sehingga hasilnya deterministik
/// dan mudah diuji.
RoadmapLayout computeRoadmapLayout(
  List<List<PathNode>> layers,
  List<PathEdge> edges,
) {
  const double cardW = roadmapCardW;
  const double baseGap = 48;
  const double wideGap = 80;
  const double subtreeGap = 48;
  const double margin = 8;

  if (layers.isEmpty) {
    return const RoadmapLayout(centers: {}, width: 0, height: 0, layerTops: []);
  }

  final orderIndex = <int, int>{};
  var flatIdx = 0;
  for (final layer in layers) {
    for (final n in layer) {
      orderIndex[n.id] = flatIdx++;
    }
  }
  final incoming = <int, List<int>>{};
  final outgoing = <int, List<int>>{};
  for (final e in edges) {
    (incoming[e.toNodeId] ??= []).add(e.fromNodeId);
    (outgoing[e.fromNodeId] ??= []).add(e.toNodeId);
  }
  List<int> childrenOf(int id) {
    final s = <int>{...(outgoing[id] ?? const [])};
    final list = s.toList()
      ..sort((a, b) => (orderIndex[a] ?? 0).compareTo(orderIndex[b] ?? 0));
    return list;
  }

  double subtreeWidth(int id, Set<int> seen) {
    if (seen.contains(id)) return cardW;
    seen.add(id);
    final kids = childrenOf(id).where((k) => !seen.contains(k)).toList();
    if (kids.isEmpty) return cardW;
    var sum = subtreeGap * (kids.length - 1);
    for (final k in kids) {
      sum += subtreeWidth(k, seen);
    }
    return sum > cardW ? sum : cardW;
  }

  // Gap fleksibel per lapisan: lapisan yang memberi makan cabang direnggangkan.
  final layerGaps = <double>[];
  for (var li = 0; li < layers.length; li++) {
    final layer = layers[li];
    final targets = <int>{};
    var anyBranching = false;
    for (final n in layer) {
      final kids = childrenOf(n.id);
      targets.addAll(kids);
      if (kids.length > 1) anyBranching = true;
    }
    layerGaps.add(targets.length > layer.length || anyBranching ? wideGap : baseGap);
  }

  // Pusat awal: baris terpusat pada lebar lapisan terlebar.
  var w0 = 0.0;
  for (var li = 0; li < layers.length; li++) {
    final n = layers[li].length;
    final rowW = n * cardW + (n - 1) * layerGaps[li];
    if (rowW > w0) w0 = rowW;
  }
  final centers = <int, double>{};
  for (var li = 0; li < layers.length; li++) {
    final layer = layers[li];
    final rowW = layer.length * cardW + (layer.length - 1) * layerGaps[li];
    var x = (w0 - rowW) / 2 + cardW / 2;
    for (final n in layer) {
      centers[n.id] = x;
      x += cardW + layerGaps[li];
    }
  }

  // Berantai dari atas ke bawah: sesuaikan pusat ke induk efektifnya.
  for (var li = 0; li < layers.length; li++) {
    final layer = layers[li];
    final items = <_RoadmapItem>[
      for (final n in layer)
        _RoadmapItem(n, subtreeWidth(n.id, <int>{}), centers[n.id] ?? 0),
    ];
    if (items.isEmpty) continue;

    List<int> srcOf(PathNode n) {
      final s = <int>{...(incoming[n.id] ?? const [])};
      return s.toList();
    }

    final siblingGroups = <int, List<_RoadmapItem>>{};
    for (final it in items) {
      final s = srcOf(it.node);
      if (s.length == 1) {
        (siblingGroups[s.first] ??= []).add(it);
      }
    }

    for (final it in items) {
      final s = srcOf(it.node);
      if (s.isEmpty) continue;
      final srcCenters = <double>[
        for (final id in s)
          if (centers[id] != null) centers[id]!,
      ];
      if (srcCenters.isEmpty) continue;
      final avg = srcCenters.reduce((a, b) => a + b) / srcCenters.length;
      if (s.length == 1) {
        final grp = siblingGroups[s.first] ?? const <_RoadmapItem>[];
        if (grp.length > 1) {
          var step = subtreeGap;
          for (var i = 1; i < grp.length; i++) {
            final d = (grp[i].reqW + grp[i - 1].reqW) / 2 + subtreeGap;
            if (d > step) step = d;
          }
          final idx = grp.indexOf(it);
          it.desired = avg + (idx - (grp.length - 1) / 2) * step;
          if (grp.length.isOdd && idx == (grp.length - 1) ~/ 2) it.pinned = true;
          continue;
        }
        it.pinned = true;
      }
      it.desired = avg;
    }

    // Relaksasi dua arah berjangkar (basis gap = subtreeGap, sama dengan
    // perhitungan lebar subtree — tidak ada defisit sistematis).
    for (var pass = 0; pass < 80; pass++) {
      var moved = false;
      for (var i = 1; i < items.length; i++) {
        final prev = items[i - 1];
        final cur = items[i];
        final minC = (prev.reqW + cur.reqW) / 2 + subtreeGap;
        final deficit = minC - (cur.desired - prev.desired);
        if (deficit <= 0) continue;
        if (prev.pinned && !cur.pinned) {
          cur.desired += deficit;
        } else if (cur.pinned && !prev.pinned) {
          prev.desired -= deficit;
        } else if (prev.pinned && cur.pinned) {
          cur.desired += deficit;
        } else {
          prev.desired -= deficit / 2;
          cur.desired += deficit / 2;
        }
        moved = true;
      }
      if (!moved) break;
    }

    for (final it in items) {
      centers[it.node.id] = it.desired;
    }
  }

  // Normalisasi: semua pusat >= margin dari tepi kiri.
  var minX = double.infinity;
  var maxX = -double.infinity;
  for (final e in centers.entries) {
    if (e.value - cardW / 2 < minX) minX = e.value - cardW / 2;
    if (e.value + cardW / 2 > maxX) maxX = e.value + cardW / 2;
  }
  if (!minX.isFinite) {
    minX = 0;
    maxX = 0;
  }
  final offset = margin - minX;
  final normalized = <int, double>{
    for (final e in centers.entries) e.key: e.value + offset,
  };
  final height =
      margin * 2 + layers.length * roadmapCardH + (layers.length - 1) * roadmapLayerGap;
  return RoadmapLayout(
    centers: normalized,
    width: (maxX - minX) + margin * 2,
    height: height,
    layerTops: [
      for (var li = 0; li < layers.length; li++)
        margin + li * (roadmapCardH + roadmapLayerGap),
    ],
  );
}
