import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:aristoteles_app/core/api_client.dart';
import 'package:aristoteles_app/features/promo/promo_api.dart';

/// Uji parsing promo (HTTP mock, tanpa backend).
ApiClient mockClient(Map<String, Object?> Function(Uri url) handler) {
  return ApiClient(
    baseUrl: 'http://uji.invalid/api/v1',
    httpClient: MockClient((req) async {
      final result = handler(req.url);
      return http.Response(jsonEncode(result['json']), result['code'] as int,
          headers: {'content-type': 'application/json'});
    }),
  );
}

Map<String, Object?> ok(Object? data) =>
    {'status': 'success', 'message': 'ok', 'data': data};

void main() {
  group('promo', () {
    test('list: kampanye aktif + kursus', () async {
      final api = PromoApi(mockClient((url) {
        expect(url.path, endsWith('/promos'));
        return {
          'code': 200,
          'json': ok([
            {
              'slug': 'flash-sale',
              'title': 'Flash Sale',
              'badgeLabel': 'Hemat 20%',
              'type': 'diskon',
              'discountPercent': 20,
              'endsAt': '2026-12-31T00:00:00Z',
              'courses': [
                {
                  'courseId': 1,
                  'title': 'Web Dasar',
                  'priceNominal': 200000,
                  'priceLabel': 'Rp200.000',
                  'discountPercent': 20,
                  'promoPrice': 160000,
                }
              ],
            }
          ]),
        };
      }));
      final rows = await api.list();
      expect(rows, hasLength(1));
      expect(rows.single.slug, 'flash-sale');
      expect(rows.single.typeLabel, 'Diskon');
      expect(rows.single.courses.single.promoPrice, 160000);
    });

    test('list kosong saat backend gagal (tanpa throw)', () async {
      final api = PromoApi(mockClient((url) {
        return {
          'code': 500,
          'json': {
            'status': 'error',
            'message': 'rusak',
            'data': null
          },
        };
      }));
      expect(await api.list(), isEmpty);
    });

    test('detail patungan: anggota + iuran terurai', () {
      final g = PatunganGroupDetail.fromJson({
        'id': 7,
        'code': 'PTG-7',
        'status': 'pending',
        'course': {'id': 5, 'title': 'Web Dasar', 'priceLabel': 'Rp300.000'},
        'campaign': {'slug': 'patungan-akhir-tahun', 'title': 'Patungan Akurat'},
        'memberCount': 3,
        'priceNominal': 300000,
        'paidCount': 1,
        'createdBy': 11,
        'expiresAt': '2026-12-30T00:00:00Z',
        'locked': true,
        'members': [
          {
            'userId': 11,
            'username': 'andi',
            'name': 'Andi',
            'position': 0,
            'inviteStatus': 'accepted',
            'shareAmount': 100000,
            'paymentStatus': 'diverifikasi',
            'paidAt': '2026-12-27T00:00:00Z',
            'isCreator': true,
          },
          {
            'userId': 12,
            'username': 'budi',
            'name': 'Budi',
            'position': 1,
            'inviteStatus': 'pending',
            'shareAmount': 100000,
            'paymentStatus': 'unpaid',
            'paidAt': null,
            'isCreator': false,
          },
        ],
      });
      expect(g.code, 'PTG-7');
      expect(g.locked, isTrue);
      expect(g.campaignTitle, 'Patungan Akurat');
      expect(g.members, hasLength(2));
      expect(g.members.first.isCreator, isTrue);
      expect(g.members.last.inviteStatus, 'pending');
      expect(g.members.last.shareAmount, 100000);
    });

    test('validate ready: shares, creatorShare, total dari server', () {
      final r = ValidateMembersResult.fromJson({
        'ready': true,
        'members': [
          {'username': 'budi', 'exists': true, 'displayName': 'Budi'},
        ],
        'creatorShare': 100000,
        'shares': {'budi': 100000},
        'total': 300000,
        'memberCount': 3,
        'course': {
          'id': 5,
          'title': 'Web Dasar',
          'priceLabel': 'Rp300.000',
          'priceNominal': 300000,
          'effectivePrice': 270000,
          'patunganPrice': 300000,
        },
        'campaign': {'slug': 'ptg', 'title': 'Patungan'},
      });
      expect(r.ready, isTrue);
      expect(r.creatorShare, 100000);
      expect(r.shares['budi'], 100000);
      expect(r.course?.patunganPrice, 300000);
      expect(r.members.single.exists, isTrue);
    });

    test('validate tidak ready: error code/message terurai', () {
      final r = ValidateMembersResult.fromJson({
        'ready': false,
        'members': [
          {'username': 'hantu', 'exists': false, 'displayName': null},
        ],
        'error': {'code': 'USER_NOT_FOUND', 'message': 'belum terdaftar'},
      });
      expect(r.ready, isFalse);
      expect(r.errorCode, 'USER_NOT_FOUND');
      expect(r.members.single.exists, isFalse);
    });

    test('ringkasan grup saya terurai', () {
      final s = PatunganGroupSummary.fromJson({
        'id': 7,
        'code': 'PTG-7',
        'status': 'pending',
        'memberCount': 3,
        'priceNominal': 300000,
        'paidCount': 1,
        'inviteStatus': 'pending',
        'myPaymentStatus': 'unpaid',
        'myShare': 100000,
        'expiresAt': null,
        'createdAt': '2026-12-27T00:00:00Z',
        'completedAt': null,
        'courseId': 5,
        'courseTitle': 'Web Dasar',
        'coursePriceLabel': 'Rp300.000',
      });
      expect(s.inviteStatus, 'pending');
      expect(s.myShare, 100000);
      expect(s.courseTitle, 'Web Dasar');
    });

    test('batas anggota mengikuti backend/web (2–15)', () {
      expect(patunganMinAnggota, 2);
      expect(patunganMaxAnggota, 15);
    });

    test('createSharePayment mengirim patunganGroupId TANPA gateway',
        () async {
      String? capturedPath;
      Object? capturedBody;
      final client = ApiClient(
        baseUrl: 'http://uji.invalid/api/v1',
        httpClient: MockClient((req) async {
          capturedPath = req.url.path;
          capturedBody = jsonDecode(req.body);
          return http.Response(
            jsonEncode(ok({
              'id': 99,
              'invoice': 'INV-PTG',
              'courseId': 5,
              'status': 'menunggu',
              'amountExpected': 100000,
              'gateway': 'manual',
            })),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final payment = await PatunganApi(client).createSharePayment(5, 7);
      expect(capturedPath, endsWith('/courses/5/payments'));
      expect(capturedBody, {'patunganGroupId': 7});
      expect((capturedBody as Map).containsKey('gateway'), isFalse);
      expect(payment.amountExpected, 100000);
      expect(payment.isPending, isTrue);
    });

    test('validate memakai endpoint + body web', () async {
      String? capturedPath;
      Object? capturedBody;
      final client = ApiClient(
        baseUrl: 'http://uji.invalid/api/v1',
        httpClient: MockClient((req) async {
          capturedPath = req.url.path;
          capturedBody = jsonDecode(req.body);
          return http.Response(
            jsonEncode(ok({
              'ready': false,
              'members': [],
              'error': {'code': 'COURSE_NOT_ELIGIBLE', 'message': 'x'},
            })),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final r = await PatunganApi(client).validate(5, ['budi']);
      expect(capturedPath, endsWith('/patungan/members/validate'));
      expect(capturedBody, {
        'courseId': 5,
        'usernames': ['budi'],
      });
      expect(r.errorCode, 'COURSE_NOT_ELIGIBLE');
    });

    test('detail: 404 → null', () async {
      final api = PromoApi(mockClient((url) {
        return {
          'code': 404,
          'json': {
            'status': 'error',
            'message': 'tidak ada',
            'code': 'CODE_NOT_FOUND',
            'data': null
          },
        };
      }));
      expect(await api.detail('hilang'), isNull);
    });
  });
}
