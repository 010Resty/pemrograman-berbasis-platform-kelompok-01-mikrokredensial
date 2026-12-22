import 'package:aristoteles_app/features/path/path_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PathDetailData.fromJson', () {
    test('memetakan path, nodes, edges, groups, options', () {
      final d = PathDetailData.fromJson({
        'path': {
          'id': 7,
          'slug': 'fullstack-web',
          'title': 'Fullstack Web',
          'status': 'published',
          'description': 'Jalur web',
          'coverImage': '/api/v1/files/3/content',
          'priceLabel': 'GRATIS',
          'priceNominal': 0,
          'version': 2,
        },
        'nodes': [
          {
            'id': 11,
            'pathId': 7,
            'courseId': 29,
            'nodeKey': 'html',
            'isStart': true,
            'isRequired': true,
            'position': 0,
          },
          {
            'id': 12,
            'pathId': 7,
            'courseId': 31,
            'nodeKey': 'js',
            'isStart': false,
            'isRequired': false,
            'position': 1,
          },
        ],
        'edges': [
          {
            'id': 21,
            'fromNodeId': 11,
            'toNodeId': 12,
            'kind': 'branch',
            'dependency': 'ANY',
            'branchGroupId': 5,
          },
        ],
        'groups': [
          {'id': 5, 'title': 'Pilih fokus', 'description': null},
        ],
        'options': [
          {
            'id': 31,
            'groupId': 5,
            'fromNodeId': 11,
            'entryNodeId': 12,
            'title': 'Frontend dulu',
            'position': 0,
          },
        ],
        'enrollmentCount': 4,
      });

      expect(d.summary.id, 7);
      expect(d.summary.title, 'Fullstack Web');
      expect(d.summary.isFree, isTrue);
      expect(d.nodes, hasLength(2));
      expect(d.nodes.first.isStart, isTrue);
      expect(d.nodes.last.isRequired, isFalse);
      expect(d.edges.single.kind, 'branch');
      expect(d.edges.single.dependency, 'ANY');
      expect(d.edges.single.branchGroupId, 5);
      expect(d.groups.single.title, 'Pilih fokus');
      expect(d.options.single.entryNodeId, 12);
      expect(d.enrollmentCount, 4);
    });

    test('payload kosong tidak melempar', () {
      final d = PathDetailData.fromJson({});
      expect(d.nodes, isEmpty);
      expect(d.summary.id, 0);
    });
  });

  group('PathAccess / PathProgressData', () {
    test('access memetakan enrollment + unlocked', () {
      final a = PathAccess.fromJson({
        'hasAccess': true,
        'enrollment': {'id': 9, 'status': 'active'},
        'unlockedCourseIds': [29, 30],
      });
      expect(a.hasAccess, isTrue);
      expect(a.enrollmentId, 9);
      expect(a.unlockedCourseIds, [29, 30]);
    });

    test('progress memetakan persen 0-100 ke 0-1 dan completed', () {
      final p = PathProgressData.fromJson({
        'enrollment': {'id': 9},
        'total': 4,
        'completed': 1,
        'percent': 25,
        'progresses': [
          {'nodeId': 11, 'courseId': 29, 'status': 'completed', 'progressPercent': 100},
          {'nodeId': 12, 'courseId': 31, 'status': 'active', 'progressPercent': 40},
        ],
        'selections': [
          {'optionId': 31, 'status': 'active'},
        ],
      });
      expect(p.percent, 0.25);
      expect(p.progresses.first.completed, isTrue);
      expect(p.progresses.last.completed, isFalse);
      expect(p.selectionOptionIds, [31]);
    });
  });

  group('MyPathEnrollment', () {
    test('isActive hanya untuk status active', () {
      expect(
          MyPathEnrollment.fromJson({'id': 1, 'pathId': 7, 'status': 'active'})
              .isActive,
          isTrue);
      expect(
          MyPathEnrollment.fromJson({'id': 2, 'pathId': 7, 'status': 'completed'})
              .isActive,
          isFalse);
    });
  });
}
