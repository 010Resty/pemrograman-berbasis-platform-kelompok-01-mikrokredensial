import 'package:aristoteles_app/features/path/path_layers.dart';
import 'package:aristoteles_app/features/path/path_models.dart';
import 'package:flutter_test/flutter_test.dart';

PathNode node(int id, {bool start = false, int pos = 0}) => PathNode(
      id: id,
      pathId: 6,
      courseId: id,
      nodeKey: 'n$id',
      isStart: start,
      position: pos,
    );

PathEdge edge(int id, int from, int to, [String kind = 'requires']) =>
    PathEdge(id: id, fromNodeId: from, toNodeId: to, kind: kind);

void main() {
  group('computeRoadmapLayout', () {
    test('rantai tunggal: semua pusat lurus vertikal', () {
      final nodes = [node(1, start: true), node(2, pos: 1), node(3, pos: 2)];
      final edges = [edge(1, 1, 2), edge(2, 2, 3)];
      final layers = computePathLayers(nodes, edges);
      final layout = computeRoadmapLayout(layers, edges);
      expect(layout.centers[1], layout.centers[2]);
      expect(layout.centers[2], layout.centers[3]);
      expect(layout.width, greaterThan(roadmapCardW));
      expect(layout.height, greaterThan(roadmapCardH));
    });

    test('cabang ganjil: anak tengah tepat di bawah induk', () {
      final nodes = [
        node(1, start: true),
        node(2, pos: 1),
        node(3, pos: 2),
        node(4, pos: 3),
      ];
      final edges = [
        edge(1, 1, 2, 'branch'),
        edge(2, 1, 3, 'branch'),
        edge(3, 1, 4, 'branch'),
      ];
      final layout = computeRoadmapLayout(computePathLayers(nodes, edges), edges);
      expect(layout.centers[3], closeTo(layout.centers[1]!, 0.01));
      expect(layout.centers[2], lessThan(layout.centers[3]!));
      expect(layout.centers[4], greaterThan(layout.centers[3]!));
    });

    test('anak tunggal dari cabang tengah lurus di bawah induknya', () {
      // 1 -> [2,3,4] cabang; 3 (tengah) -> 5 lanjutan tunggal.
      final nodes = [
        node(1, start: true),
        node(2, pos: 1),
        node(3, pos: 2),
        node(4, pos: 3),
        node(5, pos: 4),
      ];
      final edges = [
        edge(1, 1, 2, 'branch'),
        edge(2, 1, 3, 'branch'),
        edge(3, 1, 4, 'branch'),
        edge(4, 3, 5),
      ];
      final layout = computeRoadmapLayout(computePathLayers(nodes, edges), edges);
      // Node 5 satu-satunya di lapisannya: pusatnya lurus di bawah induk (3).
      expect(layout.centers[5], closeTo(layout.centers[3]!, 0.01));
    });

    test('cabang bertingkat: induk di tengah kelompok anaknya', () {
      // 1 -> [2(A), 3(B)] cabang; 2 -> [4,5] cabang lagi.
      final nodes = [
        node(1, start: true),
        node(2, pos: 1),
        node(3, pos: 2),
        node(4, pos: 3),
        node(5, pos: 4),
      ];
      final edges = [
        edge(1, 1, 2, 'branch'),
        edge(2, 1, 3, 'branch'),
        edge(3, 2, 4, 'branch'),
        edge(4, 2, 5, 'branch'),
      ];
      final layout = computeRoadmapLayout(computePathLayers(nodes, edges), edges);
      final mid = (layout.centers[4]! + layout.centers[5]!) / 2;
      expect(layout.centers[2], closeTo(mid, 1.0));
    });
  });
}
