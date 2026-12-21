import { z } from "zod";
import { and, eq, inArray, sql } from "drizzle-orm";
import { db } from "../../db";
import {
  auditLogs,
  certificates,
  courseInstructors,
  courses,
  enrollments,
  learningPathBranchGroups,
  learningPathBranchOptions,
  learningPathEdges,
  learningPathNodes,
  learningPathTeachers,
  learningPaths,
  materials,
  modules,
  pathBranchHistory,
  pathBranchSelections,
  pathCourseProgress,
  pathEnrollments,
  pathLaneSelections,
  pathStageCompletions,
  pathStageCourses,
  pathStageLanes,
  pathStages,
  progress,
  quizAttempts,
  submissions,
  users,
} from "../../db/schema";
import { canManageCourse } from "../courses/course.service";

export class PathError extends Error {
  readonly http: number;
  readonly code: string;
  readonly details?: unknown;
  constructor(http: number, code: string, message: string, details?: unknown) {
    super(message);
    this.http = http;
    this.code = code;
    this.details = details;
  }
}

// ---------- Skema ----------

export const createPathSchema = z.object({
  slug: z.string().trim().min(3).max(100).regex(/^[a-z0-9-]+$/),
  title: z.string().trim().min(10).max(200),
  description: z.string().trim().max(5000).optional(),
  coverImage: z.string().trim().max(500).optional(),
  // Harga paket Tahap 1: 0 = gratis (cukup enroll). >0 = paket berbayar.
  priceNominal: z.number().int().min(0).max(100000000).optional().default(0),
  // Model builder: legacy (peta graph lama) atau staged (susunan Tahap vertikal).
  // Hanya bisa dipilih saat buat; tidak bisa diubah setelah Path dibuat.
  builderMode: z.enum(["legacy", "staged"]).optional().default("legacy"),
});

export const updatePathSchema = createPathSchema
  .omit({ builderMode: true })
  .partial()
  .refine((v) => Object.keys(v).length > 0, {
    message: "Tidak ada field yang diubah",
  });

export const addNodeSchema = z.object({
  courseId: z.number().int().positive(),
  nodeKey: z.string().trim().min(1).max(64),
  isStart: z.boolean().optional().default(false),
  isRequired: z.boolean().optional().default(true),
  position: z.number().int().min(0).max(10000).optional().default(0),
});

export const addEdgeSchema = z.object({
  fromNodeId: z.number().int().positive(),
  toNodeId: z.number().int().positive(),
  kind: z.enum(["requires", "branch", "converge"]).default("requires"),
  dependency: z.enum(["ALL", "ANY"]).default("ALL"),
  branchGroupId: z.number().int().positive().optional(),
});

export const createBranchGroupSchema = z.object({
  key: z.string().trim().min(1).max(64).regex(/^[a-z0-9-]+$/),
  title: z.string().trim().min(3).max(200),
  description: z.string().trim().max(2000).optional(),
});

export const createBranchOptionSchema = z.object({
  fromNodeId: z.number().int().positive(),
  entryNodeId: z.number().int().positive(),
  title: z.string().trim().min(3).max(200),
  position: z.number().int().min(0).max(10000).optional().default(0),
});

export const updateBranchGroupSchema = z.object({
  title: z.string().trim().min(3).max(200),
});

export const createStageSchema = z.object({
  title: z.string().trim().min(3).max(200),
  kind: z.enum(["wajib", "pilihan"]),
});

export const updateStageSchema = z
  .object({
    title: z.string().trim().min(3).max(200).optional(),
    position: z.number().int().min(0).max(10000).optional(),
  })
  .refine((v) => Object.keys(v).length > 0, {
    message: "Tidak ada field yang diubah",
  });

export const createStageLaneSchema = z.object({
  title: z.string().trim().min(3).max(200),
});

export const updateStageLaneSchema = z
  .object({
    title: z.string().trim().min(3).max(200).optional(),
    position: z.number().int().min(0).max(10000).optional(),
  })
  .refine((v) => Object.keys(v).length > 0, {
    message: "Tidak ada field yang diubah",
  });

export const addStageCourseSchema = z.object({
  courseId: z.number().int().positive(),
  laneId: z.number().int().positive().optional(),
});

export const updateStageCourseSchema = z.object({
  position: z.number().int().min(0).max(10000),
});

export const assignPathTeacherSchema = z.object({
  userId: z.number().int().positive().optional(),
  email: z.string().trim().email().max(191).optional(),
}).refine((v) => v.userId !== undefined || v.email !== undefined, {
  message: "userId atau email wajib diisi",
});

export const selectBranchSchema = z.object({
  optionId: z.number().int().positive(),
});

// ---------- Helper hak akses ----------

export const isPathTeacher = async (
  userId: number,
  pathId: number
): Promise<boolean> => {
  const rows = await db
    .select({ pathId: learningPathTeachers.pathId })
    .from(learningPathTeachers)
    .where(
      and(
        eq(learningPathTeachers.pathId, pathId),
        eq(learningPathTeachers.userId, userId)
      )
    )
    .limit(1);
  return rows.length > 0;
};

export const canManagePath = async (
  userId: number,
  role: string,
  pathId: number
): Promise<boolean> => {
  if (role === "admin") return true;
  return isPathTeacher(userId, pathId);
};

/** Guru boleh menilai bila pengampu Course mana pun dalam Path (atau admin). */
export const canGradeInPath = async (
  userId: number,
  role: string,
  pathId: number
): Promise<boolean> => {
  if (role === "admin") return true;
  if (await isPathTeacher(userId, pathId)) return true;
  const nodes = await db
    .select({ courseId: learningPathNodes.courseId })
    .from(learningPathNodes)
    .where(eq(learningPathNodes.pathId, pathId));
  for (const n of nodes) {
    if (await canManageCourse(userId, role, n.courseId)) return true;
  }
  return false;
};

// ---------- DAG ----------

interface EdgeLike {
  fromNodeId: number;
  toNodeId: number;
}

/** DFS cycle-detect. Return true bila ada siklus. */
export const hasCycle = (
  nodeIds: number[],
  edges: EdgeLike[]
): boolean => {
  const adj = new Map<number, number[]>();
  for (const id of nodeIds) adj.set(id, []);
  for (const e of edges) {
    const list = adj.get(e.fromNodeId);
    if (list) list.push(e.toNodeId);
  }
  const color = new Map<number, number>(); // 0=unvisited,1=in-stack,2=done
  const visit = (u: number): boolean => {
    color.set(u, 1);
    for (const v of adj.get(u) ?? []) {
      const c = color.get(v) ?? 0;
      if (c === 1) return true;
      if (c === 0 && visit(v)) return true;
    }
    color.set(u, 2);
    return false;
  };
  for (const id of nodeIds) {
    if ((color.get(id) ?? 0) === 0 && visit(id)) return true;
  }
  return false;
};

// ---------- CRUD Path ----------

export const createPath = async (
  actorId: number,
  input: z.infer<typeof createPathSchema>
) => {
  const priceNominal = input.priceNominal ?? 0;
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(learningPaths).values({
      slug: input.slug,
      title: input.title,
      description: input.description ?? null,
      coverImage: input.coverImage?.trim() ? input.coverImage.trim() : null,
      status: "draft",
      version: 1,
      builderMode: input.builderMode ?? "legacy",
      priceNominal,
      priceLabel: formatPathIDR(priceNominal),
      createdBy: actorId,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.create",
      targetType: "learning_path",
      targetIdInt: newId,
      metadata: { slug: input.slug, title: input.title, priceNominal, builderMode: input.builderMode ?? "legacy" },
    });
    return newId;
  });
  return { id };
};

const formatPathIDR = (n: number): string =>
  n === 0 ? "GRATIS" : "Rp" + n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");

export const updatePath = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof updatePathSchema>
) => {
  await db.transaction(async (tx) => {
    const cur = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1);
    if (!cur[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (cur[0].status !== "draft")
      throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
    await tx
      .update(learningPaths)
      .set({
        ...(input.slug !== undefined ? { slug: input.slug } : {}),
        ...(input.title !== undefined ? { title: input.title } : {}),
        ...(input.description !== undefined ? { description: input.description } : {}),
        ...(input.coverImage !== undefined ? { coverImage: input.coverImage || null } : {}),
        ...(input.priceNominal !== undefined
          ? { priceNominal: input.priceNominal, priceLabel: formatPathIDR(input.priceNominal) }
          : {}),
      })
      .where(eq(learningPaths.id, pathId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.update",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { ...input },
    });
  });
};

export const publishPath = async (pathId: number, actorId: number) => {
  await db.transaction(async (tx) => {
    const [path] = await tx
      .select()
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1)
      .for("update");
    if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path.status === "published") return;
    if (path.status === "archived")
      throw new PathError(409, "PATH_ARCHIVED", "Path terarsip tidak bisa dipublish ulang langsung");
    // Tahap 2: Path staged belum bisa dipublish sampai validasi publish tahap dibuat.
    // Guard eksplisit agar tidak lolos validasi legacy secara tidak sengaja.
    if (path.builderMode === "staged")
      throw new PathError(
        422,
        "PATH_STAGED_PUBLISH_UNSUPPORTED",
        "Publish Path tahap belum tersedia (menunggu validasi publish tahap)"
      );
    const nodes = await tx
      .select()
      .from(learningPathNodes)
      .where(eq(learningPathNodes.pathId, pathId));
    if (nodes.length === 0)
      throw new PathError(422, "PATH_EMPTY", "Path belum memiliki Course");
    if (!nodes.some((n) => n.isStart))
      throw new PathError(422, "PATH_NO_START", "Path wajib memiliki ≥1 node awal (isStart)");
    const edges = await tx
      .select()
      .from(learningPathEdges)
      .where(eq(learningPathEdges.pathId, pathId));
    if (hasCycle(nodes.map((n) => n.id), edges))
      throw new PathError(422, "CIRCULAR_DEPENDENCY", "Graph mengandung circular dependency");
    // Semua Course harus published + semua grup punya opsi
    const courseIds = [...new Set(nodes.map((n) => n.courseId))];
    const courseRows = await tx
      .select({ id: courses.id, status: courses.status })
      .from(courses)
      .where(inArray(courses.id, courseIds));
    const byId = new Map(courseRows.map((c) => [c.id, c.status]));
    const draftCourse = nodes.find((n) => byId.get(n.courseId) !== "published");
    if (draftCourse)
      throw new PathError(422, "PATH_COURSE_NOT_PUBLISHED", `Course node ${draftCourse.nodeKey} belum published`);
    // Setiap Course wajib memiliki tepat satu Instruktur aktif (keputusan produk:
    // satu Course satu Instruktur aktif). Nol = belum ditugaskan; >1 = konflik
    // penugasan lama yang harus diselesaikan Admin via Builder (ganti penugasan).
    const instrRows = await tx
      .select({ courseId: courseInstructors.courseId })
      .from(courseInstructors)
      .where(
        and(
          inArray(courseInstructors.courseId, courseIds),
          eq(courseInstructors.isActive, true)
        )
      );
    const activeCount = new Map<number, number>();
    for (const r of instrRows) activeCount.set(r.courseId, (activeCount.get(r.courseId) ?? 0) + 1);
    const noInstructor = nodes.find((n) => (activeCount.get(n.courseId) ?? 0) === 0);
    if (noInstructor)
      throw new PathError(422, "PATH_COURSE_NO_INSTRUCTOR", `Course node ${noInstructor.nodeKey} belum memiliki Instruktur aktif — tetapkan dulu di Builder`);
    const multiInstructor = nodes.find((n) => (activeCount.get(n.courseId) ?? 0) > 1);
    if (multiInstructor)
      throw new PathError(422, "PATH_COURSE_MULTIPLE_INSTRUCTORS", `Course node ${multiInstructor.nodeKey} memiliki lebih dari satu Instruktur aktif — tentukan satu penanggung jawab di Builder`);
    const groups = await tx
      .select()
      .from(learningPathBranchGroups)
      .where(eq(learningPathBranchGroups.pathId, pathId));
    for (const g of groups) {
      const opts = await tx
        .select({ id: learningPathBranchOptions.id })
        .from(learningPathBranchOptions)
        .where(eq(learningPathBranchOptions.groupId, g.id))
        .limit(1);
      if (opts.length === 0)
        throw new PathError(422, "BRANCH_GROUP_EMPTY", `Grup cabang ${g.key} belum memiliki opsi`);
    }
    // Orphan check: semua non-start harus reachable dari start
    const adj = new Map<number, number[]>();
    for (const n of nodes) adj.set(n.id, []);
    for (const e of edges) adj.get(e.fromNodeId)?.push(e.toNodeId);
    const reached = new Set<number>();
    const stack = nodes.filter((n) => n.isStart).map((n) => n.id);
    while (stack.length > 0) {
      const u = stack.pop()!;
      if (reached.has(u)) continue;
      reached.add(u);
      for (const v of adj.get(u) ?? []) if (!reached.has(v)) stack.push(v);
    }
    const orphan = nodes.find((n) => !reached.has(n.id));
    if (orphan)
      throw new PathError(422, "PATH_ORPHAN_NODE", `Node ${orphan.nodeKey} tidak terjangkau dari start`);
    await tx
      .update(learningPaths)
      .set({ status: "published", publishedAt: new Date() })
      .where(eq(learningPaths.id, pathId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.publish",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { nodes: nodes.length, edges: edges.length },
    });
  });
};

export const archivePath = async (pathId: number, actorId: number) => {
  await db.transaction(async (tx) => {
    const [path] = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1);
    if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    await tx
      .update(learningPaths)
      .set({ status: "archived", archivedAt: new Date() })
      .where(eq(learningPaths.id, pathId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.archive",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: {},
    });
  });
};

/**
 * Pulihkan Path arsip ke draft (bukan langsung published): struktur tetap
 * terkunci selama arsip, dan Path wajib melewati validasi publish ulang.
 */
export const unarchivePath = async (pathId: number, actorId: number) => {
  await db.transaction(async (tx) => {
    const [path] = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1)
      .for("update");
    if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path.status !== "archived")
      throw new PathError(409, "PATH_NOT_ARCHIVED", "Hanya Path arsip yang bisa dipulihkan");
    await tx
      .update(learningPaths)
      .set({ status: "draft", archivedAt: null })
      .where(eq(learningPaths.id, pathId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.unarchive",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { previousStatus: "archived" },
    });
  });
};

/**
 * Hapus Path permanen. Hanya draft/archived TANPA peserta terdaftar:
 * - published harus diarsipkan dulu (cegah katalog hilang mendadak);
 * - enrollment apa pun memblokir, karena cascade FK akan ikut menghapus
 *   progres cabang dan sertifikat peserta.
 * Struktur (node/edge/grup/tahap) ikut terhapus lewat cascade FK.
 */
export const deletePath = async (pathId: number, actorId: number) => {
  await db.transaction(async (tx) => {
    const [path] = await tx
      .select({ status: learningPaths.status, slug: learningPaths.slug })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1)
      .for("update");
    if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path.status === "published")
      throw new PathError(
        409,
        "PATH_PUBLISHED_CANNOT_DELETE",
        "Path published tidak bisa dihapus — arsipkan dulu"
      );
    const [enrollment] = await tx
      .select({ id: pathEnrollments.id })
      .from(pathEnrollments)
      .where(eq(pathEnrollments.pathId, pathId))
      .limit(1);
    if (enrollment)
      throw new PathError(
        409,
        "PATH_HAS_ENROLLMENTS",
        "Path ini masih punya peserta terdaftar dan tidak bisa dihapus permanen"
      );
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.delete",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { slug: path.slug, previousStatus: path.status },
    });
    await tx.delete(learningPaths).where(eq(learningPaths.id, pathId));
  });
};

// ---------- Nodes & Edges ----------

export const addNode = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof addNodeSchema>
) => {
  const path = await db
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  if (path[0].status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
  const course = await db
    .select({ id: courses.id, status: courses.status })
    .from(courses)
    .where(eq(courses.id, input.courseId))
    .limit(1);
  if (!course[0]) throw new PathError(404, "COURSE_NOT_FOUND", "Course tidak ditemukan");
  // Learning Path-first: Course draft boleh dimasukkan ke Path draft agar Admin
  // dapat menyusun alur sebelum konten selesai. Validasi kesiapan (published)
  // tetap ditegakkan saat publish (422 PATH_COURSE_NOT_PUBLISHED).
  // Course archived ditolak karena tidak boleh dipelajari peserta.
  if (course[0].status === "archived")
    throw new PathError(422, "PATH_COURSE_ARCHIVED", `Course #${input.courseId} sudah diarsipkan dan tidak bisa dimasukkan Path`);
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(learningPathNodes).values({
      pathId,
      courseId: input.courseId,
      nodeKey: input.nodeKey,
      isStart: input.isStart ?? false,
      isRequired: input.isRequired ?? true,
      position: input.position ?? 0,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.node_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { nodeId: newId, ...input },
    });
    return newId;
  });
  return { id };
};

export const removeNode = async (pathId: number, nodeId: number, actorId: number) => {
  await db.transaction(async (tx) => {
    const path = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1);
    if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path[0].status !== "draft")
      throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
    const active = await tx
      .select({ id: pathEnrollments.id })
      .from(pathEnrollments)
      .where(
        and(
          eq(pathEnrollments.pathId, pathId),
          eq(pathEnrollments.status, "active")
        )
      )
      .limit(1);
    if (active.length > 0)
      throw new PathError(409, "PATH_IN_USE", "Path memiliki enrollment aktif");
    await tx
      .delete(learningPathNodes)
      .where(
        and(
          eq(learningPathNodes.id, nodeId),
          eq(learningPathNodes.pathId, pathId)
        )
      );
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.node_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { nodeId },
    });
  });
};

export const updateNodeSchema = z
  .object({
    nodeKey: z.string().trim().min(1).max(64).optional(),
    isStart: z.boolean().optional(),
    isRequired: z.boolean().optional(),
    position: z.number().int().min(0).max(10000).optional(),
  })
  .refine((v) => Object.keys(v).length > 0, {
    message: "Tidak ada field yang diubah",
  });

export const updateNode = async (
  pathId: number,
  nodeId: number,
  actorId: number,
  input: z.infer<typeof updateNodeSchema>
) => {
  try {
    await db.transaction(async (tx) => {
      const path = await tx
        .select({ status: learningPaths.status })
        .from(learningPaths)
        .where(eq(learningPaths.id, pathId))
        .limit(1);
      if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
      if (path[0].status !== "draft")
        throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
      const node = await tx
        .select({ id: learningPathNodes.id, courseId: learningPathNodes.courseId })
        .from(learningPathNodes)
        .where(
          and(
            eq(learningPathNodes.id, nodeId),
            eq(learningPathNodes.pathId, pathId)
          )
        )
        .limit(1);
      if (!node[0]) throw new PathError(404, "NODE_NOT_FOUND", "Node tidak ditemukan di Path ini");
      await tx
        .update(learningPathNodes)
        .set({
          ...(input.nodeKey !== undefined ? { nodeKey: input.nodeKey } : {}),
          ...(input.isStart !== undefined ? { isStart: input.isStart } : {}),
          ...(input.isRequired !== undefined ? { isRequired: input.isRequired } : {}),
          ...(input.position !== undefined ? { position: input.position } : {}),
        })
        .where(eq(learningPathNodes.id, nodeId));
      await tx.insert(auditLogs).values({
        actorUserId: actorId,
        action: "path.node_update",
        targetType: "learning_path",
        targetIdInt: pathId,
        metadata: { nodeId, ...input },
      });
    });
  } catch (e) {
    if (e instanceof PathError) throw e;
    if (e !== null && typeof e === "object" && "code" in e && (e as { code?: unknown }).code === "ER_DUP_ENTRY") {
      throw new PathError(409, "NODE_KEY_EXISTS", "Nama pendek (nodeKey) sudah dipakai Course ini di Path ini");
    }
    throw e;
  }
};

export const addEdge = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof addEdgeSchema>
) => {
  if (input.fromNodeId === input.toNodeId)
    throw new PathError(422, "SELF_EDGE", "Edge tidak boleh ke node sendiri");
  const path = await db
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  if (path[0].status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
  const nodes = await db
    .select({ id: learningPathNodes.id })
    .from(learningPathNodes)
    .where(eq(learningPathNodes.pathId, pathId));
  const ids = new Set(nodes.map((n) => n.id));
  if (!ids.has(input.fromNodeId) || !ids.has(input.toNodeId))
    throw new PathError(404, "NODE_NOT_FOUND", "Node harus dalam Path yang sama");
  if (input.branchGroupId !== undefined) {
    const g = await db
      .select({ pathId: learningPathBranchGroups.pathId })
      .from(learningPathBranchGroups)
      .where(eq(learningPathBranchGroups.id, input.branchGroupId))
      .limit(1);
    if (!g[0] || g[0].pathId !== pathId)
      throw new PathError(404, "BRANCH_GROUP_NOT_FOUND", "Grup cabang tidak dalam Path ini");
  }
  const existing = await db
    .select()
    .from(learningPathEdges)
    .where(eq(learningPathEdges.pathId, pathId));
  const trial = [
    ...existing.map((e) => ({ fromNodeId: e.fromNodeId, toNodeId: e.toNodeId })),
    { fromNodeId: input.fromNodeId, toNodeId: input.toNodeId },
  ];
  if (hasCycle([...ids], trial))
    throw new PathError(422, "CIRCULAR_DEPENDENCY", "Edge ini membentuk circular dependency");
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(learningPathEdges).values({
      pathId,
      fromNodeId: input.fromNodeId,
      toNodeId: input.toNodeId,
      kind: input.kind,
      dependency: input.dependency,
      branchGroupId: input.branchGroupId ?? null,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.edge_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { edgeId: newId, ...input },
    });
    return newId;
  });
  return { id };
};

export const removeEdge = async (pathId: number, edgeId: number, actorId: number) => {
  const path = await db
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  if (path[0].status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
  await db.transaction(async (tx) => {
    await tx
      .delete(learningPathEdges)
      .where(
        and(
          eq(learningPathEdges.id, edgeId),
          eq(learningPathEdges.pathId, pathId)
        )
      );
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.edge_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { edgeId },
    });
  });
};

// ---------- Branch ----------

export const createBranchGroup = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof createBranchGroupSchema>
) => {
  const path = await db
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  if (path[0].status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(learningPathBranchGroups).values({
      pathId,
      key: input.key,
      title: input.title,
      description: input.description ?? null,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.branch_group_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { groupId: newId, ...input },
    });
    return newId;
  });
  return { id };
};

export const createBranchOption = async (
  pathId: number,
  groupId: number,
  actorId: number,
  input: z.infer<typeof createBranchOptionSchema>
) => {
  const path = await db
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  if (path[0].status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
  const g = await db
    .select({ pathId: learningPathBranchGroups.pathId })
    .from(learningPathBranchGroups)
    .where(eq(learningPathBranchGroups.id, groupId))
    .limit(1);
  if (!g[0] || g[0].pathId !== pathId)
    throw new PathError(404, "BRANCH_GROUP_NOT_FOUND", "Grup tidak dalam Path ini");
  const nodes = await db
    .select({ id: learningPathNodes.id })
    .from(learningPathNodes)
    .where(eq(learningPathNodes.pathId, pathId));
  const ids = new Set(nodes.map((n) => n.id));
  if (!ids.has(input.fromNodeId) || !ids.has(input.entryNodeId))
    throw new PathError(404, "NODE_NOT_FOUND", "Node harus dalam Path yang sama");
  const id = await db.transaction(async (tx) => {
    const [h] = await tx.insert(learningPathBranchOptions).values({
      groupId,
      fromNodeId: input.fromNodeId,
      entryNodeId: input.entryNodeId,
      title: input.title,
      position: input.position ?? 0,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.branch_option_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { optionId: newId, groupId, ...input },
    });
    return newId;
  });
  return { id };
};

// ---------- Hapus grup cabang ----------

/**
 * Hapus satu grup cabang dari Path draft beserta seluruh opsinya
 * (cascade FK). Dipakai Builder saat admin menghapus kotak grup dari Peta:
 * node-node anggota dihapus dulu satu per satu di sisi klien, lalu grup
 * kosong ini dihapus. Kursus master tidak ikut terhapus.
 */
export const removeBranchGroup = async (
  pathId: number,
  groupId: number,
  actorId: number
) => {
  await db.transaction(async (tx) => {
    const path = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1);
    if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path[0].status !== "draft")
      throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
    const active = await tx
      .select({ id: pathEnrollments.id })
      .from(pathEnrollments)
      .where(
        and(
          eq(pathEnrollments.pathId, pathId),
          eq(pathEnrollments.status, "active")
        )
      )
      .limit(1);
    if (active.length > 0)
      throw new PathError(409, "PATH_IN_USE", "Path memiliki enrollment aktif");
    const g = await tx
      .select({ id: learningPathBranchGroups.id })
      .from(learningPathBranchGroups)
      .where(
        and(
          eq(learningPathBranchGroups.id, groupId),
          eq(learningPathBranchGroups.pathId, pathId)
        )
      )
      .limit(1);
    if (!g[0])
      throw new PathError(404, "BRANCH_GROUP_NOT_FOUND", "Grup tidak dalam Path ini");
    await tx
      .delete(learningPathBranchGroups)
      .where(eq(learningPathBranchGroups.id, groupId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.branch_group_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { groupId },
    });
  });
  return { id: groupId };
};

/**
 * Ubah judul grup cabang (mis. rename "Pilih Minat" jadi "Pilih Bidang").
 * Hanya judul yang bisa diubah; key dipakai URL internal dan tidak berubah.
 */
export const updateBranchGroup = async (
  pathId: number,
  groupId: number,
  actorId: number,
  input: z.infer<typeof updateBranchGroupSchema>
) => {
  await db.transaction(async (tx) => {
    const path = await tx
      .select({ status: learningPaths.status })
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1);
    if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path[0].status !== "draft")
      throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
    const g = await tx
      .select({ id: learningPathBranchGroups.id })
      .from(learningPathBranchGroups)
      .where(
        and(
          eq(learningPathBranchGroups.id, groupId),
          eq(learningPathBranchGroups.pathId, pathId)
        )
      )
      .limit(1);
    if (!g[0])
      throw new PathError(404, "BRANCH_GROUP_NOT_FOUND", "Grup tidak dalam Path ini");
    await tx
      .update(learningPathBranchGroups)
      .set({ title: input.title })
      .where(eq(learningPathBranchGroups.id, groupId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.branch_group_update",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { groupId, ...input },
    });
  });
  return { id: groupId };
};

// ---------- Tahap (model staged; builder vertikal) ----------

/** Path harus ada dan masih draft (struktur hanya boleh diubah di draft). */
const requireDraftPath = async (
  tx: Parameters<Parameters<typeof db.transaction>[0]>[0],
  pathId: number
) => {
  const path = await tx
    .select({ id: learningPaths.id })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path[0]) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  const [cur] = await tx
    .select({ status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (cur!.status !== "draft")
    throw new PathError(409, "PATH_NOT_DRAFT", "Hanya draft yang bisa diubah");
};

/** Hapus struktur dilarang bila Path sudah punya enrollment aktif (progres peserta). */
const assertNoActiveEnrollment = async (
  tx: Parameters<Parameters<typeof db.transaction>[0]>[0],
  pathId: number
) => {
  const active = await tx
    .select({ id: pathEnrollments.id })
    .from(pathEnrollments)
    .where(
      and(
        eq(pathEnrollments.pathId, pathId),
        eq(pathEnrollments.status, "active")
      )
    )
    .limit(1);
  if (active.length > 0)
    throw new PathError(409, "PATH_IN_USE", "Path memiliki enrollment aktif");
};

/** Tahap harus milik Path ini (anti campur Path lain). */
const requirePathStage = async (
  tx: Parameters<Parameters<typeof db.transaction>[0]>[0],
  pathId: number,
  stageId: number
) => {
  const [s] = await tx
    .select({ id: pathStages.id, kind: pathStages.kind })
    .from(pathStages)
    .where(and(eq(pathStages.id, stageId), eq(pathStages.pathId, pathId)))
    .limit(1);
  if (!s) throw new PathError(404, "STAGE_NOT_FOUND", "Tahap tidak dalam Path ini");
  return s;
};

/** Posisi berikutnya = max(position)+1 dalam suatu lingkup (JS-side, lingkup kecil). */
const nextPositionIn = (rows: Array<{ position: number }>): number =>
  rows.reduce((m, r) => Math.max(m, r.position), -1) + 1;

export const createStage = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof createStageSchema>
) => {
  const created = await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    const existing = await tx
      .select({ position: pathStages.position })
      .from(pathStages)
      .where(eq(pathStages.pathId, pathId));
    const position = nextPositionIn(existing);
    const [h] = await tx.insert(pathStages).values({
      pathId,
      kind: input.kind,
      title: input.title,
      position,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    // Tahap Pilihan langsung dibuatkan Jalur A + Jalur B kosong agar admin
    // tinggal mengisi kursus — tanpa langkah tambah jalur terpisah.
    let laneIds: number[] = [];
    if (input.kind === "pilihan") {
      for (const [i, title] of ["Jalur A", "Jalur B"].entries()) {
        const [lh] = await tx.insert(pathStageLanes).values({
          stageId: newId,
          title,
          position: i,
        });
        laneIds.push(Number((lh as unknown as { insertId: number }).insertId));
      }
    }
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId: newId, ...input, autoLanes: laneIds },
    });
    return { id: newId, laneIds };
  });
  return created;
};

export const updateStage = async (
  pathId: number,
  stageId: number,
  actorId: number,
  input: z.infer<typeof updateStageSchema>
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    await requirePathStage(tx, pathId, stageId);
    await tx
      .update(pathStages)
      .set({
        ...(input.title !== undefined ? { title: input.title } : {}),
        ...(input.position !== undefined ? { position: input.position } : {}),
      })
      .where(eq(pathStages.id, stageId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_update",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId, ...input },
    });
  });
  return { id: stageId };
};

export const removeStage = async (
  pathId: number,
  stageId: number,
  actorId: number
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    await assertNoActiveEnrollment(tx, pathId);
    await requirePathStage(tx, pathId, stageId);
    // Jalur, kursus tahap, pilihan jalur, dan progres tahap ikut ter-cascade via FK.
    await tx.delete(pathStages).where(eq(pathStages.id, stageId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId },
    });
  });
  return { id: stageId };
};

export const createStageLane = async (
  pathId: number,
  stageId: number,
  actorId: number,
  input: z.infer<typeof createStageLaneSchema>
) => {
  const id = await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    const stage = await requirePathStage(tx, pathId, stageId);
    if (stage.kind !== "pilihan")
      throw new PathError(
        400,
        "LANE_NOT_ALLOWED",
        "Jalur hanya untuk tahap Pilihan (tahap Wajib menempel kursus langsung)"
      );
    const existing = await tx
      .select({ position: pathStageLanes.position })
      .from(pathStageLanes)
      .where(eq(pathStageLanes.stageId, stageId));
    const position = nextPositionIn(existing);
    const [h] = await tx.insert(pathStageLanes).values({
      stageId,
      title: input.title,
      position,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_lane_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId, laneId: newId, ...input },
    });
    return newId;
  });
  return { id };
};

export const updateStageLane = async (
  pathId: number,
  laneId: number,
  actorId: number,
  input: z.infer<typeof updateStageLaneSchema>
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    const [lane] = await tx
      .select({
        id: pathStageLanes.id,
        stageId: pathStageLanes.stageId,
        pathId: pathStages.pathId,
      })
      .from(pathStageLanes)
      .innerJoin(pathStages, eq(pathStages.id, pathStageLanes.stageId))
      .where(and(eq(pathStageLanes.id, laneId), eq(pathStages.pathId, pathId)))
      .limit(1);
    if (!lane)
      throw new PathError(404, "LANE_NOT_FOUND", "Jalur tidak dalam Path ini");
    await tx
      .update(pathStageLanes)
      .set({
        ...(input.title !== undefined ? { title: input.title } : {}),
        ...(input.position !== undefined ? { position: input.position } : {}),
      })
      .where(eq(pathStageLanes.id, laneId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_lane_update",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { laneId, ...input },
    });
  });
  return { id: laneId };
};

export const removeStageLane = async (
  pathId: number,
  laneId: number,
  actorId: number
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    await assertNoActiveEnrollment(tx, pathId);
    const [lane] = await tx
      .select({ id: pathStageLanes.id })
      .from(pathStageLanes)
      .innerJoin(pathStages, eq(pathStages.id, pathStageLanes.stageId))
      .where(and(eq(pathStageLanes.id, laneId), eq(pathStages.pathId, pathId)))
      .limit(1);
    if (!lane)
      throw new PathError(404, "LANE_NOT_FOUND", "Jalur tidak dalam Path ini");
    // Baris penempelan kursus ikut ter-cascade; kursus masternya tetap utuh.
    await tx.delete(pathStageLanes).where(eq(pathStageLanes.id, laneId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_lane_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { laneId },
    });
  });
  return { id: laneId };
};

export const addStageCourse = async (
  pathId: number,
  stageId: number,
  actorId: number,
  input: z.infer<typeof addStageCourseSchema>
) => {
  const id = await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    const stage = await requirePathStage(tx, pathId, stageId);
    const [course] = await tx
      .select({ id: courses.id })
      .from(courses)
      .where(eq(courses.id, input.courseId))
      .limit(1);
    if (!course)
      throw new PathError(404, "COURSE_NOT_FOUND", "Kursus tidak ditemukan");
    let laneId: number | null = null;
    if (input.laneId !== undefined) {
      if (stage.kind !== "pilihan")
        throw new PathError(
          400,
          "LANE_NOT_ALLOWED",
          "Tahap Wajib menempel kursus langsung tanpa jalur"
        );
      const [lane] = await tx
        .select({ id: pathStageLanes.id })
        .from(pathStageLanes)
        .where(
          and(
            eq(pathStageLanes.id, input.laneId),
            eq(pathStageLanes.stageId, stageId)
          )
        )
        .limit(1);
      if (!lane)
        throw new PathError(404, "LANE_NOT_FOUND", "Jalur tidak dalam tahap ini");
      laneId = input.laneId;
    } else if (stage.kind === "pilihan") {
      throw new PathError(400, "LANE_REQUIRED", "Pilih jalur untuk tahap Pilihan");
    }
    const dup = await tx
      .select({ id: pathStageCourses.id })
      .from(pathStageCourses)
      .where(
        and(
          eq(pathStageCourses.pathId, pathId),
          eq(pathStageCourses.courseId, input.courseId)
        )
      )
      .limit(1);
    if (dup.length > 0)
      throw new PathError(
        409,
        "COURSE_ALREADY_IN_PATH",
        "Kursus ini sudah ada di Path ini (satu kursus sekali per Path)"
      );
    const position =
      laneId === null
        ? nextPositionIn(
            await tx
              .select({ position: pathStageCourses.position })
              .from(pathStageCourses)
              .where(
                and(
                  eq(pathStageCourses.stageId, stageId),
                  sql`${pathStageCourses.laneId} IS NULL`
                )
              )
          )
        : nextPositionIn(
            await tx
              .select({ position: pathStageCourses.position })
              .from(pathStageCourses)
              .where(
                and(
                  eq(pathStageCourses.stageId, stageId),
                  eq(pathStageCourses.laneId, laneId)
                )
              )
          );
    const [h] = await tx.insert(pathStageCourses).values({
      pathId,
      stageId,
      laneId,
      courseId: input.courseId,
      position,
    });
    const newId = Number((h as unknown as { insertId: number }).insertId);
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_course_add",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId, laneId, ...input },
    });
    return newId;
  });
  return { id };
};

export const updateStageCourse = async (
  pathId: number,
  stageId: number,
  itemId: number,
  actorId: number,
  input: z.infer<typeof updateStageCourseSchema>
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    const [row] = await tx
      .select({ id: pathStageCourses.id })
      .from(pathStageCourses)
      .where(
        and(
          eq(pathStageCourses.id, itemId),
          eq(pathStageCourses.pathId, pathId),
          eq(pathStageCourses.stageId, stageId)
        )
      )
      .limit(1);
    if (!row)
      throw new PathError(404, "STAGE_COURSE_NOT_FOUND", "Kursus tahap tidak ditemukan");
    await tx
      .update(pathStageCourses)
      .set({ position: input.position })
      .where(eq(pathStageCourses.id, itemId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_course_update",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId, itemId, ...input },
    });
  });
  return { id: itemId };
};

export const removeStageCourse = async (
  pathId: number,
  stageId: number,
  itemId: number,
  actorId: number
) => {
  await db.transaction(async (tx) => {
    await requireDraftPath(tx, pathId);
    await assertNoActiveEnrollment(tx, pathId);
    const [row] = await tx
      .select({ id: pathStageCourses.id })
      .from(pathStageCourses)
      .where(
        and(
          eq(pathStageCourses.id, itemId),
          eq(pathStageCourses.pathId, pathId),
          eq(pathStageCourses.stageId, stageId)
        )
      )
      .limit(1);
    if (!row)
      throw new PathError(404, "STAGE_COURSE_NOT_FOUND", "Kursus tahap tidak ditemukan");
    // Yang dihapus hanya penempelannya; kursus masternya tetap utuh.
    await tx.delete(pathStageCourses).where(eq(pathStageCourses.id, itemId));
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.stage_course_remove",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { stageId, itemId },
    });
  });
  return { id: itemId };
};

/** Struktur staged utuh untuk Builder admin (tahap → jalur → kursus + info kursus). */
export const getStagedTree = async (pathId: number) => {
  const [path] = await db
    .select({ id: learningPaths.id, status: learningPaths.status })
    .from(learningPaths)
    .where(eq(learningPaths.id, pathId))
    .limit(1);
  if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
  const [stages, lanes, items] = await Promise.all([
    db
      .select()
      .from(pathStages)
      .where(eq(pathStages.pathId, pathId))
      .orderBy(pathStages.position, pathStages.id),
    db
      .select({
        id: pathStageLanes.id,
        stageId: pathStageLanes.stageId,
        title: pathStageLanes.title,
        position: pathStageLanes.position,
      })
      .from(pathStageLanes)
      .innerJoin(pathStages, eq(pathStages.id, pathStageLanes.stageId))
      .where(eq(pathStages.pathId, pathId))
      .orderBy(pathStageLanes.position, pathStageLanes.id),
    db
      .select({
        id: pathStageCourses.id,
        stageId: pathStageCourses.stageId,
        laneId: pathStageCourses.laneId,
        courseId: pathStageCourses.courseId,
        position: pathStageCourses.position,
        title: courses.title,
        status: courses.status,
        priceNominal: courses.priceNominal,
      })
      .from(pathStageCourses)
      .innerJoin(courses, eq(courses.id, pathStageCourses.courseId))
      .where(eq(pathStageCourses.pathId, pathId))
      .orderBy(pathStageCourses.position, pathStageCourses.id),
  ]);
  const courseIds = [...new Set(items.map((i) => i.courseId))];
  const instrByCourse = new Map<number, string>();
  if (courseIds.length > 0) {
    const links = await db
      .select({ courseId: courseInstructors.courseId, name: users.name })
      .from(courseInstructors)
      .innerJoin(users, eq(users.id, courseInstructors.userId))
      .where(
        and(
          inArray(courseInstructors.courseId, courseIds),
          eq(courseInstructors.isActive, true)
        )
      );
    for (const l of links) {
      if (!instrByCourse.has(l.courseId)) instrByCourse.set(l.courseId, l.name);
    }
  }
  const lanesByStage = new Map<number, typeof lanes>();
  for (const l of lanes) {
    const list = lanesByStage.get(l.stageId) ?? [];
    list.push(l);
    lanesByStage.set(l.stageId, list);
  }
  const itemsByLane = new Map<number | null, typeof items>();
  const itemsByStageDirect = new Map<number, typeof items>();
  for (const it of items) {
    if (it.laneId === null) {
      const list = itemsByStageDirect.get(it.stageId) ?? [];
      list.push(it);
      itemsByStageDirect.set(it.stageId, list);
    } else {
      const list = itemsByLane.get(it.laneId) ?? [];
      list.push(it);
      itemsByLane.set(it.laneId, list);
    }
  }
  return {
    stages: stages.map((s) => ({
      id: s.id,
      kind: s.kind,
      title: s.title,
      position: s.position,
      courses: (itemsByStageDirect.get(s.id) ?? []).map((it) => ({
        id: it.id,
        courseId: it.courseId,
        title: it.title,
        status: it.status,
        priceNominal: it.priceNominal,
        instructorName: instrByCourse.get(it.courseId) ?? null,
        position: it.position,
      })),
      lanes: (lanesByStage.get(s.id) ?? []).map((l) => ({
        id: l.id,
        title: l.title,
        position: l.position,
        courses: (itemsByLane.get(l.id) ?? []).map((it) => ({
          id: it.id,
          courseId: it.courseId,
          title: it.title,
          status: it.status,
          priceNominal: it.priceNominal,
          instructorName: instrByCourse.get(it.courseId) ?? null,
          position: it.position,
        })),
      })),
    })),
  };
};

// ---------- Path teachers ----------

export const assignPathTeacher = async (
  pathId: number,
  actorId: number,
  input: z.infer<typeof assignPathTeacherSchema>
) => {
  let targetId = input.userId ?? null;
  if (targetId === null && input.email) {
    const u = await db
      .select({ id: users.id, role: users.role })
      .from(users)
      .where(eq(users.email, input.email))
      .limit(1);
    if (!u[0]) throw new PathError(404, "USER_NOT_FOUND", "Pengguna tidak ditemukan");
    targetId = u[0].id;
  }
  if (targetId === null) throw new PathError(400, "INVALID_INPUT", "userId atau email wajib diisi");
  const u = await db
    .select({ role: users.role })
    .from(users)
    .where(eq(users.id, targetId))
    .limit(1);
  if (!u[0]) throw new PathError(404, "USER_NOT_FOUND", "Pengguna tidak ditemukan");
  if (u[0].role !== "teacher" && u[0].role !== "admin")
    throw new PathError(400, "NOT_TEACHER", "Hanya teacher/admin yang bisa jadi wali Path");
  await db.transaction(async (tx) => {
    await tx
      .insert(learningPathTeachers)
      .values({ pathId, userId: targetId as number, assignedBy: actorId })
      .onDuplicateKeyUpdate({ set: { assignedBy: actorId } });
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.teacher_assign",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { userId: targetId },
    });
  });
};

export const unassignPathTeacher = async (
  pathId: number,
  userId: number,
  actorId: number
) => {
  await db.transaction(async (tx) => {
    await tx
      .delete(learningPathTeachers)
      .where(
        and(
          eq(learningPathTeachers.pathId, pathId),
          eq(learningPathTeachers.userId, userId)
        )
      );
    await tx.insert(auditLogs).values({
      actorUserId: actorId,
      action: "path.teacher_unassign",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { userId },
    });
  });
};

// ---------- Enrollment + DAG ----------

export const enrollPath = async (pathId: number, userId: number) => {
  const result = await db.transaction(async (tx) => {
    const [path] = await tx
      .select()
      .from(learningPaths)
      .where(eq(learningPaths.id, pathId))
      .limit(1)
      .for("update");
    if (!path) throw new PathError(404, "PATH_NOT_FOUND", "Learning Path tidak ditemukan");
    if (path.status !== "published")
      throw new PathError(403, "PATH_NOT_PUBLISHED", "Path belum dipublikasikan");
    const existing = await tx
      .select()
      .from(pathEnrollments)
      .where(
        and(
          eq(pathEnrollments.pathId, pathId),
          eq(pathEnrollments.userId, userId)
        )
      )
      .limit(1);
    if (existing[0] && existing[0].status === "active")
      return { enrollmentId: existing[0].id, already: true };
    let enrollmentId = existing[0]?.id ?? null;
    const nodes = await tx
      .select()
      .from(learningPathNodes)
      .where(eq(learningPathNodes.pathId, pathId));
    if (nodes.length === 0)
      throw new PathError(422, "PATH_EMPTY", "Path belum memiliki Course");
    // Payment guard: root Course berbayar wajib sudah dibayar via alur
    // per-course yang ada (payments/voucher/manual) sebelum Path dibuka.
    // Tanpa ini enrollPath akan bypass pembayaran (risiko akuntansi).
    const rootNodes = nodes.filter((n) => n.isStart);
    const courseIds = [...new Set(nodes.map((n) => n.courseId))];
    const courseRows = await tx
      .select({ id: courses.id, priceNominal: courses.priceNominal })
      .from(courses)
      .where(inArray(courses.id, courseIds));
    const priceById = new Map(courseRows.map((c) => [c.id, c.priceNominal ?? 0]));
    const pricedRoots = rootNodes.filter((n) => (priceById.get(n.courseId) ?? 0) > 0);
    if (pricedRoots.length > 0) {
      const paidRows = await tx
        .select({ courseId: enrollments.courseId })
        .from(enrollments)
        .where(
          and(
            eq(enrollments.userId, userId),
            inArray(
              enrollments.courseId,
              pricedRoots.map((n) => n.courseId)
            )
          )
        );
      const paid = new Set(paidRows.map((r) => r.courseId));
      const missing = pricedRoots
        .filter((n) => !paid.has(n.courseId))
        .map((n) => n.courseId);
      if (missing.length > 0)
        throw new PathError(
          402,
          "PATH_PAYMENT_REQUIRED",
          "Path ini memuat Course berbayar: selesaikan pembayaran per-Course dulu via /courses/:id/payments atau voucher",
          { missingCourseIds: missing }
        );
    }
    if (!enrollmentId) {
      const [h] = await tx.insert(pathEnrollments).values({
        pathId,
        userId,
        status: "active",
      });
      enrollmentId = Number((h as unknown as { insertId: number }).insertId);
    } else {
      await tx
        .update(pathEnrollments)
        .set({ status: "active", completedAt: null })
        .where(eq(pathEnrollments.id, enrollmentId));
    }
    for (const n of nodes) {
      await tx
        .insert(pathCourseProgress)
        .values({
          pathEnrollmentId: enrollmentId as number,
          courseId: n.courseId,
          nodeId: n.id,
          status: n.isStart ? "available" : "locked",
          progressPercent: 0,
        })
        .onDuplicateKeyUpdate({
          set: {
            nodeId: n.id,
          },
        });
      // Kompat enrollments lama HANYA untuk root GRATIS.
      // Root berbayar sudah diverifikasi lunas di atas → jangan timpa
      // source pembayaran asli (voucher/manual/payment:*) dengan path:X.
      if (n.isStart && (priceById.get(n.courseId) ?? 0) === 0) {
        await tx
          .insert(enrollments)
          .values({ userId, courseId: n.courseId, source: `path:${pathId}`, status: "active" })
          .onDuplicateKeyUpdate({ set: { status: "active" } });
      }
    }
    await tx.insert(auditLogs).values({
      actorUserId: userId,
      action: "path.enroll",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { enrollmentId },
    });
    return { enrollmentId: enrollmentId as number, already: false };
  });
  return result;
};

export interface UnlockNodeInput {
  id: number;
  isStart: boolean;
}

export interface UnlockEdgeInput {
  fromNodeId: number;
  toNodeId: number;
  kind: "requires" | "branch" | "converge";
  dependency: "ALL" | "ANY";
}

/**
 * Pure DAG unlock (tanpa DB) agar bisa di-unit-test.
 * - requires: semua from completed.
 * - branch: from completed DAN node ini entry yang dipilih.
 * - converge ANY: >=1 incoming completed.
 * - converge ALL: semua incoming completed, kecuali from yang belum pernah
 *   terbuka (dianggap opsi tak-dipilih → diabaikan, agar pilih 1 tidak deadlock).
 */
export const computeUnlockedNodeIds = (args: {
  nodes: UnlockNodeInput[];
  edges: UnlockEdgeInput[];
  completedNodeIds: Set<number> | number[];
  selectedEntryNodeIds: Set<number> | number[];
}): Set<number> => {
  const { nodes, edges } = args;
  const completed = args.completedNodeIds instanceof Set
    ? args.completedNodeIds
    : new Set(args.completedNodeIds);
  const selectedEntries = args.selectedEntryNodeIds instanceof Set
    ? args.selectedEntryNodeIds
    : new Set(args.selectedEntryNodeIds);
  const byTo = new Map<number, UnlockEdgeInput[]>();
  for (const e of edges) {
    const list = byTo.get(e.toNodeId) ?? [];
    list.push(e);
    byTo.set(e.toNodeId, list);
  }
  const unlocked = new Set<number>();
  for (const n of nodes) if (n.isStart) unlocked.add(n.id);
  let changed = true;
  let guard = 0;
  while (changed && guard < nodes.length + 5) {
    changed = false;
    guard++;
    for (const n of nodes) {
      if (unlocked.has(n.id)) continue;
      const incoming = byTo.get(n.id) ?? [];
      if (incoming.length === 0) continue;
      let ok = false;
      const requiresEdges = incoming.filter((e) => e.kind === "requires");
      const branchEdges = incoming.filter((e) => e.kind === "branch");
      const convergeEdges = incoming.filter((e) => e.kind === "converge");
      if (requiresEdges.length > 0 && incoming.length === requiresEdges.length) {
        ok = requiresEdges.every((e) => completed.has(e.fromNodeId));
      } else if (branchEdges.length > 0 && incoming.length === branchEdges.length) {
        ok = branchEdges.some(
          (e) => completed.has(e.fromNodeId) && selectedEntries.has(n.id)
        );
      } else if (convergeEdges.length > 0 && incoming.length === convergeEdges.length) {
        const completedIncoming = convergeEdges.filter((e) => completed.has(e.fromNodeId));
        const dep = convergeEdges[0]?.dependency ?? "ALL";
        if (dep === "ANY") ok = completedIncoming.length >= 1;
        else {
          ok =
            completedIncoming.length >= 1 &&
            convergeEdges.every(
              (e) => completed.has(e.fromNodeId) || !unlocked.has(e.fromNodeId)
            );
        }
      } else {
        const reqOk = requiresEdges.every((e) => completed.has(e.fromNodeId));
        if (!reqOk) {
          ok = false;
        } else if (branchEdges.length + convergeEdges.length === 0) {
          ok = true;
        } else {
          const branchOk = branchEdges.some(
            (e) => completed.has(e.fromNodeId) && selectedEntries.has(n.id)
          );
          const convOk = convergeEdges.some((e) => completed.has(e.fromNodeId));
          ok = branchOk || convOk;
        }
      }
      if (ok) {
        unlocked.add(n.id);
        changed = true;
      }
    }
  }
  return unlocked;
};

/** Node yang boleh dibuka untuk satu enrollment (pure DAG + selected branches). */
export const getUnlockedNodeIds = async (
  pathEnrollmentId: number
): Promise<{ unlocked: Set<number>; nodes: typeof learningPathNodes.$inferSelect[]; edges: typeof learningPathEdges.$inferSelect[] }> => {
  const [enr] = await db
    .select()
    .from(pathEnrollments)
    .where(eq(pathEnrollments.id, pathEnrollmentId))
    .limit(1);
  if (!enr) throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
  const nodes = await db
    .select()
    .from(learningPathNodes)
    .where(eq(learningPathNodes.pathId, enr.pathId));
  const edges = await db
    .select()
    .from(learningPathEdges)
    .where(eq(learningPathEdges.pathId, enr.pathId));
  const selections = await db
    .select()
    .from(pathBranchSelections)
    .where(
      and(
        eq(pathBranchSelections.pathEnrollmentId, pathEnrollmentId),
        eq(pathBranchSelections.status, "active")
      )
    );
  const selectedEntry = new Set(selections.map((s) => s.optionId));
  // optionId -> entryNodeId
  const optRows =
    selections.length > 0
      ? await db
          .select()
          .from(learningPathBranchOptions)
          .where(
            inArray(
              learningPathBranchOptions.id,
              selections.map((s) => s.optionId)
            )
          )
      : [];
  const selectedEntryNodes = new Set(optRows.map((o) => o.entryNodeId));
  void selectedEntry;
  const progressRows = await db
    .select()
    .from(pathCourseProgress)
    .where(eq(pathCourseProgress.pathEnrollmentId, pathEnrollmentId));
  const completedCourseByNode = new Set(
    progressRows.filter((p) => p.status === "completed").map((p) => p.nodeId ?? -1)
  );
  const completedNodes = new Set(
    progressRows.filter((p) => p.status === "completed").map((p) => p.nodeId ?? -1)
  );
  void completedCourseByNode;
  const unlocked = computeUnlockedNodeIds({
    nodes: nodes.map((n) => ({ id: n.id, isStart: n.isStart })),
    edges: edges.map((e) => ({
      fromNodeId: e.fromNodeId,
      toNodeId: e.toNodeId,
      kind: e.kind,
      dependency: e.dependency,
    })),
    completedNodeIds: progressRows
      .filter((p) => p.status === "completed")
      .map((p) => p.nodeId ?? -1),
    selectedEntryNodeIds: [...selectedEntryNodes],
  });
  return { unlocked, nodes, edges };
};

export const selectBranch = async (
  pathId: number,
  enrollmentId: number,
  userId: number,
  optionId: number
) => {
  await db.transaction(async (tx) => {
    const [enr] = await tx
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.id, enrollmentId))
      .limit(1);
    if (!enr || enr.pathId !== pathId)
      throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
    if (enr.userId !== userId)
      throw new PathError(403, "FORBIDDEN", "Bukan enrollment milik Anda");
    const [opt] = await tx
      .select()
      .from(learningPathBranchOptions)
      .where(eq(learningPathBranchOptions.id, optionId))
      .limit(1);
    if (!opt) throw new PathError(404, "OPTION_NOT_FOUND", "Opsi cabang tidak ditemukan");
    const [grp] = await tx
      .select()
      .from(learningPathBranchGroups)
      .where(eq(learningPathBranchGroups.id, opt.groupId))
      .limit(1);
    if (!grp || grp.pathId !== pathId)
      throw new PathError(404, "OPTION_NOT_FOUND", "Opsi tidak dalam Path ini");
    const existing = await tx
      .select()
      .from(pathBranchSelections)
      .where(
        and(
          eq(pathBranchSelections.pathEnrollmentId, enrollmentId),
          eq(pathBranchSelections.optionId, optionId)
        )
      )
      .limit(1);
    if (existing[0] && existing[0].status === "active") return;
    if (existing[0] && existing[0].status === "left") {
      await tx
        .update(pathBranchSelections)
        .set({ status: "active", leftAt: null, selectedAt: new Date() })
        .where(eq(pathBranchSelections.id, existing[0].id));
      await tx.insert(pathBranchHistory).values({
        pathEnrollmentId: enrollmentId,
        groupId: opt.groupId,
        optionId,
        action: "reselected",
        actorUserId: userId,
      });
    } else {
      await tx.insert(pathBranchSelections).values({
        pathEnrollmentId: enrollmentId,
        groupId: opt.groupId,
        optionId,
        status: "active",
      });
      await tx.insert(pathBranchHistory).values({
        pathEnrollmentId: enrollmentId,
        groupId: opt.groupId,
        optionId,
        action: "selected",
        actorUserId: userId,
      });
    }
    // Unlock entry node bila pemisah sudah completed
    const fromProg = await tx
      .select()
      .from(pathCourseProgress)
      .where(
        and(
          eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
          eq(pathCourseProgress.nodeId, opt.fromNodeId)
        )
      )
      .limit(1);
    if (fromProg[0]?.status === "completed") {
      await tx
        .update(pathCourseProgress)
        .set({ status: "available" })
        .where(
          and(
            eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
            eq(pathCourseProgress.nodeId, opt.entryNodeId),
            eq(pathCourseProgress.status, "locked")
          )
        );
    }
    await tx.insert(auditLogs).values({
      actorUserId: userId,
      action: "path.branch_select",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { enrollmentId, optionId },
    });
  });
};

/** Nodes dalam satu opsi cabang (entry + downstream hingga converge berikutnya). */
const nodesInOption = async (
  pathId: number,
  optionId: number
): Promise<number[]> => {
  const [opt] = await db
    .select()
    .from(learningPathBranchOptions)
    .where(eq(learningPathBranchOptions.id, optionId))
    .limit(1);
  if (!opt) return [];
  const nodes = await db
    .select()
    .from(learningPathNodes)
    .where(eq(learningPathNodes.pathId, pathId));
  const edges = await db
    .select()
    .from(learningPathEdges)
    .where(eq(learningPathEdges.pathId, pathId));
  const adj = new Map<number, number[]>();
  const kindByTo = new Map<number, string>();
  for (const e of edges) {
    const l = adj.get(e.fromNodeId) ?? [];
    l.push(e.toNodeId);
    adj.set(e.fromNodeId, l);
    kindByTo.set(e.toNodeId, e.kind);
  }
  const out: number[] = [];
  const seen = new Set<number>();
  const stack = [opt.entryNodeId];
  while (stack.length > 0) {
    const u = stack.pop()!;
    if (seen.has(u)) continue;
    seen.add(u);
    out.push(u);
    // Berhenti sebelum melewati converge (converge milik bersama, bukan milik opsi)
    for (const v of adj.get(u) ?? []) {
      if (kindByTo.get(v) === "converge") continue;
      if (!seen.has(v)) stack.push(v);
    }
  }
  return out;
};

export const leaveBranch = async (
  pathId: number,
  enrollmentId: number,
  userId: number,
  optionId: number
) => {
  await db.transaction(async (tx) => {
    const [enr] = await tx
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.id, enrollmentId))
      .limit(1);
    if (!enr || enr.pathId !== pathId)
      throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
    if (enr.userId !== userId)
      throw new PathError(403, "FORBIDDEN", "Bukan enrollment milik Anda");
    const sel = await tx
      .select()
      .from(pathBranchSelections)
      .where(
        and(
          eq(pathBranchSelections.pathEnrollmentId, enrollmentId),
          eq(pathBranchSelections.optionId, optionId),
          eq(pathBranchSelections.status, "active")
        )
      )
      .limit(1);
    if (!sel[0]) throw new PathError(404, "SELECTION_NOT_FOUND", "Cabang tidak sedang dipilih");
    const nodeIds = await nodesInOption(pathId, optionId);
    if (nodeIds.length > 0) {
      const prog = await tx
        .select()
        .from(pathCourseProgress)
        .where(
          and(
            eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
            inArray(pathCourseProgress.nodeId, nodeIds)
          )
        );
      const done = prog.find((p) => p.status === "completed");
      if (done) {
        const c = await tx
          .select({ title: courses.title })
          .from(courses)
          .where(eq(courses.id, done.courseId))
          .limit(1);
        throw new PathError(
          403,
          "BRANCH_HAS_COMPLETED_COURSE",
          `Cabang tidak bisa ditinggalkan: Course ${c[0]?.title ?? done.courseId} sudah selesai`
        );
      }
      // Kunci lagi (progres granular progress/quiz/submission TIDAK dihapus → bisa pulih)
      for (const nid of nodeIds) {
        await tx
          .update(pathCourseProgress)
          .set({ status: "locked" })
          .where(
            and(
              eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
              eq(pathCourseProgress.nodeId, nid)
            )
          );
      }
    }
    await tx
      .update(pathBranchSelections)
      .set({ status: "left", leftAt: new Date() })
      .where(eq(pathBranchSelections.id, sel[0].id));
    await tx.insert(pathBranchHistory).values({
      pathEnrollmentId: enrollmentId,
      groupId: sel[0].groupId,
      optionId,
      action: "left",
      actorUserId: userId,
    });
    await tx.insert(auditLogs).values({
      actorUserId: userId,
      action: "path.branch_leave",
      targetType: "learning_path",
      targetIdInt: pathId,
      metadata: { enrollmentId, optionId },
    });
  });
};

// ---------- Completion + sertifikat Path ----------

export interface CourseCompletion {
  eligible: boolean;
  failReasons: string[];
  total: number;
  done: number;
}

export const getCourseCompletionInPath = async (
  pathEnrollmentId: number,
  courseId: number
): Promise<CourseCompletion> => {
  const [enr] = await db
    .select()
    .from(pathEnrollments)
    .where(eq(pathEnrollments.id, pathEnrollmentId))
    .limit(1);
  if (!enr) throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
  const userId = enr.userId;
  const mods = await db
    .select({ id: modules.id, title: modules.title })
    .from(modules)
    .where(eq(modules.courseId, courseId));
  if (mods.length === 0)
    return { eligible: false, failReasons: ["Course belum memiliki modul"], total: 0, done: 0 };
  const mats = await db
    .select()
    .from(materials)
    .where(
      inArray(
        materials.moduleId,
        mods.map((m) => m.id)
      )
    );
  const quizIds = mats.filter((m) => m.type === "kuis").map((m) => m.id);
  const taskIds = mats.filter((m) => m.type === "tugas").map((m) => m.id);
  const plainIds = mats.filter((m) => m.type !== "kuis" && m.type !== "tugas").map((m) => m.id);
  const [doneRows, attemptRows, subRows] = await Promise.all([
    plainIds.length > 0
      ? db.select({ materialId: progress.materialId }).from(progress).where(
          and(eq(progress.userId, userId), inArray(progress.materialId, plainIds))
        )
      : Promise.resolve([] as Array<{ materialId: number }>),
    quizIds.length > 0
      ? db.select({ materialId: quizAttempts.materialId, score: quizAttempts.score, passScore: quizAttempts.passScore })
          .from(quizAttempts)
          .where(and(eq(quizAttempts.userId, userId), inArray(quizAttempts.materialId, quizIds)))
      : Promise.resolve([] as Array<{ materialId: number; score: number; passScore: number }>),
    taskIds.length > 0
      ? db.select({ materialId: submissions.materialId, status: submissions.status })
          .from(submissions)
          .where(and(eq(submissions.userId, userId), inArray(submissions.materialId, taskIds)))
      : Promise.resolve([] as Array<{ materialId: number; status: string }>),
  ]);
  const doneSet = new Set(doneRows.map((r) => r.materialId));
  const bestByQuiz = new Map<number, { best: number; passed: boolean }>();
  for (const r of attemptRows) {
    const e = bestByQuiz.get(r.materialId);
    if (!e) bestByQuiz.set(r.materialId, { best: r.score, passed: r.score >= r.passScore });
    else {
      if (r.score > e.best) e.best = r.score;
      if (r.score >= r.passScore) e.passed = true;
    }
  }
  const passedTask = new Set(
    subRows.filter((r) => r.status === "passed").map((r) => r.materialId)
  );
  const failReasons: string[] = [];
  let done = 0;
  for (const m of mats) {
    if (m.type === "kuis") {
      const q = bestByQuiz.get(m.id);
      if (q?.passed) done++;
      else failReasons.push(`Kuis belum lulus: ${m.title}`);
    } else if (m.type === "tugas") {
      if (passedTask.has(m.id)) done++;
      else failReasons.push(`Tugas belum lulus: ${m.title}`);
    } else {
      if (doneSet.has(m.id)) done++;
      else failReasons.push(`Materi belum selesai: ${m.title}`);
    }
  }
  return { eligible: failReasons.length === 0, failReasons, total: mats.length, done };
};

const genCertCode = (): string => {
  const hex = "0123456789ABCDEF";
  let s = "";
  for (let i = 0; i < 8; i++) s += hex[Math.floor(Math.random() * 16)];
  return `ATS-${new Date().getFullYear()}-${s}`;
};

export const claimPathCourseCertificate = async (
  pathId: number,
  courseId: number,
  enrollmentId: number,
  userId: number,
  role: string
) => {
  const [enr] = await db
    .select()
    .from(pathEnrollments)
    .where(eq(pathEnrollments.id, enrollmentId))
    .limit(1);
  if (!enr || enr.pathId !== pathId || enr.userId !== userId)
    throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
  if (role !== "student") {
    // Guru/Admin boleh klaim? Tetap cek akses kelola
    const ok = role === "admin" || (await canManageCourse(userId, role, courseId));
    if (!ok)
      throw new PathError(403, "FORBIDDEN", "Bukan pengelola Course ini");
  }
  const completion = await getCourseCompletionInPath(enrollmentId, courseId);
  if (!completion.eligible)
    throw new PathError(403, "NOT_ELIGIBLE", `Belum memenuhi syarat: ${completion.failReasons[0] ?? ""}`, {
      failReasons: completion.failReasons,
    });
  const owners = await db.select({ name: users.name }).from(users).where(eq(users.id, userId)).limit(1);
  const recipientName = owners[0]?.name ?? "Peserta";
  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const created = await db.transaction(async (tx) => {
        const lock = await tx
          .select({ id: pathEnrollments.id })
          .from(pathEnrollments)
          .where(eq(pathEnrollments.id, enrollmentId))
          .for("update")
          .limit(1);
        if (!lock[0]) throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
        const dup = await tx
          .select({ id: certificates.id, status: certificates.status })
          .from(certificates)
          .where(
            and(
              eq(certificates.userId, userId),
              eq(certificates.courseId, courseId),
              eq(certificates.pathEnrollmentId, enrollmentId)
            )
          )
          .limit(1);
        if (dup[0]) return { id: dup[0].id, created: false, status: dup[0].status };
        const snapshot = {
          evaluatedAt: new Date().toISOString(),
          pathId,
          pathEnrollmentId: enrollmentId,
          materials: [] as Array<{ materialId: number; title: string; type: string; state: string }>,
        };
        const [h] = await tx.insert(certificates).values({
          userId,
          courseId,
          moduleId: null,
          pathEnrollmentId: enrollmentId,
          code: genCertCode(),
          recipientName,
          requirementsSnapshot: snapshot,
          status: "issued",
        });
        const id = Number((h as unknown as { insertId: number }).insertId);
        await tx.insert(auditLogs).values({
          actorUserId: userId,
          action: "certificate.path_course_issue",
          targetType: "certificate",
          targetIdInt: id,
          metadata: { certificateId: id, userId, courseId, pathId, enrollmentId },
        });
        return { id, created: true as boolean, status: "issued" as string };
      });
      if (!created.created && created.status === "revoked")
        throw new PathError(409, "CERT_REVOKED", "Sertifikat pernah dicabut; hubungi admin");
      // Tandai course completed + unlock tetangga (best-effort, di luar tx sertifikat)
      try {
        await markCourseCompletedAndUnlock(enrollmentId, courseId);
      } catch (e) {
        console.error("[path-cert] Gagal unlock lanjutan:", e);
      }
      return created;
    } catch (e) {
      if (e instanceof PathError) throw e;
      const code = (e as { code?: unknown }).code;
      if (code !== "ER_DUP_ENTRY") throw e;
      const again = await db
        .select({ id: certificates.id })
        .from(certificates)
        .where(
          and(
            eq(certificates.userId, userId),
            eq(certificates.courseId, courseId),
            eq(certificates.pathEnrollmentId, enrollmentId)
          )
        )
        .limit(1);
      if (again[0]) return { id: again[0].id, created: false, status: "issued" };
    }
  }
  throw new Error("Gagal menerbitkan sertifikat setelah beberapa percobaan");
};

/** Tandai satu Course completed dalam Path + unlock tetangga DAG. Idempoten. */
export const markCourseCompletedAndUnlock = async (
  enrollmentId: number,
  courseId: number
): Promise<{ unlocked: number[] }> => {
  const [enr] = await db
    .select()
    .from(pathEnrollments)
    .where(eq(pathEnrollments.id, enrollmentId))
    .limit(1);
  if (!enr) return { unlocked: [] };
  const nodeRows = await db
    .select()
    .from(learningPathNodes)
    .where(
      and(
        eq(learningPathNodes.pathId, enr.pathId),
        eq(learningPathNodes.courseId, courseId)
      )
    );
  for (const n of nodeRows) {
    await db
      .update(pathCourseProgress)
      .set({ status: "completed", completedAt: new Date(), progressPercent: 100 })
      .where(
        and(
          eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
          eq(pathCourseProgress.nodeId, n.id)
        )
      );
    // Kompat enrollments lama
    await db
      .update(enrollments)
      .set({ status: "completed" })
      .where(and(eq(enrollments.userId, enr.userId), eq(enrollments.courseId, courseId)));
  }
  const { unlocked } = await getUnlockedNodeIds(enrollmentId);
  // Sinkron status available untuk yang baru terbuka (tanpa menimpa completed)
  for (const nid of unlocked) {
    const rows = await db
      .select()
      .from(pathCourseProgress)
      .where(
        and(
          eq(pathCourseProgress.pathEnrollmentId, enrollmentId),
          eq(pathCourseProgress.nodeId, nid)
        )
      )
      .limit(1);
    if (rows[0] && rows[0].status === "locked") {
      await db
        .update(pathCourseProgress)
        .set({ status: "available" })
        .where(eq(pathCourseProgress.id, rows[0].id));
    }
  }
  return { unlocked: [...unlocked] };
};

/** Ringkas akses satu Course dalam Path (untuk gate materi). */
export const isCourseAvailableInPath = async (
  enrollmentId: number,
  courseId: number
): Promise<boolean> => {
  const { unlocked, nodes } = await getUnlockedNodeIds(enrollmentId);
  const ids = nodes.filter((n) => n.courseId === courseId).map((n) => n.id);
  return ids.some((id) => unlocked.has(id));
};

/**
 * Gate materi dalam konteks Path. Dipanggil controller progres/kuis/tugas
 * bila query ?pathEnrollmentId= dikirim.
 * - Enrollment harus milik user.
 * - Course dari material harus unlocked (DAG + cabang).
 * - Tanpa param = perilaku lama (kompat Web/Android lama).
 * Melempar PathError 403 PATH_LOCKED bila terkunci.
 */
export const assertPathUnlockedForMaterial = async (
  userId: number,
  materialId: number,
  pathEnrollmentId: number
): Promise<void> => {
  const [enr] = await db
    .select()
    .from(pathEnrollments)
    .where(eq(pathEnrollments.id, pathEnrollmentId))
    .limit(1);
  if (!enr || enr.userId !== userId)
    throw new PathError(404, "ENROLLMENT_NOT_FOUND", "Enrollment Path tidak ditemukan");
  const [mat] = await db
    .select({ moduleId: materials.moduleId })
    .from(materials)
    .where(eq(materials.id, materialId))
    .limit(1);
  if (!mat) throw new PathError(404, "MATERIAL_NOT_FOUND", "Materi tidak ditemukan");
  const [mod] = await db
    .select({ courseId: modules.courseId })
    .from(modules)
    .where(eq(modules.id, mat.moduleId))
    .limit(1);
  if (!mod) throw new PathError(404, "MATERIAL_NOT_FOUND", "Materi tidak ditemukan");
  const ok = await isCourseAvailableInPath(pathEnrollmentId, mod.courseId);
  if (!ok)
    throw new PathError(
      403,
      "PATH_LOCKED",
      "Course terkunci: selesaikan prasyarat / pilih cabang dulu"
    );
};
