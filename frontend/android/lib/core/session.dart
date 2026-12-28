import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';
import 'auth_api.dart';
import 'models.dart';
import 'offline_cache.dart';

/// Sesi aplikasi: access token di memori, refresh token di secure storage.
/// Login-first: tidak ada sesi valid = wajib ke halaman login.
class SessionManager extends ChangeNotifier {
  SessionManager({required AuthApi authApi, FlutterSecureStorage? storage})
      : _auth = authApi,
        _storage = storage ?? const FlutterSecureStorage();

  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _kUser = 'session_user';

  final AuthApi _auth;
  final FlutterSecureStorage _storage;

  String? _accessToken;
  AppUser? _user;
  bool _ready = false;
  bool _busy = false;

  bool get ready => _ready;
  bool get busy => _busy;
  bool get loggedIn => _user != null && _accessToken != null;
  AppUser? get user => _user;
  String? get accessToken => _accessToken;

  void _setBusy(bool v) {
    _busy = v;
    notifyListeners();
  }

  /// Dipanggil sekali saat splash: coba hidupkan sesi dari refresh token.
  /// Gagal = tetap loggedOut (pengguna diarahkan ke login).
  Future<void> bootstrap() async {
    _setBusy(true);
    try {
      final refresh = await _storage.read(key: _kRefresh);
      if (refresh == null || refresh.isEmpty) return;
      final payload = await _auth.refresh(refresh);
      await _applyPayload(payload);
    } on ApiException {
      await clear();
    } finally {
      _ready = true;
      _setBusy(false);
    }
  }

  Future<void> login(
      {required String email, required String password, bool rememberMe = true}) async {
    _setBusy(true);
    try {
      final payload = await _auth.login(email: email.trim(), password: password);
      await _applyPayload(payload, persist: rememberMe);
    } finally {
      _setBusy(false);
    }
  }

  /// Login with UNIRA (SIMAT): NIM + password kampus via backend
  /// (tanpa memanggil api.unira.ac.id dari aplikasi).
  /// Sesi yang diterbitkan identik dengan login email.
  Future<void> loginWithUnira(
      {required String username, required String password, bool rememberMe = true}) async {
    _setBusy(true);
    try {
      final payload =
          await _auth.loginUnira(username: username.trim(), password: password);
      await _applyPayload(payload, persist: rememberMe);
    } finally {
      _setBusy(false);
    }
  }

  /// Terapkan pasangan sesi yang sudah ada (mis. hasil verifikasi OTP).
  Future<void> loginWithPayload(AuthPayload payload,
      {bool rememberMe = true}) async {
    _setBusy(true);
    try {
      await _applyPayload(payload, persist: rememberMe);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> logout({bool allDevices = false}) async {
    final refresh = await _storage.read(key: _kRefresh);
    try {
      if (allDevices) {
        await _auth.logout();
      } else if (refresh != null) {
        await _auth.logout(refreshToken: refresh);
      }
    } on ApiException {
      // Logout lokal tetap jalan walau server gagal dihubungi.
    }
    await clear();
  }

  /// Paksa rotasi manual (dipakai bila API mengembalikan 401).
  /// Single-flight: N pemanggil bersamaan berbagi satu POST /auth/refresh —
  /// WAJIB karena refresh token sekali pakai (dua pakai = seluruh sesi dicabut).
  Future<bool>? _refreshFuture;

  Future<bool> refreshNow() {
    final running = _refreshFuture;
    if (running != null) return running;
    final fut = _doRefresh();
    _refreshFuture = fut;
    fut.whenComplete(() {
      if (identical(_refreshFuture, fut)) _refreshFuture = null;
    });
    return fut;
  }

  Future<bool> _doRefresh() async {
    final refresh = await _storage.read(key: _kRefresh);
    if (refresh == null || refresh.isEmpty) {
      await clear();
      return false;
    }
    try {
      final payload = await _auth.refresh(refresh);
      await _applyPayload(payload);
      return true;
    } on ApiException {
      await clear();
      return false;
    }
  }

  /// Terapkan pasangan sesi. `persist=false` ("Ingat Saya" mati) berarti
  /// token hanya di memori — aplikasi lupa sesi setelah ditutup.
  Future<void> _applyPayload(AuthPayload payload, {bool persist = true}) async {
    _accessToken = payload.accessToken;
    _user = payload.user;
    if (persist) {
      if (payload.refreshToken != null && payload.refreshToken!.isNotEmpty) {
        await _storage.write(key: _kRefresh, value: payload.refreshToken);
      }
      await _storage.write(key: _kUser, value: jsonEncode(payload.user.toJson()));
    }
    notifyListeners();
  }

  Future<void> clear() async {
    _accessToken = null;
    _user = null;
    // Cache offline berisi cuplikan data akun ini — wajib dibersihkan di
    // semua jalur keluar sesi (termasuk 401 paksa), bukan hanya logout manual.
    await OfflineCache().clearAll();
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
    await _storage.delete(key: _kUser);
    notifyListeners();
  }
}
