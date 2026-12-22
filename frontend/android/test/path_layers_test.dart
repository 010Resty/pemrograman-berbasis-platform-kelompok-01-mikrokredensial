import 'package:aristoteles_app/features/path/path_layers.dart';
import 'package:aristoteles_app/features/path/path_models.dart';
import 'package:flutter_test/flutter_test.dart';

PathNode _n(int id, int pos, {bool start = false}) => PathNode(
      id: id,
      pathId: 1,
      courseId: id * 10,
      nodeKey: 'n$id',
      isStart: start,
      position: pos,
    );

PathEdge _e(int id, int from, int to, {String kind = 'requires'}) =>
    PathEdge(
        id: id, fromNodeId: from, toNodeId: to, kind: kind);

void main() {
  group('computePathLayers', () {
    test('rantai lanjutan biasa menjadi satu lapisan per node', () {
      final nodes = [_n(3, 2), _n(1, 0, start: true), _n(2, 1)];
      final edges = [_e(1, 1, 2), _e(2, 2, 3)];
      final layers = computePathLayers(nodes, edges);
      expect(layers.map((l) => l.single.id).toList(), [1, 2, 3]);
    });

    test('cabang dari splitter berada di lapisan yang sama (urutan position)', () {
      final nodes = [
        _n(1, 0, start: true),
        _n(3, 2),
        _n(2, 1),
        _n(4, 3),
      ];
      final edges = [
        _e(1, 1, 2, kind: 'branch'),
        _e(2, 1, 3, kind: 'branch'),
        _e(3, 2, 4, kind: 'converge'),
        _e(4, 3, 4, kind: 'converge'),
      ];
      final layers = computePathLayers(nodes, edges);
      expect(layers.length, 3);
      expect(layers[1].map((n) => n.id).toList(), [2, 3]);
      expect(layers[2].single.id, 4);
    });

    test('jalur terpanjang menentukan lapisan (bukan BFS terpendek)', () {
      // 1->2->4 dan 1->3->4->5: node 4 di lapisan 2, node 5 di lapisan 3.
      final nodes = [
        _n(1, 0, start: true),
        _n(2, 1),
        _n(3, 1),
        _n(4, 2),
        _n(5, 3),
      ];
      final edges = [
        _e(1, 1, 2),
        _e(2, 1, 3),
        _e(3, 2, 4),
        _e(4, 3, 4),
        _e(5, 4, 5),
      ];
      final layers = computePathLayers(nodes, edges);
      expect(layers.map((l) => l.map((n) => n.id).toList()).toList(), [
        [1],
        [2, 3],
        [4],
        [5],
      ]);
    });

    test('node tak terjangkau dari start masuk lapisan 0', () {
      final nodes = [_n(1, 0, start: true), _n(9, 1)];
      final layers = computePathLayers(nodes, const []);
      expect(layers.first.map((n) => n.id).toList(), [1, 9]);
    });
  });

  group('pathNodeRole', () {
    test('start menang atas edge masuk lain', () {
      final node = _n(1, 0, start: true);
      expect(
          pathNodeRole(node, [_e(1, 9, 1, kind: 'branch')]),
          PathNodeRole.start);
    });

    test('branch-entry dan converge dari edge masuk', () {
      final node = _n(2, 1);
      expect(
          pathNodeRole(node, [_e(1, 1, 2, kind: 'branch')]),
          PathNodeRole.branchEntry);
      expect(
          pathNodeRole(node, [_e(1, 1, 2, kind: 'converge')]),
          PathNodeRole.converge);
      expect(
          pathNodeRole(node, [_e(1, 1, 2)]), PathNodeRole.plain);
    });
  });
}
