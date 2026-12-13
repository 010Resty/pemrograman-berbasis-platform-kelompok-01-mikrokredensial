import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:aristoteles_app/core/api_client.dart';
import 'package:aristoteles_app/core/auth_api.dart';

/// Kontrak login UNIRA (SIMAT) dengan HTTP mock (tanpa backend).
/// Backend menukar NIM+password ke token UNIRA server-side lalu
/// menerbitkan AuthPayload biasa — bentuknya identik login email.
ApiClient mockUniraClient(
    Map<String, Object?> Function(Uri url, String? body) handler) {
  return ApiClient(
    baseUrl: 'http://uji.invalid/api/v1',
    httpClient: MockClient((req) async {
      final result = handler(req.url, req.body.isEmpty ? null : req.body);
      return http.Response(jsonEncode(result['json']), result['code'] as int,
          headers: {'content-type': 'application/json'});
    }),
  );
}

Map<String, Object?> ok(Object? data) =>
    {'status': 'success', 'message': 'Login berhasil', 'data': data};

Object? uniraPayload() => {
      'message': 'Login berhasil',
      'accessToken': 'atk-123',
      'refreshToken': 'rtk-456',
      'user': {
        'id': 22,
        'name': 'Nama Mahasiswa',
        'username': '2024520011',
        'email': 'mhs@example.ac.id',
        'role': 'student',
        'avatarUrl': '/api/v1/auth/unira/photo/22',
      },
    };

void main() {
  group('kontrak login UNIRA', () {
    test('kirim username+password, parse sesi + foto proxy', () async {
      String? seenPath;
      Map<String, Object?>? seenBody;
      final api = AuthApi(mockUniraClient((url, body) {
        seenPath = url.path;
        seenBody = body == null
            ? null
            : (jsonDecode(body) as Map).cast<String, Object?>();
        return {'code': 200, 'json': ok(uniraPayload())};
      }));
      final payload =
          await api.loginUnira(username: '2024520011', password: 'rahasia');
      expect(seenPath, '/api/v1/auth/unira/login');
      expect(seenBody?['username'], '2024520011');
      expect(seenBody?['password'], 'rahasia');
      expect(payload.accessToken, 'atk-123');
      expect(payload.user.username, '2024520011');
      expect(payload.user.role.name, 'student');
      expect(payload.user.avatarUrl, '/api/v1/auth/unira/photo/22');
    });

    test('kredensial salah: 401 dengan pesan backend', () async {
      final api = AuthApi(mockUniraClient((url, body) {
        return {
          'code': 401,
          'json': {
            'status': 'error',
            'message': 'NIM atau password SIMAT tidak valid',
            'data': null,
          },
        };
      }));
      expect(
        () => api.loginUnira(username: '2024520011', password: 'salah'),
        throwsA(isA<ApiException>().having(
            (e) => e.message, 'message', 'NIM atau password SIMAT tidak valid')),
      );
    });
  });
}
