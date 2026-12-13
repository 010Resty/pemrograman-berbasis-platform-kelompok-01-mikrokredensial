import { z } from "zod";
import { eq, and, or, like, inArray, desc, asc, sql } from "drizzle-orm";
import { db } from "../../db";
import { auditLogs, courses, courseInstructors, enrollments, users } from "../../db/schema";
import { resolveActiveCategoryName } from "../categories/category.service";

type DbTx = Parameters<Parameters<typeof db.transaction>[0]>[0];

const writeCourseAudit = async (
  tx: DbTx,
  entry: {
    actorUserId: number | null;
    action: string;
    targetIdInt?: number | null;
    metadata?: Record<string, unknown>;
  }
) => {
  await tx.insert(auditLogs).values({
    actorUserId: entry.actorUserId,
    action: entry.action,
    targetType: "course",
    targetIdInt: entry.targetIdInt ?? null,
    metadata: entry.metadata ?? null,
  });
};

export class CourseError extends Error {
  readonly http: number;
  readonly code: string;
  constructor(http: number, code: string, message: string) {
    super(message);
    this.http = http;
    this.code = code;
  }
}

/**
 * Daftar kategori bawaan (parity dengan seed migrasi 0026).
 * Sumber kebenaran runtime adalah tabel `course_categories` (dikelola admin);
 * konstanta ini hanya fallback dokumentasi, BUKAN validasi.
 */
export const CATEGORIES = [
  "Pengembangan Web",
  "Basis Data",
  "Jaringan",
  "Keamanan",
  "AI & Data",
  "Infrastruktur",
  "Desain",
  "Bisnis",
] as const;

export const LEVELS = ["Pemula", "Menengah", "Lanjutan"] as const;

/** Escape wildcard LIKE (% _ \) agar input user tidak melebar. Masih parameterized. */
const escapeLike = (s: string): string => s.replace(/[\\%_]/g, (m) => `\\${m}`);

/** Query list kursus — koersi string query-param (selalu string) ke angka/enum.
 * Dipakai di boundary controller (validate-early, zod coercion-for-form-data). */
export const courseListQuerySchema = z.object({
  category: z.string().trim().min(1).max(100).optional(),
  period: z.string().trim().min(1).max(100).optional(),
  q: z.string().trim().max(200).optional(),
  status: z.enum(["draft", "published", "archived"]).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(20),
  page: z.coerce.number().int().min(1).max(1000).default(1),
  sort: z.enum(["newest", "oldest"]).default("newest"),
});

export type CourseListQuery = z.infer<typeof courseListQuerySchema>;

const urlOrPath = z
  .string()
  .trim()
  .max(500)
  .refine(
    (v) =>
      v === "" ||
      v.startsWith("/") ||
      /^https?:\/\/.+/i.test(v),
    "Cover harus URL http(s) atau path /api/..."
  );

export const createCourseSchema = z.object({
  title: z.string().trim().min(10).max(120),
  // Buat cepat oleh admin: hanya judul + deskripsi yang wajib.
  // Kategori valid = baris aktif di tabel course_categories (dikelola admin);
  // pengecekan DB di createCourse/updateCourse (INVALID_CATEGORY bila asing/nonaktif).
  // Kosong = NULL (belum dikategorikan), dilengkapi kemudian.
  category: z.string().trim().min(1).max(100).optional(),
  level: z.enum(LEVELS).default("Pemula"),
  durationMonths: z.number().int().min(1).max(36).optional(),
  description: z.string().trim().min(30).max(5000),
  coverUrl: urlOrPath.optional().nullable(),
  period: z.enum(["upcoming", "ongoing", "ended"]).default("upcoming"),
  startMonth: z.string().trim().min(1).max(100).optional(),
  priceNominal: z.number().int().min(0).default(0),
  outcomes: z.array(z.string().trim().min(10)).max(20).default([]),
  tools: z.array(z.string().trim().min(1)).max(20).default([]),
});

export const updateCourseSchema = createCourseSchema
  .partial()
  .extend({
    status: z.enum(["draft", "published", "archived"]).optional(),
  })
  .refine((v) => Object.keys(v).length > 0, {
    message: "Tidak ada field yang diubah",
  });

export type CreateCourseInput = z.infer<typeof createCourseSchema>;

const formatIDR = (n: number): string =>
  n === 0 ? "GRATIS" : "Rp" + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");

const durationLabel = (months: number): string => `${months} Bulan`;

/** true bila user boleh mengelola kursus (admin atau pengampu aktif/pembuat). */
export const canManageCourse = async (
  userId: number,
  role: string,
  courseId: number
): Promise<boolean> => {
  if (role === "admin") return true;
  const [course] = await db
    .select({ createdBy: courses.createdBy })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!course) return false;
  if (course.createdBy === userId) return true;
  const link = await db
    .select({ courseId: courseInstructors.courseId })
    .from(courseInstructors)
    .where(
      and(
        eq(courseInstructors.courseId, courseId),
        eq(courseInstructors.userId, userId),
        eq(courseInstructors.isActive, true)
      )
    )
    .limit(1);
  return link.length > 0;
};

export const createCourse = async (
  ownerUserId: number,
  input: CreateCourseInput
) => {
  // Kategori opsional saat buat: bila diisi harus aktif di tabel kelola-admin
  // (bukan enum kode lagi); kosong = NULL (belum dikategorikan, dilengkapi nanti).
  let category: string | null = null;
  if (input.category !== undefined) {
    category = await resolveActiveCategoryName(input.category);
    if (!category) {
      throw new CourseError(
        400,
        "INVALID_CATEGORY",
        "Kategori tidak dikenal atau sedang nonaktif — pilih dari daftar resmi"
      );
    }
  }
  // Pembuat dicatat via courses.createdBy + audit course.create, tetapi TIDAK
  // otomatis menjadi Instruktur: penugasan Instruktur adalah keputusan Admin
  // tersendiri (satu Instruktur aktif per Course).
  const courseId = await db.transaction(async (tx) => {
    const [header] = await tx.insert(courses).values({
      title: input.title,
      description: input.description,
      category,
      level: input.level,
      duration: input.durationMonths ? durationLabel(input.durationMonths) : null,
      image: input.coverUrl?.trim() ? input.coverUrl.trim() : null,
      status: "draft",
      priceLabel: formatIDR(input.priceNominal),
      priceNominal: input.priceNominal,
      period: input.period,
      startMonth: input.startMonth ?? null,
      outcomes: input.outcomes,
      requirements: [],
      tools: input.tools,
      createdBy: ownerUserId,
    });

    const id = Number((header as unknown as { insertId: number }).insertId);
    if (!Number.isInteger(id) || id <= 0) {
      throw new Error("Gagal membaca kursus baru");
    }

    await writeCourseAudit(tx, {
      actorUserId: ownerUserId,
      action: "course.create",
      targetIdInt: id,
      metadata: { courseId: id, title: input.title, createdBy: ownerUserId },
    });
    return id;
  });

  return getCourseById(courseId);
};

export const getCourseById = async (courseId: number) => {
  const rows = await db
    .select()
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  const course = rows[0];
  if (!course) return null;
  // Hanya penugasan aktif yang ditampilkan sebagai Instruktur.
  const instructors = await db
    .select({ id: users.id, name: users.name })
    .from(courseInstructors)
    .innerJoin(users, eq(users.id, courseInstructors.userId))
    .where(
      and(
        eq(courseInstructors.courseId, courseId),
        eq(courseInstructors.isActive, true)
      )
    );
  return { ...course, instructors };
};

export interface CourseListFilter {
  category?: string;
  period?: string;
  q?: string;
  status?: "draft" | "published" | "archived";
  level?: string;
}

export const listCourses = async (
  filter: CourseListFilter,
  onlyPublished: boolean,
  pagination?: { limit?: number; page?: number; sort?: "newest" | "oldest" }
) => {
  const conditions = [];
  if (onlyPublished) {
    // Katalog publik: published + archived (arsip read-only), draft tidak bocor.
    if (filter.status === "published" || filter.status === "archived") {
      conditions.push(eq(courses.status, filter.status));
    } else {
      conditions.push(inArray(courses.status, ["published", "archived"]));
    }
  } else if (filter.status) {
    conditions.push(eq(courses.status, filter.status));
  }
  if (filter.category) conditions.push(eq(courses.category, filter.category));
  if (filter.period) conditions.push(eq(courses.period, filter.period));
  if (filter.level !== undefined && (LEVELS as readonly string[]).includes(filter.level)) {
    conditions.push(eq(courses.level, filter.level));
  }
  if (filter.q) {
    const q = escapeLike(filter.q);
    conditions.push(
      or(
        like(courses.title, `%${q}%`),
        like(courses.description, `%${q}%`)
      )
    );
  }
  const limit = Math.min(Math.max(pagination?.limit ?? 100, 1), 100);
  const page = Math.max(pagination?.page ?? 1, 1);
  const order =
    pagination?.sort === "oldest" ? asc(courses.id) : desc(courses.id);
  const rows = await db
    .select()
    .from(courses)
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(order)
    .limit(limit)
    .offset((page - 1) * limit);
  return rows;
};

export const listRankings = async (limit = 10) => {
  const n = Math.min(Math.max(limit, 1), 50);
  // Hanya kursus published; hitung enrollment aktif + selesai.
  // Termasuk kursus tanpa peserta (0) agar halaman tidak kosong sia-sia.
  const rows = await db
    .select({
      courseId: courses.id,
      title: courses.title,
      category: courses.category,
      level: courses.level,
      image: courses.image,
      priceLabel: courses.priceLabel,
      priceNominal: courses.priceNominal,
      period: courses.period,
      studentCount: sql<number>`count(distinct case when ${enrollments.status} in ('active', 'completed') then ${enrollments.userId} end)`,
    })
    .from(courses)
    .leftJoin(
      enrollments,
      and(
        eq(enrollments.courseId, courses.id),
        inArray(enrollments.status, ["active", "completed"])
      )
    )
    .where(eq(courses.status, "published"))
    .groupBy(courses.id)
    .orderBy(sql`count(distinct case when ${enrollments.status} in ('active', 'completed') then ${enrollments.userId} end) desc, ${courses.id} asc`)
    .limit(n);
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.courseId);
  // Nama pengampu: pembuat + penugasan, satu query untuk semua baris.
  const [creators, assigned] = await Promise.all([
    db
      .select({ courseId: courses.id, name: users.name })
      .from(courses)
      .innerJoin(users, eq(users.id, courses.createdBy))
      .where(inArray(courses.id, ids)),
    db
      .select({ courseId: courseInstructors.courseId, name: users.name })
      .from(courseInstructors)
      .innerJoin(users, eq(users.id, courseInstructors.userId))
      .where(
        and(
          inArray(courseInstructors.courseId, ids),
          eq(courseInstructors.isActive, true)
        )
      ),
  ]);
  const names = new Map<number, string[]>();
  for (const r of [...creators, ...assigned]) {
    const list = names.get(r.courseId) ?? [];
    if (!list.includes(r.name)) list.push(r.name);
    names.set(r.courseId, list);
  }
  return rows.map((r) => ({
    courseId: r.courseId,
    title: r.title,
    category: r.category,
    level: r.level,
    image: r.image,
    priceLabel: r.priceLabel,
    priceNominal: r.priceNominal,
    period: r.period,
    studentCount: Number(r.studentCount ?? 0),
    instructorNames: names.get(r.courseId) ?? [],
  }));
};

export const listMyCourses = async (
  userId: number,
  pagination?: { limit?: number; page?: number; sort?: "newest" | "oldest" }
) => {
  const links = await db
    .select({ courseId: courseInstructors.courseId })
    .from(courseInstructors)
    .where(
      and(
        eq(courseInstructors.userId, userId),
        eq(courseInstructors.isActive, true)
      )
    );
  const owned = new Set(links.map((l) => l.courseId));
  const created = await db
    .select({ id: courses.id })
    .from(courses)
    .where(eq(courses.createdBy, userId));
  for (const c of created) owned.add(c.id);
  if (owned.size === 0) return [];
  const ids = [...owned];
  const limit = Math.min(Math.max(pagination?.limit ?? 100, 1), 100);
  const page = Math.max(pagination?.page ?? 1, 1);
  const order =
    pagination?.sort === "oldest" ? asc(courses.id) : desc(courses.id);
  return db
    .select()
    .from(courses)
    .where(inArray(courses.id, ids))
    .orderBy(order)
    .limit(limit)
    .offset((page - 1) * limit);
};

/** Hapus kursus + seluruh tree (FK cascade) dalam satu transaksi.
 * Mengembalikan URL cover bila menunjuk file internal agar controller
 * bisa bersih-bersih metadata + disk best-effort. */
export const deleteCourse = async (
  courseId: number,
  actorId: number | null = null
): Promise<{ coverUrl: string | null }> => {
  const existing = await getCourseById(courseId);
  const coverUrl =
    typeof existing?.image === "string" && existing.image.trim() !== ""
      ? existing.image.trim()
      : null;
  await db.transaction(async (tx) => {
    await writeCourseAudit(tx, {
      actorUserId: actorId,
      action: "course.delete",
      targetIdInt: courseId,
      metadata: { courseId, title: existing?.title ?? null },
    });
    await tx.delete(courses).where(eq(courses.id, courseId));
  });
  return { coverUrl };
};

/** Ambil id file cover internal dari URL /api/v1/files/:id/content. */
export const parseCoverFileId = (coverUrl: string | null): number | null => {
  if (!coverUrl) return null;
  const m = coverUrl.match(/\/api\/v1\/files\/(\d+)\/content/);
  if (!m) return null;
  const id = Number(m[1]);
  return Number.isInteger(id) && id > 0 ? id : null;
};

export const updateCourse = async (
  courseId: number,
  input: Partial<CreateCourseInput> & { status?: "draft" | "published" | "archived" },
  actorId: number | null = null
) => {
  const patch: Record<string, unknown> = {};
  if (input.title !== undefined) patch.title = input.title;
  if (input.category !== undefined) {
    const category = await resolveActiveCategoryName(input.category);
    if (!category) {
      throw new CourseError(
        400,
        "INVALID_CATEGORY",
        "Kategori tidak dikenal atau sedang nonaktif — pilih dari daftar resmi"
      );
    }
    patch.category = category;
  }
  if (input.level !== undefined) patch.level = input.level;
  if (input.durationMonths !== undefined) patch.duration = durationLabel(input.durationMonths);
  if (input.description !== undefined) patch.description = input.description;
  if (input.coverUrl !== undefined) patch.image = input.coverUrl?.trim() ? input.coverUrl.trim() : null;
  if (input.period !== undefined) patch.period = input.period;
  if (input.startMonth !== undefined) patch.startMonth = input.startMonth;
  if (input.priceNominal !== undefined) {
    patch.priceNominal = input.priceNominal;
    patch.priceLabel = formatIDR(input.priceNominal);
  }
  if (input.outcomes !== undefined) patch.outcomes = input.outcomes;
  if (input.tools !== undefined) patch.tools = input.tools;
  if (input.status !== undefined) patch.status = input.status;

  await db.transaction(async (tx) => {
    await tx.update(courses).set(patch).where(eq(courses.id, courseId));
    await writeCourseAudit(tx, {
      actorUserId: actorId,
      action: "course.update",
      targetIdInt: courseId,
      metadata: { courseId, changed: Object.keys(patch) },
    });
  });
  return getCourseById(courseId);
};
