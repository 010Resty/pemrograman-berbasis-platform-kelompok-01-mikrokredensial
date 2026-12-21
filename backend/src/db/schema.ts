import {
  mysqlTable,
  varchar,
  int,
  bigint,
  double,
  char,
  boolean,
  timestamp,
  date,
  mysqlEnum,
  text,
  mediumtext,
  json,
  index,
  uniqueIndex,
  primaryKey,
} from "drizzle-orm/mysql-core";
import type { AnyMySqlColumn } from "drizzle-orm/mysql-core";

// Konvensi ID: integer auto-increment di semua tabel entitas,
// selaras dengan frontend (mis. Course.id: number).
// Satu-satunya PK non-numerik adalah kode voucher (string final).

export const users = mysqlTable("users", {
  id: int("id").autoincrement().primaryKey(),
  name: varchar("name", { length: 100 }).notNull(),
  email: varchar("email", { length: 191 }).notNull().unique(),
  // Username unik untuk identitas publik (mis. anggota patungan).
  // Wajib diisi untuk akun baru; baris lama di-backfill saat migrasi 0014.
  username: varchar("username", { length: 50 }).notNull().unique(),
  passwordHash: varchar("password_hash", { length: 255 }).notNull(),
  role: mysqlEnum("role", ["student", "teacher", "admin"])
    .notNull()
    .default("student"),
  // Keahlian instruktur (opsional, dikelola admin; NULL = belum diisi).
  expertise: varchar("expertise", { length: 100 }),
  // Profil peserta (opsional, dikelola pemilik akun via /me/profile).
  // NULL = belum diisi; avatar menunjuk files kind=image milik sendiri.
  phone: varchar("phone", { length: 30 }),
  gender: mysqlEnum("gender", ["L", "P"]),
  birthPlace: varchar("birth_place", { length: 100 }),
  birthDate: date("birth_date"),
  avatarFileId: int("avatar_file_id").references(
    (): AnyMySqlColumn => files.id,
    {
      onDelete: "set null",
      onUpdate: "cascade",
    }
  ),
  // Foto profil eksternal (URL https) dari provider SSO kampus (UNIRA/SIMAT
  // `thumbnail`). NULL = belum ada. Upload manual (avatarFileId) selalu
  // menang saat render — lihat utils/avatar.ts.
  photoUrl: varchar("avatar_url", { length: 500 }),
  // Sampul banner profil (opsional, milik sendiri, kind=profile_cover).
  // Anotasi sama demi siklus inferensi (lihat avatar).
  coverFileId: int("cover_file_id").references(
    (): AnyMySqlColumn => files.id,
    {
      onDelete: "set null",
      onUpdate: "cascade",
    }
  ),
  // Tanda tangan instruktur (opsional, milik sendiri, kind=signature).
  // Dipakai pada PDF sertifikat; NULL = fallback nama diketik.
  signatureFileId: int("signature_file_id").references(
    (): AnyMySqlColumn => files.id,
    {
      onDelete: "set null",
      onUpdate: "cascade",
    }
  ),
  // Penonaktifan oleh admin; ditegakkan saat login (jendela token ≤15 mnt).
  // Penanda verifikasi email alur OTP. NULL = belum diverifikasi.
  // Baris lama di-backfill saat migrasi 0008.
  emailVerifiedAt: timestamp("email_verified_at"),
  isActive: boolean("is_active").notNull().default(true),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
},
  (table) => ({
    // Filter daftar admin: role / isActive (admin.service.ts).
    userRoleIdx: index("users_role_idx").on(table.role),
    userActiveIdx: index("users_is_active_idx").on(table.isActive),
    // Corong admin per peran + rentang tanggal (admin.service.ts).
    userRoleCreatedIdx: index("users_role_created_idx").on(
      table.role,
      table.createdAt
    ),
  })
);

// Sesi refresh untuk klien mobile (Flutter): token opaque sekali pakai
// (rotasi), hanya hash SHA-256 yang disimpan — mirip undangan instruktur.
// Akses tetap JWT 15 menit; refresh berlaku REFRESH_EXPIRES_DAYS (default 30).
// Pencabutan = tandai revokedAt; rotasi mencatat replacedByTokenHash agar
// pakai-ulang balapan (dua klien refresh bersamaan) dalam grace window
// singkat dapat diputar dari token penerus, bukan dianggap pencurian.
export const refreshTokens = mysqlTable(
  "refresh_tokens",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    tokenHash: varchar("token_hash", { length: 64 }).notNull().unique(),
    expiresAt: timestamp("expires_at").notNull(),
    revokedAt: timestamp("revoked_at"),
    // Hash token pengganti saat baris ini dicabut karena rotasi.
    // NULL = dicabut via logout/kedaluwarsa/nonaktif (tanpa penerus).
    replacedByTokenHash: varchar("replaced_by_token_hash", { length: 64 }),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    refreshUserIdx: index("refresh_tokens_user_idx").on(table.userId),
    // Hot path mobile: userId + belum dicabut (refresh.service.ts).
    refreshUserRevokedIdx: index("refresh_tokens_user_revoked_idx").on(
      table.userId,
      table.revokedAt
    ),
    // Susur rantai grace: cari penerus via replacedByTokenHash (refresh.service.ts).
    refreshReplacedIdx: index("refresh_tokens_replaced_idx").on(
      table.replacedByTokenHash
    ),
  })
);

export const instructorInvitations = mysqlTable(
  "instructor_invitations",
  {
    id: int("id").autoincrement().primaryKey(),
    email: varchar("email", { length: 191 }).notNull(),
    // Nama + catatan undangan sesuai alur aktivasi di frontend
    // (routes/admin/invitations, routes/invite/[token]).
    name: varchar("name", { length: 100 }),
    note: text("note"),
    tokenHash: varchar("token_hash", { length: 255 }).notNull().unique(),
    status: mysqlEnum("status", [
      "pending",
      "accepted",
      "revoked",
      "expired",
    ])
      .notNull()
      .default("pending"),
    invitedBy: int("invited_by").references(() => users.id, {
      onDelete: "restrict",
      onUpdate: "cascade",
    }),
    expiresAt: timestamp("expires_at").notNull(),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
  emailIdx: index("instructor_invitations_email_idx").on(table.email),
  // Daftar admin filter status (invitation.service.ts listInvitations).
  invitationStatusIdx: index("instructor_invitations_status_idx").on(
    table.status
  ),
})
);

// Profil kursus sesuai halaman katalog/detail frontend
// (routes/modules, user/semua-kursus, instruktur/kursusku/tambah):
// judul, kategori, durasi, deskripsi, sampul, harga, periode,
// hasil belajar (outcomes), syarat (requirements), dan alat (tools).
export const courses = mysqlTable("courses", {
  id: int("id").autoincrement().primaryKey(),
  title: varchar("title", { length: 255 }).notNull(),
  description: text("description"),
  category: varchar("category", { length: 100 }),
  duration: varchar("duration", { length: 100 }),
  image: varchar("image", { length: 500 }),
  status: mysqlEnum("status", ["draft", "published", "archived"])
    .notNull()
    .default("draft"),
  // Label harga tampil ("GRATIS" / "Rp...") + nominal untuk logika berbayar.
  priceLabel: varchar("price_label", { length: 100 }).notNull(),
  priceNominal: int("price_nominal").notNull().default(0),
  period: varchar("period", { length: 100 }).notNull(),
  startMonth: varchar("start_month", { length: 100 }),
  outcomes: json("outcomes").$type<string[]>(),
  requirements: json("requirements").$type<string[]>(),
  tools: json("tools").$type<string[]>(),
  // Pemilik kursus (instruktur pembuat).
  createdBy: int("created_by").references(() => users.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
},
(table) => ({
  // Katalog + dasbor: filter status/kategori/pemilik (course.service.ts).
  courseStatusIdx: index("courses_status_idx").on(table.status),
  courseCategoryIdx: index("courses_category_idx").on(table.category),
  courseCreatedByIdx: index("courses_created_by_idx").on(table.createdBy),
  courseStatusCategoryIdx: index("courses_status_category_idx").on(
    table.status,
    table.category
  ),
}));

// Kategori kursus yang dikelola admin (sumber kebenaran dropdown/filter).
// `courses.category` menyimpan NAMA kategori (varchar, tanpa FK) agar kursus
// lama tetap tampil bila kategorinya dinonaktifkan/dihapus.
// Baris aktif = boleh dipakai kursus baru; nonaktif = disembunyikan dari
// pilihan tapi tetap valid untuk kursus yang sudah memakainya.
export const courseCategories = mysqlTable(
  "course_categories",
  {
    id: int("id").autoincrement().primaryKey(),
    slug: varchar("slug", { length: 100 }).notNull().unique(),
    name: varchar("name", { length: 100 }).notNull().unique(),
    isActive: boolean("is_active").notNull().default(true),
    sortOrder: int("sort_order").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    activeSortIdx: index("course_categories_active_sort_idx").on(
      table.isActive,
      table.sortOrder,
      table.id
    ),
  })
);

// Relasi pengampu: satu Course tepat satu Instruktur aktif; satu Instruktur
// boleh mengampu banyak Course. Kolom isActive membedakan penugasan aktif
// dari riwayat (penggantian menonaktifkan baris lama, bukan menghapusnya).
// Dipakai menegakkan "instruktur mengelola kursus tanggung jawabnya".
export const courseInstructors = mysqlTable(
  "course_instructors",
  {
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    isActive: boolean("is_active").notNull().default(true),
    assignedAt: timestamp("assigned_at").defaultNow().notNull(),
  },
  (table) => ({
    pk: primaryKey({
      columns: [table.courseId, table.userId],
    }),
    // Arah sebaliknya: kursus per instruktur (listMyCourses, dasbor).
    courseInstructorUserIdx: index("course_instructors_user_idx").on(
      table.userId
    ),
    // Lookup penugasan aktif per kursus (validasi publish, daftar pengampu).
    courseInstructorActiveIdx: index("course_instructors_active_idx").on(
      table.courseId,
      table.isActive
    ),
  })
);

// Pengajuan penerbitan kursus: instruktur (pengampu/pembuat) meminta,
// admin menyetujui (kursus jadi published) atau menolak (wajib alasan).
// Satu antrean pending per kursus; setelah ditolak boleh diajukan ulang.
export const coursePublishRequests = mysqlTable(
  "course_publish_requests",
  {
    id: int("id").autoincrement().primaryKey(),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    requestedBy: int("requested_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    // Catatan instruktur saat mengajukan (opsional, mis. "materi sudah lengkap").
    note: varchar("note", { length: 500 }),
    status: mysqlEnum("status", ["pending", "approved", "rejected"])
      .notNull()
      .default("pending"),
    decidedBy: int("decided_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    decidedAt: timestamp("decided_at"),
    // Alasan keputusan admin (wajib saat menolak).
    decidedNote: varchar("decided_note", { length: 500 }),
    // Kapan instruktur melihat keputusan (NULL = belum dibaca; badge nav).
    seenAt: timestamp("seen_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    publishRequestStatusIdx: index("course_publish_requests_status_idx").on(
      table.status
    ),
    publishRequestCourseIdx: index("course_publish_requests_course_idx").on(
      table.courseId
    ),
    // Antrean "pengajuanku" per instruktur.
    publishRequestByIdx: index("course_publish_requests_by_idx").on(
      table.requestedBy
    ),
  })
);

// Bucket rate limiting bersama (multi-instance) — hanya bila RATE_LIMIT_STORE=db.
// Kunci selalu hasil SHA-256 (bucketKey char 64), tidak pernah identifier mentah.
export const rateLimitCounters = mysqlTable(
  "rate_limit_counters",
  {
    bucketKey: char("bucket_key", { length: 64 }).primaryKey(),
    windowStart: bigint("window_start", { mode: "number" }).notNull(),
    prevCount: int("prev_count").notNull().default(0),
    currCount: int("curr_count").notNull().default(0),
    tokens: double("tokens").notNull().default(0),
    lastRefill: bigint("last_refill", { mode: "number" }).notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    rateLimitWindowIdx: index("rate_limit_counters_window_idx").on(table.windowStart),
  })
);

export const modules = mysqlTable("modules", {
  id: int("id").autoincrement().primaryKey(),
  courseId: int("course_id")
    .notNull()
    .references(() => courses.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  title: varchar("title", { length: 255 }).notNull(),
  description: text("description"),
  type: mysqlEnum("type", ["materi", "tugas", "kuis"]).notNull(),
  position: int("position").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
}, (table) => ({
  courseIdx: index("modules_course_idx").on(table.courseId),
}));

// Hierarki frontend: Course -> Modul -> Sub-Modul -> Materi.
// Kolom `materials` flat di UI adalah turunan kompatibilitas, bukan tabel.
export const subModules = mysqlTable("sub_modules", {
  id: int("id").autoincrement().primaryKey(),
  moduleId: int("module_id")
    .notNull()
    .references(() => modules.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  title: varchar("title", { length: 255 }).notNull(),
  description: text("description"),
  position: int("position").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
},
(table) => ({
  subModuleIdx: index("sub_modules_module_idx").on(table.moduleId),
}));

export const materials = mysqlTable("materials", {
  id: int("id").autoincrement().primaryKey(),
  moduleId: int("module_id")
    .notNull()
    .references(() => modules.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  // Keanggotaan sub-modul. Nullable: materi lama tetap valid tanpa sub-modul.
  subModuleId: int("sub_module_id").references(() => subModules.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  title: varchar("title", { length: 255 }).notNull(),
  // Jenis materi sesuai UI (7 nilai, dinormalisasi ke materi/tugas/kuis di klien).
  type: mysqlEnum("type", [
    "materi",
    "tugas",
    "kuis",
    "video",
    "bacaan",
    "audio",
    "foto",
  ])
    .notNull()
    .default("materi"),
  duration: varchar("duration", { length: 50 }),
  // Dokumen JSON Tiptap (diserialisasi). MEDIUMTEXT agar muat dokumen kaya;
  // base64 dilarang via validasi aplikasi (lihat modul materials).
  content: mediumtext("content"),
  // Versi skema node konten — pengaman kompatibilitas render.
  contentSchemaVersion: int("content_schema_version").notNull().default(1),
  // Ambang kelulusan kuis (0–100, default 70). Hanya bermakna untuk type='kuis';
  // materi non-kuis mengabaikan kolom ini (bukan persyaratan kelulusan).
  passScore: int("pass_score").notNull().default(70),
  position: int("position").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
}, (table) => ({
  moduleIdx: index("materials_module_idx").on(table.moduleId),
  materialSubModuleIdx: index("materials_submodule_idx").on(table.subModuleId),
}));

// Metadata berkas yang disimpan di disk server (Opsi A).
// Byte berkas TIDAK di database — kolom ini hanya penunjuk + metadata.
export const files = mysqlTable("files", {
  id: int("id").autoincrement().primaryKey(),
  // Pemilik NULL = unggahan publik tanpa akun (mis. pengajuan instruktur).
  // Berkas jenis applicant_* hanya boleh dibaca admin (lihat serveFile).
  ownerUserId: int("owner_user_id").references(() => users.id, {
    onDelete: "cascade",
    onUpdate: "cascade",
  }),
  kind: mysqlEnum("kind", [
    "image",
    "audio",
    "pdf",
    "cover",
    "assignment",
    "applicant_image",
    "applicant_cv",
    "payment_proof",
    "avatar",
    "profile_cover",
    "signature",
  ])
    .notNull()
    .default("image"),
  originalName: varchar("original_name", { length: 255 }).notNull(),
  mimeType: varchar("mime_type", { length: 100 }).notNull(),
  sizeBytes: int("size_bytes").notNull().default(0),
  // Dimensi gambar hasil optimasi (NULL = berkas lama pra-optimasi / non-gambar).
  width: int("width"),
  height: int("height"),
  // Ukuran byte SEBELUM optimasi (untuk audit perbandingan); NULL bila dilewati.
  originalSizeBytes: int("original_size_bytes"),
  storageKey: varchar("storage_key", { length: 255 }).notNull().unique(),
  url: varchar("url", { length: 500 }).notNull(),
  sha256: varchar("sha256", { length: 64 }),
  createdAt: timestamp("created_at").defaultNow().notNull(),
},
(table) => ({
  // Lookup berkas per pemilik (profil, unggahan saya).
  fileOwnerIdx: index("files_owner_idx").on(table.ownerUserId),
}));

// Varian responsif gambar hasil optimasi (untuk srcset frontend).
// Satu baris per lebar: file turunan dari `files` yang sama, dihapus
// berjenjang (FK cascade) tetapi byte di disk dibersihkan manual
// (lihat deleteFileById) karena DB tak tahu filesystem.
export const fileVariants = mysqlTable(
  "file_variants",
  {
    id: int("id").autoincrement().primaryKey(),
    fileId: int("file_id")
      .notNull()
      .references(() => files.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    width: int("width").notNull(),
    storageKey: varchar("storage_key", { length: 255 }).notNull().unique(),
    sizeBytes: int("size_bytes").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    variantFileIdx: index("file_variants_file_idx").on(table.fileId),
  })
);

export const enrollments = mysqlTable(
  "enrollments",
  {
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // Asal pendaftaran: free | voucher | manual | payment:<gateway>.
    // Nilai sah final diputuskan saat kebijakan pembayaran ditetapkan.
    source: varchar("source", { length: 50 }).notNull(),
    status: mysqlEnum("status", [
      "active",
      "completed",
      "expired",
      "cancelled",
    ])
      .notNull()
      .default("active"),
    enrolledAt: timestamp("enrolled_at").defaultNow().notNull(),
  },
  (table) => ({
    pk: primaryKey({
      columns: [table.userId, table.courseId],
    }),
    // Optimasi daftar peserta per kursus (eligibility/dashboard): filter courseId+status.
    courseStatusIdx: index("enrollments_course_status_idx").on(
      table.courseId,
      table.status
    ),
    // Laporan admin: filter status + rentang tanggal (admin.service.ts).
    enrollmentStatusEnrolledIdx: index("enrollments_status_enrolled_idx").on(
      table.status,
      table.enrolledAt
    ),
  })
);

// Riwayat percobaan kuis: tiap baris satu percobaan.
// Nilai terbaik = MAX(score) per user+materi; ambang lulus per percobaan.
// Kolom answers + snapshot diisi server saat menilai (audit); baris lama
// (pra-Batch 1) boleh NULL karena berasal dari era skor demo.
export interface QuizAttemptAnswer {
  questionId: number;
  optionId: number | null;
}

export interface QuizSnapshotOption {
  id: number;
  position: number;
  optionText: string;
  isCorrect: boolean;
}

export interface QuizSnapshotQuestion {
  id: number;
  position: number;
  questionText: string;
  explanation: string | null;
  imageUrl: string | null;
  audioUrl: string | null;
  fileUrl: string | null;
  fileName: string | null;
  options: QuizSnapshotOption[];
}

export interface QuizSnapshot {
  questions: QuizSnapshotQuestion[];
}

export const quizAttempts = mysqlTable("quiz_attempts", {
  id: int("id").autoincrement().primaryKey(),
  userId: int("user_id")
    .notNull()
    .references(() => users.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  materialId: int("material_id")
    .notNull()
    .references(() => materials.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  score: int("score").notNull(),
  total: int("total"),
  correct: int("correct"),
  passScore: int("pass_score").notNull().default(70),
  // Jawaban mentah peserta per percobaan (selalu diisi server untuk attempt baru).
  answers: json("answers").$type<QuizAttemptAnswer[]>(),
  // Snapshot soal+opsi+kunci saat dinilai — audit tetap valid walau soal berubah.
  snapshot: json("snapshot").$type<QuizSnapshot>(),
  attemptedAt: timestamp("attempted_at").defaultNow().notNull(),
},
(table) => ({
  userMaterialIdx: index("quiz_attempts_user_material_idx").on(
    table.userId,
    table.materialId
  ),
  // Batch eligibility per materi: filter materialId (+userId) (certificate.service.ts).
  materialUserIdx: index("quiz_attempts_material_user_idx").on(
    table.materialId,
    table.userId
  ),
}));

// Bank soal kuis MVP: pilihan ganda, tepat satu benar per soal.
// Soal & kunci hidup di server agar penilaian otomatis aman
// (skor kiriman klien tidak dipercaya).
export const quizQuestions = mysqlTable(
  "quiz_questions",
  {
    id: int("id").autoincrement().primaryKey(),
    materialId: int("material_id")
      .notNull()
      .references(() => materials.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    position: int("position").notNull(),
    questionText: text("question_text").notNull(),
    explanation: text("explanation"),
    // Lampiran opsional per soal (URL berkas server /api/v1/files/...,
    // diunggah via POST /uploads; NULL = tanpa lampiran).
    imageUrl: varchar("image_url", { length: 500 }),
    audioUrl: varchar("audio_url", { length: 500 }),
    fileUrl: varchar("file_url", { length: 500 }),
    fileName: varchar("file_name", { length: 255 }),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    materialIdx: index("quiz_questions_material_idx").on(table.materialId),
  })
);

export const quizOptions = mysqlTable(
  "quiz_options",
  {
    id: int("id").autoincrement().primaryKey(),
    questionId: int("question_id")
      .notNull()
      .references(() => quizQuestions.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    position: int("position").notNull(),
    optionText: text("option_text").notNull(),
    isCorrect: boolean("is_correct").notNull().default(false),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    questionIdx: index("quiz_options_question_idx").on(table.questionId),
  })
);

// Riwayat pengumpulan tugas: kumpul ulang tanpa batas (satu baris per kumpul).
// Kolom identitas + Drive mengikuti kontrak proxy frontend
// (/api/assignments/*); integrasi Drive diputuskan terpisah.
// fileId menautkan ke tabel files (kind='assignment') agar proteksi akses
// berkas dapat ditegakkan; filePath menyimpan snapshot URL konten.
// Penilaian: gradedBy/gradedAt + decision eksplisit (passed/failed/
// revision_requested); lulus bersifat menempel (EXISTS passed).
export const submissions = mysqlTable(
  "submissions",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    materialId: int("material_id")
      .notNull()
      .references(() => materials.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    fileId: int("file_id").references(() => files.id, {
      onDelete: "restrict",
      onUpdate: "cascade",
    }),
    filePath: varchar("file_path", { length: 500 }).notNull(),
    studentName: varchar("student_name", { length: 100 }),
    studentNim: varchar("student_nim", { length: 30 }),
    note: text("note"),
    driveFileId: varchar("drive_file_id", { length: 255 }),
    driveLink: varchar("drive_link", { length: 500 }),
    score: int("score"),
    feedback: text("feedback"),
    // Rincian rubrik K-06 (Kelengkapan/Ketepatan isi/Kerapian, 0–100).
    // NULL = dinilai langsung tanpa rubrik (kompatibel nilai lama).
    // Skor efektif = rata-rata bulat, dihitung SERVER saat rubrik dikirim.
    rubricScores: json("rubric_scores").$type<{
      kelengkapan: number;
      ketepatan: number;
      kerapian: number;
    }>(),
    gradedBy: int("graded_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    gradedAt: timestamp("graded_at"),
    status: mysqlEnum("status", [
      "submitted",
      "reviewed",
      "revision_requested",
      "passed",
      "failed",
    ])
      .notNull()
      .default("submitted"),
    submittedAt: timestamp("submitted_at").defaultNow().notNull(),
  },
  (table) => ({
    materialUserIdx: index("submissions_material_user_idx").on(
      table.materialId,
      table.userId
    ),
    // Riwayat per peserta + antrean nilai per materi (dashboard, certificates).
    submissionUserIdx: index("submissions_user_idx").on(table.userId),
    // Proteksi akses berkas via fileId (submission.service.ts).
    submissionFileIdx: index("submissions_file_idx").on(table.fileId),
    // Agregat antrean per materi+status (dashboard.service.ts).
    submissionMaterialStatusIdx: index("submissions_material_status_idx").on(
      table.materialId,
      table.status
    ),
  })
);

export const progress = mysqlTable(
  "progress",
  {
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    materialId: int("material_id")
      .notNull()
      .references(() => materials.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    completedAt: timestamp("completed_at").defaultNow().notNull(),
  },
  (table) => ({
    pk: primaryKey({
      columns: [table.userId, table.materialId],
    }),
    // Batch progres per materi (eligibility): filter materialId.
    materialIdx: index("progress_material_idx").on(table.materialId),
  })
);

// Voucher resmi: terikat kursus, batas pakai, riwayat penukaran.
// Pemetaan status UI: Aktif~available/assigned, Habis/Digunakan~redeemed,
// Kedaluwarsa~expired, Dinonaktifkan~revoked.
export const vouchers = mysqlTable(
  "vouchers",
  {
    code: varchar("code", { length: 100 }).primaryKey(),
    courseId: int("course_id").references(() => courses.id, {
      onDelete: "restrict",
      onUpdate: "cascade",
    }),
    kind: mysqlEnum("kind", ["personal", "umum", "diskon"]).notNull().default("umum"),
    maxUses: int("max_uses").notNull().default(1),
    /** Diskon khusus kind="diskon" (K-03 opsi A): percent 1–100 atau nominal rupiah. */
    discountType: mysqlEnum("discount_type", ["percent", "nominal"]),
    discountValue: int("discount_value"),
    usedCount: int("used_count").notNull().default(0),
    assignedUserId: int("assigned_user_id").references(() => users.id, {
      onDelete: "restrict",
      onUpdate: "cascade",
    }),
    expiresAt: timestamp("expires_at"),
    status: mysqlEnum("status", [
      "available",
      "assigned",
      "redeemed",
      "expired",
      "revoked",
    ])
      .notNull()
      .default("available"),
  },
  (table) => ({
    courseIdx: index("vouchers_course_idx").on(table.courseId),
    // Filter daftar admin (voucher.service.ts): status / kind / assigned.
    voucherStatusIdx: index("vouchers_status_idx").on(table.status),
    voucherKindIdx: index("vouchers_kind_idx").on(table.kind),
    voucherAssignedIdx: index("vouchers_assigned_idx").on(table.assignedUserId),
    // Grup status active/expired memakai expiresAt (voucher.service.ts).
    voucherStatusExpiresIdx: index("vouchers_status_expires_idx").on(
      table.status,
      table.expiresAt
    ),
  })
);

// Jejak audit penukaran: 1 baris per (voucher, akun, kursus) — basis anti-race K-03.
export const voucherRedemptions = mysqlTable(
  "voucher_redemptions",
  {
    id: int("id").autoincrement().primaryKey(),
    voucherCode: varchar("voucher_code", { length: 100 })
      .notNull()
      .references(() => vouchers.code, {
        onDelete: "restrict",
        onUpdate: "cascade",
      }),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    redeemedAt: timestamp("redeemed_at").defaultNow().notNull(),
  },
  (table) => ({
    voucherUserUniq: uniqueIndex("voucher_redemptions_voucher_user_uniq").on(
      table.voucherCode,
      table.userId
    ),
    // Laporan admin per kursus + riwayat per peserta.
    redemptionCourseIdx: index("voucher_redemptions_course_idx").on(
      table.courseId
    ),
    redemptionUserIdx: index("voucher_redemptions_user_idx").on(table.userId),
  })
);

// Pembayaran manual QRIS + verifikasi admin (tanpa gateway).
// Alur: peserta ajukan (bukti bayar) → admin setujui/tolak.
// Setuju (nominal >= tagihan) → enrollment source "payment:manual" + audit.
// Satu antrean "menunggu" per (peserta, kursus); bukti boleh diunggah ulang
// selama masih menunggu.
export const payments = mysqlTable(
  "payments",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id").references(() => courses.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
    // Paket Learning Path (Tahap 1): satu pembayaran paket memberi entitlement
    // ke seluruh Course dalam Path. Tepat satu dari courseId/pathId yang terisi.
    // courseId NULL = pembayaran paket; pathId NULL = pembayaran individual.
    // FK set-null: riwayat pembayaran tetap utuh bila Path dihapus.
    pathId: int("path_id").references((): AnyMySqlColumn => learningPaths.id as unknown as AnyMySqlColumn, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    invoice: varchar("invoice", { length: 50 }).notNull().unique(),
    method: mysqlEnum("method", ["qris"]).notNull().default("qris"),
    amountExpected: int("amount_expected").notNull(),
    amountPaid: int("amount_paid"),
    voucherCode: varchar("voucher_code", { length: 100 }).references(() => vouchers.code, {
      onDelete: "restrict",
      onUpdate: "cascade",
    }),
    discountAmount: int("discount_amount").notNull().default(0),
    // Snapshot slug promo yang menang (non-stack: promo vs voucher, terbesar menang).
    // Tanpa FK agar riwayat tidak ikut berubah bila slug kampanye diubah.
    promoSlug: varchar("promo_slug", { length: 100 }),
    // Tautan grup patungan bila pembayaran ini adalah iuran anggota patungan.
    // FK set-null: riwayat pembayaran tetap utuh bila grup dihapus.
    patunganGroupId: int("patungan_group_id").references(() => patunganGroups.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    proofFileId: int("proof_file_id").references(() => files.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    status: mysqlEnum("status", ["menunggu", "diverifikasi", "ditolak"])
      .notNull()
      .default("menunggu"),
    rejectReason: varchar("reject_reason", { length: 500 }),
    // Gateway pembayaran: manual (QRIS statis + verifikasi admin, lawas)
    // atau doku (QRIS dinamis DOKU + webhook otomatis).
    gateway: varchar("gateway", { length: 20 }).notNull().default("manual"),
    // Referensi DOKU Direct API (null untuk antrean manual lawas).
    dokuReferenceId: varchar("doku_reference_id", { length: 100 }).unique(),
    // String EMVCo QRIS dinamis per invoice (nominal sudah termasuk diskon).
    // Pindai → nominal tampil otomatis di aplikasi pembayar.
    dokuQrString: text("doku_qr_string"),
    dokuExpiresAt: timestamp("doku_expires_at"),
    verifiedBy: int("verified_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    verifiedAt: timestamp("verified_at"),
    // Kapan peserta melihat keputusan (NULL = belum dibaca; badge bell).
    studentSeenAt: timestamp("student_seen_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    paymentUserCourseIdx: index("payments_user_course_idx").on(
      table.userId,
      table.courseId,
      table.status
    ),
    paymentPatunganGroupIdx: index("payments_patungan_group_idx").on(
      table.patunganGroupId
    ),
    // Antrean admin (status / kursus) + daftar milik sendiri (userId+status).
    paymentStatusIdx: index("payments_status_idx").on(table.status),
    paymentCourseIdx: index("payments_course_idx").on(table.courseId),
    // Pembelian paket Path (Tahap 1): lookup antrean per (user, path, status).
    paymentPathIdx: index("payments_path_idx").on(table.pathId),
    paymentUserStatusIdx: index("payments_user_status_idx").on(
      table.userId,
      table.status
    ),
    // Rekonsiliasi promo patungan (promo.service.ts).
    paymentPromoSlugIdx: index("payments_promo_slug_idx").on(table.promoSlug),
    // Laporan admin: filter status + rentang tanggal (admin.service.ts).
    paymentStatusCreatedIdx: index("payments_status_created_idx").on(
      table.status,
      table.createdAt
    ),
  })
);

// Bagi hasil instruktur: persen global (satu baris id=1) + minimal penarikan.
// Diubah admin; snapshot persen per pembayaran dicatat di revenue_ledger
// agar perubahan tidak mengubah hak yang sudah terjadi.
export const revenueSettings = mysqlTable("revenue_settings", {
  id: int("id").autoincrement().primaryKey(),
  instructorPercent: int("instructor_percent").notNull().default(70),
  minWithdrawal: int("min_withdrawal").notNull().default(100000),
  updatedBy: int("updated_by").references(() => users.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
});

// Snapshot hak instruktur per pembayaran terverifikasi (anti-retroaktif).
// Satu baris per paymentId; diisi saat grant sukses (manual + webhook DOKU).
export const revenueLedger = mysqlTable(
  "revenue_ledger",
  {
    id: int("id").autoincrement().primaryKey(),
    paymentId: int("payment_id")
      .notNull()
      .references(() => payments.id, {
        onDelete: "restrict",
        onUpdate: "cascade",
      }),
    instructorId: int("instructor_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    amountPaid: int("amount_paid").notNull(),
    percent: int("percent").notNull(),
    amount: int("amount").notNull(),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    ledgerInstructorIdx: index("revenue_ledger_instructor_idx").on(table.instructorId),
    ledgerCourseIdx: index("revenue_ledger_course_idx").on(table.courseId),
    // Tahap 1 paket Path: satu pembayaran paket -> banyak baris (satu per Course).
    // Keunikan per (payment, course) menjaga idempoten retry webhook/verify.
    ledgerPaymentCourseUniq: uniqueIndex("revenue_ledger_payment_course_uniq").on(
      table.paymentId,
      table.courseId
    ),
  })
);

// Pengajuan penarikan instruktur: rekening diisi tiap pengajuan
// (tanpa rekening tersimpan). Transfer dilakukan manual di luar sistem;
// admin menandai berhasil / menolak dengan alasan.
export const payouts = mysqlTable(
  "payouts",
  {
    id: int("id").autoincrement().primaryKey(),
    instructorId: int("instructor_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    amount: int("amount").notNull(),
    bankName: varchar("bank_name", { length: 100 }).notNull(),
    accountNumber: varchar("account_number", { length: 50 }).notNull(),
    accountName: varchar("account_name", { length: 150 }).notNull(),
    status: mysqlEnum("status", ["diajukan", "diproses", "berhasil", "ditolak"])
      .notNull()
      .default("diajukan"),
    rejectReason: varchar("reject_reason", { length: 500 }),
    decidedBy: int("decided_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    decidedAt: timestamp("decided_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    payoutsInstructorIdx: index("payouts_instructor_idx").on(table.instructorId),
    payoutsStatusIdx: index("payouts_status_idx").on(table.status),
    // Ringkasan per instruktur + status (revenue.service.ts).
    payoutsInstructorStatusIdx: index("payouts_instructor_status_idx").on(
      table.instructorId,
      table.status
    ),
  })
);

// Jejak audit tindakan administratif dan perubahan hak akses
// (pemberian/pencabutan akses manual, penerbitan/pencabutan sertifikat, dsb).
export const auditLogs = mysqlTable("audit_logs", {
  id: int("id").autoincrement().primaryKey(),
  actorUserId: int("actor_user_id").references(() => users.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  action: varchar("action", { length: 100 }).notNull(),
  targetType: varchar("target_type", { length: 50 }).notNull(),
  targetIdInt: int("target_id_int"),
  targetIdStr: varchar("target_id_str", { length: 100 }),
  metadata: json("metadata").$type<Record<string, unknown>>(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
},
(table) => ({
  // Riwayat kurikulum per materi + filter aksi/aktor (curricula.service.ts).
  auditActionIdx: index("audit_logs_action_idx").on(table.action),
  auditActorIdx: index("audit_logs_actor_idx").on(table.actorUserId),
  auditTargetIdx: index("audit_logs_target_idx").on(
    table.targetType,
    table.targetIdInt
  ),
}));

// Sertifikat per modul (K-05) + satu baris per (peserta, kursus) untuk
// sertifikat tingkat kursus (moduleId NULL; terbit bila semua modul tuntas).
// Kelayakan dievaluasi sekali saat penerbitan; snapshot persyaratan + nama
// penerima diarsipkan agar materi baru belakangan tidak menginvalidasi.
// Modul: UNIQUE(userId, moduleId) + transaksi = idempoten anti-ganda.
// Kursus: keunikan aplikasi (cek-dalam-transaksi + retry tabrakan kode).
export const certificates = mysqlTable(
  "certificates",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    moduleId: int("module_id")
      .references(() => modules.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // Konteks Path (Tahap Learning Path): NULL = pra-Path / modul-kursus lama.
    // Sertifikat per Course-Path: moduleId NULL + pathEnrollmentId NOT NULL.
    // Tetap valid walau cabang ditukar (leave tidak menyentuh baris ini).
    pathEnrollmentId: int("path_enrollment_id").references(
      (): AnyMySqlColumn => pathEnrollments.id as unknown as AnyMySqlColumn,
      {
        onDelete: "cascade",
        onUpdate: "cascade",
      }
    ),
    // NULL = sertifikat level kursus (terbit bila semua modul tuntas,
    // Fase B). Keunikan sertifikat kursus (satu per peserta+kursus)
    // ditegakkan di lapisan aplikasi (cek-dulu-dalam-transaksi +
    // retry tabrakan kode) karena indeks unik tak mencakup NULL.
    // ID kredensial deterministik ala frontend lawas, mis. ATS-2026-C1-M1.
    // Dipertahankan nullable demi kompatibilitas seed lama; kode verifikasi
    // resmi adalah `code` (unik per sertifikat, tak tertebak).
    credentialId: varchar("credential_id", { length: 100 }).unique(),
    // Kode verifikasi unik buatan server, mis. ATS-2026-3F9AC2E1.
    code: varchar("code", { length: 32 }).notNull().unique(),
    // Snapshot nama penerima saat terbit; ganti nama profil tak mengubahnya.
    recipientName: varchar("recipient_name", { length: 100 }).notNull(),
    // Arsip persyaratan saat kelayakan diverifikasi (audit Tahap 3).
    // Sertifikat kursus (moduleId NULL): materials agregat + courseModules per modul.
    requirementsSnapshot: json("requirements_snapshot").$type<{
      evaluatedAt: string;
      materials: Array<{
        materialId: number;
        title: string;
        type: string;
        state: string;
      }>;
      courseModules?: Array<{ moduleId: number; title: string; eligible: boolean }>;
    }>(),
    // issued = berlaku; revoked = dicabut pengelola; superseded = modul
    // yang digantikan sertifikat kursus (disembunyikan dari daftar).
    status: mysqlEnum("status", ["issued", "revoked", "superseded"])
      .notNull()
      .default("issued"),
    revokeReason: varchar("revoke_reason", { length: 500 }),
    revokedBy: int("revoked_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    revokedAt: timestamp("revoked_at"),
    issuedAt: timestamp("issued_at").defaultNow().notNull(),
  },
  (table) => ({
    userModuleUniq: uniqueIndex("certificates_user_module_uniq").on(
      table.userId,
      table.moduleId
    ),
    // Optimasi baca instruktur: filter courseId+status (riwayat/summary) dan moduleId.
    courseStatusIdx: index("certificates_course_status_idx").on(
      table.courseId,
      table.status
    ),
    moduleIdx: index("certificates_module_idx").on(table.moduleId),
    // Konteks Path: lookup sertifikat per enrollment Path + keunikan
    // per-Course-Path (retry paralel aman, tetap valid setelah tukar cabang).
    pathEnrollmentIdx: index("certificates_path_enrollment_idx").on(
      table.pathEnrollmentId
    ),
    userCoursePathUniq: uniqueIndex(
      "certificates_user_course_path_uniq"
    ).on(table.userId, table.courseId, table.pathEnrollmentId),
    issuedIdx: index("certificates_issued_idx").on(table.issuedAt),
    // Sertifikat milik peserta per kursus (profil / verifikasi kelulusan).
    certificateUserCourseIdx: index("certificates_user_course_idx").on(
      table.userId,
      table.courseId
    ),
    // Daftar milik sendiri: userId + status + urut terbit (certificate.service.ts).
    certificateUserStatusIssuedIdx: index(
      "certificates_user_status_issued_idx"
    ).on(table.userId, table.status, table.issuedAt),
    // Laporan admin: filter status + rentang terbit (admin.service.ts).
    certificateStatusIssuedIdx: index("certificates_status_issued_idx").on(
      table.status,
      table.issuedAt
    ),
  })
);

// Registrasi tertunda alur OTP email (K-01: publik hanya student).
// Akun permanen di `users` baru dibuat saat kode diverifikasi
// (POST /auth/verify-email). Satu baris aktif per email.
export const emailVerificationPending = mysqlTable(
  "email_verification_pending",
  {
    email: varchar("email", { length: 191 }).primaryKey(),
    name: varchar("name", { length: 100 }).notNull(),
    // Username pilihan pendaftar; disalin ke `users` saat OTP terverifikasi.
    username: varchar("username", { length: 50 }),
    passwordHash: varchar("password_hash", { length: 255 }).notNull(),
    codeHash: varchar("code_hash", { length: 64 }).notNull(),
    expiresAt: timestamp("expires_at").notNull(),
    attempts: int("attempts").notNull().default(0),
    lastSentAt: timestamp("last_sent_at").defaultNow().notNull(),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    // Cek keunikan username lintas antrean + users (auth.service.ts).
    pendingUsernameIdx: index("email_verification_pending_username_idx").on(
      table.username
    ),
  })
);

// Pengajuan minat menjadi instruktur (formulir publik /menjadi-instruktur).
// BUKAN akun (K-01): akun resmi tetap lahir dari undangan admin
// (POST /admin/invitations → /invitations/accept). Satu email satu pengajuan.
export const instructorApplications = mysqlTable(
  "instructor_applications",
  {
    id: int("id").autoincrement().primaryKey(),
    // Kode pelacakan pendaftar, mis. APL-7KQ2XA.
    code: varchar("code", { length: 12 }).notNull().unique(),
    name: varchar("name", { length: 100 }).notNull(),
    email: varchar("email", { length: 191 }).notNull().unique(),
    about: text("about"),
    skills: varchar("skills", { length: 255 }),
    youtubeTutorial: varchar("youtube_tutorial", { length: 500 }),
    youtubeChannel: varchar("youtube_channel", { length: 500 }),
    linkedin: varchar("linkedin", { length: 500 }),
    referralEmail: varchar("referral_email", { length: 191 }),
    photoFileId: int("photo_file_id").references(() => files.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    cvFileId: int("cv_file_id").references(() => files.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    cvName: varchar("cv_name", { length: 255 }),
    cvSize: int("cv_size").notNull().default(0),
    status: mysqlEnum("status", [
      "submitted",
      "under_review",
      "approved",
      "rejected",
    ])
      .notNull()
      .default("submitted"),
    reviewNote: text("review_note"),
    reviewedBy: int("reviewed_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    reviewedAt: timestamp("reviewed_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    emailIdx: index("instructor_applications_email_idx").on(table.email),
    // Antrean admin: filter status + urut terbaru (application.service.ts).
    applicationStatusCreatedIdx: index(
      "instructor_applications_status_created_idx"
    ).on(table.status, table.createdAt),
  })
);

// OTP reset password. Respons lupa-password selalu generik agar tidak
// membocorkan daftar email terdaftar. Satu baris aktif per email.
export const passwordResetOtps = mysqlTable("password_reset_otps", {
  email: varchar("email", { length: 191 }).primaryKey(),
  codeHash: varchar("code_hash", { length: 64 }).notNull(),
  expiresAt: timestamp("expires_at").notNull(),
  attempts: int("attempts").notNull().default(0),
  lastSentAt: timestamp("last_sent_at").defaultNow().notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

// Promo kurasi admin (diskon persen / pajang / patungan).
// Diskon fase 1: percent-only 1–90 (ditegakkan di Zod, bukan DB).
// `status: pending` + `proposedBy` disiapkan untuk alur usulan instruktur
// (fase 2) tanpa mengubah kontrak publik.
export const promoCampaigns = mysqlTable(
  "promo_campaigns",
  {
    id: int("id").autoincrement().primaryKey(),
    slug: varchar("slug", { length: 100 }).notNull().unique(),
    title: varchar("title", { length: 200 }).notNull(),
    badgeLabel: varchar("badge_label", { length: 100 }),
    /** Sampul promo untuk highlight (URL http(s) atau path /api/...); NULL = fallback. */
    coverImage: varchar("cover_image", { length: 500 }),
    type: mysqlEnum("type", ["diskon", "kurasi", "patungan"]).notNull().default("diskon"),
    discountPercent: int("discount_percent"),
    status: mysqlEnum("status", ["draft", "active", "archived"]).notNull().default("draft"),
    startsAt: timestamp("starts_at"),
    endsAt: timestamp("ends_at"),
    proposedBy: int("proposed_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    createdBy: int("created_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    promoStatusIdx: index("promo_campaigns_status_idx").on(table.status),
    // Filter tipe patungan + status aktif (patungan.service.ts).
    promoTypeIdx: index("promo_campaigns_type_idx").on(table.type),
    // Pencarian kampanye aktif per tipe + status (promo/patungan.service.ts).
    promoTypeStatusIdx: index("promo_campaigns_type_status_idx").on(
      table.type,
      table.status
    ),
  })
);

// Keanggotaan kursus per promo (kurasi per kursus, bukan global).
export const promoCourses = mysqlTable(
  "promo_courses",
  {
    campaignId: int("campaign_id")
      .notNull()
      .references(() => promoCampaigns.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    position: int("position").notNull().default(0),
    customBadge: varchar("custom_badge", { length: 100 }),
    // Harga khusus patungan (total grup) untuk kursus ini di kampanye ini.
    // NULL = ikut harga kursus. Hanya bermakna bila kampanye bertipe patungan.
    patunganPrice: int("patungan_price"),
  },
  (table) => ({
    pk: primaryKey({ columns: [table.campaignId, table.courseId] }),
    promoCourseIdx: index("promo_courses_course_idx").on(table.courseId),
  })
);

// Pengajuan instruktur agar kursusnya masuk promo (wajib approve admin).
// Jalur admin langsung (promo_courses) tetap ada; baris proposal TIDAK tampil
// di katalog publik — hanya jadi antrean sebelum approve.
export const promoCourseProposals = mysqlTable(
  "promo_course_proposals",
  {
    id: int("id").autoincrement().primaryKey(),
    campaignId: int("campaign_id")
      .notNull()
      .references(() => promoCampaigns.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    proposedBy: int("proposed_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    customBadge: varchar("custom_badge", { length: 100 }),
    // Usulan harga khusus patungan (total grup); NULL = ikut harga kursus.
    // Hanya bermakna bila kampanye bertipe patungan.
    patunganPrice: int("patungan_price"),
    note: varchar("note", { length: 500 }),
    status: mysqlEnum("status", ["pending", "approved", "rejected"])
      .notNull()
      .default("pending"),
    decidedBy: int("decided_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    decidedAt: timestamp("decided_at"),
    decidedNote: varchar("decided_note", { length: 500 }),
    // Kapan instruktur melihat keputusan (NULL = belum dibaca; badge nav).
    seenAt: timestamp("seen_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    proposalStatusIdx: index("promo_proposals_status_idx").on(table.status),
    proposalCourseIdx: index("promo_proposals_course_idx").on(table.courseId),
    proposalCampaignIdx: index("promo_proposals_campaign_idx").on(table.campaignId),
    // Antrean "usulan saya" per instruktur + filter kampanye+status.
    proposalProposedByIdx: index("promo_proposals_proposed_by_idx").on(
      table.proposedBy
    ),
    proposalCampaignStatusIdx: index("promo_proposals_campaign_status_idx").on(
      table.campaignId,
      table.status
    ),
  })
);

// Grup patungan: 1 grup = 1 kursus, anggota 2–15 (termasuk pembuat).
// Alur: pending (kumpul iuran sendiri-sendiri) → complete (semua approve
// → akses dibuka untuk semua sekaligus) / cancelled. Tidak ada akses
// parsial: tidak satu pun anggota mendapat akses sebelum grup complete.
export const patunganGroups = mysqlTable(
  "patungan_groups",
  {
    id: int("id").autoincrement().primaryKey(),
    // Kode grup untuk tampilan (mis. PTG-7KQ2XA), unik tak tertebak.
    code: varchar("code", { length: 20 }).notNull().unique(),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // Snapshot slug kampanye patungan yang dipakai saat grup dibuat.
    // Tanpa FK agar riwayat tidak ikut berubah bila slug kampanye diubah.
    promoSlug: varchar("promo_slug", { length: 100 }),
    memberCount: int("member_count").notNull(),
    // Snapshot nominal kursus saat grup dibuat (iuran dihitung dari ini).
    priceNominal: int("price_nominal").notNull(),
    status: mysqlEnum("status", ["pending", "complete", "cancelled", "expired"])
      .notNull()
      .default("pending"),
    // Batas waktu fase pending (dibuat + 3x24 jam). Lewat batas → expired
    // otomatis (lazy saat dibaca); slot anggota bebas ikut grup lain.
    expiresAt: timestamp("expires_at"),
    createdBy: int("created_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    cancelledBy: int("cancelled_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    cancelReason: varchar("cancel_reason", { length: 500 }),
    completedAt: timestamp("completed_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    patunganGroupCourseIdx: index("patungan_groups_course_idx").on(table.courseId),
    patunganGroupStatusIdx: index("patungan_groups_status_idx").on(table.status),
    // Rekonsiliasi kuota kampanye (promo.service.ts): slug + status.
    patunganGroupPromoSlugIdx: index("patungan_groups_promo_slug_idx").on(
      table.promoSlug,
      table.status
    ),
    // Lazy-expiry: pending + lewat batas (patungan.service.ts).
    patunganGroupStatusExpiresIdx: index(
      "patungan_groups_status_expires_idx"
    ).on(table.status, table.expiresAt),
  })
);

// Anggota grup patungan. `position` 0 = pembuat grup.
// `inviteStatus`: pending (diundang) → accepted (boleh bayar) | declined (keluar).
// Pembuat otomatis accepted. Tolak hanya bisa sebelum ada iuran masuk;
// nominal iuran dihitung ulang dari anggota aktif (non-declined).
// `paymentStatus`: unpaid → menunggu (bukti diunggah) → diverifikasi/ditolak.
// Grup complete hanya bila SEMUA anggota aktif diverifikasi.
export const patunganGroupMembers = mysqlTable(
  "patungan_group_members",
  {
    groupId: int("group_id")
      .notNull()
      .references(() => patunganGroups.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    position: int("position").notNull().default(0),
    inviteStatus: mysqlEnum("invite_status", ["pending", "accepted", "declined"])
      .notNull()
      .default("pending"),
    // Iuran anggota ini (total habis dibagi; jumlah = priceNominal grup).
    shareAmount: int("share_amount").notNull(),
    paymentStatus: mysqlEnum("payment_status", [
      "unpaid",
      "menunggu",
      "diverifikasi",
      "ditolak",
    ])
      .notNull()
      .default("unpaid"),
    paymentId: int("payment_id").references(() => payments.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    paidAt: timestamp("paid_at"),
  },
  (table) => ({
    pk: primaryKey({ columns: [table.groupId, table.userId] }),
    patunganMemberUserIdx: index("patungan_members_user_idx").on(table.userId),
    // Cek kelengkapan grup: semua anggota diverifikasi (patungan.service.ts).
    patunganMemberGroupPaymentIdx: index(
      "patungan_members_group_payment_idx"
    ).on(table.groupId, table.paymentStatus),
    // Filter anggota aktif vs keluar per grup (patungan.service.ts).
    patunganMemberGroupInviteIdx: index(
      "patungan_members_group_invite_idx"
    ).on(table.groupId, table.inviteStatus),
  })
);

// Relasi identitas provider eksternal (SSO kampus UNIRA/SIMAT).
// Satu user bisa punya banyak provider; satu identitas provider hanya
// menunjuk satu user. UNIQUE(provider, provider_user_id) mencegah duplikat
// saat dua login UNIRA bersamaan membuat akun (lihat unira.service.ts).
// NIM disimpan di provider_username untuk pencarian; identifier stabil
// (bila profil resmi sudah terkonfirmasi) di provider_user_id.
export const userAuthProviders = mysqlTable(
  "user_auth_providers",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    provider: varchar("provider", { length: 50 }).notNull().default("unira"),
    providerUserId: varchar("provider_user_id", { length: 191 }).notNull(),
    providerUsername: varchar("provider_username", { length: 100 }),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    providerUserUniq: uniqueIndex("user_auth_providers_provider_uid_uniq").on(
      table.provider,
      table.providerUserId
    ),
    providerUserIdx: index("user_auth_providers_user_idx").on(table.userId),
    providerUsernameIdx: index("user_auth_providers_username_idx").on(
      table.provider,
      table.providerUsername
    ),
  })
);

// ================= LEARNING PATH (Branching DAG) =================
// Tahap 1 expansion: Course sebagai referensi reusable (RESTRICT).
// Progres terisolasi per pathEnrollment (lihat pathCourseProgress).

export const learningPaths = mysqlTable(
  "learning_paths",
  {
    id: int("id").autoincrement().primaryKey(),
    slug: varchar("slug", { length: 100 }).notNull().unique(),
    title: varchar("title", { length: 200 }).notNull(),
    description: text("description"),
    coverImage: varchar("cover_image", { length: 500 }),
    status: mysqlEnum("status", ["draft", "published", "archived"])
      .notNull()
      .default("draft"),
    // Model builder: legacy = peta graph lama (nodes/edges/groups);
    // staged = susunan vertikal Tahap → (Jalur) → Kursus tanpa edge manual.
    // Path lama tetap legacy; hanya Path baru yang dibuat sebagai staged.
    builderMode: mysqlEnum("builder_mode", ["legacy", "staged"])
      .notNull()
      .default("legacy"),
    version: int("version").notNull().default(1),
    // Harga paket Learning Path (Tahap 1 pembelian paket).
    // 0 = gratis (cukup enroll). >0 = wajib bayar paket atau per-Course.
    // Label tampil ("GRATIS" / "Rp...") + nominal untuk logika paket.
    priceLabel: varchar("price_label", { length: 100 }).notNull().default("GRATIS"),
    priceNominal: int("price_nominal").notNull().default(0),
    createdBy: int("created_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    publishedAt: timestamp("published_at"),
    archivedAt: timestamp("archived_at"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    pathStatusIdx: index("learning_paths_status_idx").on(table.status),
    pathStatusPublishedIdx: index("learning_paths_status_published_idx").on(
      table.status,
      table.publishedAt
    ),
  })
);

export const learningPathNodes = mysqlTable(
  "learning_path_nodes",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "restrict",
        onUpdate: "cascade",
      }),
    nodeKey: varchar("node_key", { length: 64 }).notNull(),
    isStart: boolean("is_start").notNull().default(false),
    isRequired: boolean("is_required").notNull().default(true),
    position: int("position").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    nodePathIdx: index("learning_path_nodes_path_idx").on(table.pathId),
    nodeCourseIdx: index("learning_path_nodes_course_idx").on(table.courseId),
    nodePathCourseKeyUniq: uniqueIndex(
      "learning_path_nodes_path_course_key_uniq"
    ).on(table.pathId, table.courseId, table.nodeKey),
  })
);

export const learningPathEdges = mysqlTable(
  "learning_path_edges",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    fromNodeId: int("from_node_id")
      .notNull()
      .references(() => learningPathNodes.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    toNodeId: int("to_node_id")
      .notNull()
      .references(() => learningPathNodes.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    kind: mysqlEnum("kind", ["requires", "branch", "converge"])
      .notNull()
      .default("requires"),
    dependency: mysqlEnum("dependency", ["ALL", "ANY"])
      .notNull()
      .default("ALL"),
    branchGroupId: int("branch_group_id").references(
      (): AnyMySqlColumn => learningPathBranchGroups.id as unknown as AnyMySqlColumn,
      {
        onDelete: "set null",
        onUpdate: "cascade",
      }
    ),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    edgePathFromIdx: index("learning_path_edges_path_from_idx").on(
      table.pathId,
      table.fromNodeId
    ),
    edgeToIdx: index("learning_path_edges_to_idx").on(table.toNodeId),
    edgePathFromToUniq: uniqueIndex(
      "learning_path_edges_path_from_to_uniq"
    ).on(table.pathId, table.fromNodeId, table.toNodeId),
  })
);

export const learningPathBranchGroups = mysqlTable(
  "learning_path_branch_groups",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    key: varchar("key", { length: 64 }).notNull(),
    title: varchar("title", { length: 200 }).notNull(),
    description: text("description"),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    branchGroupPathIdx: index("learning_path_branch_groups_path_idx").on(
      table.pathId
    ),
    branchGroupPathKeyUniq: uniqueIndex(
      "learning_path_branch_groups_path_key_uniq"
    ).on(table.pathId, table.key),
  })
);

export const learningPathBranchOptions = mysqlTable(
  "learning_path_branch_options",
  {
    id: int("id").autoincrement().primaryKey(),
    groupId: int("group_id")
      .notNull()
      .references(() => learningPathBranchGroups.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    fromNodeId: int("from_node_id")
      .notNull()
      .references(() => learningPathNodes.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    entryNodeId: int("entry_node_id")
      .notNull()
      .references(() => learningPathNodes.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    title: varchar("title", { length: 200 }).notNull(),
    position: int("position").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    branchOptionGroupIdx: index("learning_path_branch_options_group_idx").on(
      table.groupId
    ),
    branchOptionFromIdx: index("learning_path_branch_options_from_idx").on(
      table.fromNodeId
    ),
    branchOptionGroupEntryUniq: uniqueIndex(
      "learning_path_branch_options_group_entry_uniq"
    ).on(table.groupId, table.entryNodeId),
  })
);

// Wali Path (monitoring saja; nilai tetap via course_instructors).
// canGrade = Course-teacher; viewPath = Path-teacher; publish = Admin.
export const learningPathTeachers = mysqlTable(
  "learning_path_teachers",
  {
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    assignedBy: int("assigned_by").references(() => users.id, {
      onDelete: "set null",
      onUpdate: "cascade",
    }),
    assignedAt: timestamp("assigned_at").defaultNow().notNull(),
  },
  (table) => ({
    pk: primaryKey({ columns: [table.pathId, table.userId] }),
    pathTeacherUserIdx: index("learning_path_teachers_user_idx").on(
      table.userId
    ),
  })
);

export const pathEnrollments = mysqlTable(
  "path_enrollments",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    status: mysqlEnum("status", ["active", "completed", "cancelled"])
      .notNull()
      .default("active"),
    enrolledAt: timestamp("enrolled_at").defaultNow().notNull(),
    completedAt: timestamp("completed_at"),
  },
  (table) => ({
    pathEnrollmentPathUserUniq: uniqueIndex(
      "path_enrollments_path_user_uniq"
    ).on(table.pathId, table.userId),
    pathEnrollmentUserStatusIdx: index(
      "path_enrollments_user_status_idx"
    ).on(table.userId, table.status),
    pathEnrollmentPathStatusIdx: index(
      "path_enrollments_path_status_idx"
    ).on(table.pathId, table.status),
  })
);

export const pathBranchSelections = mysqlTable(
  "path_branch_selections",
  {
    id: int("id").autoincrement().primaryKey(),
    pathEnrollmentId: int("path_enrollment_id")
      .notNull()
      .references(() => pathEnrollments.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    groupId: int("group_id")
      .notNull()
      .references(() => learningPathBranchGroups.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    optionId: int("option_id")
      .notNull()
      .references(() => learningPathBranchOptions.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    status: mysqlEnum("status", ["active", "left"])
      .notNull()
      .default("active"),
    selectedAt: timestamp("selected_at").defaultNow().notNull(),
    leftAt: timestamp("left_at"),
  },
  (table) => ({
    branchSelEnrollmentOptionUniq: uniqueIndex(
      "path_branch_selections_enrollment_option_uniq"
    ).on(table.pathEnrollmentId, table.optionId),
    branchSelEnrollmentStatusIdx: index(
      "path_branch_selections_enrollment_status_idx"
    ).on(table.pathEnrollmentId, table.status),
  })
);

export const pathBranchHistory = mysqlTable("path_branch_history", {
  id: int("id").autoincrement().primaryKey(),
  pathEnrollmentId: int("path_enrollment_id")
    .notNull()
    .references(() => pathEnrollments.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
  groupId: int("group_id").references(() => learningPathBranchGroups.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  optionId: int("option_id").references(() => learningPathBranchOptions.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  action: mysqlEnum("action", ["selected", "left", "reselected"]).notNull(),
  actorUserId: int("actor_user_id").references(() => users.id, {
    onDelete: "set null",
    onUpdate: "cascade",
  }),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const pathCourseProgress = mysqlTable(
  "path_course_progress",
  {
    id: int("id").autoincrement().primaryKey(),
    pathEnrollmentId: int("path_enrollment_id")
      .notNull()
      .references(() => pathEnrollments.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    nodeId: int("node_id").references(() => learningPathNodes.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
    status: mysqlEnum("status", [
      "locked",
      "available",
      "in_progress",
      "completed",
    ])
      .notNull()
      .default("locked"),
    progressPercent: int("progress_percent").notNull().default(0),
    completedAt: timestamp("completed_at"),
    updatedAt: timestamp("updated_at").defaultNow().onUpdateNow().notNull(),
  },
  (table) => ({
    courseProgressEnrollmentCourseNodeUniq: uniqueIndex(
      "path_course_progress_enrollment_course_node_uniq"
    ).on(table.pathEnrollmentId, table.courseId, table.nodeId),
    courseProgressEnrollmentStatusIdx: index(
      "path_course_progress_enrollment_status_idx"
    ).on(table.pathEnrollmentId, table.status),
  })
);

// ---------- Tahap (model staged; builder baru, satu halaman vertikal) ----------
// Path "staged" disusun Tahap → (Jalur) → Kursus tanpa edge manual.
// - Tahap Wajib: kursus menempel langsung ke stage (laneId NULL), semua wajib selesai.
// - Tahap Pilihan: kursus menempel lewat jalur (laneId terisi); cukup jalur terpilih yang selesai.
// Path lama (builder_mode legacy) tetap memakai nodes/edges/groups dan tidak tersentuh.

export const pathStages = mysqlTable(
  "path_stages",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // wajib = semua kursus tahap harus selesai; pilihan = cukup jalur terpilih yang selesai.
    kind: mysqlEnum("kind", ["wajib", "pilihan"]).notNull(),
    title: varchar("title", { length: 200 }).notNull(),
    position: int("position").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    pathStagePathIdx: index("path_stages_path_idx").on(table.pathId),
    pathStagePathPosIdx: index("path_stages_path_position_idx").on(
      table.pathId,
      table.position
    ),
  })
);

export const pathStageLanes = mysqlTable(
  "path_stage_lanes",
  {
    id: int("id").autoincrement().primaryKey(),
    stageId: int("stage_id")
      .notNull()
      .references(() => pathStages.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    title: varchar("title", { length: 200 }).notNull(),
    position: int("position").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    pathStageLaneStageIdx: index("path_stage_lanes_stage_idx").on(
      table.stageId
    ),
    pathStageLaneStagePosIdx: index("path_stage_lanes_stage_position_idx").on(
      table.stageId,
      table.position
    ),
  })
);

export const pathStageCourses = mysqlTable(
  "path_stage_courses",
  {
    id: int("id").autoincrement().primaryKey(),
    pathId: int("path_id")
      .notNull()
      .references(() => learningPaths.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    stageId: int("stage_id")
      .notNull()
      .references(() => pathStages.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // NULL = kursus langsung menempel ke tahap Wajib;
    // terisi = anggota jalur pada tahap Pilihan (wajib diisi untuk tahap pilihan).
    laneId: int("lane_id").references(() => pathStageLanes.id, {
      onDelete: "cascade",
      onUpdate: "cascade",
    }),
    courseId: int("course_id")
      .notNull()
      .references(() => courses.id, {
        onDelete: "restrict",
        onUpdate: "cascade",
      }),
    position: int("position").notNull().default(0),
    createdAt: timestamp("created_at").defaultNow().notNull(),
  },
  (table) => ({
    // Satu kursus hanya boleh muncul sekali dalam satu Path (aturan tahap 1).
    // pathId didenormalisasi agar aturan ini bisa ditegakkan unik di DB.
    pathStageCoursePathCourseUniq: uniqueIndex(
      "path_stage_courses_path_course_uniq"
    ).on(table.pathId, table.courseId),
    pathStageCourseStageIdx: index("path_stage_courses_stage_idx").on(
      table.stageId
    ),
    pathStageCourseLaneIdx: index("path_stage_courses_lane_idx").on(
      table.laneId
    ),
    pathStageCourseCourseIdx: index("path_stage_courses_course_idx").on(
      table.courseId
    ),
  })
);

// Pilihan jalur peserta per tahap (satu tahap satu jalur aktif).
// - Ganti jalur = baris lama jadi 'left' (riwayat + progres tersimpan), bukan hapus.
// - Pilih ulang jalur yang sama = aktifkan ulang baris ini (upsert), bukan baris baru.
// - "Tepat satu aktif" ditegakkan di service dalam transaksi + lock (tahap berikutnya).
export const pathLaneSelections = mysqlTable(
  "path_lane_selections",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    stageId: int("stage_id")
      .notNull()
      .references(() => pathStages.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    laneId: int("lane_id")
      .notNull()
      .references(() => pathStageLanes.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    // active = jalur yang sedang dipilih; left = pilihan yang ditinggalkan.
    status: mysqlEnum("status", ["active", "left"])
      .notNull()
      .default("active"),
    selectedAt: timestamp("selected_at").defaultNow().notNull(),
    leftAt: timestamp("left_at"),
  },
  (table) => ({
    pathLaneSelectionUserStageLaneUniq: uniqueIndex(
      "path_lane_selections_user_stage_lane_uniq"
    ).on(table.userId, table.stageId, table.laneId),
    pathLaneSelectionUserStageStatusIdx: index(
      "path_lane_selections_user_stage_status_idx"
    ).on(table.userId, table.stageId, table.status),
  })
);

// Tahap selesai per peserta (sticky: sekali tercatat tidak pernah dihapus,
// walau peserta ganti jalur — kelulusan Path = semua tahap berstatus selesai).
export const pathStageCompletions = mysqlTable(
  "path_stage_completions",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    stageId: int("stage_id")
      .notNull()
      .references(() => pathStages.id, {
        onDelete: "cascade",
        onUpdate: "cascade",
      }),
    completedAt: timestamp("completed_at").defaultNow().notNull(),
  },
  (table) => ({
    pathStageCompletionUserStageUniq: uniqueIndex(
      "path_stage_completions_user_stage_uniq"
    ).on(table.userId, table.stageId),
    pathStageCompletionUserIdx: index("path_stage_completions_user_idx").on(
      table.userId
    ),
  })
);
