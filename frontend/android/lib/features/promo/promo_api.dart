import 'dart:convert';

import '../../core/api_client.dart';
import '../../core/uploads_api.dart';
import '../payment/payment_api.dart';

/// Kampanye promo (cermin kontrak web `PromoCampaign`).
class PromoCourse {
  PromoCourse({
    required this.courseId,
    required this.title,
    this.image,
    this.priceLabel = '',
    this.priceNominal = 0,
    this.discountPercent,
    this.promoPrice,
    this.badgeLabel,
    this.promoEndsAt,
    this.patunganPrice,
  });

  final int courseId;
  final String title;
  final String? image;
  final String priceLabel;
  final int priceNominal;
  final int? discountPercent;
  final int? promoPrice;
  final String? badgeLabel;
  final String? promoEndsAt;
  final int? patunganPrice;

  factory PromoCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    int? asIntN(Object? v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));
    return PromoCourse(
      courseId: asInt(m['courseId']),
      title: '${m['title'] ?? ''}',
      image: m['image'] as String?,
      priceLabel: '${m['priceLabel'] ?? ''}',
      priceNominal: asInt(m['priceNominal']),
      discountPercent: asIntN(m['discountPercent']),
      promoPrice: asIntN(m['promoPrice']),
      badgeLabel: m['badgeLabel'] as String?,
      promoEndsAt: m['promoEndsAt'] as String?,
      patunganPrice: asIntN(m['patunganPrice']),
    );
  }

  Map<String, Object?> toJson() => {
        'courseId': courseId,
        'title': title,
        'image': image,
        'priceLabel': priceLabel,
        'priceNominal': priceNominal,
        'discountPercent': discountPercent,
        'promoPrice': promoPrice,
        'badgeLabel': badgeLabel,
        'promoEndsAt': promoEndsAt,
        'patunganPrice': patunganPrice,
      };
}

class PromoCampaign {
  PromoCampaign({
    required this.slug,
    required this.title,
    this.badgeLabel,
    this.coverImage,
    this.type = 'kurasi',
    this.discountPercent,
    this.startsAt,
    this.endsAt,
    required this.courses,
  });

  final String slug;
  final String title;
  final String? badgeLabel;
  final String? coverImage;
  final String type;
  final int? discountPercent;
  final String? startsAt;
  final String? endsAt;
  final List<PromoCourse> courses;

  String get typeLabel {
    switch (type) {
      case 'diskon':
        return 'Diskon';
      case 'patungan':
        return 'Patungan';
      default:
        return 'Kurasi';
    }
  }

  Map<String, Object?> toJson() => {
        'slug': slug,
        'title': title,
        'badgeLabel': badgeLabel,
        'coverImage': coverImage,
        'type': type,
        'discountPercent': discountPercent,
        'startsAt': startsAt,
        'endsAt': endsAt,
        'courses': courses.map((c) => c.toJson()).toList(),
      };

  factory PromoCampaign.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final rawCourses = m['courses'];
    return PromoCampaign(
      slug: '${m['slug'] ?? ''}',
      title: '${m['title'] ?? ''}',
      badgeLabel: m['badgeLabel'] as String?,
      coverImage: m['coverImage'] as String?,
      type: '${m['type'] ?? 'kurasi'}',
      discountPercent: m['discountPercent'] is int
          ? m['discountPercent'] as int
          : int.tryParse('${m['discountPercent'] ?? ''}'),
      startsAt: m['startsAt'] as String?,
      endsAt: m['endsAt'] as String?,
      courses: rawCourses is List
          ? rawCourses.map(PromoCourse.fromJson).toList()
          : const [],
    );
  }
}

class PromoApi {
  PromoApi(this._api);

  final ApiClient _api;

  /// Daftar kampanye aktif (publik).
  Future<List<PromoCampaign>> list() async {
    try {
      final data = await _api.get<List<Object?>>(
        '/promos',
        (json) => apiList(json),
      );
      return data.map(PromoCampaign.fromJson).toList();
    } on ApiException {
      return [];
    }
  }

  /// Riwayat pengajuan promo milikku (instruktur).
  Future<List<PromoProposal>> myProposals() async {
    try {
      final data = await _api.get<List<Object?>>(
        '/instructor/promo-proposals',
        (json) => apiList(json),
      );
      return data.map(PromoProposal.fromJson).toList();
    } on ApiException {
      return [];
    }
  }

  /// Ajukan kursus milikku ke sebuah kampanye (butuh approve admin).
  Future<PromoProposal> propose(
    String slug, {
    required int courseId,
    String? customBadge,
    int? patunganPrice,
    String? note,
  }) {
    return _api.post<PromoProposal>(
      '/instructor/promos/${Uri.encodeComponent(slug)}/proposals',
      body: {
        'courseId': courseId,
        if (customBadge != null && customBadge.isNotEmpty)
          'customBadge': customBadge,
        'patunganPrice': ?patunganPrice,
        if (note != null && note.isNotEmpty) 'note': note,
      },
      fromData: PromoProposal.fromJson,
    );
  }

  /// Tandai semua keputusan pengajuanku sudah dibaca.
  Future<void> markProposalsSeen() async {
    await _api.post<Object?>(
      '/instructor/promo-proposals/seen',
      body: <String, Object?>{},
      fromData: (_) => null,
    );
  }

  /// Detail kampanye + kursus (publik; 404 bila kedaluwarsa/draft).
  Future<PromoCampaign?> detail(String slug) async {
    try {
      final data = await _api.get<Object?>(
        '/promos/${Uri.encodeComponent(slug)}',
        (json) => json,
      );
      if (data == null) return null;
      return PromoCampaign.fromJson(data);
    } on ApiException {
      return null;
    }
  }
}

/// --- Patungan (cermin web `lib/api/patungan.ts`) -------------------------
/// Username tervalidasi, iuran sendiri-sendiri, akses dibuka setelah semua
/// lunas. Semua aturan ditegakkan server; klien hanya cermin.
const int patunganMinAnggota = 2;
const int patunganMaxAnggota = 15;

int _asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
int? _asIntN(Object? v) =>
    v == null ? null : (v is int ? v : int.tryParse('$v'));

/// Anggota grup patungan (cermin web `PatunganMember`).
class PatunganMember {
  PatunganMember({
    required this.userId,
    required this.username,
    required this.name,
    this.position = 0,
    this.inviteStatus = 'pending',
    this.shareAmount = 0,
    this.paymentStatus = 'unpaid',
    this.paidAt,
    this.isCreator = false,
  });

  final int userId;
  final String username;
  final String name;
  final int position;

  /// pending | accepted | declined.
  final String inviteStatus;
  final int shareAmount;

  /// unpaid | menunggu | diverifikasi | ditolak.
  final String paymentStatus;
  final String? paidAt;
  final bool isCreator;

  factory PatunganMember.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return PatunganMember(
      userId: _asInt(m['userId']),
      username: '${m['username'] ?? ''}',
      name: '${m['name'] ?? ''}',
      position: _asInt(m['position']),
      inviteStatus: '${m['inviteStatus'] ?? 'pending'}',
      shareAmount: _asInt(m['shareAmount']),
      paymentStatus: '${m['paymentStatus'] ?? 'unpaid'}',
      paidAt: m['paidAt'] as String?,
      isCreator: m['isCreator'] == true,
    );
  }
}

/// Kursus ringkas di dalam detail grup.
class PatunganCourse {
  PatunganCourse({
    required this.id,
    this.title = '',
    this.priceLabel = '',
    this.priceNominal = 0,
    this.effectivePrice,
    this.patunganPrice,
  });

  final int id;
  final String title;
  final String priceLabel;
  final int priceNominal;
  final int? effectivePrice;
  final int? patunganPrice;

  factory PatunganCourse.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return PatunganCourse(
      id: _asInt(m['id']),
      title: '${m['title'] ?? ''}',
      priceLabel: '${m['priceLabel'] ?? ''}',
      priceNominal: _asInt(m['priceNominal']),
      effectivePrice: _asIntN(m['effectivePrice']),
      patunganPrice: _asIntN(m['patunganPrice']),
    );
  }
}

/// Detail grup patungan (cermin web `PatunganGroupDetail`).
class PatunganGroupDetail {
  PatunganGroupDetail({
    required this.id,
    required this.code,
    this.status = 'pending',
    required this.course,
    this.campaignSlug,
    this.campaignTitle,
    this.memberCount = 0,
    this.priceNominal = 0,
    this.paidCount = 0,
    this.createdBy,
    this.cancelReason,
    this.completedAt,
    this.createdAt = '',
    this.expiresAt,
    this.locked = false,
    this.members = const [],
  });

  final int id;
  final String code;

  /// pending | complete | cancelled | expired.
  final String status;
  final PatunganCourse course;
  final String? campaignSlug;
  final String? campaignTitle;
  final int memberCount;
  final int priceNominal;
  final int paidCount;
  final int? createdBy;
  final String? cancelReason;
  final String? completedAt;
  final String createdAt;
  final String? expiresAt;

  /// True bila semua anggota aktif sudah menerima undangan (iuran boleh dibayar).
  final bool locked;
  final List<PatunganMember> members;

  factory PatunganGroupDetail.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final camp = (m['campaign'] as Map?)?.cast<String, Object?>();
    final rawMembers = m['members'];
    return PatunganGroupDetail(
      id: _asInt(m['id']),
      code: '${m['code'] ?? ''}',
      status: '${m['status'] ?? 'pending'}',
      course: PatunganCourse.fromJson(m['course']),
      campaignSlug: camp?['slug'] as String?,
      campaignTitle: camp?['title'] as String?,
      memberCount: _asInt(m['memberCount']),
      priceNominal: _asInt(m['priceNominal']),
      paidCount: _asInt(m['paidCount']),
      createdBy: _asIntN(m['createdBy']),
      cancelReason: m['cancelReason'] as String?,
      completedAt: m['completedAt'] as String?,
      createdAt: '${m['createdAt'] ?? ''}',
      expiresAt: m['expiresAt'] as String?,
      locked: m['locked'] == true,
      members: rawMembers is List
          ? rawMembers.map(PatunganMember.fromJson).toList()
          : const [],
    );
  }
}

/// Ringkasan grup saya (cermin web `PatunganGroupSummary`).
class PatunganGroupSummary {
  PatunganGroupSummary({
    required this.id,
    required this.code,
    this.status = 'pending',
    this.memberCount = 0,
    this.priceNominal = 0,
    this.paidCount = 0,
    this.inviteStatus = 'pending',
    this.myPaymentStatus = 'unpaid',
    this.myShare = 0,
    this.expiresAt,
    this.createdAt = '',
    this.completedAt,
    this.courseId = 0,
    this.courseTitle,
    this.coursePriceLabel,
  });

  final int id;
  final String code;
  final String status;
  final int memberCount;
  final int priceNominal;
  final int paidCount;
  final String inviteStatus;
  final String myPaymentStatus;
  final int myShare;
  final String? expiresAt;
  final String createdAt;
  final String? completedAt;
  final int courseId;
  final String? courseTitle;
  final String? coursePriceLabel;

  factory PatunganGroupSummary.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return PatunganGroupSummary(
      id: _asInt(m['id']),
      code: '${m['code'] ?? ''}',
      status: '${m['status'] ?? 'pending'}',
      memberCount: _asInt(m['memberCount']),
      priceNominal: _asInt(m['priceNominal']),
      paidCount: _asInt(m['paidCount']),
      inviteStatus: '${m['inviteStatus'] ?? 'pending'}',
      myPaymentStatus: '${m['myPaymentStatus'] ?? 'unpaid'}',
      myShare: _asInt(m['myShare']),
      expiresAt: m['expiresAt'] as String?,
      createdAt: '${m['createdAt'] ?? ''}',
      completedAt: m['completedAt'] as String?,
      courseId: _asInt(m['courseId']),
      courseTitle: m['courseTitle'] as String?,
      coursePriceLabel: m['coursePriceLabel'] as String?,
    );
  }
}

/// Satu baris hasil validasi username.
class ValidateMemberRow {
  ValidateMemberRow({required this.username, required this.exists, this.displayName});

  final String username;
  final bool exists;
  final String? displayName;

  factory ValidateMemberRow.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return ValidateMemberRow(
      username: '${m['username'] ?? ''}',
      exists: m['exists'] == true,
      displayName: m['displayName'] as String?,
    );
  }
}

/// Hasil validasi anggota (cermin web `ValidateMembersResult`).
class ValidateMembersResult {
  ValidateMembersResult({
    required this.ready,
    required this.members,
    this.creatorShare,
    this.shares = const {},
    this.total,
    this.memberCount,
    this.course,
    this.campaignTitle,
    this.errorCode,
    this.errorMessage,
  });

  final bool ready;
  final List<ValidateMemberRow> members;
  final int? creatorShare;
  final Map<String, int> shares;
  final int? total;
  final int? memberCount;
  final PatunganCourse? course;
  final String? campaignTitle;
  final String? errorCode;
  final String? errorMessage;

  factory ValidateMembersResult.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    final rawMembers = m['members'];
    final rawShares = (m['shares'] as Map?)?.cast<String, Object?>();
    final err = (m['error'] as Map?)?.cast<String, Object?>();
    final camp = (m['campaign'] as Map?)?.cast<String, Object?>();
    return ValidateMembersResult(
      ready: m['ready'] == true,
      members: rawMembers is List
          ? rawMembers.map(ValidateMemberRow.fromJson).toList()
          : const [],
      creatorShare: _asIntN(m['creatorShare']),
      shares: rawShares == null
          ? const {}
          : rawShares.map((k, v) => MapEntry(k, _asInt(v))),
      total: _asIntN(m['total']),
      memberCount: _asIntN(m['memberCount']),
      course: m['course'] == null ? null : PatunganCourse.fromJson(m['course']),
      campaignTitle: camp?['title'] as String?,
      errorCode: err?['code'] as String?,
      errorMessage: err?['message'] as String?,
    );
  }
}

/// Hasil tolak undangan (cermin web: `{cancelled, group}`).
class DeclinePatunganResult {
  DeclinePatunganResult({required this.cancelled, required this.group});

  final bool cancelled;
  final PatunganGroupDetail group;

  factory DeclinePatunganResult.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    return DeclinePatunganResult(
      cancelled: m['cancelled'] == true,
      group: PatunganGroupDetail.fromJson(m['group']),
    );
  }
}

/// API grup patungan peserta. Endpoint mengikuti web `lib/api/patungan.ts`
/// dan backend `patungan.routes.ts` persis.
class PatunganApi {
  PatunganApi(this._api);

  final ApiClient _api;

  /// Batas bukti bayar iuran (sama dengan web & backend kind payment_proof).
  static const int proofMaxBytes = 5 * 1024 * 1024;

  /// Cek username anggota (exact-match, tanpa bocor data sensitif).
  Future<ValidateMembersResult> validate(int courseId, List<String> usernames) {
    return _api.post<ValidateMembersResult>(
      '/patungan/members/validate',
      body: {'courseId': courseId, 'usernames': usernames},
      fromData: ValidateMembersResult.fromJson,
    );
  }

  /// Buat grup (pembuat otomatis anggota #1).
  Future<PatunganGroupDetail> create(int courseId, List<String> usernames) {
    return _api.post<PatunganGroupDetail>(
      '/patungan/groups',
      body: {'courseId': courseId, 'usernames': usernames},
      fromData: PatunganGroupDetail.fromJson,
    );
  }

  /// Daftar grup patungan saya (sebagai anggota).
  Future<List<PatunganGroupSummary>> mine() {
    return _api.get<List<Object?>>(
      '/patungan/groups/mine',
      (json) => apiList(json),
    ).then((rows) => rows.map(PatunganGroupSummary.fromJson).toList());
  }

  /// Detail grup (anggota/admin).
  Future<PatunganGroupDetail> detail(int groupId) {
    return _api.get<PatunganGroupDetail>(
      '/patungan/groups/$groupId',
      PatunganGroupDetail.fromJson,
    );
  }

  /// Terima undangan grup patungan.
  Future<PatunganGroupDetail> accept(int groupId) {
    return _api.post<PatunganGroupDetail>(
      '/patungan/groups/$groupId/accept',
      body: <String, Object?>{},
      fromData: PatunganGroupDetail.fromJson,
    );
  }

  /// Tolak undangan grup patungan (iuran anggota lain dihitung server ulang).
  Future<DeclinePatunganResult> decline(int groupId) {
    return _api.post<DeclinePatunganResult>(
      '/patungan/groups/$groupId/decline',
      body: <String, Object?>{},
      fromData: DeclinePatunganResult.fromJson,
    );
  }

  /// Batal grup (pembuat selama belum ada iuran masuk).
  Future<void> cancel(int groupId, {String? reason}) {
    return _api.post<Object?>(
      '/patungan/groups/$groupId/cancel',
      body: reason != null && reason.trim().isNotEmpty
          ? {'reason': reason.trim()}
          : <String, Object?>{},
      fromData: (_) => null,
    );
  }

  /// Batal grup oleh admin (paritas web; UI peserta tidak memakainya).
  Future<void> adminCancel(int groupId, {String? reason}) {
    return _api.post<Object?>(
      '/admin/patungan/groups/$groupId/cancel',
      body: reason != null && reason.trim().isNotEmpty
          ? {'reason': reason.trim()}
          : <String, Object?>{},
      fromData: (_) => null,
    );
  }

  /// Buat tagihan iuran — mengikuti web persis:
  /// `createPayment(courseId, {patunganGroupId})` TANPA field gateway.
  /// Backend menolak DOKU untuk patungan (`PATUNGAN_DOKU_PENDING`, 400),
  /// jadi gateway tidak boleh dikirim/dipilih di sini.
  Future<MyPayment> createSharePayment(int courseId, int groupId) {
    return _api.post<MyPayment>(
      '/courses/$courseId/payments',
      body: {'patunganGroupId': groupId},
      fromData: MyPayment.fromJson,
    );
  }

  /// Unggah berkas bukti bayar iuran (kind `payment_proof`, ≤5MB) lalu
  /// tautkan ke antrean lewat `PATCH /payments/:id/proof` (pola web).
  Future<MyPayment> uploadShareProof({
    required int paymentId,
    required String filename,
    required List<int> bytes,
  }) async {
    if (bytes.isEmpty) throw ApiException('Berkas bukti kosong.');
    if (bytes.length > proofMaxBytes) {
      throw ApiException(
          'Ukuran bukti maksimal 5MB (terpilih ${(bytes.length / 1024 / 1024).toStringAsFixed(1)}MB).');
    }
    final mime = UploadsApi.mimeForFilename(filename);
    if (mime == null) {
      throw ApiException('Pilih berkas gambar (JPG/PNG/WebP).');
    }
    final up = await _api.post<UploadedFile>(
      '/uploads',
      body: {
        'filename': filename,
        'mimeType': mime,
        'kind': 'payment_proof',
        'data': base64Encode(bytes),
      },
      fromData: UploadedFile.fromJson,
    );
    return PaymentApi(_api).attachProof(paymentId, up.id);
  }
}

/// Pengajuan kursus instruktur ke kampanye promo (cermin web `PromoProposal`).
class PromoProposal {
  PromoProposal({
    required this.id,
    required this.campaignSlug,
    this.campaignTitle = '',
    this.courseId = 0,
    this.courseTitle = '',
    this.customBadge,
    this.patunganPrice,
    this.note,
    this.status = 'pending',
    this.decidedNote,
    this.createdAt,
  });

  final int id;
  final String campaignSlug;
  final String campaignTitle;
  final int courseId;
  final String courseTitle;
  final String? customBadge;
  final int? patunganPrice;
  final String? note;
  final String status;
  final String? decidedNote;
  final String? createdAt;

  factory PromoProposal.fromJson(Object? json) {
    final m = (json as Map?)?.cast<String, Object?>() ?? {};
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    int? asIntN(Object? v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));
    return PromoProposal(
      id: asInt(m['id']),
      campaignSlug: '${m['campaignSlug'] ?? ''}',
      campaignTitle: '${m['campaignTitle'] ?? ''}',
      courseId: asInt(m['courseId']),
      courseTitle: '${m['courseTitle'] ?? ''}',
      customBadge: m['customBadge'] as String?,
      patunganPrice: asIntN(m['patunganPrice']),
      note: m['note'] as String?,
      status: '${m['status'] ?? 'pending'}',
      decidedNote: m['decidedNote'] as String?,
      createdAt: m['createdAt'] as String?,
    );
  }
}
