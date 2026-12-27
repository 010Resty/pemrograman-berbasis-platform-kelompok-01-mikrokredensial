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
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final bool isActive;
  /// Relatif backend (/api/v1/files/:id/content) atau null; publik.
  final String? avatarUrl;
  final String? coverUrl;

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
  });

  final int id;
  final String email;
  final String status;
  final String? inviteUrl;
  final String? token;

  factory AdminInvitation.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminInvitation(
      id: asId(m['id']),
      email: '${m['email'] ?? ''}',
      status: '${m['status'] ?? ''}',
      inviteUrl: m['inviteUrl'] as String?,
      token: m['token'] as String?,
    );
  }
}

class AdminVoucher {
  AdminVoucher({
    required this.code,
    required this.courseId,
    required this.kind,
    required this.status,
  });

  final String code;
  final int courseId;
  final String kind;
  final String status;

  factory AdminVoucher.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asId(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return AdminVoucher(
      code: '${m['code'] ?? ''}',
      courseId: asId(m['courseId']),
      kind: '${m['kind'] ?? ''}',
      status: '${m['status'] ?? ''}',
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

  Future<List<AdminInvitation>> invitations() async {
    final data = await _api.get<List<Object?>>(
      '/admin/invitations',
      apiList,
    );
    return data.map(AdminInvitation.fromJson).toList();
  }

  Future<AdminInvitation> createInvitation(
      {required String email, String? name}) async {
    final body = <String, Object?>{'email': email};
    if (name != null) body['name'] = name;
    final data = await _api.post<Object?>(
      '/admin/invitations',
      body: body,
      fromData: (json) => json,
    );
    final m = (data as Map?)?.cast<String, Object?>();
    final inv = m?['invitation'];
    return AdminInvitation.fromJson(inv ?? data);
  }

  Future<List<AdminVoucher>> vouchers({int limit = 50}) async {
    final data = await _api.get<List<Object?>>(
      '/admin/vouchers?limit=$limit',
      apiList,
    );
    return data.map(AdminVoucher.fromJson).toList();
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

/// Kampanye promo admin (ringkas).
class AdminPromoCampaign {
  AdminPromoCampaign({
    required this.slug,
    required this.title,
    this.type = 'kurasi',
    this.discountPercent,
    this.status = '',
    this.courseCount = 0,
    this.endsAt,
  });

  final String slug;
  final String title;
  final String type;
  final int? discountPercent;
  final String status;
  final int courseCount;
  final String? endsAt;

  factory AdminPromoCampaign.fromJson(Object? json) {
    final m = _asMap(json);
    final cc = m['courseCount'];
    return AdminPromoCampaign(
      slug: '${m['slug'] ?? ''}',
      title: '${m['title'] ?? ''}',
      type: '${m['type'] ?? 'kurasi'}',
      discountPercent:
          m['discountPercent'] == null ? null : _asInt(m['discountPercent']),
      status: '${m['status'] ?? ''}',
      courseCount: cc is int ? cc : _asInt(cc),
      endsAt: m['endsAt'] as String?,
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
