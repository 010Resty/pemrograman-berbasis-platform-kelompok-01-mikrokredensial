import { randomBytes } from "node:crypto";
import { promises as fsp } from "node:fs";
import { z } from "zod";
import QRCode from "qrcode";
import { and, asc, desc, eq, gte, inArray, isNotNull, isNull, like, lte, ne, or, sql } from "drizzle-orm";
import { db } from "../../db";
import {
  auditLogs,
  certificates,
  courseInstructors,
  courses,
  enrollments,
  materials,
  modules,
  progress,
  quizAttempts,
  submissions,
  users,
} from "../../db/schema";
import { canManageCourse } from "../courses/course.service";
import {
  buildCertificatePdf,
  certificateFileName,
  ensureCertificatePdf,
  verifyUrlFor,
  type CertificatePdfData,
} from "./certificate-pdf";
import {
  canReadCourseTree,
  countMaterialsByModules,
  listMaterialsByModule,
} from "../courses/curricula.service";
import { hasCourseAccess } from "../enrollments/enrollment.service";
import { getSignerSignaturePng, primaryBatchByCourse, signatureUrlForCourse } from "./signature.service";

// ---------- Skema input ----------

export const issueInputSchema = z
  .object({
    displayName: z.string().trim().min(2).max(100).optional(),
  })
  .strict();

export const revokeInputSchema = z.object({
  reason: z.string().trim().min(5).max(500),
});

export class CertificateError extends Error {
  readonly http: number;
  readonly code: string;
  readonly details: unknown;
  constructor(http: number, code: string, message: string, details?: unknown) {
    super(message);
    this.http = http;
    this.code = code;
    this.details = details;
  }
}

/** Escape wildcard LIKE (% _ \) agar pencarian tidak melebar. */
const escapeLike = (s: string): string => s.replace(/[\\%_]/g, (m) => `\\${m}`);

// ---------- Bentuk baca ----------

export type RequirementState =
  | "selesai"
  | "belum"
  | "lulus"
  | "belum_lulus"
  | "menunggu";

export interface RequirementItem {
  materialId: number;
  title: string;
  type: string;
  state: RequirementState;
  extra: string | null;
}

export interface PublicCertificate {
  id: number;
  code: string;
  recipientName: string;
  courseId: number;
  courseTitle: string;
  /** null = sertifikat level kursus (satu-satunya jenis yang diterbitkan). */
  moduleId: number | null;
  moduleTitle: string | null;
  /** Konteks Path: NOT NULL = sertifikat per-Course-Path (moduleId NULL + pathEnrollmentId NOT NULL). */
  pathEnrollmentId: number | null;
  /** Nama instruktur utama kursus (untuk blok tanda tangan). Opsional. */
  instructorName?: string | null;
  /** URL gambar tanda tangan instruktur utama (null = fallback nama diketik). */
  signatureUrl?: string | null;
  /** issued | revoked | superseded (digantikan sertifikat kursus). */
  status: string;
  issuedAt: Date;
  revokedAt: Date | null;
  revokeReason: string | null;
}

const toPublicCertificate = (row: {
  id: number;
  code: string;
  recipientName: string;
  courseId: number;
  courseTitle: string;
  moduleId: number | null;
  moduleTitle: string | null;
  pathEnrollmentId: number | null;
  status: string;
  issuedAt: Date;
  revokedAt: Date | null;
  revokeReason: string | null;
}): PublicCertificate => ({ ...row });

const certWithTitles = async (certId: number): Promise<PublicCertificate | null> => {
  const rows = await db
    .select({
      id: certificates.id,
      code: certificates.code,
      recipientName: certificates.recipientName,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleId: certificates.moduleId,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .where(eq(certificates.id, certId))
    .limit(1);
  if (!rows[0]) return null;
  const cert = toPublicCertificate(rows[0]);
  cert.signatureUrl = await signatureUrlForCourse(cert.courseId);
  return cert;
};

// ---------- Kelayakan ----------

/** Nilai gate kelulusan per materi (K-05): biasa = progres, kuis = lulus
 * ambang, tugas = lulus penilaian. Dipakai per modul maupun agregat kursus. */
const evaluateMaterialGates = async (
  userId: number,
  mats: Array<{ id: number; title: string; type: string }>
): Promise<{ requirements: RequirementItem[]; failReasons: string[] }> => {
  // Batch: 3 query untuk semua materi (dulu N query sekuensial).
  // Akses kursus sudah diverifikasi di atas; guard per-materi redundan.
  const quizIds = mats.filter((m) => m.type === "kuis").map((m) => m.id);
  const taskIds = mats.filter((m) => m.type === "tugas").map((m) => m.id);
  const plainIds = mats
    .filter((m) => m.type !== "kuis" && m.type !== "tugas")
    .map((m) => m.id);
  const [doneRows, attemptRows, subRows] = await Promise.all([
    plainIds.length > 0
      ? db
          .select({ materialId: progress.materialId })
          .from(progress)
          .where(
            and(
              eq(progress.userId, userId),
              inArray(progress.materialId, plainIds)
            )
          )
      : Promise.resolve([] as Array<{ materialId: number }>),
    quizIds.length > 0
      ? db
          .select({
            materialId: quizAttempts.materialId,
            score: quizAttempts.score,
            passScore: quizAttempts.passScore,
          })
          .from(quizAttempts)
          .where(
            and(
              eq(quizAttempts.userId, userId),
              inArray(quizAttempts.materialId, quizIds)
            )
          )
      : Promise.resolve(
          [] as Array<{ materialId: number; score: number; passScore: number }>
        ),
    taskIds.length > 0
      ? db
          .select({
            materialId: submissions.materialId,
            status: submissions.status,
            score: submissions.score,
          })
          .from(submissions)
          .where(
            and(
              eq(submissions.userId, userId),
              inArray(submissions.materialId, taskIds)
            )
          )
          .orderBy(desc(submissions.submittedAt), desc(submissions.id))
      : Promise.resolve(
          [] as Array<{
            materialId: number;
            status: string;
            score: number | null;
          }>
        ),
  ]);
  const doneSet = new Set(doneRows.map((r) => r.materialId));
  const quizMap = new Map<
    number,
    { attempts: number; best: number | null; passed: boolean }
  >();
  for (const r of attemptRows) {
    const e = quizMap.get(r.materialId);
    if (!e) {
      quizMap.set(r.materialId, {
        attempts: 1,
        best: r.score,
        passed: r.score >= r.passScore,
      });
    } else {
      e.attempts++;
      if (r.score > (e.best ?? Number.NEGATIVE_INFINITY)) e.best = r.score;
      if (r.score >= r.passScore) e.passed = true;
    }
  }
  // subRows terurut terbaru dulu: baris pertama = status terakhir.
  const taskMap = new Map<
    number,
    {
      attempts: number;
      lastStatus: string;
      passed: boolean;
      best: number | null;
    }
  >();
  for (const r of subRows) {
    const e = taskMap.get(r.materialId);
    if (!e) {
      taskMap.set(r.materialId, {
        attempts: 1,
        lastStatus: r.status,
        passed: r.status === "passed",
        best: r.score,
      });
    } else {
      e.attempts++;
      if (r.status === "passed") e.passed = true;
      if (r.score !== null && (e.best === null || r.score > e.best))
        e.best = r.score;
    }
  }

  const requirements: RequirementItem[] = [];
  const failReasons: string[] = [];
  if (mats.length === 0) {
    failReasons.push("Modul belum memiliki materi");
  }
  for (const m of mats) {
    if (m.type === "kuis") {
      const q = quizMap.get(m.id);
      const attempts = q?.attempts ?? 0;
      const passed = attempts > 0 && (q?.passed ?? false);
      const bestScore = q?.best ?? null;
      requirements.push({
        materialId: m.id,
        title: m.title,
        type: m.type,
        state: passed ? "lulus" : attempts > 0 ? "belum_lulus" : "belum",
        extra: attempts > 0 ? `Terbaik ${bestScore}` : null,
      });
      if (!passed) failReasons.push(`Kuis belum lulus: ${m.title}`);
    } else if (m.type === "tugas") {
      const t = taskMap.get(m.id);
      const attempts = t?.attempts ?? 0;
      const passed = t?.passed ?? false;
      const lastStatus = t?.lastStatus ?? null;
      const bestScore = t?.best ?? null;
      const waiting =
        !passed &&
        attempts > 0 &&
        lastStatus !== null &&
        ["submitted", "reviewed"].includes(lastStatus);
      requirements.push({
        materialId: m.id,
        title: m.title,
        type: m.type,
        state: passed ? "lulus" : waiting ? "menunggu" : "belum_lulus",
        extra:
          attempts > 0
            ? `${attempts}x kumpul${bestScore !== null ? `, skor ${bestScore}` : ""}`
            : null,
      });
      if (!passed) {
        failReasons.push(
          waiting
            ? `Tugas menunggu penilaian: ${m.title}`
            : `Tugas belum lulus: ${m.title}`
        );
      }
    } else {
      const done = doneSet.has(m.id);
      requirements.push({
        materialId: m.id,
        title: m.title,
        type: m.type,
        state: done ? "selesai" : "belum",
        extra: null,
      });
      if (!done) failReasons.push(`Materi belum selesai: ${m.title}`);
    }
  }
  return { requirements, failReasons };
};

export interface CourseModuleProgress {
  moduleId: number;
  title: string;
  eligible: boolean;
  failReasons: string[];
  requirements: RequirementItem[];
}

export interface CourseEligibility {
  courseId: number;
  eligible: boolean;
  failReasons: string[];
  modules: CourseModuleProgress[];
  certificate: { id: number; code: string; status: string } | null;
}

/** Kelayakan sertifikat level kursus: SEMUA modul bermateri tuntas (gate per tipe).
 * Sertifikat hanya terbit per kursus — tidak ada lagi sertifikat per modul. */
export const getCourseEligibility = async (
  userId: number,
  role: string,
  courseId: number
): Promise<CourseEligibility> => {
  const courseRows = await db
    .select({ id: courses.id })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!courseRows[0]) {
    throw new CertificateError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  const verdict = await canReadCourseTree(userId, role, courseId);
  if (verdict !== "ok") {
    throw new CertificateError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  if (!(await hasCourseAccess(userId, role, courseId))) {
    throw new CertificateError(
      403,
      "NO_ACCESS",
      "Anda tidak memiliki akses ke kursus ini"
    );
  }
  const mods = await db
    .select({ id: modules.id, title: modules.title })
    .from(modules)
    .where(eq(modules.courseId, courseId));
  const matCounts = await countMaterialsByModules(mods.map((m) => m.id));
  // Modul kosong (tanpa materi) tak pernah bersertifikat → dikecualikan,
  // kalau tidak kursus takkan pernah tuntas.
  const certifiable = mods.filter((m) => (matCounts.get(m.id) ?? 0) > 0);
  const existing = await findCourseCert(userId, courseId);
  const certificate = existing ?? null;
  if (certifiable.length === 0) {
    return {
      courseId,
      eligible: false,
      failReasons: ["Kursus ini belum memiliki modul bermateri"],
      modules: [],
      certificate,
    };
  }
  const moduleStates: CourseModuleProgress[] = [];
  for (const m of certifiable) {
    const mats = await listMaterialsByModule(m.id);
    const g = await evaluateMaterialGates(userId, mats);
    moduleStates.push({
      moduleId: m.id,
      title: m.title,
      eligible: g.failReasons.length === 0,
      failReasons: g.failReasons,
      requirements: g.requirements,
    });
  }
  const failReasons: string[] = [];
  for (const m of moduleStates) {
    if (!m.eligible) failReasons.push(`Modul "${m.title}" belum tuntas`);
  }
  return {
    courseId,
    eligible: failReasons.length === 0,
    failReasons,
    modules: moduleStates,
    certificate,
  };
};

// ---------- Penerbitan ----------

const genCode = (): string =>
  `ATS-${new Date().getFullYear()}-${randomBytes(4).toString("hex").toUpperCase()}`;

export interface IssueResult {
  certificate: PublicCertificate;
  created: boolean;
}

/** Terbitkan sertifikat modul (idempoten; anti-ganda via UNIQUE + transaksi). */
/** Terbitkan sertifikat level kursus (idempoten; satu per peserta+kursus).
 * Syarat: SEMUA modul bermateri tuntas (gate per tipe). Tidak ada lagi
 * sertifikat per modul — modul hanya menyumbang progres kelulusan. */
export const issueCourseCertificate = async (
  userId: number,
  role: string,
  courseId: number,
  input: z.infer<typeof issueInputSchema> = {}
): Promise<IssueResult> => {
  const eg = await getCourseEligibility(userId, role, courseId);
  if (!eg.eligible) {
    throw new CertificateError(
      403,
      "NOT_ELIGIBLE",
      `Belum memenuhi syarat sertifikat kursus: ${eg.failReasons[0] ?? "periksa kembali progres belajar"}`,
      { failReasons: eg.failReasons, modules: eg.modules }
    );
  }
  const owners = await db
    .select({ name: users.name })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);
  const recipientName = input.displayName ?? owners[0]?.name ?? "Peserta";
  const snapshot = {
    evaluatedAt: new Date().toISOString(),
    materials: eg.modules.flatMap((m) =>
      m.requirements.map((r) => ({
        materialId: r.materialId,
        title: r.title,
        type: r.type,
        state: r.state,
      }))
    ),
    courseModules: eg.modules.map((m) => ({
      moduleId: m.moduleId,
      title: m.title,
      eligible: m.eligible,
    })),
  };

  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const createdId = await db.transaction(async (tx) => {
        // Di dalam tx verifikasi ringan: kursus masih ada (cegah FK race hapus kursus).
        const stillThere = await tx
          .select({ id: courses.id })
          .from(courses)
          .where(eq(courses.id, courseId))
          .limit(1);
        if (!stillThere[0]) {
          throw new CertificateError(
            404,
            "COURSE_NOT_FOUND",
            "Kursus tidak ditemukan"
          );
        }
        const dup = await tx
          .select({ id: certificates.id, status: certificates.status })
          .from(certificates)
          .where(
            and(
              eq(certificates.userId, userId),
              eq(certificates.courseId, courseId),
              isNull(certificates.moduleId)
            )
          )
          .limit(1);
        if (dup[0]) return { id: dup[0].id, created: false, status: dup[0].status };
        const [h] = await tx.insert(certificates).values({
          userId,
          courseId,
          moduleId: null,
          code: genCode(),
          recipientName,
          requirementsSnapshot: snapshot,
          status: "issued",
        });
        const id = Number((h as unknown as { insertId: number }).insertId);
        await tx.insert(auditLogs).values({
          actorUserId: userId,
          action: "certificate.course_issue",
          targetType: "certificate",
          targetIdInt: id,
          metadata: { certificateId: id, userId, courseId },
        });
        return { id, created: true as boolean, status: "issued" as string };
      });
      if (!createdId.created) {
        if (createdId.status === "revoked") {
          throw new CertificateError(
            409,
            "CERT_REVOKED",
            "Sertifikat kursus ini pernah dicabut dan tidak dapat diterbitkan ulang; hubungi admin"
          );
        }
        const cert = await certWithTitles(createdId.id);
        if (!cert) throw new Error("Gagal membaca sertifikat");
        return { certificate: cert, created: false };
      }
      const cert = await certWithTitles(createdId.id);
      if (!cert) throw new Error("Gagal membaca sertifikat");
      return { certificate: cert, created: true };
    } catch (e) {
      if (
        e instanceof CertificateError ||
        !(e !== null && typeof e === "object" && "code" in e)
      ) {
        throw e;
      }
      const code = (e as { code?: unknown }).code;
      if (code !== "ER_DUP_ENTRY") throw e;
      // Balapan kode atau baris: baca ulang; bila baris milik sendiri ada → idempoten.
      const again = await findCourseCert(userId, courseId);
      if (again && again.status !== "revoked") {
        const cert = await certWithTitles(again.id);
        if (!cert) throw new Error("Gagal membaca sertifikat");
        return { certificate: cert, created: false };
      }
      if (again && again.status === "revoked") {
        throw new CertificateError(
          409,
          "CERT_REVOKED",
          "Sertifikat kursus ini pernah dicabut dan tidak dapat diterbitkan ulang; hubungi admin"
        );
      }
      // Tabrakan kode acak milik orang lain: coba lagi dengan kode baru.
    }
  }
  throw new Error("Gagal menerbitkan sertifikat setelah beberapa percobaan");
};

// ---------- Penerbitan otomatis ----------

export interface AutoIssueResult {
  issued: boolean;
  certificateId: number | null;
}

/**
 * Terbitkan otomatis sertifikat KURSUS bila seluruh kursus tuntas.
 * Dipanggil setelah progres materi ditandai, percobaan kuis dinilai,
 * atau tugas dinilai.
 *
 * TIDAK PERNAH melempar: belum tuntas / sudah dicabut / balapan
 * → `{ issued: false }`. Kegagalan tak terduga dicatat log saja agar aksi
 * utama (progres/kuis/nilai) tidak ikut gagal.
 */
export const tryAutoIssueForMaterial = async (
  userId: number,
  materialId: number
): Promise<AutoIssueResult> => {
  try {
    const mRows = await db
      .select({ moduleId: materials.moduleId })
      .from(materials)
      .where(eq(materials.id, materialId))
      .limit(1);
    const moduleId = mRows[0]?.moduleId;
    if (!moduleId) return { issued: false, certificateId: null };
    const modRows = await db
      .select({ courseId: modules.courseId })
      .from(modules)
      .where(eq(modules.id, moduleId))
      .limit(1);
    const courseId = modRows[0]?.courseId;
    if (!courseId) return { issued: false, certificateId: null };
    const result = await tryAutoIssueCourse(userId, courseId);
    return { issued: result.issued, certificateId: result.certificateId };
  } catch (e) {
    if (e instanceof CertificateError) return { issued: false, certificateId: null };
    console.error("[auto-issue] Gagal menerbitkan otomatis:", e);
    return { issued: false, certificateId: null };
  }
};

// ---------- Sertifikat kursus ----------

export interface CourseAutoIssueResult {
  issued: boolean;
  certificateId: number | null;
}

/** Baris sertifikat kursus (moduleId NULL) milik peserta, bila ada. */
const findCourseCert = async (userId: number, courseId: number) => {
  const rows = await db
    .select({ id: certificates.id, code: certificates.code, status: certificates.status })
    .from(certificates)
    .where(
      and(
        eq(certificates.userId, userId),
        eq(certificates.courseId, courseId),
        isNull(certificates.moduleId)
      )
    )
    .limit(1);
  return rows[0] ?? null;
};

export interface CourseModuleState {
  moduleId: number;
  title: string;
  eligible: boolean;
}

export interface CourseCompletion {
  complete: boolean;
  failReasons: string[];
  materials: Array<{ materialId: number; title: string; type: string; state: string }>;
  modules: CourseModuleState[];
}

/**
 * Semua materi modul terpilih dalam 1 query ringan (id/judul/tipe/moduleId,
 * tanpa content MEDIUMTEXT), urut posisi per modul. Pengganti loop
 * `listMaterialsByModule` per modul yang menarik seluruh baris materi
 * berkali-kali di hot-path evaluasi kelayakan.
 */
const listMaterialStubsByModules = async (
  moduleIds: number[]
): Promise<Array<{ id: number; title: string; type: string; moduleId: number }>> => {
  if (moduleIds.length === 0) return [];
  return db
    .select({
      id: materials.id,
      title: materials.title,
      type: materials.type,
      moduleId: materials.moduleId,
    })
    .from(materials)
    .where(inArray(materials.moduleId, moduleIds))
    .orderBy(asc(materials.moduleId), asc(materials.position), asc(materials.id));
};

/** Susun stub materi per urutan modul yang diminta (urutan tampilan lama). */
const groupStubsInModuleOrder = (
  stubs: Array<{ id: number; title: string; type: string; moduleId: number }>,
  moduleIdsInOrder: number[]
): Array<{ id: number; title: string; type: string }> => {
  const byModule = new Map<number, Array<{ id: number; title: string; type: string }>>();
  for (const s of stubs) {
    const arr = byModule.get(s.moduleId) ?? [];
    arr.push({ id: s.id, title: s.title, type: s.type });
    byModule.set(s.moduleId, arr);
  }
  return moduleIdsInOrder.flatMap((id) => byModule.get(id) ?? []);
};

/** Promise.all per potongan agar fan-out antar-kursus tidak menjenuhkan pool. */
const mapWithConcurrency = async <T, R>(
  items: T[],
  limit: number,
  fn: (item: T) => Promise<R>
): Promise<R[]> => {
  const out: R[] = new Array<R>(items.length);
  for (let i = 0; i < items.length; i += limit) {
    const chunk = items.slice(i, i + limit);
    const results = await Promise.all(chunk.map(fn));
    results.forEach((r, idx) => {
      out[i + idx] = r;
    });
  }
  return out;
};

/** Apakah seluruh modul bermateri kursus tuntas (gate per tipe)?
 * Tanpa cek akses — pemanggil (auto-issue/manual berhak) sudah memverifikasi. */
const checkCourseCompletion = async (
  userId: number,
  courseId: number
): Promise<CourseCompletion> => {
  const empty = {
    complete: false,
    failReasons: ["Kursus ini belum memiliki modul bermateri"],
    materials: [] as CourseCompletion["materials"],
    modules: [] as CourseModuleState[],
  };
  const mods = await db
    .select({ id: modules.id, title: modules.title })
    .from(modules)
    .where(eq(modules.courseId, courseId));
  if (mods.length === 0) return empty;
  // Batch hitung (dulu N× list full MEDIUMTEXT hanya untuk cek non-kosong).
  const matCounts = await countMaterialsByModules(mods.map((m) => m.id));
  const certifiable = mods.filter((m) => (matCounts.get(m.id) ?? 0) > 0);
  if (certifiable.length === 0) return empty;
  // Satu query materi ringan + satu evaluasi batch untuk SELURUH kursus
  // (dulu: listMaterialsByModule + evaluateMaterialGates per modul —
  // biaya tumbuh per modul di setiap tanda-selesai materi).
  const stubs = await listMaterialStubsByModules(certifiable.map((m) => m.id));
  const matsAll = groupStubsInModuleOrder(stubs, certifiable.map((m) => m.id));
  const moduleOf = new Map(stubs.map((s) => [s.id, s.moduleId]));
  const g = await evaluateMaterialGates(userId, matsAll);
  const reqByModule = new Map<number, RequirementItem[]>();
  for (const r of g.requirements) {
    const mid = moduleOf.get(r.materialId);
    if (mid === undefined) continue;
    const arr = reqByModule.get(mid) ?? [];
    arr.push(r);
    reqByModule.set(mid, arr);
  }
  const moduleStates: CourseModuleState[] = [];
  const materials: CourseCompletion["materials"] = [];
  const failReasons: string[] = [];
  for (const m of certifiable) {
    const reqs = reqByModule.get(m.id) ?? [];
    const eligible =
      reqs.length > 0 && reqs.every((r) => r.state === "lulus" || r.state === "selesai");
    moduleStates.push({ moduleId: m.id, title: m.title, eligible });
    for (const r of reqs) {
      materials.push({
        materialId: r.materialId,
        title: r.title,
        type: r.type,
        state: r.state,
      });
    }
    if (!eligible) failReasons.push(`Modul "${m.title}" belum tuntas`);
  }
  return { complete: failReasons.length === 0, failReasons, materials, modules: moduleStates };
};

/**
 * Terbitkan sertifikat kursus bila SELURUH modul bermateri tuntas
 * (gate per tipe). TIDAK PERNAH melempar: gagal di titik mana pun
 * → log + `{ issued: false }`.
 *
 * Idempoten + anti-ganda: kunci baris enrollment + cek-duplikat dalam
 * transaksi + retry tabrakan kode.
 */
export const tryAutoIssueCourse = async (
  userId: number,
  courseId: number
): Promise<CourseAutoIssueResult> => {
  try {
    const existing = await findCourseCert(userId, courseId);
    if (existing) {
      // Dicabut → jangan terbitkan diam-diam (jalur manual menjawab 409).
      // Sudah ada → idempoten, bukan penerbitan baru.
      return { issued: false, certificateId: existing.id };
    }
    const completion = await checkCourseCompletion(userId, courseId);
    if (!completion.complete) return { issued: false, certificateId: null };

    const owners = await db
      .select({ name: users.name })
      .from(users)
      .where(eq(users.id, userId))
      .limit(1);
    const recipientName = owners[0]?.name ?? "Peserta";
    const snapshot = {
      evaluatedAt: new Date().toISOString(),
      materials: completion.materials,
      courseModules: completion.modules.map((m) => ({
        moduleId: m.moduleId,
        title: m.title,
        eligible: m.eligible,
      })),
    };

    for (let attempt = 0; attempt < 5; attempt++) {
      try {
        const createdId = await db.transaction(async (tx) => {
          // Kunci baris enrollment: dua penerbitan kursus yang balapan
          // (dua modul tuntas bersamaan) antre tertib di sini, sehingga
          // cek-duplikat di bawah tak bisa lolos ganda.
          const lock = await tx
            .select({ status: enrollments.status })
            .from(enrollments)
            .where(
              and(
                eq(enrollments.userId, userId),
                eq(enrollments.courseId, courseId)
              )
            )
            .for("update")
            .limit(1);
          if (!lock[0] || !["active", "completed"].includes(lock[0].status)) {
            throw new CertificateError(
              403,
              "NO_ACCESS",
              "Anda tidak memiliki akses ke kursus ini"
            );
          }
          const dup = await tx
            .select({ id: certificates.id, status: certificates.status })
            .from(certificates)
            .where(
              and(
                eq(certificates.userId, userId),
                eq(certificates.courseId, courseId),
                isNull(certificates.moduleId)
              )
            )
            .limit(1);
          if (dup[0]) return { id: dup[0].id, created: false };
          const [h] = await tx.insert(certificates).values({
            userId,
            courseId,
            moduleId: null,
            code: genCode(),
            recipientName,
            requirementsSnapshot: snapshot,
            status: "issued",
          });
          const id = Number((h as unknown as { insertId: number }).insertId);
          await tx.insert(auditLogs).values({
            actorUserId: userId,
            action: "certificate.course_issue",
            targetType: "certificate",
            targetIdInt: id,
            metadata: { certificateId: id, userId, courseId },
          });
          return { id, created: true as boolean };
        });
        const cert = await certWithTitles(createdId.id);
        if (!cert) throw new Error("Gagal membaca sertifikat kursus");
        return { issued: createdId.created, certificateId: cert.id };
      } catch (e) {
        if (e !== null && typeof e === "object" && "code" in e) {
          const code = (e as { code?: unknown }).code;
          if (code === "ER_DUP_ENTRY") {
            const again = await findCourseCert(userId, courseId);
            if (again) {
              return { issued: false, certificateId: again.id };
            }
            continue; // tabrakan kode acak → coba lagi
          }
        }
        throw e;
      }
    }
    return { issued: false, certificateId: null };
  } catch (e) {
    console.error("[auto-issue] Gagal menerbitkan sertifikat kursus:", e);
    return { issued: false, certificateId: null };
  }
};

/**
 * Klaim manual sertifikat kursus (POST /courses/:id/certificate).
 * Idempoten: sudah ada (non-revoked) → 200; revoked → 409.
 * Belum layak → 403 NOT_ELIGIBLE + failReasons per modul (tidak ditelan).
 * Dipakai memulihkan kasus sertifikat kursus tak terbit (mis. auto-issue
 * lama gagal diam-diam sebelum perbaikan pemicu).
 */
export const claimCourseCertificate = async (
  userId: number,
  role: string,
  courseId: number,
  input: z.infer<typeof issueInputSchema> = {}
): Promise<IssueResult> => {
  return issueCourseCertificate(userId, role, courseId, input);
};

// ---------- Daftar milik sendiri ----------

export const listMyCertificates = async (
  userId: number,
  limit = 200
): Promise<PublicCertificate[]> => {
  // Hanya sertifikat level kursus (moduleId NULL, termasuk konteks Path).
  // Sertifikat per modul tidak lagi diterbitkan; baris modul lama tetap
  // tersimpan sebagai riwayat dan bisa diverifikasi via kode.
  // Cap default 200: user normal jauh di bawahnya, query tetap terbatas.
  const safeLimit = Math.min(Math.max(Math.floor(limit) || 200, 1), 500);
  const rows = await db
    .select({
      id: certificates.id,
      code: certificates.code,
      recipientName: certificates.recipientName,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleId: certificates.moduleId,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .where(
      and(
        eq(certificates.userId, userId),
        ne(certificates.status, "superseded"),
        isNull(certificates.moduleId)
      )
    )
    .orderBy(desc(certificates.issuedAt), desc(certificates.id))
    .limit(safeLimit);
  const certs = rows.map(toPublicCertificate);
  // Nama instruktur + URL tanda tangan per kursus: 1 batch untuk semua
  // courseId (dulu 2 batch terpisah yang masing-masing resolusi ulang).
  const batch = await primaryBatchByCourse(certs.map((c) => c.courseId));
  for (const c of certs) {
    const b = batch.get(c.courseId);
    c.instructorName = b?.name ?? "Tim Pengajar ARISTOTELES";
    c.signatureUrl = b?.signatureUrl ?? null;
  }
  return certs;
};

// ---------- Unduh PDF ----------

/**
 * Nama instruktur utama kursus untuk blok tanda tangan:
 * pengampu terawal → pembuat kursus → generik. Tidak pernah melempar
 * (fallback generik) agar PDF tetap bisa dibuat.
 */
const primaryInstructorName = async (courseId: number): Promise<string> => {
  try {
    const link = await db
      .select({ name: users.name })
      .from(courseInstructors)
      .innerJoin(users, eq(users.id, courseInstructors.userId))
      .where(
        and(
          eq(courseInstructors.courseId, courseId),
          eq(courseInstructors.isActive, true)
        )
      )
      .orderBy(asc(courseInstructors.assignedAt), asc(courseInstructors.userId))
      .limit(1);
    if (link[0]?.name) return link[0].name;
    const course = await db
      .select({ createdBy: courses.createdBy })
      .from(courses)
      .where(eq(courses.id, courseId))
      .limit(1);
    const ownerId = course[0]?.createdBy;
    if (ownerId) {
      const owner = await db
        .select({ name: users.name })
        .from(users)
        .where(eq(users.id, ownerId))
        .limit(1);
      if (owner[0]?.name) return owner[0].name;
    }
  } catch (e) {
    console.error("[certificate] Gagal membaca instruktur utama:", e);
  }
  return "Tim Pengajar ARISTOTELES";
};

export interface CertificateDownload {
  buffer: Buffer;
  filename: string;
}

/**
 * Siapkan PDF unduhan satu sertifikat. Isolasi kegagalan: PDF dibuat malas
 * dari data (tanpa mengubah jalur penerbitan); galat di sini hanya
 * menggagalkan request unduh ini — daftar/terbit/verifikasi tak tersentuh.
 */
export const downloadCertificatePdf = async (
  viewerId: number,
  role: string,
  certId: number
): Promise<CertificateDownload> => {
  const rows = await db
    .select()
    .from(certificates)
    .where(eq(certificates.id, certId))
    .limit(1);
  const row = rows[0];
  // 404 untuk milik orang lain juga (hindari oracle keberadaan ID).
  if (!row) {
    throw new CertificateError(404, "CERT_NOT_FOUND", "Sertifikat tidak ditemukan");
  }
  const owner = row.userId === viewerId;
  if (!owner && !(await canManageCourse(viewerId, role, row.courseId))) {
    throw new CertificateError(404, "CERT_NOT_FOUND", "Sertifikat tidak ditemukan");
  }
  if (row.status === "revoked") {
    throw new CertificateError(403, "CERT_REVOKED", "Sertifikat telah dicabut");
  }
  if (row.status === "superseded") {
    // Modul digantikan sertifikat kursus: arahkan ke kode pengganti bila ada.
    const courseCert = await findCourseCert(row.userId, row.courseId);
    throw new CertificateError(
      410,
      "CERT_SUPERSEDED",
      courseCert
        ? `Sertifikat ini telah digantikan sertifikat kursus ${courseCert.code}`
        : "Sertifikat ini telah digantikan sertifikat kursus",
      { courseCertificateCode: courseCert?.code ?? null }
    );
  }
  const cert = await certWithTitles(certId);
  if (!cert) {
    throw new CertificateError(404, "CERT_NOT_FOUND", "Sertifikat tidak ditemukan");
  }
  const [holder, instructorName, signaturePng] = await Promise.all([
    db
      .select({ email: users.email })
      .from(users)
      .where(eq(users.id, row.userId))
      .limit(1),
    primaryInstructorName(row.courseId),
    getSignerSignaturePng(row.courseId),
  ]);
  const data: CertificatePdfData = {
    code: cert.code,
    recipientName: cert.recipientName,
    recipientEmail: holder[0]?.email ?? null,
    courseTitle: cert.courseTitle,
    moduleTitle: cert.moduleTitle,
    instructorName,
    signaturePng,
    issuedAt: cert.issuedAt,
    verifyUrl: verifyUrlFor(cert.code),
  };
  const filePath = await ensureCertificatePdf(data);
  return {
    buffer: await fsp.readFile(filePath),
    filename: certificateFileName(cert.moduleTitle ?? cert.courseTitle, cert.recipientName),
  };
};

// ---------- Verifikasi publik (minimal, aman) ----------

export interface PublicVerification {
  code: string;
  recipientName: string;
  courseTitle: string;
  /** null = sertifikat level kursus. */
  moduleTitle: string | null;
  /** Konteks Path: NOT NULL = sertifikat per-Course-Path. */
  pathEnrollmentId: number | null;
  /** Nama instruktur utama kursus (untuk blok tanda tangan). */
  instructorName: string | null;
  /** URL gambar tanda tangan instruktur utama (null = fallback nama diketik). */
  signatureUrl: string | null;
  /** issued | revoked | superseded (lihat revokeReason untuk pengganti). */
  status: string;
  issuedAt: Date;
  revokedAt: Date | null;
  revokeReason: string | null;
}

export const verifyCertificate = async (
  code: string
): Promise<PublicVerification> => {
  const rows = await db
    .select({
      code: certificates.code,
      recipientName: certificates.recipientName,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .where(eq(certificates.code, code.trim().toUpperCase()))
    .limit(1);
  if (!rows[0]) {
    throw new CertificateError(
      404,
      "CODE_NOT_FOUND",
      "Kode sertifikat tidak ditemukan"
    );
  }
  const row = rows[0];
  // Respons minimal publik: courseId hanya dipakai internal (instruktur).
  // Dua lookup independen dijalankan paralel — hemat ~1 round-trip DB.
  const [instructorName, signatureUrl] = await Promise.all([
    primaryInstructorName(row.courseId),
    signatureUrlForCourse(row.courseId),
  ]);
  return {
    code: row.code,
    recipientName: row.recipientName,
    courseTitle: row.courseTitle,
    moduleTitle: row.moduleTitle,
    pathEnrollmentId: row.pathEnrollmentId,
    instructorName,
    signatureUrl,
    status: row.status,
    issuedAt: row.issuedAt,
    revokedAt: row.revokedAt,
    revokeReason: row.revokeReason,
  };
};

/**
 * Buffer PNG QR tautan verifikasi satu kode (untuk fasimil sampul).
 * Publik dan tanpa PII (QR hanya menaut ke halaman verifikasi).
 * 404 untuk kode tak dikenal — sama seperti endpoint verifikasi.
 */
export const getCertificateQr = async (code: string): Promise<Buffer> => {
  const normalized = code.trim().toUpperCase();
  const rows = await db
    .select({ id: certificates.id })
    .from(certificates)
    .where(eq(certificates.code, normalized))
    .limit(1);
  if (!rows[0]) {
    throw new CertificateError(
      404,
      "CODE_NOT_FOUND",
      "Kode sertifikat tidak ditemukan"
    );
  }
  return QRCode.toBuffer(verifyUrlFor(normalized), {
    type: "png",
    width: 480,
    margin: 1,
    errorCorrectionLevel: "M",
  });
};

// ---------- Cakupan instruktur ----------

/** Daftar id kursus yang dikelola (admin: null = semua). */
const managedCourseIds = async (
  userId: number,
  role: string
): Promise<number[] | null> => {
  if (role === "admin") return null;
  // Dihitung langsung (hindari impor sirkular via course.service).
  const a = await db
    .select({ id: courseInstructors.courseId })
    .from(courseInstructors)
    .where(and(eq(courseInstructors.userId, userId), eq(courseInstructors.isActive, true)));
  const b = await db
    .select({ id: courses.id })
    .from(courses)
    .where(eq(courses.createdBy, userId));
  return [...new Set([...a.map((r) => r.id), ...b.map((r) => r.id)])];
};

export type InstructorCertificateStatus = "aktif" | "dicabut" | "digantikan";

/** Item sertifikat untuk UI instruktur (kontrak frontend certificates.ts). */
export interface InstructorCertificateItem {
  id: number;
  code: string;
  studentName: string;
  /** URL foto profil peserta atau null (relatif server, publik). */
  studentAvatarUrl: string | null;
  printedName: string;
  /** Nama snapshot (kompatibel lama). */
  recipientName: string;
  courseId: number;
  courseTitle: string;
  /** null = sertifikat level kursus. */
  moduleId: number | null;
  moduleTitle: string | null;
  /** Konteks Path: NOT NULL = per-Course-Path. */
  pathEnrollmentId?: number | null;
  issuedAt: Date;
  status: InstructorCertificateStatus;
  revokedAt: Date | null;
  revokeReason: string | null;
}

const toInstructorItem = (row: {
  id: number;
  code: string;
  recipientName: string;
  studentName: string;
  studentAvatarFileId?: number | null;
  courseId: number;
  courseTitle: string;
  moduleId: number | null;
  moduleTitle: string | null;
  pathEnrollmentId?: number | null;
  status: string;
  issuedAt: Date;
  revokedAt: Date | null;
  revokeReason: string | null;
}): InstructorCertificateItem => ({
  id: row.id,
  code: row.code,
  studentName: row.studentName,
  studentAvatarUrl: row.studentAvatarFileId
    ? `/api/v1/files/${row.studentAvatarFileId}/content`
    : null,
  printedName: row.recipientName,
  recipientName: row.recipientName,
  courseId: row.courseId,
  courseTitle: row.courseTitle,
  moduleId: row.moduleId,
  moduleTitle: row.moduleTitle,
  pathEnrollmentId: row.pathEnrollmentId ?? null,
  issuedAt: row.issuedAt,
  status:
    row.status === "revoked"
      ? "dicabut"
      : row.status === "superseded"
        ? "digantikan"
        : "aktif",
  revokedAt: row.revokedAt,
  revokeReason: row.revokeReason,
});

/** Normalisasi status filter frontend (aktif/dicabut/digantikan) ke nilai DB. */
const normalizeCertStatus = (
  s: string | undefined
): "issued" | "revoked" | "superseded" | undefined => {
  if (s === "issued" || s === "aktif") return "issued";
  if (s === "revoked" || s === "dicabut") return "revoked";
  if (s === "superseded" || s === "digantikan") return "superseded";
  return undefined;
};

export interface CertificateListFilter {
  courseId?: number;
  status?: "issued" | "revoked" | "superseded" | "aktif" | "dicabut" | "digantikan";
  q?: string;
  from?: string;
  to?: string;
  limit?: number;
  page?: number;
}

/** Riwayat sertifikat untuk admin / instruktur pemilik (termasuk yang dicabut). */
export const listCertificates = async (
  viewerId: number,
  role: string,
  filter: CertificateListFilter = {}
): Promise<{ items: InstructorCertificateItem[]; total: number }> => {
  const managed = await managedCourseIds(viewerId, role);
  if (managed !== null) {
    if (managed.length === 0) return { items: [], total: 0 };
    if (filter.courseId !== undefined && !managed.includes(filter.courseId)) {
      throw new CertificateError(
        403,
        "NOT_MANAGER",
        "Bukan pengelola kursus tersebut"
      );
    }
  }
  const conditions = [];
  if (filter.courseId !== undefined) {
    conditions.push(eq(certificates.courseId, filter.courseId));
  } else if (managed !== null) {
    conditions.push(inArray(certificates.courseId, managed));
  }
  const dbStatus = normalizeCertStatus(filter.status);
  if (dbStatus !== undefined) conditions.push(eq(certificates.status, dbStatus));
  if (filter.q) {
    const q = escapeLike(filter.q);
    conditions.push(
      or(
        like(certificates.recipientName, `%${q}%`),
        like(certificates.code, `%${q}%`)
      )
    );
  }
  if (filter.from) {
    const d = new Date(`${filter.from}T00:00:00`);
    if (!Number.isNaN(d.getTime())) conditions.push(gte(certificates.issuedAt, d));
  }
  if (filter.to) {
    const d = new Date(`${filter.to}T23:59:59`);
    if (!Number.isNaN(d.getTime())) conditions.push(lte(certificates.issuedAt, d));
  }
  const limit = Math.min(Math.max(filter.limit ?? 20, 1), 100);
  const page = Math.max(filter.page ?? 1, 1);
  const base = db
    .select({
      id: certificates.id,
      code: certificates.code,
      recipientName: certificates.recipientName,
      studentName: users.name,
      studentAvatarFileId: users.avatarFileId,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleId: certificates.moduleId,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .innerJoin(users, eq(users.id, certificates.userId));
  const where = conditions.length > 0 ? and(...conditions) : undefined;
  const [countRows, rows] = await Promise.all([
    db
      .select({ n: sql<number>`count(*)` })
      .from(certificates)
      .where(where),
    base
      .where(where)
      .orderBy(desc(certificates.issuedAt), desc(certificates.id))
      .limit(limit)
      .offset((page - 1) * limit),
  ]);
  return {
    items: rows.map(toInstructorItem),
    total: Number(countRows[0]?.n ?? 0),
  };
};

/** Detail satu sertifikat (pengelola kursus / admin). */
export const getCertificateDetail = async (
  viewerId: number,
  role: string,
  certId: number
): Promise<InstructorCertificateItem & { requirementsSnapshot: unknown; revokedBy: number | null }> => {
  const rows = await db
    .select()
    .from(certificates)
    .where(eq(certificates.id, certId))
    .limit(1);
  const row = rows[0];
  if (!row) {
    throw new CertificateError(
      404,
      "CERT_NOT_FOUND",
      "Sertifikat tidak ditemukan"
    );
  }
  const managed = await managedCourseIds(viewerId, role);
  if (managed !== null && !managed.includes(row.courseId)) {
    throw new CertificateError(
      403,
      "NOT_MANAGER",
      "Bukan pengelola kursus tersebut"
    );
  }
  const joined = await db
    .select({
      id: certificates.id,
      code: certificates.code,
      recipientName: certificates.recipientName,
      studentName: users.name,
      studentAvatarFileId: users.avatarFileId,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleId: certificates.moduleId,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .innerJoin(users, eq(users.id, certificates.userId))
    .where(eq(certificates.id, certId))
    .limit(1);
  const cert = joined[0];
  if (!cert) {
    throw new CertificateError(404, "CERT_NOT_FOUND", "Sertifikat tidak ditemukan");
  }
  return {
    ...toInstructorItem(cert),
    requirementsSnapshot: row.requirementsSnapshot,
    revokedBy: row.revokedBy,
  };
};

// ---------- Pencabutan ----------

export const revokeCertificate = async (
  actorId: number,
  role: string,
  certId: number,
  reason: string
): Promise<InstructorCertificateItem> => {
  const rows = await db
    .select()
    .from(certificates)
    .where(eq(certificates.id, certId))
    .limit(1);
  const row = rows[0];
  if (!row) {
    throw new CertificateError(404, "CERT_NOT_FOUND", "Sertifikat tidak ditemukan");
  }
  const managed = await managedCourseIds(actorId, role);
  if (managed !== null && !managed.includes(row.courseId)) {
    throw new CertificateError(
      403,
      "NOT_MANAGER",
      "Bukan pengelola kursus tersebut"
    );
  }
  if (row.status === "revoked") {
    throw new CertificateError(
      409,
      "ALREADY_REVOKED",
      "Sertifikat sudah dicabut"
    );
  }
  await db.transaction(async (tx) => {
    await tx
      .update(certificates)
      .set({
        status: "revoked",
        revokeReason: reason,
        revokedBy: actorId,
        revokedAt: new Date(),
      })
      .where(eq(certificates.id, certId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "certificate.revoke",
      targetType: "certificate",
      targetIdInt: certId,
      metadata: {
        certificateId: certId,
        userId: row.userId,
        courseId: row.courseId,
        moduleId: row.moduleId,
        reason,
      },
    });
  });
  const cert = await certWithTitles(certId);
  if (!cert) throw new Error("Gagal membaca sertifikat");
  const joined = await db
    .select({
      id: certificates.id,
      code: certificates.code,
      recipientName: certificates.recipientName,
      studentName: users.name,
      studentAvatarFileId: users.avatarFileId,
      courseId: certificates.courseId,
      courseTitle: courses.title,
      moduleId: certificates.moduleId,
      moduleTitle: modules.title,
      pathEnrollmentId: certificates.pathEnrollmentId,
      status: certificates.status,
      issuedAt: certificates.issuedAt,
      revokedAt: certificates.revokedAt,
      revokeReason: certificates.revokeReason,
    })
    .from(certificates)
    .innerJoin(courses, eq(courses.id, certificates.courseId))
    .leftJoin(modules, eq(modules.id, certificates.moduleId))
    .innerJoin(users, eq(users.id, certificates.userId))
    .where(eq(certificates.id, certId))
    .limit(1);
  if (!joined[0]) throw new Error("Gagal membaca sertifikat");
  return toInstructorItem(joined[0]);
};

// ---------- Kelayakan per peserta (instrukur) ----------

export type ParticipantEligibilityStatus =
  | "belum_memenuhi"
  | "menunggu_penilaian"
  | "memenuhi"
  | "sudah_terbit";

export interface ParticipantEligibility {
  userId: number;
  studentName: string;
  /** URL foto profil peserta atau null (relatif server, publik). */
  studentAvatarUrl: string | null;
  email: string;
  status: ParticipantEligibilityStatus;
  certStatus: string | null;
  materialDone: number;
  materialTotal: number;
  quizPassed: number;
  quizTotal: number;
  taskPassed: number;
  taskTotal: number;
  failReasons: string[];
}

/** Daftar kelayakan seluruh peserta pada satu kursus (pengelola/admin).
 * Agregat seluruh modul bermateri: peserta memenuhi bila semua modul tuntas. */
export const listCourseEligibility = async (
  viewerId: number,
  role: string,
  courseId: number,
  onlyStatus?: ParticipantEligibilityStatus
): Promise<ParticipantEligibility[]> => {
  const courseRows = await db
    .select({ id: courses.id })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!courseRows[0]) {
    throw new CertificateError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  const managed = await managedCourseIds(viewerId, role);
  if (managed !== null && !managed.includes(courseId)) {
    throw new CertificateError(
      403,
      "NOT_MANAGER",
      "Bukan pengelola kursus tersebut"
    );
  }
  const mods = await db
    .select({ id: modules.id })
    .from(modules)
    .where(eq(modules.courseId, courseId));
  const matCounts = await countMaterialsByModules(mods.map((m) => m.id));
  const certifiable = mods.filter((m) => (matCounts.get(m.id) ?? 0) > 0);
  const mats = groupStubsInModuleOrder(
    await listMaterialStubsByModules(certifiable.map((m) => m.id)),
    certifiable.map((m) => m.id)
  );
  const parts = await db
    .select({
      userId: enrollments.userId,
      status: enrollments.status,
      name: users.name,
      email: users.email,
      avatarFileId: users.avatarFileId,
    })
    .from(enrollments)
    .innerJoin(users, eq(users.id, enrollments.userId))
    .where(
      and(
        eq(enrollments.courseId, courseId),
        inArray(enrollments.status, ["active", "completed"])
      )
    )
    .orderBy(asc(users.name), asc(users.id));

  if (parts.length === 0) return [];

  const quizMats = mats.filter((m) => m.type === "kuis");
  const taskMats = mats.filter((m) => m.type === "tugas");
  const plainMats = mats.filter((m) => m.type !== "kuis" && m.type !== "tugas");

  const userIds = parts.map((p) => p.userId);

  // Batch: 4 query total, bukan P×M (drizzle skill: hindari N+1, pakai inArray).
  const [progressRows, attemptRows, submissionRows, certRows] = await Promise.all([
    plainMats.length > 0
      ? db
          .select({ userId: progress.userId, materialId: progress.materialId })
          .from(progress)
          .where(
            and(
              inArray(progress.materialId, plainMats.map((m) => m.id)),
              inArray(progress.userId, userIds)
            )
          )
      : Promise.resolve([] as Array<{ userId: number; materialId: number }>),
    quizMats.length > 0
      ? db
          .select({
            userId: quizAttempts.userId,
            materialId: quizAttempts.materialId,
            score: quizAttempts.score,
            passScore: quizAttempts.passScore,
          })
          .from(quizAttempts)
          .where(
            and(
              inArray(quizAttempts.materialId, quizMats.map((m) => m.id)),
              inArray(quizAttempts.userId, userIds)
            )
          )
      : Promise.resolve(
          [] as Array<{ userId: number; materialId: number; score: number; passScore: number }>
        ),
    taskMats.length > 0
      ? db
          .select({
            userId: submissions.userId,
            materialId: submissions.materialId,
            status: submissions.status,
            submittedAt: submissions.submittedAt,
            id: submissions.id,
          })
          .from(submissions)
          .where(
            and(
              inArray(submissions.materialId, taskMats.map((m) => m.id)),
              inArray(submissions.userId, userIds)
            )
          )
          .orderBy(desc(submissions.submittedAt), desc(submissions.id))
      : Promise.resolve(
          [] as Array<{
            userId: number;
            materialId: number;
            status: string;
            submittedAt: Date;
            id: number;
          }>
        ),
    db
      .select({ userId: certificates.userId, status: certificates.status })
      .from(certificates)
      .where(
        and(
          eq(certificates.courseId, courseId),
          isNull(certificates.moduleId),
          inArray(certificates.userId, userIds)
        )
      ),
  ]);

  const doneSet = new Set(progressRows.map((r) => `${r.userId}:${r.materialId}`));
  const quizByKey = new Map<string, Array<{ score: number; passScore: number }>>();
  for (const r of attemptRows) {
    const k = `${r.userId}:${r.materialId}`;
    const arr = quizByKey.get(k);
    if (arr) arr.push({ score: r.score, passScore: r.passScore });
    else quizByKey.set(k, [{ score: r.score, passScore: r.passScore }]);
  }
  // submissionRows sudah terurut terbaru dulu; ambil status terakhir + flag lulus.
  const taskLast = new Map<string, string>();
  const taskPassedSet = new Set<string>();
  for (const r of submissionRows) {
    const k = `${r.userId}:${r.materialId}`;
    if (!taskLast.has(k)) taskLast.set(k, r.status);
    if (r.status === "passed") taskPassedSet.add(k);
  }
  const certByUser = new Map(certRows.map((r) => [r.userId, r.status]));

  const out: ParticipantEligibility[] = [];
  for (const p of parts) {
    let done = 0;
    for (const m of plainMats) {
      if (doneSet.has(`${p.userId}:${m.id}`)) done++;
    }
    let quizPassed = 0;
    for (const m of quizMats) {
      const atts = quizByKey.get(`${p.userId}:${m.id}`);
      if (atts && atts.some((a) => a.score >= a.passScore)) quizPassed++;
    }
    let taskPassed = 0;
    let waiting = false;
    for (const m of taskMats) {
      const k = `${p.userId}:${m.id}`;
      if (taskPassedSet.has(k)) taskPassed++;
      else {
        const last = taskLast.get(k);
        if (last && ["submitted", "reviewed"].includes(last)) waiting = true;
      }
    }
    const certStatus = certByUser.get(p.userId) ?? null;
    const failReasons: string[] = [];
    if (done < plainMats.length) failReasons.push(`${plainMats.length - done} materi belum selesai`);
    if (quizPassed < quizMats.length) failReasons.push(`${quizMats.length - quizPassed} kuis belum lulus`);
    if (taskPassed < taskMats.length) failReasons.push(`${taskMats.length - taskPassed} tugas belum lulus`);
    const meets = failReasons.length === 0 && mats.length > 0;
    const status: ParticipantEligibilityStatus =
      certStatus === "issued"
        ? "sudah_terbit"
        : meets
          ? "memenuhi"
          : waiting
            ? "menunggu_penilaian"
            : "belum_memenuhi";
    if (onlyStatus !== undefined && status !== onlyStatus) continue;
    out.push({
      userId: p.userId,
      studentName: p.name,
      studentAvatarUrl: p.avatarFileId ? `/api/v1/files/${p.avatarFileId}/content` : null,
      email: p.email,
      status,
      certStatus,
      materialDone: done,
      materialTotal: plainMats.length,
      quizPassed,
      quizTotal: quizMats.length,
      taskPassed,
      taskTotal: taskMats.length,
      failReasons,
    });
  }
  return out;
};

// ---------- Ringkasan & status modul (kontrak frontend instruktur/sertifikat) ----------

export interface SummaryCourseRow {
  courseId: number;
  courseTitle: string;
  eligibleCount: number;
  issuedActiveCount: number;
  notEligibleCount: number;
  revokedCount: number;
}

export interface RecentlyEligible {
  eligibilityId: string;
  studentName: string;
  /** URL foto profil peserta atau null (relatif server, publik). */
  studentAvatarUrl: string | null;
  courseTitle: string;
}

export interface InstructorCertificateSummary {
  eligibleCount: number;
  issuedActiveCount: number;
  notEligibleCount: number;
  revokedCount: number;
  perCourse: SummaryCourseRow[];
  recentlyEligible: RecentlyEligible[];
}

export interface ModuleCertificateStatus {
  courseId: number;
  courseTitle: string;
  eligibleCount: number;
  issuedCount: number;
  notEligibleCount: number;
  revokedCount: number;
}

const managedCoursesWithTitles = async (
  viewerId: number,
  role: string
): Promise<Array<{ id: number; title: string }>> => {
  if (role === "admin") {
    return db.select({ id: courses.id, title: courses.title }).from(courses);
  }
  const ids = await managedCourseIds(viewerId, role);
  if (!ids || ids.length === 0) return [];
  return db
    .select({ id: courses.id, title: courses.title })
    .from(courses)
    .where(inArray(courses.id, ids));
};

/** Agregat ringkasan sertifikat untuk tab ringkasan instruktur. */
export const getCertificateSummary = async (
  viewerId: number,
  role: string
): Promise<InstructorCertificateSummary> => {
  const courseList = await managedCoursesWithTitles(viewerId, role);
  if (courseList.length === 0) {
    return {
      eligibleCount: 0,
      issuedActiveCount: 0,
      notEligibleCount: 0,
      revokedCount: 0,
      perCourse: [],
      recentlyEligible: [],
    };
  }
  const courseIds = courseList.map((c) => c.id);

  let eligibleCount = 0;
  let notEligibleCount = 0;
  const perCourse = new Map<number, SummaryCourseRow>();
  const recent: RecentlyEligible[] = [];

  for (const c of courseList) {
    perCourse.set(c.id, {
      courseId: c.id,
      courseTitle: c.title,
      eligibleCount: 0,
      issuedActiveCount: 0,
      notEligibleCount: 0,
      revokedCount: 0,
    });
  }

  // Paralel: kelayakan per kursus + 2 agregat sertifikat jalan bersamaan.
  const [eligibilityByCourse, issuedRows, revokedRows] = await Promise.all([
    mapWithConcurrency(courseList, 4, async (c) => ({
      courseId: c.id,
      items: await listCourseEligibility(viewerId, role, c.id),
    })),
    db
      .select({ courseId: certificates.courseId, n: sql<number>`count(*)` })
      .from(certificates)
      .where(
        and(
          inArray(certificates.courseId, courseIds),
          isNull(certificates.moduleId),
          eq(certificates.status, "issued")
        )
      )
      .groupBy(certificates.courseId),
    db
      .select({ courseId: certificates.courseId, n: sql<number>`count(*)` })
      .from(certificates)
      .where(
        and(
          inArray(certificates.courseId, courseIds),
          isNull(certificates.moduleId),
          eq(certificates.status, "revoked")
        )
      )
      .groupBy(certificates.courseId),
  ]);

  for (const { courseId, items } of eligibilityByCourse) {
    const row = perCourse.get(courseId);
    if (!row) continue;
    for (const e of items) {
      if (e.certStatus === "revoked") {
        row.revokedCount += 1;
        continue;
      }
      if (e.status === "memenuhi") {
        eligibleCount += 1;
        row.eligibleCount += 1;
        if (recent.length < 5) {
          recent.push({
            eligibilityId: `${courseId}:${e.userId}`,
            studentName: e.studentName,
            studentAvatarUrl: e.studentAvatarUrl,
            courseTitle: row.courseTitle,
          });
        }
      } else if (e.status === "sudah_terbit") {
        // Dihitung via tabel sertifikat di bawah agar konsisten dengan riwayat.
      } else {
        notEligibleCount += 1;
        row.notEligibleCount += 1;
      }
    }
  }

  let issuedActiveCount = 0;
  let revokedCount = 0;
  for (const r of issuedRows) {
    issuedActiveCount += Number(r.n);
    const row = perCourse.get(r.courseId);
    if (row) row.issuedActiveCount = Number(r.n);
  }
  for (const r of revokedRows) {
    revokedCount += Number(r.n);
    const row = perCourse.get(r.courseId);
    if (row) row.revokedCount = Number(r.n);
  }

  return {
    eligibleCount,
    issuedActiveCount,
    notEligibleCount,
    revokedCount,
    perCourse: [...perCourse.values()],
    recentlyEligible: recent,
  };
};

/** Status angka satu kursus untuk tab kursus instruktur. */
export const getCourseCertificateStatus = async (
  viewerId: number,
  role: string,
  courseId: number
): Promise<ModuleCertificateStatus> => {
  const courseRows = await db
    .select({ id: courses.id, title: courses.title })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!courseRows[0]) {
    throw new CertificateError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  const managed = await managedCourseIds(viewerId, role);
  if (managed !== null && !managed.includes(courseId)) {
    throw new CertificateError(403, "NOT_MANAGER", "Bukan pengelola kursus tersebut");
  }
  const items = await listCourseEligibility(viewerId, role, courseId);
  let eligibleCount = 0;
  let notEligibleCount = 0;
  for (const e of items) {
    if (e.certStatus === "revoked") continue;
    if (e.status === "memenuhi") eligibleCount += 1;
    else if (e.status !== "sudah_terbit") notEligibleCount += 1;
  }
  const certRows = await db
    .select({ status: certificates.status, n: sql<number>`count(*)` })
    .from(certificates)
    .where(and(eq(certificates.courseId, courseId), isNull(certificates.moduleId)))
    .groupBy(certificates.status);
  let issuedCount = 0;
  let revokedCount = 0;
  for (const r of certRows) {
    if (r.status === "issued") issuedCount = Number(r.n);
    if (r.status === "revoked") revokedCount = Number(r.n);
  }
  return {
    courseId,
    courseTitle: courseRows[0]?.title ?? "",
    eligibleCount,
    issuedCount,
    notEligibleCount,
    revokedCount,
  };
};

// ---------- Kelayakan global (kontrak frontend) ----------

export type FrontendEligibilityStatus =
  | "belum_memenuhi"
  | "menunggu_penilaian"
  | "memenuhi"
  | "sudah_terbit";

export interface FrontendEligibilityEntry {
  id: string;
  studentName: string;
  /** URL foto profil peserta atau null (relatif server, publik). */
  studentAvatarUrl: string | null;
  nim: string | null;
  courseId: number;
  courseTitle: string;
  materialDone: number;
  materialTotal: number;
  quizStatus: "lulus" | "belum_lulus" | "tidak_ada";
  taskStatus: "lulus" | "belum_lulus" | "menunggu_penilaian" | "tidak_ada";
  status: FrontendEligibilityStatus;
}

export interface FrontendEligibilityDetail extends FrontendEligibilityEntry {
  certificateId: number | null;
  failReasons: string[];
  materials: Array<{ id: string; title: string; state: string; extra: string | null }>;
  quizzes: Array<{ id: string; title: string; state: string; extra: string | null }>;
  tasks: Array<{ id: string; title: string; state: string; extra: string | null }>;
}

export interface GlobalEligibilityFilter {
  courseId?: number;
  status?: FrontendEligibilityStatus;
  q?: string;
}

const latestNimByUser = async (userIds: number[]): Promise<Map<number, string | null>> => {
  const out = new Map<number, string | null>();
  const uniq = [...new Set(userIds)];
  if (uniq.length === 0) return out;
  // 1 query untuk semua user (terbaru dulu), lalu ambil pertama per user di memori.
  const rows = await db
    .select({
      userId: submissions.userId,
      nim: submissions.studentNim,
      submittedAt: submissions.submittedAt,
      id: submissions.id,
    })
    .from(submissions)
    .where(inArray(submissions.userId, uniq))
    .orderBy(desc(submissions.submittedAt), desc(submissions.id))
    .limit(Math.min(uniq.length * 5, 2000));
  for (const r of rows) {
    if (out.has(r.userId)) continue;
    const nim = r.nim ?? null;
    out.set(r.userId, typeof nim === "string" && nim.trim() !== "" ? nim : null);
  }
  for (const uid of uniq) {
    if (!out.has(uid)) out.set(uid, null);
  }
  return out;
};

/** Daftar kelayakan per peserta untuk filter tab kelayakan (level kursus). */
export const listGlobalEligibility = async (
  viewerId: number,
  role: string,
  filter: GlobalEligibilityFilter = {}
): Promise<FrontendEligibilityEntry[]> => {
  // Batas eksplisit (performa): agregat eligibility berat di data besar.
  const MAX_ELIGIBILITY_ROWS = 500;
  const courseList = await managedCoursesWithTitles(viewerId, role);
  if (courseList.length === 0) return [];
  const allowedCourseIds = new Set(courseList.map((c) => c.id));
  if (filter.courseId !== undefined && !allowedCourseIds.has(filter.courseId)) {
    throw new CertificateError(403, "NOT_MANAGER", "Bukan pengelola kursus tersebut");
  }
  const titleByCourse = new Map(courseList.map((c) => [c.id, c.title]));
  const targetCourseIds =
    filter.courseId !== undefined ? [filter.courseId] : [...allowedCourseIds];

  // Paralel per kursus + 1 batch NIM global.
  const perCourse = await mapWithConcurrency(targetCourseIds, 4, async (courseId) => ({
    courseId,
    items: await listCourseEligibility(viewerId, role, courseId),
  }));
  const allUserIds = [...new Set(perCourse.flatMap((r) => r.items.map((e) => e.userId)))];
  const nimByUser = await latestNimByUser(allUserIds);

  const out: FrontendEligibilityEntry[] = [];
  for (const { courseId, items } of perCourse) {
    for (const e of items) {
      if (filter.status !== undefined && e.status !== filter.status) continue;
      if (filter.q) {
        const q = filter.q.toLowerCase();
        if (!e.studentName.toLowerCase().includes(q)) continue;
      }
      const quizStatus =
        e.quizTotal === 0 ? "tidak_ada" : e.quizPassed >= e.quizTotal ? "lulus" : "belum_lulus";
      const taskStatus =
        e.taskTotal === 0
          ? "tidak_ada"
          : e.taskPassed >= e.taskTotal
            ? "lulus"
            : e.status === "menunggu_penilaian"
              ? "menunggu_penilaian"
              : "belum_lulus";
      out.push({
        id: `${courseId}:${e.userId}`,
        studentName: e.studentName,
        studentAvatarUrl: e.studentAvatarUrl,
        nim: nimByUser.get(e.userId) ?? null,
        courseId,
        courseTitle: titleByCourse.get(courseId) ?? "",
        materialDone: e.materialDone,
        materialTotal: e.materialTotal,
        quizStatus: quizStatus as FrontendEligibilityEntry["quizStatus"],
        taskStatus: taskStatus as FrontendEligibilityEntry["taskStatus"],
        status: e.status,
      });
      // Batasi kerja sejak awal: berhenti bila sudah mencapai batas eksplisit
      // (hindari hitung semua baru potong; batas didokumentasikan di API_CONTRACT §14).
      if (out.length >= MAX_ELIGIBILITY_ROWS) return out;
    }
  }
  return out.slice(0, MAX_ELIGIBILITY_ROWS);
};

/** Rincian kelayakan satu peserta pada satu kursus (id gabungan courseId:userId). */
export const getGlobalEligibilityDetail = async (
  viewerId: number,
  role: string,
  eligibilityId: string
): Promise<FrontendEligibilityDetail> => {
  const parts = eligibilityId.split(":");
  if (parts.length !== 2) {
    throw new CertificateError(404, "ELIGIBILITY_NOT_FOUND", "Data kelayakan tidak ditemukan");
  }
  const courseId = Number(parts[0]);
  const targetUserId = Number(parts[1]);
  if (!Number.isInteger(courseId) || courseId <= 0 || !Number.isInteger(targetUserId) || targetUserId <= 0) {
    throw new CertificateError(404, "ELIGIBILITY_NOT_FOUND", "Data kelayakan tidak ditemukan");
  }
  const courseRows0 = await db
    .select({ id: courses.id, title: courses.title })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!courseRows0[0]) throw new CertificateError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  const managed = await managedCourseIds(viewerId, role);
  if (managed !== null && !managed.includes(courseId)) {
    throw new CertificateError(403, "NOT_MANAGER", "Bukan pengelola kursus tersebut");
  }
  const targetRows = await db
    .select({ id: users.id, name: users.name, avatarFileId: users.avatarFileId })
    .from(users)
    .where(eq(users.id, targetUserId))
    .limit(1);
  if (!targetRows[0]) {
    throw new CertificateError(404, "ELIGIBILITY_NOT_FOUND", "Data kelayakan tidak ditemukan");
  }
  const enrollRows = await db
    .select({ status: enrollments.status })
    .from(enrollments)
    .where(and(eq(enrollments.userId, targetUserId), eq(enrollments.courseId, courseId)))
    .limit(1);
  if (!enrollRows[0] || !["active", "completed"].includes(enrollRows[0].status)) {
    throw new CertificateError(404, "ELIGIBILITY_NOT_FOUND", "Data kelayakan tidak ditemukan");
  }
  const mods = await db
    .select({ id: modules.id })
    .from(modules)
    .where(eq(modules.courseId, courseId));
  const matCounts = await countMaterialsByModules(mods.map((m) => m.id));
  const certifiableIds = mods
    .filter((x) => (matCounts.get(x.id) ?? 0) > 0)
    .map((x) => x.id);
  const mats = groupStubsInModuleOrder(
    await listMaterialStubsByModules(certifiableIds),
    certifiableIds
  );
  const plainMats = mats.filter((m) => m.type !== "kuis" && m.type !== "tugas");
  const quizMats = mats.filter((m) => m.type === "kuis");
  const taskMats = mats.filter((m) => m.type === "tugas");

  // Batch: 3 query untuk semua materi (dulu N query sekuensial).
  const [plainDoneRows, detailAttemptRows, detailSubRows] = await Promise.all([
    plainMats.length > 0
      ? db
          .select({ materialId: progress.materialId })
          .from(progress)
          .where(
            and(
              eq(progress.userId, targetUserId),
              inArray(
                progress.materialId,
                plainMats.map((m) => m.id)
              )
            )
          )
      : Promise.resolve([] as Array<{ materialId: number }>),
    quizMats.length > 0
      ? db
          .select({
            materialId: quizAttempts.materialId,
            score: quizAttempts.score,
            passScore: quizAttempts.passScore,
          })
          .from(quizAttempts)
          .where(
            and(
              eq(quizAttempts.userId, targetUserId),
              inArray(
                quizAttempts.materialId,
                quizMats.map((m) => m.id)
              )
            )
          )
      : Promise.resolve(
          [] as Array<{ materialId: number; score: number; passScore: number }>
        ),
    taskMats.length > 0
      ? db
          .select({
            materialId: submissions.materialId,
            status: submissions.status,
            score: submissions.score,
          })
          .from(submissions)
          .where(
            and(
              eq(submissions.userId, targetUserId),
              inArray(
                submissions.materialId,
                taskMats.map((m) => m.id)
              )
            )
          )
          .orderBy(desc(submissions.submittedAt), desc(submissions.id))
      : Promise.resolve(
          [] as Array<{
            materialId: number;
            status: string;
            score: number | null;
          }>
        ),
  ]);
  const plainDoneSet = new Set(plainDoneRows.map((r) => r.materialId));
  const detailQuizMap = new Map<
    number,
    { attempts: number; best: number | null; passed: boolean }
  >();
  for (const r of detailAttemptRows) {
    const e = detailQuizMap.get(r.materialId);
    if (!e) {
      detailQuizMap.set(r.materialId, {
        attempts: 1,
        best: r.score,
        passed: r.score >= r.passScore,
      });
    } else {
      e.attempts++;
      if (r.score > (e.best ?? Number.NEGATIVE_INFINITY)) e.best = r.score;
      if (r.score >= r.passScore) e.passed = true;
    }
  }
  const detailTaskMap = new Map<
    number,
    { attempts: number; lastStatus: string; passed: boolean; best: number | null }
  >();
  for (const r of detailSubRows) {
    const e = detailTaskMap.get(r.materialId);
    if (!e) {
      detailTaskMap.set(r.materialId, {
        attempts: 1,
        lastStatus: r.status,
        passed: r.status === "passed",
        best: r.score,
      });
    } else {
      e.attempts++;
      if (r.status === "passed") e.passed = true;
      if (r.score !== null && (e.best === null || r.score > e.best))
        e.best = r.score;
    }
  }

  let done = 0;
  const materialItems: FrontendEligibilityDetail["materials"] = [];
  for (const m of plainMats) {
    const ok = plainDoneSet.has(m.id);
    if (ok) done += 1;
    materialItems.push({
      id: String(m.id),
      title: m.title,
      state: ok ? "selesai" : "belum",
      extra: null,
    });
  }
  let quizPassed = 0;
  const quizItems: FrontendEligibilityDetail["quizzes"] = [];
  for (const m of quizMats) {
    const q = detailQuizMap.get(m.id);
    const attempts = q?.attempts ?? 0;
    const passed = q?.passed ?? false;
    const bestScore = q?.best ?? null;
    if (passed) quizPassed += 1;
    quizItems.push({
      id: String(m.id),
      title: m.title,
      state: attempts === 0 ? "belum_lulus" : passed ? "lulus" : "belum_lulus",
      extra: attempts > 0 && bestScore !== null ? `Nilai terbaik ${bestScore}` : null,
    });
  }
  let taskPassed = 0;
  let waiting = false;
  const taskItems: FrontendEligibilityDetail["tasks"] = [];
  for (const m of taskMats) {
    const t = detailTaskMap.get(m.id);
    const attempts = t?.attempts ?? 0;
    const passed = t?.passed ?? false;
    const lastStatus = t?.lastStatus ?? null;
    const bestScore = t?.best ?? null;
    if (passed) taskPassed += 1;
    else if (attempts > 0 && lastStatus && ["submitted", "reviewed"].includes(lastStatus)) {
      waiting = true;
    }
    taskItems.push({
      id: String(m.id),
      title: m.title,
      state: passed ? "lulus" : attempts > 0 && lastStatus && ["submitted", "reviewed"].includes(lastStatus) ? "menunggu" : "belum_lulus",
      extra: attempts > 0 ? `${attempts}x kumpul${bestScore !== null ? `, skor ${bestScore}` : ""}` : null,
    });
  }
  const certRows = await db
    .select({ id: certificates.id, status: certificates.status })
    .from(certificates)
    .where(
      and(
        eq(certificates.userId, targetUserId),
        eq(certificates.courseId, courseId),
        isNull(certificates.moduleId)
      )
    )
    .limit(1);
  const certStatus = certRows[0]?.status ?? null;
  const failReasons: string[] = [];
  if (done < plainMats.length) failReasons.push(`Materi wajib belum selesai (${done}/${plainMats.length}).`);
  if (quizPassed < quizMats.length) failReasons.push("Kuis wajib belum lulus.");
  if (taskPassed < taskMats.length) {
    failReasons.push(
      waiting ? "Tugas wajib menunggu penilaian instruktur." : "Tugas wajib belum lulus."
    );
  }
  if (mats.length === 0) failReasons.push("Kursus belum memiliki modul bermateri");
  const meets = failReasons.length === 0 && mats.length > 0;
  const status: FrontendEligibilityStatus =
    certStatus === "issued"
      ? "sudah_terbit"
      : meets
        ? "memenuhi"
        : waiting
          ? "menunggu_penilaian"
          : "belum_memenuhi";
  const quizStatus =
    quizMats.length === 0 ? "tidak_ada" : quizPassed >= quizMats.length ? "lulus" : "belum_lulus";
  const taskStatus =
    taskMats.length === 0
      ? "tidak_ada"
      : taskPassed >= taskMats.length
        ? "lulus"
        : waiting
          ? "menunggu_penilaian"
          : "belum_lulus";
  const nimByUser = await latestNimByUser([targetUserId]);
  return {
    id: `${courseId}:${targetUserId}`,
    studentName: targetRows[0].name,
    studentAvatarUrl: targetRows[0].avatarFileId
      ? `/api/v1/files/${targetRows[0].avatarFileId}/content`
      : null,
    nim: nimByUser.get(targetUserId) ?? null,
    courseId,
    courseTitle: courseRows0[0]?.title ?? "",
    materialDone: done,
    materialTotal: plainMats.length,
    quizStatus: quizStatus as FrontendEligibilityEntry["quizStatus"],
    taskStatus: taskStatus as FrontendEligibilityEntry["taskStatus"],
    status,
    certificateId: certRows[0]?.id ?? null,
    failReasons,
    materials: materialItems,
    quizzes: quizItems,
    tasks: taskItems,
  };
};
