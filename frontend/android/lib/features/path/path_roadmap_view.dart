import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import 'path_models.dart';

/// Status belajar satu course dalam Path (untuk warna + ikon node).
enum PathCourseState { done, open, locked, preview }

/// Peta roadmap Learning Path untuk peserta (paritas web `PathRoadmap`
/// versi mobile): baris per lapisan (computePathLayers), cabang tampil
/// menyamping dalam satu baris yang bisa digeser horizontal, antar-baris
/// dihubungkan garis vertikal berpanah. Node adalah kotak berisi nama
/// course + status non-warna (ikon + label kecil).
class PathRoadmapView extends StatelessWidget {
  const PathRoadmapView({
    super.key,
    required this.layers,
    required this.courseTitleOf,
    required this.stateOf,
    required this.onNodeTap,
    this.selectedCourseId,
    this.emptyText = 'Path ini belum punya isi.',
  });

  final List<List<PathNode>> layers;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var li = 0; li < layers.length; li++) ...[
          if (li > 0) const _Connector(),
          _layerRow(layers[li]),
        ],
      ],
    );
  }

  Widget _layerRow(List<PathNode> layer) {
    if (layer.length == 1) {
      return Center(child: _node(layer.first));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < layer.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.md),
            _node(layer[i]),
          ],
        ],
      ),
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
        child: Container(
          constraints: const BoxConstraints(minWidth: 128, maxWidth: 210),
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
    );
  }
}

/// Garis penghubung antar-lapisan: garis vertikal + panah bawah.
class _Connector extends StatelessWidget {
  const _Connector();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          SizedBox(
            height: 18,
            child: VerticalDivider(
              width: 2,
              thickness: 2,
              color: AppColors.primary,
            ),
          ),
          Icon(Icons.arrow_drop_down, size: 18, color: AppColors.primary),
        ],
      ),
    );
  }
}
