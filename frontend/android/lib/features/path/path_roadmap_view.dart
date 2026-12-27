import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import 'path_layers.dart';
import 'path_models.dart';

/// Status belajar satu course dalam Path (untuk warna + ikon node).
enum PathCourseState { done, open, locked, preview }

/// Peta roadmap Learning Path (paritas web `PathRoadmap` versi mobile):
/// posisi node dihitung analitik per node (`computeRoadmapLayout`) —
/// anak tunggal & anak tengah berjangkar lurus di bawah induknya,
/// subtree cabang menempati wilayahnya sendiri — lalu digambar dalam
/// satu kanvas dengan kurva kubik halus melekat dari tengah bawah node
/// sumber ke tengah atas node tujuan, berwarna per jenis relasi.
/// Kanvas yang lebih lebar dari layar digeser horizontal; tingginya
/// mengikuti seluruh lapisan (halaman yang digulir).
class PathRoadmapView extends StatelessWidget {
  const PathRoadmapView({
    super.key,
    required this.layers,
    required this.courseTitleOf,
    required this.stateOf,
    required this.onNodeTap,
    this.edges = const [],
    this.selectedCourseId,
    this.emptyText = 'Path ini belum punya isi.',
  });

  final List<List<PathNode>> layers;
  final List<PathEdge> edges;
  final String Function(int courseId) courseTitleOf;
  final PathCourseState Function(PathNode node) stateOf;
  final void Function(PathNode node) onNodeTap;
  final int? selectedCourseId;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (layers.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(child: Text(emptyText, style: AppText.caption)),
        ),
      );
    }
    final layout = computeRoadmapLayout(layers, edges);
    Widget stack() => SizedBox(
          width: layout.width,
          height: layout.height,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RoadmapPainter(
                    layers: layers,
                    edges: edges,
                    layout: layout,
                  ),
                ),
              ),
              for (var li = 0; li < layers.length; li++)
                for (final node in layers[li])
                  Positioned(
                    left: (layout.centers[node.id] ?? roadmapCardW / 2) -
                        roadmapCardW / 2,
                    top: layout.layerTops[li],
                    child: _node(node),
                  ),
            ],
          ),
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (layout.width <= constraints.maxWidth) {
          return Align(alignment: Alignment.topCenter, child: stack());
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: stack(),
        );
      },
    );
  }

  Widget _node(PathNode node) {
    final state = stateOf(node);
    final selected = selectedCourseId == node.courseId;
    final (bg, fg, icon, statusText) = switch (state) {
      PathCourseState.done => (
          AppColors.success,
          Colors.white,
          Icons.check_circle,
          'Selesai'
        ),
      PathCourseState.open => (
          AppColors.primary,
          Colors.white,
          Icons.play_circle_outline,
          'Terbuka'
        ),
      PathCourseState.locked => (
          AppColors.primarySoft,
          AppColors.muted,
          Icons.lock_outline,
          'Terkunci'
        ),
      PathCourseState.preview => (
          AppColors.primarySoft,
          AppColors.primary,
          Icons.route_outlined,
          'Pratinjau'
        ),
    };
    return Semantics(
      button: true,
      label:
          '${courseTitleOf(node.courseId)}. Status: $statusText${node.isRequired ? '. Wajib' : '. Opsional'}',
      child: InkWell(
        onTap: state == PathCourseState.locked
            ? null
            : () => onNodeTap(node),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: roadmapCardW,
          height: roadmapCardH,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: selected
                  ? Border.all(color: AppColors.ink, width: 2)
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  courseTitleOf(node.courseId),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700, color: fg),
                ),
                Text(statusText,
                    style: TextStyle(fontSize: 10, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kurva kubik halus per edge dari tengah bawah node sumber ke tengah
/// atas node tujuan, dengan kepala panah mengikuti tangen ujung kurva.
class _RoadmapPainter extends CustomPainter {
  _RoadmapPainter({
    required this.layers,
    required this.edges,
    required this.layout,
  });

  final List<List<PathNode>> layers;
  final List<PathEdge> edges;
  final RoadmapLayout layout;

  Color _colorFor(String kind) => switch (kind) {
        'branch' => const Color(0xFF8B5CF6),
        'converge' => AppColors.success,
        _ => AppColors.primary,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final layerOf = <int, int>{};
    for (var li = 0; li < layers.length; li++) {
      for (final n in layers[li]) {
        layerOf[n.id] = li;
      }
    }
    for (final e in edges) {
      final cx1 = layout.centers[e.fromNodeId];
      final cx2 = layout.centers[e.toNodeId];
      final lf = layerOf[e.fromNodeId];
      final lt = layerOf[e.toNodeId];
      if (cx1 == null || cx2 == null || lf == null || lt == null) continue;
      final y1 = layout.layerTops[lf] + roadmapCardH;
      final y2 = layout.layerTops[lt];
      final dy = y2 - y1;
      if (dy <= 0) continue;
      final bend = math.min(dy * 0.5, math.max(18.0, dy * 0.45));
      final p0 = Offset(cx1, y1);
      final p1 = Offset(cx1, y1 + bend);
      final p2 = Offset(cx2, y2 - bend);
      final p3 = Offset(cx2, y2);
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);
      final color = _colorFor(e.kind);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
      // Kepala panah sejajar tangen ujung kurva (arah p2 -> p3).
      final dir = p3 - p2;
      final len = dir.distance;
      if (len == 0) continue;
      final unit = dir / len;
      final perp = Offset(-unit.dy, unit.dx);
      const arrowLen = 9.0;
      const arrowHalf = 4.5;
      final tip = p3;
      final base = tip - unit * arrowLen;
      final arrow = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(base.dx + perp.dx * arrowHalf, base.dy + perp.dy * arrowHalf)
        ..lineTo(base.dx - perp.dx * arrowHalf, base.dy - perp.dy * arrowHalf)
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_RoadmapPainter old) =>
      old.edges != edges || old.layout != layout;
}
