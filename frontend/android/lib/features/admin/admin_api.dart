import '../../core/api_client.dart';

class AdminOverview {
  AdminOverview({
    required this.totalStudents,
    required this.totalTeachers,
    required this.totalCourses,
    required this.totalCertificates,
  });

  final int totalStudents;
  final int totalTeachers;
  final int totalCourses;
  final int totalCertificates;

  factory AdminOverview.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminOverview(
      totalStudents: asInt(m['totalStudents']),
      totalTeachers: asInt(m['totalTeachers']),
      totalCourses: asInt(m['totalCourses']),
      totalCertificates: asInt(m['totalCertificates']),
    );
  }
}

class AdminUser {
  AdminUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.isActive,
    this.avatarUrl,
    this.coverUrl,
    this.expertise,
    this.createdAt,
    this.enrollmentCount = 0,
    this.certificateCount = 0,
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final bool isActive;
  /// Relatif backend (/api/v1/files/:id/content) atau null; publik.
  final String? avatarUrl;
  final String? coverUrl;

  /// Keahlian (web `AdminUser.expertise`); hanya terisi bila diisi admin.
  final String? expertise;
  final String? createdAt;

  /// Hitungan detail (`AdminUserDetail` web); 0 pada baris daftar.
  final int enrollmentCount;
  final int certificateCount;

  factory AdminUser.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminUser(
      id: asId(m['id']),
      name: '${m['name'] ?? ''}',
      email: '${m['email'] ?? ''}',
      role: '${m['role'] ?? ''}',
      isActive: m['isActive'] != false,
      avatarUrl: m['avatarUrl'] as String?,
      coverUrl: m['coverUrl'] as String?,
      expertise: m['expertise'] as String?,
      createdAt: m['createdAt'] as String?,
      enrollmentCount: asId(m['enrollmentCount']),
      certificateCount: asId(m['certificateCount']),
    );
  }
}

class AdminInvitation {
  AdminInvitation({
    required this.id,
    required this.email,
    required this.status,
    this.inviteUrl,
    this.token,
    this.name,
    this.note,
    this.expiresAt,
    this.createdAt,
    this.emailSent,
  });

  final int id;
  final String email;
  final String status;
  final String? inviteUrl;
  final String? token;
  final String? name;
  final String? note;
  final String? expiresAt;
  final String? createdAt;

  /// Hanya pada respons buat/terbit-ulang; null pada baris daftar.
  final bool? emailSent;

  factory AdminInvitation.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminInvitation(
      id: asId(m['id']),
      email: '${m['email'] ?? ''}',
      status: '${m['status'] ?? ''}',
      inviteUrl: m['inviteUrl'] as String?,
      token: m['token'] as String?,
      name: m['name'] as String?,
      note: m['note'] as String?,
      expiresAt: m['expiresAt'] as String?,
      createdAt: m['createdAt'] as String?,
      emailSent: m['emailSent'] is bool ? m['emailSent'] as bool : null,
    );
  }
}

class AdminVoucher {
  AdminVoucher({
    required this.code,
    required this.courseId,
    required this.kind,
    required this.status,
    this.courseTitle,
    this.maxUses = 1,
    this.usedCount = 0,
    this.remaining,
    this.assignedUserId,
    this.assignedEmail,
    this.expiresAt,
    this.discountType,
    this.discountValue,
    this.redemptions = const [],
    this.redemptionCount = 0,
  });

  final String code;
  final int courseId;
  final String kind;
  final String status;
  final String? courseTitle;
  final int maxUses;
  final int usedCount;
  final int? remaining;
  final int? assignedUserId;
  final String? assignedEmail;
  final String? expiresAt;

  /// Hanya untuk jenis diskon (`percent`/`nominal`, cermin web K-03 opsi A).
  final String? discountType;
  final int? discountValue;

  /// Riwayat penukaran; hanya terisi pada detail (`GET /admin/vouchers/:code`).
  final List<VoucherRedemption> redemptions;
  final int redemptionCount;

  factory AdminVoucher.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    int? asIntN(Object? v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));
    final reds = m['redemptions'];
    final parsedReds = reds is List
        ? reds.map(VoucherRedemption.fromJson).toList()
        : const <VoucherRedemption>[];
    return AdminVoucher(
      code: '${m['code'] ?? ''}',
      courseId: asId(m['courseId']),
      kind: '${m['kind'] ?? ''}',
      status: '${m['status'] ?? ''}',
      courseTitle: m['courseTitle'] as String?,
      maxUses: m['maxUses'] == null ? 1 : asId(m['maxUses']),
      usedCount: asId(m['usedCount']),
      remaining: asIntN(m['remaining']),
      assignedUserId: asIntN(m['assignedUserId']),
      assignedEmail: m['assignedEmail'] as String?,
      expiresAt: m['expiresAt'] as String?,
      discountType: m['discountType'] as String?,
      discountValue: asIntN(m['discountValue']),
      redemptions: parsedReds,
      redemptionCount: m['redemptionCount'] == null
          ? parsedReds.length
          : asId(m['redemptionCount']),
    );
  }
}

/// Satu penukaran voucher (cermin web `VoucherRedemption`).
class VoucherRedemption {
  VoucherRedemption({
    required this.id,
    this.userId = 0,
    this.userEmail = '',
    this.userName = '',
    this.courseId = 0,
    this.redeemedAt = '',
  });

  final int id;
  final int userId;
  final String userEmail;
  final String userName;
  final int courseId;
  final String redeemedAt;

  factory VoucherRedemption.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return VoucherRedemption(
      id: asId(m['id']),
      userId: asId(m['userId']),
      userEmail: '${m['userEmail'] ?? ''}',
      userName: '${m['userName'] ?? ''}',
      courseId: asId(m['courseId']),
      redeemedAt: '${m['redeemedAt'] ?? ''}',
    );
  }
}

/// Statistik voucher dari server (`GET /admin/vouchers/stats`, cermin web
/// `fetchVoucherCounts`): total/aktif/habis/kedaluarsa/batal.
class AdminVoucherStats {
  AdminVoucherStats({
    required this.total,
    required this.aktif,
    required this.habis,
    required this.kedaluarsa,
    required this.batal,
  });

  final int total;
  final int aktif;
  final int habis;
  final int kedaluarsa;
  final int batal;

  factory AdminVoucherStats.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminVoucherStats(
      total: asId(m['total']),
      aktif: asId(m['aktif'] ?? m['active']),
      habis: asId(m['habis'] ?? m['redeemed']),
      kedaluarsa: asId(m['kedaluarsa'] ?? m['expired']),
      batal: asId(m['batal'] ?? m['revoked']),
    );
  }
}

/// Pilihan kursus ringkas untuk pemilih admin (voucher, promo, grant).
/// `createdBy` dipakai menyaring kursus buatan seorang instruktur (web
/// `fetchAdminCourses` lalu saring `createdBy`).
class AdminCourseOption {
  AdminCourseOption({
    required this.id,
    required this.title,
    this.status,
    this.category,
    this.createdBy,
    this.priceNominal = 0,
  });

  final int id;
  final String title;
  final String? status;
  final String? category;
  final int? createdBy;
  final int priceNominal;

  factory AdminCourseOption.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    int? asIntN(Object? v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));
    return AdminCourseOption(
      id: asId(m['id']),
      title: '${m['title'] ?? ''}',
      status: m['status'] as String?,
      category: m['category'] as String?,
      createdBy: asIntN(m['createdBy']),
      priceNominal: asId(m['priceNominal']),
    );
  }
}

class AdminPaymentRow {
  AdminPaymentRow({
    required this.id,
    required this.userName,
    required this.courseTitle,
    required this.invoice,
    required this.status,
    required this.amountExpected,
    this.rejectReason,
  });

  final int id;
  final String userName;
  final String courseTitle;
  final String invoice;
  final String status;
  final int amountExpected;
  final String? rejectReason;

  factory AdminPaymentRow.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminPaymentRow(
      id: asId(m['id']),
      userName: '${m['userName'] ?? m['user_name'] ?? ''}',
      courseTitle: '${m['courseTitle'] ?? ''}',
      invoice: '${m['invoice'] ?? ''}',
      status: '${m['status'] ?? ''}',
      amountExpected: asInt(m['amountExpected']),
      rejectReason: m['rejectReason'] as String?,
    );
  }
}

class AdminApi {
  AdminApi(this._api);

  final ApiClient _api;

  Future<AdminOverview> overview() {
    return _api.get<AdminOverview>(
      '/admin/overview',
      AdminOverview.fromJson,
    );
  }

  Future<List<AdminUser>> users({String role = 'student', int limit = 50}) async {
    final data = await _api.get<List<Object?>>(
      '/admin/users?role=$role&limit=$limit',
      apiList,
    );
    return data.map(AdminUser.fromJson).toList();
  }

  /// Detail satu pengguna (`GET /admin/users/:id`, cermin web
  /// `fetchAdminUser`): identitas + enrollmentCount/certificateCount.
  Future<AdminUser> userDetail(int id) {
    return _api.get<AdminUser>('/admin/users/$id', AdminUser.fromJson);
  }

  /// Ubah pengguna (`PATCH /admin/users/:id` {name?,email?,expertise?,isActive?},
  /// cermin web `updateAdminUser`). Peran TIDAK termasuk: backend tidak
  /// menerima field role pada PATCH ini.
  Future<AdminUser> updateUser(int id, Map<String, Object?> input) {
    return _api.patch<AdminUser>(
      '/admin/users/$id',
      body: input,
      fromData: AdminUser.fromJson,
    );
  }

  /// Aktif/nonaktifkan akun (`PATCH /admin/users/:id` {isActive}).
  Future<AdminUser> setUserActive(int id, bool isActive) {
    return _api.patch<AdminUser>(
      '/admin/users/$id',
      body: {'isActive': isActive},
      fromData: AdminUser.fromJson,
    );
  }

  /// Beri akses kursus manual (`POST /admin/courses/:id/grants`
  /// {userId|email, reason 5–500}) — kontrak §5, tidak dipakai halaman
  /// peserta/instruktur web.
  Future<void> grantEnrollment(int courseId,
      {int? userId, String? email, required String reason}) async {
    await _api.post<Object?>(
      '/admin/courses/$courseId/grants',
      body: {
        'userId': ?userId,
        'email': ?email,
        'reason': reason,
      },
      fromData: (_) => null,
    );
  }

  /// Cabut akses kursus manual (`POST /admin/courses/:id/grants/:userId/revoke`
  /// {reason 5–500}) — kontrak §5.
  Future<void> revokeEnrollment(int courseId, int userId,
      {required String reason}) async {
    await _api.post<Object?>(
      '/admin/courses/$courseId/grants/$userId/revoke',
      body: {'reason': reason},
      fromData: (_) => null,
    );
  }

  /// Seluruh kursus untuk pemilih admin (`GET /instructor/courses`, admin
  /// melihat semua; cermin web `fetchAdminCourses`).
  Future<List<AdminCourseOption>> adminCourses({int limit = 100}) async {
    final data = await _api.get<List<Object?>>(
      '/instructor/courses?limit=$limit&sort=newest',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>();
        return apiList(m?['courses'] ?? json);
      },
    );
    return data.map(AdminCourseOption.fromJson).toList();
  }

  Future<List<AdminInvitation>> invitations({String? status}) async {
    final q = status == null
        ? ''
        : '?status=${Uri.encodeQueryComponent(status)}';
    final data = await _api.get<List<Object?>>(
      '/admin/invitations$q',
      apiList,
    );
    return data.map(AdminInvitation.fromJson).toList();
  }

  /// Gabung respons buat/terbit-ulang: token/inviteUrl/emailSent boleh di
  /// tingkat atas, data undangan boleh terbungkus `invitation`.
  AdminInvitation _invitationResult(Object? data) {
    final m = (data as Map?)?.cast<String, Object?>();
    final inv = m?['invitation'];
    if (inv is Map) {
      final merged = <String, Object?>{
        ...inv.cast<String, Object?>(),
        for (final e in (m ?? const <String, Object?>{}).entries)
          if (e.key != 'invitation') e.key: e.value,
      };
      return AdminInvitation.fromJson(merged);
    }
    return AdminInvitation.fromJson(data);
  }

  Future<AdminInvitation> createInvitation(
      {required String email,
      String? name,
      String? note,
      int? expiresInDays}) async {
    final body = <String, Object?>{'email': email};
    if (name != null && name.isNotEmpty) body['name'] = name;
    if (note != null && note.isNotEmpty) body['note'] = note;
    if (expiresInDays != null) body['expiresInDays'] = expiresInDays;
    final data = await _api.post<Object?>(
      '/admin/invitations',
      body: body,
      fromData: (json) => json,
    );
    return _invitationResult(data);
  }

  /// Cabut undangan (`POST /admin/invitations/:id/revoke` {reason? ≤500}).
  Future<void> revokeInvitation(int id, {String? reason}) async {
    await _api.post<Object?>(
      '/admin/invitations/$id/revoke',
      body: reason != null && reason.trim().isNotEmpty
          ? {'reason': reason.trim().substring(
              0, reason.trim().length > 500 ? 500 : reason.trim().length)}
          : <String, Object?>{},
      fromData: (_) => null,
    );
  }

  /// Terbitkan ulang undangan (`POST /admin/invitations/:id/reissue`):
  /// token baru sekali-tampil, token lama hangus, berlaku 7 hari baru.
  Future<AdminInvitation> reissueInvitation(int id) async {
    final data = await _api.post<Object?>(
      '/admin/invitations/$id/reissue',
      body: <String, Object?>{},
      fromData: (json) => json,
    );
    return _invitationResult(data);
  }

  Future<List<AdminVoucher>> vouchers({int limit = 50}) async {
    final page = await vouchersPage(limit: limit);
    return page.items;
  }

  /// Daftar voucher berpaginasi (`GET /admin/vouchers`, respons
  /// `{items,total}`; cermin web `fetchVouchers`).
  Future<({List<AdminVoucher> items, int total})> vouchersPage({
    int? courseId,
    String? status,
    String? kind,
    String? q,
    int limit = 50,
    int page = 1,
  }) async {
    final params = <String>['limit=$limit', 'page=$page'];
    if (courseId != null) params.add('courseId=$courseId');
    if (status != null) params.add('status=${Uri.encodeQueryComponent(status)}');
    if (kind != null) params.add('kind=${Uri.encodeQueryComponent(kind)}');
    if (q != null && q.trim().isNotEmpty) {
      params.add('q=${Uri.encodeQueryComponent(q.trim())}');
    }
    final data = await _api.get<Map<String, Object?>>(
      '/admin/vouchers?${params.join('&')}',
      (json) => _asMap(json),
    );
    final items = data['items'];
    return (
      items: items is List
          ? items.map(AdminVoucher.fromJson).toList()
          : <AdminVoucher>[],
      total: _asInt(data['total']),
    );
  }

  /// Statistik voucher (`GET /admin/vouchers/stats`).
  Future<AdminVoucherStats> voucherStats(
      {int? courseId, String? kind, String? q}) async {
    final params = <String>[];
    if (courseId != null) params.add('courseId=$courseId');
    if (kind != null) params.add('kind=${Uri.encodeQueryComponent(kind)}');
    if (q != null && q.trim().isNotEmpty) {
      params.add('q=${Uri.encodeQueryComponent(q.trim())}');
    }
    final qs = params.isEmpty ? '' : '?${params.join('&')}';
    return _api.get<AdminVoucherStats>(
      '/admin/vouchers/stats$qs',
      AdminVoucherStats.fromJson,
    );
  }

  /// Buat voucher (`POST /admin/vouchers`; cermin web
  /// `createBackendVoucher`). Personal wajib penerima; diskon wajib
  /// discountType+discountValue.
  Future<AdminVoucher> createVoucher({
    String? code,
    required int courseId,
    required String kind,
    int? maxUses,
    int? assignedUserId,
    String? assignedEmail,
    String? expiresAt,
    String? discountType,
    int? discountValue,
  }) {
    return _api.post<AdminVoucher>(
      '/admin/vouchers',
      body: {
        'code': ?code,
        'courseId': courseId,
        'kind': kind,
        'maxUses': ?maxUses,
        'assignedUserId': ?assignedUserId,
        'assignedEmail': ?assignedEmail,
        'expiresAt': ?expiresAt,
        'discountType': ?discountType,
        'discountValue': ?discountValue,
      },
      fromData: AdminVoucher.fromJson,
    );
  }

  /// Detail voucher + ≤50 penukaran terakhir (`GET /admin/vouchers/:code`).
  Future<AdminVoucher> voucherDetail(String code) {
    return _api.get<AdminVoucher>(
      '/admin/vouchers/${Uri.encodeComponent(code)}',
      AdminVoucher.fromJson,
    );
  }

  /// Nonaktifkan voucher (`POST /admin/vouchers/:code/disable` {reason?}).
  Future<void> disableVoucher(String code, {String? reason}) async {
    await _api.post<Object?>(
      '/admin/vouchers/${Uri.encodeComponent(code)}/disable',
      body: reason != null && reason.trim().isNotEmpty
          ? {'reason': reason.trim().substring(
              0, reason.trim().length > 500 ? 500 : reason.trim().length)}
          : <String, Object?>{},
      fromData: (_) => null,
    );
  }

  /// Aktifkan kembali voucher (`POST /admin/vouchers/:code/enable`).
  Future<void> enableVoucher(String code) async {
    await _api.post<Object?>(
      '/admin/vouchers/${Uri.encodeComponent(code)}/enable',
      body: <String, Object?>{},
      fromData: (_) => null,
    );
  }

  Future<List<AdminPaymentRow>> pendingPayments({int limit = 50}) async {
    final data = await _api.get<List<Object?>>(
      '/admin/payments?status=menunggu&limit=$limit',
      apiList,
    );
    return data.map(AdminPaymentRow.fromJson).toList();
  }

  Future<void> verifyPayment({
    required int paymentId,
    required bool accept,
    int? amountPaid,
    String? reason,
  }) {
    final body = <String, Object?>{
      'decision': accept ? 'terima' : 'tolak',
    };
    if (accept && amountPaid != null) body['amountPaid'] = amountPaid;
    if (!accept && reason != null) body['reason'] = reason;
    return _api.post<Object?>(
      '/admin/payments/$paymentId/verify',
      body: body,
      fromData: (_) => null,
    );
  }

  /// Daftar pembayaran admin dengan filter status (menunggu/berhasil/ditolak).
  Future<List<AdminPaymentRow>> payments({String? status, int limit = 100}) async {
    final q = status == null ? 'limit=$limit' : 'status=$status&limit=$limit';
    final data = await _api.get<List<Object?>>(
      '/admin/payments?$q',
      apiList,
    );
    return data.map(AdminPaymentRow.fromJson).toList();
  }

  // ---------- Kursus (admin) ----------

  Future<Map<String, Object?>> createCourse(Map<String, Object?> input) {
    return _api.post<Map<String, Object?>>(
      '/courses',
      body: input,
      fromData: (json) => _asMap(json),
    );
  }

  Future<Map<String, Object?>> updateCourse(
      int id, Map<String, Object?> input) {
    return _api.patch<Map<String, Object?>>(
      '/courses/$id',
      body: input,
      fromData: (json) => _asMap(json),
    );
  }

  Future<void> deleteCourse(int id) => _api.delete('/courses/$id');

  /// Tugaskan pengampu ke kursus (POST /admin/courses/:id/instructors).
  Future<void> assignCourseInstructor(int courseId, {int? userId, String? email}) async {
    await _api.post<Object?>(
      '/admin/courses/$courseId/instructors',
      body: {
        'userId': ?userId,
        'email': ?email,
      },
      fromData: (_) => null,
    );
  }

  /// Pengampu satu kursus dari detail kursus (GET /courses/:id → instructors[]).
  Future<List<AdminUser>> courseInstructors(int courseId) async {
    final data = await _api.get<List<Object?>>(
      '/courses/$courseId',
      (json) {
        final m = (json as Map?)?.cast<String, Object?>() ?? {};
        final inst = m['instructors'];
        return inst is List ? inst.cast<Object?>() : const [];
      },
    );
    return data.map(AdminUser.fromJson).toList();
  }

  // ---------- Kategori (admin) ----------

  Future<List<AdminCategory>> categories() async {
    final data = await _api.get<List<Object?>>('/admin/categories', apiList);
    return data.map(AdminCategory.fromJson).toList();
  }

  Future<AdminCategory> createCategory(
      {required String name, int? sortOrder}) {
    return _api.post<AdminCategory>(
      '/admin/categories',
      body: {
        'name': name,
        'sortOrder': ?sortOrder,
      },
      fromData: AdminCategory.fromJson,
    );
  }

  Future<AdminCategory> patchCategory(
      int id, Map<String, Object?> input) {
    return _api.patch<AdminCategory>(
      '/admin/categories/$id',
      body: input,
      fromData: AdminCategory.fromJson,
    );
  }

  Future<void> deleteCategory(int id) => _api.delete('/admin/categories/$id');

  // ---------- Pengajuan instruktur (admin) ----------

  /// Daftar pengajuan (total untuk badge). Status opsional.
  Future<({List<InstructorApplication> items, int total})> applications({
    String? status,
    int limit = 100,
  }) async {
    final q = StringBuffer('limit=$limit');
    if (status != null) q.write('&status=$status');
    final data = await _api.get<Map<String, Object?>>(
      '/admin/instructor-applications?$q',
      (json) => _asMap(json),
    );
    final items = data['items'];
    return (
      items: items is List
          ? items.map(InstructorApplication.fromJson).toList()
          : <InstructorApplication>[],
      total: _asInt(data['total']),
    );
  }

  Future<InstructorApplication> reviewApplication(
      int id, String status, String? note) {
    return _api.patch<InstructorApplication>(
      '/admin/instructor-applications/$id',
      body: {
        'status': status,
        if (note != null && note.isNotEmpty) 'reviewNote': note,
      },
      fromData: InstructorApplication.fromJson,
    );
  }

  Future<void> deleteApplication(int id) =>
      _api.delete('/admin/instructor-applications/$id');

  /// Undang pelamar terpilih (token sekali tampil untuk disalin admin).
  Future<Map<String, Object?>> inviteApplication(int id) {
    return _api.post<Map<String, Object?>>(
      '/admin/instructor-applications/$id/invite',
      body: <String, Object?>{},
      fromData: (json) => _asMap(json),
    );
  }

  // ---------- Publikasi kursus (admin) ----------

  Future<List<PublishRequestRow>> publishRequests({String? status}) async {
    final q = status == null ? '' : '?status=$status';
    final data = await _api.get<List<Object?>>(
      '/admin/publish-requests$q',
      apiList,
    );
    return data.map(PublishRequestRow.fromJson).toList();
  }

  Future<void> approvePublishRequest(int id) async {
    await _api.post<Object?>(
      '/admin/publish-requests/$id/approve',
      body: <String, Object?>{},
      fromData: (_) => null,
    );
  }

  Future<void> rejectPublishRequest(int id, String note) async {
    await _api.post<Object?>(
      '/admin/publish-requests/$id/reject',
      body: {'note': note},
      fromData: (_) => null,
    );
  }

  // ---------- Promo admin ----------

  Future<List<AdminPromoCampaign>> adminPromos() async {
    final data = await _api.get<List<Object?>>('/admin/promos', apiList);
    return data.map(AdminPromoCampaign.fromJson).toList();
  }

  Future<AdminPromoCampaign> createPromo(Map<String, Object?> input) {
    return _api.post<AdminPromoCampaign>(
      '/admin/promos',
      body: input,
      fromData: AdminPromoCampaign.fromJson,
    );
  }

  Future<void> deletePromo(String slug) =>
      _api.delete('/admin/promos/${Uri.encodeComponent(slug)}');

  /// Detail kampanye + anggota (`GET /admin/promos/:slug`; cermin web
  /// `fetchAdminPromoDetail`).
  Future<AdminPromoCampaign> promoDetail(String slug) {
    return _api.get<AdminPromoCampaign>(
      '/admin/promos/${Uri.encodeComponent(slug)}',
      AdminPromoCampaign.fromJson,
    );
  }

  /// Ubah kampanye parsial (`PATCH /admin/promos/:slug`; cermin web
  /// `patchPromo`: title/badgeLabel/coverImage/type/discountPercent/
  /// status/startsAt/endsAt — kontrak promo tidak punya field deskripsi).
  Future<AdminPromoCampaign> patchPromo(
      String slug, Map<String, Object?> input) {
    return _api.patch<AdminPromoCampaign>(
      '/admin/promos/${Uri.encodeComponent(slug)}',
      body: input,
      fromData: AdminPromoCampaign.fromJson,
    );
  }

  /// Tambah kursus anggota (`POST /admin/promos/:slug/courses`).
  Future<void> addCourseToPromo(
    String slug, {
    required int courseId,
    int? position,
    String? customBadge,
    int? patunganPrice,
  }) async {
    await _api.post<Object?>(
      '/admin/promos/${Uri.encodeComponent(slug)}/courses',
      body: {
        'courseId': courseId,
        'position': ?position,
        'customBadge': ?customBadge,
        'patunganPrice': ?patunganPrice,
      },
      fromData: (_) => null,
    );
  }

  /// Keluarkan kursus anggota (`DELETE /admin/promos/:slug/courses/:courseId`).
  Future<void> removeCourseFromPromo(String slug, int courseId) =>
      _api.delete(
          '/admin/promos/${Uri.encodeComponent(slug)}/courses/$courseId');

  Future<List<PromoProposalAdmin>> adminProposals({String? status}) async {
    final q = status == null ? '' : '?status=$status';
    final data = await _api.get<List<Object?>>(
      '/admin/promo-proposals$q',
      apiList,
    );
    return data.map(PromoProposalAdmin.fromJson).toList();
  }

  Future<void> approveProposal(int id) async {
    await _api.post<Object?>(
      '/admin/promo-proposals/$id/approve',
      body: <String, Object?>{},
      fromData: (_) => null,
    );
  }

  Future<void> rejectProposal(int id, String? note) async {
    await _api.post<Object?>(
      '/admin/promo-proposals/$id/reject',
      body: note == null || note.isEmpty ? <String, Object?>{} : {'note': note},
      fromData: (_) => null,
    );
  }

  // ---------- Bagi hasil / payout admin ----------

  Future<List<AdminPayoutRow>> adminPayouts({String? status}) async {
    final q = status == null ? '' : '?status=$status';
    final data = await _api.get<Map<String, Object?>>(
      '/admin/payouts$q',
      (json) => _asMap(json),
    );
    final items = data['items'];
    return items is List ? items.map(AdminPayoutRow.fromJson).toList() : [];
  }

  Future<void> processPayout(int id, String action, String? reason) async {
    await _api.post<Object?>(
      '/admin/payouts/$id/process',
      body: {
        'action': action,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
      fromData: (_) => null,
    );
  }

  Future<({int percent, int minWithdrawal})> revenueSettings() async {
    final data = await _api.get<Map<String, Object?>>(
      '/admin/revenue-settings',
      (json) => _asMap(json),
    );
    return (
      percent: _asInt(data['instructorPercent']),
      minWithdrawal: _asInt(data['minWithdrawal']),
    );
  }

  Future<void> updateRevenueSettings(
      {required int percent, required int minWithdrawal}) async {
    await _api.put<Object?>(
      '/admin/revenue-settings',
      body: {'instructorPercent': percent, 'minWithdrawal': minWithdrawal},
      fromData: (_) => null,
    );
  }
}

Map<String, Object?> _asMap(Object? json) =>
    (json as Map?)?.cast<String, Object?>() ?? <String, Object?>{};

int _asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;

/// Kategori kursus kelola-admin (cermin web `AdminCategory`).
class AdminCategory {
  AdminCategory({
    required this.id,
    required this.name,
    this.slug = '',
    this.isActive = true,
    this.sortOrder = 0,
    this.courseCount = 0,
  });

  final int id;
  final String name;
  final String slug;
  final bool isActive;
  final int sortOrder;
  final int courseCount;

  factory AdminCategory.fromJson(Object? json) {
    final m = _asMap(json);
    return AdminCategory(
      id: _asInt(m['id']),
      name: '${m['name'] ?? ''}',
      slug: '${m['slug'] ?? ''}',
      isActive: m['isActive'] != false,
      sortOrder: _asInt(m['sortOrder']),
      courseCount: _asInt(m['courseCount']),
    );
  }
}

/// Pengajuan instruktur (cermin web `PengajuanInstruktur`, field ringkas).
class InstructorApplication {
  InstructorApplication({
    required this.id,
    this.code = '',
    this.nama = '',
    this.email = '',
    this.tentang = '',
    this.skill = '',
    this.status = 'submitted',
    this.reviewNote,
    this.createdAt,
  });

  final int id;
  final String code;
  final String nama;
  final String email;
  final String tentang;
  final String skill;
  final String status;
  final String? reviewNote;
  final String? createdAt;

  factory InstructorApplication.fromJson(Object? json) {
    final m = _asMap(json);
    return InstructorApplication(
      id: _asInt(m['id']),
      code: '${m['code'] ?? ''}',
      nama: '${m['nama'] ?? m['name'] ?? ''}',
      email: '${m['email'] ?? ''}',
      tentang: '${m['tentang'] ?? ''}',
      skill: '${m['skill'] ?? ''}',
      status: '${m['status'] ?? 'submitted'}',
      reviewNote: m['reviewNote'] as String?,
      createdAt: m['createdAt'] as String?,
    );
  }
}

/// Baris antrean penerbitan kursus (cermin web `PublishRequest`).
class PublishRequestRow {
  PublishRequestRow({
    required this.id,
    required this.courseId,
    this.courseTitle = '',
    this.requesterName,
    this.note,
    this.status = 'pending',
    this.decidedNote,
    this.createdAt,
  });

  final int id;
  final int courseId;
  final String courseTitle;
  final String? requesterName;
  final String? note;
  final String status;
  final String? decidedNote;
  final String? createdAt;

  factory PublishRequestRow.fromJson(Object? json) {
    final m = _asMap(json);
    return PublishRequestRow(
      id: _asInt(m['id']),
      courseId: _asInt(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      requesterName: m['requesterName'] as String?,
      note: m['note'] as String?,
      status: '${m['status'] ?? 'pending'}',
      decidedNote: m['decidedNote'] as String?,
      createdAt: m['createdAt'] as String?,
    );
  }
}

/// Anggota kursus satu kampanye promo (cermin web `AdminPromoDetail.courses[]`).
class AdminPromoMember {
  AdminPromoMember({
    required this.courseId,
    this.position = 0,
    this.customBadge,
    this.title = '',
    this.status = '',
    this.priceNominal = 0,
    this.patunganPrice,
  });

  final int courseId;
  final int position;
  final String? customBadge;
  final String title;
  final String status;
  final int priceNominal;
  final int? patunganPrice;

  factory AdminPromoMember.fromJson(Object? json) {
    final m = _asMap(json);
    return AdminPromoMember(
      courseId: _asInt(m['courseId']),
      position: _asInt(m['position']),
      customBadge: m['customBadge'] as String?,
      title: '${m['title'] ?? ''}',
      status: '${m['status'] ?? ''}',
      priceNominal: _asInt(m['priceNominal']),
      patunganPrice:
          m['patunganPrice'] == null ? null : _asInt(m['patunganPrice']),
    );
  }
}

/// Kampanye promo admin (ringkas pada daftar; penuh + `members` pada detail).
class AdminPromoCampaign {
  AdminPromoCampaign({
    required this.slug,
    required this.title,
    this.type = 'kurasi',
    this.discountPercent,
    this.status = '',
    this.courseCount = 0,
    this.endsAt,
    this.id = 0,
    this.badgeLabel,
    this.coverImage,
    this.startsAt,
    this.members = const [],
  });

  final String slug;
  final String title;
  final String type;
  final int? discountPercent;
  final String status;
  final int courseCount;
  final String? endsAt;
  final int id;
  final String? badgeLabel;
  final String? coverImage;
  final String? startsAt;

  /// Kursus anggota; hanya terisi pada detail (`GET /admin/promos/:slug`).
  final List<AdminPromoMember> members;

  factory AdminPromoCampaign.fromJson(Object? json) {
    final m = _asMap(json);
    final cc = m['courseCount'];
    final rawMembers = m['courses'];
    final members = rawMembers is List
        ? rawMembers.map(AdminPromoMember.fromJson).toList()
        : const <AdminPromoMember>[];
    return AdminPromoCampaign(
      slug: '${m['slug'] ?? ''}',
      title: '${m['title'] ?? ''}',
      type: '${m['type'] ?? 'kurasi'}',
      discountPercent:
          m['discountPercent'] == null ? null : _asInt(m['discountPercent']),
      status: '${m['status'] ?? ''}',
      courseCount: cc is int
          ? cc
          : (cc == null && members.isNotEmpty ? members.length : _asInt(cc)),
      endsAt: m['endsAt'] as String?,
      id: _asInt(m['id']),
      badgeLabel: m['badgeLabel'] as String?,
      coverImage: m['coverImage'] as String?,
      startsAt: m['startsAt'] as String?,
      members: members,
    );
  }
}

/// Pengajuan promo dari instruktur (antrean admin, ringkas).
class PromoProposalAdmin {
  PromoProposalAdmin({
    required this.id,
    this.courseTitle = '',
    this.campaignTitle = '',
    this.proposerName,
    this.note,
    this.status = 'pending',
  });

  final int id;
  final String courseTitle;
  final String campaignTitle;
  final String? proposerName;
  final String? note;
  final String status;

  factory PromoProposalAdmin.fromJson(Object? json) {
    final m = _asMap(json);
    return PromoProposalAdmin(
      id: _asInt(m['id']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      campaignTitle: '${m['campaignTitle'] ?? ''}',
      proposerName: m['proposerName'] as String?,
      note: m['note'] as String?,
      status: '${m['status'] ?? 'pending'}',
    );
  }
}

/// Baris penarikan untuk antrean admin bagi hasil.
class AdminPayoutRow {
  AdminPayoutRow({
    required this.id,
    required this.amount,
    this.instructorName = '',
    this.instructorEmail = '',
    this.bankName = '',
    this.accountName = '',
    this.status = '',
    this.rejectReason,
    this.createdAt,
  });

  final int id;
  final int amount;
  final String instructorName;
  final String instructorEmail;
  final String bankName;
  final String accountName;
  final String status;
  final String? rejectReason;
  final String? createdAt;

  factory AdminPayoutRow.fromJson(Object? json) {
    final m = _asMap(json);
    return AdminPayoutRow(
      id: _asInt(m['id']),
      amount: _asInt(m['amount']),
      instructorName: '${m['instructorName'] ?? ''}',
      instructorEmail: '${m['instructorEmail'] ?? ''}',
      bankName: '${m['bankName'] ?? ''}',
      accountName: '${m['accountName'] ?? ''}',
      status: '${m['status'] ?? ''}',
      rejectReason: m['rejectReason'] as String?,
      createdAt: m['createdAt'] as String?,
    );
  }
}
