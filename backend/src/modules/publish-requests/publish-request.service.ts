import { z } from "zod";
import { and, desc, eq, inArray, isNull } from "drizzle-orm";
import { db } from "../../db";
import {
  auditLogs,
  coursePublishRequests,
  courses,
  users,
} from "../../db/schema";
import { canManageCourse } from "../courses/course.service";

export class PublishRequestError extends Error {
  readonly http: number;
  readonly code: string;
  constructor(http: number, code: string, message: string) {
    super(message);
    this.http = http;
    this.code = code;
  }
}

// ---------- Skema input ----------

/** Instruktur mengajukan penerbitan: catatan opsional untuk admin. */
export const requestPublishSchema = z
  .object({
    note: z.string().trim().min(3).max(500).optional(),
  })
  .strict();

/** Admin menolak: alasan wajib agar instruktur tahu yang harus diperbaiki. */
export const rejectPublishSchema = z
  .object({
    note: z.string().trim().min(3).max(500),
  })
  .strict();

// ---------- Helper ----------

type DbTx = Parameters<Parameters<typeof db.transaction>[0]>[0];

const writePublishAudit = async (
  tx: DbTx,
  entry: {
    actorUserId: number;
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

/** Satu antrean pending per kursus — pengajuan ganda ditolak 409. */
const findPendingForCourse = async (courseId: number) => {
  const rows = await db
    .select({ id: coursePublishRequests.id })
    .from(coursePublishRequests)
    .where(
      and(
        eq(coursePublishRequests.courseId, courseId),
        eq(coursePublishRequests.status, "pending")
      )
    )
    .limit(1);
  return rows[0] ?? null;
};

// ---------- Aksi instruktur ----------

/** Pengampu/pembuat meminta kursus draft-nya diterbitkan (status pending). */
export const createPublishRequest = async (
  requesterId: number,
  role: string,
  courseId: number,
  input: z.infer<typeof requestPublishSchema>
) => {
  const course = await db
    .select({ id: courses.id, status: courses.status })
    .from(courses)
    .where(eq(courses.id, courseId))
    .limit(1);
  if (!course[0]) {
    throw new PublishRequestError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  if (!(await canManageCourse(requesterId, role, courseId))) {
    throw new PublishRequestError(
      403,
      "NOT_YOUR_COURSE",
      "Hanya kursus yang kamu ampu yang bisa diminta diterbitkan"
    );
  }
  if (course[0].status !== "draft") {
    throw new PublishRequestError(
      409,
      "COURSE_NOT_DRAFT",
      "Kursus sudah tidak berstatus draft — tidak perlu pengajuan"
    );
  }
  if (await findPendingForCourse(courseId)) {
    throw new PublishRequestError(
      409,
      "REQUEST_EXISTS",
      "Pengajuan untuk kursus ini masih menunggu keputusan admin"
    );
  }
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(coursePublishRequests).values({
      courseId,
      requestedBy: requesterId,
      note: input.note ?? null,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await writePublishAudit(tx, {
      actorUserId: requesterId,
      action: "publish.request.create",
      targetIdInt: courseId,
      metadata: { courseId, requestId: newId },
    });
    return newId;
  });
  const rows = await db
    .select()
    .from(coursePublishRequests)
    .where(eq(coursePublishRequests.id, id))
    .limit(1);
  return rows[0]!;
};

/** Riwayat pengajuan milik instruktur (beserta judul + status kursus). */
export const listMyPublishRequests = async (userId: number) => {
  const rows = await db
    .select({
      id: coursePublishRequests.id,
      courseId: coursePublishRequests.courseId,
      courseTitle: courses.title,
      courseStatus: courses.status,
      note: coursePublishRequests.note,
      status: coursePublishRequests.status,
      decidedNote: coursePublishRequests.decidedNote,
      seenAt: coursePublishRequests.seenAt,
      createdAt: coursePublishRequests.createdAt,
      decidedAt: coursePublishRequests.decidedAt,
    })
    .from(coursePublishRequests)
    .innerJoin(courses, eq(courses.id, coursePublishRequests.courseId))
    .where(eq(coursePublishRequests.requestedBy, userId))
    .orderBy(desc(coursePublishRequests.id));
  return rows;
};

/**
 * Tandai semua keputusan atas pengajuanku sudah dibaca.
 * Hanya baris yang sudah diputuskan (bukan pending) dan belum dibaca.
 */
export const markPublishRequestsSeen = async (
  userId: number
): Promise<{ seen: number }> => {
  const [res] = (await db
    .update(coursePublishRequests)
    .set({ seenAt: new Date() })
    .where(
      and(
        eq(coursePublishRequests.requestedBy, userId),
        inArray(coursePublishRequests.status, ["approved", "rejected"]),
        isNull(coursePublishRequests.seenAt)
      )
    )) as unknown as Array<{ affectedRows?: number }>;
  const affected = Number(res?.affectedRows ?? 0);
  return { seen: Number.isInteger(affected) && affected > 0 ? affected : 0 };
};

// ---------- Aksi admin ----------

/** Antrean pengajuan untuk admin (filter status opsional). */
export const listPublishRequestsAdmin = async (filter: { status?: string } = {}) => {
  const conditions = [];
  if (
    filter.status === "pending" ||
    filter.status === "approved" ||
    filter.status === "rejected"
  ) {
    conditions.push(eq(coursePublishRequests.status, filter.status));
  }
  const rows = await db
    .select({
      id: coursePublishRequests.id,
      courseId: coursePublishRequests.courseId,
      courseTitle: courses.title,
      courseStatus: courses.status,
      requestedBy: coursePublishRequests.requestedBy,
      requesterName: users.name,
      note: coursePublishRequests.note,
      status: coursePublishRequests.status,
      decidedBy: coursePublishRequests.decidedBy,
      decidedNote: coursePublishRequests.decidedNote,
      seenAt: coursePublishRequests.seenAt,
      createdAt: coursePublishRequests.createdAt,
      decidedAt: coursePublishRequests.decidedAt,
    })
    .from(coursePublishRequests)
    .innerJoin(courses, eq(courses.id, coursePublishRequests.courseId))
    .leftJoin(users, eq(users.id, coursePublishRequests.requestedBy))
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(coursePublishRequests.id));
  return rows;
};

/** Admin menyetujui: pengajuan approved + kursus langsung terbit (transaksi). */
export const approvePublishRequest = async (adminId: number, requestId: number) => {
  const rows = await db
    .select()
    .from(coursePublishRequests)
    .where(eq(coursePublishRequests.id, requestId))
    .limit(1);
  const p = rows[0];
  if (!p) {
    throw new PublishRequestError(404, "REQUEST_NOT_FOUND", "Pengajuan tidak ditemukan");
  }
  if (p.status !== "pending") {
    throw new PublishRequestError(409, "REQUEST_DECIDED", "Pengajuan ini sudah diputuskan");
  }
  const course = await db
    .select({ id: courses.id, status: courses.status })
    .from(courses)
    .where(eq(courses.id, p.courseId))
    .limit(1);
  if (!course[0]) {
    throw new PublishRequestError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
  }
  await db.transaction(async (tx) => {
    await tx
      .update(courses)
      .set({ status: "published" })
      .where(eq(courses.id, p.courseId));
    await tx
      .update(coursePublishRequests)
      .set({ status: "approved", decidedBy: adminId, decidedAt: new Date() })
      .where(eq(coursePublishRequests.id, p.id));
    await writePublishAudit(tx, {
      actorUserId: adminId,
      action: "publish.request.approve",
      targetIdInt: p.courseId,
      metadata: { courseId: p.courseId, requestId: p.id },
    });
  });
  const fresh = await db
    .select()
    .from(coursePublishRequests)
    .where(eq(coursePublishRequests.id, p.id))
    .limit(1);
  return fresh[0]!;
};

/** Admin menolak (alasan wajib); kursus tetap draft, boleh diajukan ulang. */
export const rejectPublishRequest = async (
  adminId: number,
  requestId: number,
  decidedNote: string
) => {
  const rows = await db
    .select()
    .from(coursePublishRequests)
    .where(eq(coursePublishRequests.id, requestId))
    .limit(1);
  const p = rows[0];
  if (!p) {
    throw new PublishRequestError(404, "REQUEST_NOT_FOUND", "Pengajuan tidak ditemukan");
  }
  if (p.status !== "pending") {
    throw new PublishRequestError(409, "REQUEST_DECIDED", "Pengajuan ini sudah diputuskan");
  }
  await db.transaction(async (tx) => {
    await tx
      .update(coursePublishRequests)
      .set({
        status: "rejected",
        decidedBy: adminId,
        decidedAt: new Date(),
        decidedNote,
      })
      .where(eq(coursePublishRequests.id, p.id));
    await writePublishAudit(tx, {
      actorUserId: adminId,
      action: "publish.request.reject",
      targetIdInt: p.courseId,
      metadata: { courseId: p.courseId, requestId: p.id },
    });
  });
  const fresh = await db
    .select()
    .from(coursePublishRequests)
    .where(eq(coursePublishRequests.id, p.id))
    .limit(1);
  return fresh[0]!;
};
