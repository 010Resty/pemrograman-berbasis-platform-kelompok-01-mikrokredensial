import { Request, Response } from "express";
import { AuthenticatedRequest } from "../../middlewares/auth.middleware";
import {
  PathError,
  addEdge,
  addEdgeSchema,
  addNode,
  addNodeSchema,
  addStageCourse,
  addStageCourseSchema,
  archivePath,
  assignPathTeacher,
  assignPathTeacherSchema,
  claimPathCourseCertificate,
  createBranchGroup,
  createBranchGroupSchema,
  createBranchOption,
  createBranchOptionSchema,
  createPath,
  createPathSchema,
  createStage,
  createStageLane,
  createStageLaneSchema,
  createStageSchema,
  enrollPath,
  getCourseCompletionInPath,
  getStagedTree,
  getUnlockedNodeIds,
  isCourseAvailableInPath,
  leaveBranch,
  publishPath,
  removeBranchGroup,
  removeEdge,
  removeNode,
  removeStage,
  removeStageCourse,
  removeStageLane,
  selectBranch,
  selectBranchSchema,
  unassignPathTeacher,
  unarchivePath,
  deletePath,
  updateBranchGroup,
  updateBranchGroupSchema,
  updateNode,
  updateNodeSchema,
  updatePath,
  updatePathSchema,
  updateStage,
  updateStageCourse,
  updateStageCourseSchema,
  updateStageLane,
  updateStageLaneSchema,
  updateStageSchema,
} from "./learning-path.service";
import { db } from "../../db";
import { setCatalogCacheHeaders } from "../../utils/http-cache";
import {
  learningPathBranchGroups,
  learningPathBranchOptions,
  learningPathEdges,
  learningPathNodes,
  learningPaths,
  pathBranchHistory,
  pathBranchSelections,
  pathCourseProgress,
  pathEnrollments,
} from "../../db/schema";
import { and, count, desc, eq, inArray } from "drizzle-orm";

const actorId = (req: AuthenticatedRequest): number => Number(req.user!.id);
const roleOf = (req: AuthenticatedRequest): string => req.user!.role;

const sendError = (res: Response, e: unknown) => {
  if (e instanceof PathError) {
    res.status(e.http).json({ status: "error", message: e.message, code: e.code, data: e.details ?? null });
    return;
  }
  if (e !== null && typeof e === "object" && "code" in e) {
    const code = (e as { code?: unknown }).code;
    if (code === "ER_DUP_ENTRY") {
      res.status(409).json({ status: "error", message: "Duplikat (idempoten): ulangi baca", code: "DUPLICATE", data: null });
      return;
    }
  }
  console.error("[learning-path]", e);
  res.status(500).json({ status: "error", message: "Internal server error", data: null });
};

// ---------- Path CRUD ----------

export const createHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = createPathSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", code: "INVALID_INPUT", data: parsed.error.flatten() });
      return;
    }
    const out = await createPath(actorId(req), parsed.data);
    res.status(201).json({ status: "success", message: "Learning Path draft dibuat", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const listHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const role = req.user?.role ?? "";
    // Publik/anon: hanya published. Admin: semua (untuk kelola draft di UI admin).
    const rows =
      role === "admin"
        ? await db.select().from(learningPaths).orderBy(desc(learningPaths.createdAt)).limit(100)
        : await db
            .select()
            .from(learningPaths)
            .where(eq(learningPaths.status, "published"))
            .orderBy(desc(learningPaths.createdAt))
            .limit(100);
    setCatalogCacheHeaders(req, res, true);
    res.json({ status: "success", message: "OK", data: { paths: rows } });
  } catch (e) {
    sendError(res, e);
  }
};

export const detailHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const pathId = Number(req.params.id);
    const [path] = await db.select().from(learningPaths).where(eq(learningPaths.id, pathId)).limit(1);
    if (!path) {
      res.status(404).json({ status: "error", message: "Learning Path tidak ditemukan", data: null });
      return;
    }
    // Draft/archived: hanya admin (kelola) yang boleh intip detail; publik 404 anti-enumerasi.
    // Published: publik. Perilaku enroll tetap 403 PATH_NOT_PUBLISHED bila belum published.
    if (path.status !== "published" && req.user?.role !== "admin") {
      res.status(404).json({ status: "error", message: "Learning Path tidak ditemukan", data: null });
      return;
    }
    const [nodes, edges, groups] = await Promise.all([
      db.select().from(learningPathNodes).where(eq(learningPathNodes.pathId, pathId)),
      db.select().from(learningPathEdges).where(eq(learningPathEdges.pathId, pathId)),
      db.select().from(learningPathBranchGroups).where(eq(learningPathBranchGroups.pathId, pathId)),
    ]);
    const options =
      groups.length > 0
        ? await db
            .select()
            .from(learningPathBranchOptions)
            .where(
              inArray(
                learningPathBranchOptions.groupId,
                groups.map((g) => g.id)
              )
            )
        : [];
    // Jumlah peserta terdaftar: dipakai admin sebagai konteks sebelum memulihkan arsip.
    const [enrollCount] = await db
      .select({ value: count() })
      .from(pathEnrollments)
      .where(eq(pathEnrollments.pathId, pathId));
    setCatalogCacheHeaders(req, res, path.status === "published");
    res.json({
      status: "success",
      message: "OK",
      data: { path, nodes, edges, groups, options, enrollmentCount: enrollCount?.value ?? 0 },
    });
  } catch (e) {
    sendError(res, e);
  }
};

export const patchHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updatePathSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    await updatePath(Number(req.params.id), actorId(req), parsed.data);
    res.json({ status: "success", message: "Learning Path diubah", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const publishHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await publishPath(Number(req.params.id), actorId(req));
    res.json({ status: "success", message: "Learning Path dipublikasikan", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const archiveHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await archivePath(Number(req.params.id), actorId(req));
    res.json({ status: "success", message: "Learning Path diarsipkan", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const unarchiveHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await unarchivePath(Number(req.params.id), actorId(req));
    res.json({ status: "success", message: "Learning Path dipulihkan ke draft", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const deleteHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await deletePath(Number(req.params.id), actorId(req));
    res.json({ status: "success", message: "Learning Path dihapus permanen", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Nodes / edges ----------

export const addNodeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = addNodeSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await addNode(Number(req.params.id), actorId(req), parsed.data);
    res.status(201).json({ status: "success", message: "Course ditambahkan ke Path", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeNodeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeNode(Number(req.params.id), Number(req.params.nodeId), actorId(req));
    res.json({ status: "success", message: "Node dihapus", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const patchNodeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updateNodeSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    await updateNode(Number(req.params.id), Number(req.params.nodeId), actorId(req), parsed.data);
    res.json({ status: "success", message: "Node diubah", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const addEdgeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = addEdgeSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await addEdge(Number(req.params.id), actorId(req), parsed.data);
    res.status(201).json({ status: "success", message: "Edge ditambahkan", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeEdgeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeEdge(Number(req.params.id), Number(req.params.edgeId), actorId(req));
    res.json({ status: "success", message: "Edge dihapus", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Branch ----------

export const createGroupHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = createBranchGroupSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await createBranchGroup(Number(req.params.id), actorId(req), parsed.data);
    res.status(201).json({ status: "success", message: "Grup cabang dibuat", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const createOptionHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = createBranchOptionSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await createBranchOption(
      Number(req.params.id),
      Number(req.params.groupId),
      actorId(req),
      parsed.data
    );
    res.status(201).json({ status: "success", message: "Opsi cabang dibuat", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeGroupHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeBranchGroup(Number(req.params.id), Number(req.params.groupId), actorId(req));
    res.json({ status: "success", message: "Grup cabang dihapus", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const updateGroupHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updateBranchGroupSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await updateBranchGroup(
      Number(req.params.id),
      Number(req.params.groupId),
      actorId(req),
      parsed.data
    );
    res.json({ status: "success", message: "Grup cabang diubah", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Tahap (model staged) ----------

export const createStageHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = createStageSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await createStage(Number(req.params.id), actorId(req), parsed.data);
    res.status(201).json({ status: "success", message: "Tahap dibuat", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const updateStageHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updateStageSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await updateStage(
      Number(req.params.id),
      Number(req.params.stageId),
      actorId(req),
      parsed.data
    );
    res.json({ status: "success", message: "Tahap diubah", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeStageHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeStage(Number(req.params.id), Number(req.params.stageId), actorId(req));
    res.json({ status: "success", message: "Tahap dihapus", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const createStageLaneHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = createStageLaneSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await createStageLane(
      Number(req.params.id),
      Number(req.params.stageId),
      actorId(req),
      parsed.data
    );
    res.status(201).json({ status: "success", message: "Jalur dibuat", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const updateStageLaneHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updateStageLaneSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await updateStageLane(
      Number(req.params.id),
      Number(req.params.laneId),
      actorId(req),
      parsed.data
    );
    res.json({ status: "success", message: "Jalur diubah", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeStageLaneHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeStageLane(Number(req.params.id), Number(req.params.laneId), actorId(req));
    res.json({ status: "success", message: "Jalur dihapus", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const addStageCourseHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = addStageCourseSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await addStageCourse(
      Number(req.params.id),
      Number(req.params.stageId),
      actorId(req),
      parsed.data
    );
    res.status(201).json({ status: "success", message: "Kursus ditambahkan ke tahap", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const updateStageCourseHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = updateStageCourseSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const out = await updateStageCourse(
      Number(req.params.id),
      Number(req.params.stageId),
      Number(req.params.itemId),
      actorId(req),
      parsed.data
    );
    res.json({ status: "success", message: "Urutan kursus diubah", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

export const removeStageCourseHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await removeStageCourse(
      Number(req.params.id),
      Number(req.params.stageId),
      Number(req.params.itemId),
      actorId(req)
    );
    res.json({ status: "success", message: "Kursus dilepas dari tahap", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const stagedTreeHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const out = await getStagedTree(Number(req.params.id));
    res.json({ status: "success", message: "OK", data: out });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Teachers ----------

export const assignTeacherHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = assignPathTeacherSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    await assignPathTeacher(Number(req.params.id), actorId(req), parsed.data);
    res.json({ status: "success", message: "Wali Path ditetapkan", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const unassignTeacherHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    await unassignPathTeacher(Number(req.params.id), Number(req.params.userId), actorId(req));
    res.json({ status: "success", message: "Wali Path dilepas", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Enrollment ----------

export const enrollHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const out = await enrollPath(Number(req.params.id), actorId(req));
    res.status(out.already ? 200 : 201).json({
      status: "success",
      message: out.already ? "Sudah terdaftar" : "Berhasil mendaftar Path",
      data: out,
    });
  } catch (e) {
    sendError(res, e);
  }
};

export const myEnrollmentsHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const rows = await db
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.userId, actorId(req)))
      .orderBy(desc(pathEnrollments.enrolledAt))
      .limit(100);
    res.json({ status: "success", message: "OK", data: { enrollments: rows } });
  } catch (e) {
    sendError(res, e);
  }
};

export const accessHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const pathId = Number(req.params.id);
    const [enr] = await db
      .select()
      .from(pathEnrollments)
      .where(and(eq(pathEnrollments.pathId, pathId), eq(pathEnrollments.userId, actorId(req))))
      .limit(1);
    if (!enr) {
      res.json({ status: "success", message: "OK", data: { hasAccess: false, enrollment: null, unlockedCourseIds: [] } });
      return;
    }
    const { unlocked, nodes } = await getUnlockedNodeIds(enr.id);
    const unlockedCourseIds = nodes.filter((n) => unlocked.has(n.id)).map((n) => n.courseId);
    const progresses = await db
      .select()
      .from(pathCourseProgress)
      .where(eq(pathCourseProgress.pathEnrollmentId, enr.id));
    res.json({
      status: "success",
      message: "OK",
      data: { hasAccess: true, enrollment: enr, unlockedCourseIds, progresses },
    });
  } catch (e) {
    sendError(res, e);
  }
};

export const progressHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const pathId = Number(req.params.id);
    const [enr] = await db
      .select()
      .from(pathEnrollments)
      .where(and(eq(pathEnrollments.pathId, pathId), eq(pathEnrollments.userId, actorId(req))))
      .limit(1);
    if (!enr) {
      res.status(404).json({ status: "error", message: "Belum terdaftar di Path ini", data: null });
      return;
    }
    const [nodes, progresses, selections] = await Promise.all([
      db.select().from(learningPathNodes).where(eq(learningPathNodes.pathId, pathId)),
      db.select().from(pathCourseProgress).where(eq(pathCourseProgress.pathEnrollmentId, enr.id)),
      db.select().from(pathBranchSelections).where(eq(pathBranchSelections.pathEnrollmentId, enr.id)),
    ]);
    const total = progresses.length;
    const completed = progresses.filter((p) => p.status === "completed").length;
    res.json({
      status: "success",
      message: "OK",
      data: {
        enrollment: enr,
        total,
        completed,
        percent: total > 0 ? Math.round((completed / total) * 1000) / 10 : 0,
        nodes,
        progresses,
        selections,
      },
    });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Branch selection ----------

export const selectHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = selectBranchSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const enrollmentId = Number(req.params.enrollmentId);
    await selectBranch(Number(req.params.id), enrollmentId, actorId(req), parsed.data.optionId);
    res.json({ status: "success", message: "Cabang dipilih", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const leaveHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const parsed = selectBranchSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ status: "error", message: "Input tidak valid", data: parsed.error.flatten() });
      return;
    }
    const enrollmentId = Number(req.params.enrollmentId);
    await leaveBranch(Number(req.params.id), enrollmentId, actorId(req), parsed.data.optionId);
    res.json({ status: "success", message: "Cabang ditinggalkan, progres tersimpan", data: null });
  } catch (e) {
    sendError(res, e);
  }
};

export const selectionsHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const enrollmentId = Number(req.params.enrollmentId);
    const pathId = Number(req.params.id);
    const [enr] = await db
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.id, enrollmentId))
      .limit(1);
    if (!enr || enr.pathId !== pathId || enr.userId !== actorId(req)) {
      res.status(404).json({ status: "error", message: "Enrollment tidak ditemukan", data: null });
      return;
    }
    const rows = await db
      .select()
      .from(pathBranchSelections)
      .where(eq(pathBranchSelections.pathEnrollmentId, enrollmentId));
    res.json({ status: "success", message: "OK", data: { selections: rows } });
  } catch (e) {
    sendError(res, e);
  }
};

export const historyHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const enrollmentId = Number(req.params.enrollmentId);
    const pathId = Number(req.params.id);
    const [enr] = await db
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.id, enrollmentId))
      .limit(1);
    if (!enr || enr.pathId !== pathId || enr.userId !== actorId(req)) {
      res.status(404).json({ status: "error", message: "Enrollment tidak ditemukan", data: null });
      return;
    }
    const rows = await db
      .select()
      .from(pathBranchHistory)
      .where(eq(pathBranchHistory.pathEnrollmentId, enrollmentId))
      .orderBy(desc(pathBranchHistory.createdAt))
      .limit(200);
    res.json({ status: "success", message: "OK", data: { history: rows } });
  } catch (e) {
    sendError(res, e);
  }
};

// ---------- Course gate + completion + cert ----------

export const courseAccessHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const enrollmentId = Number(req.params.enrollmentId);
    const courseId = Number(req.params.courseId);
    const pathId = Number(req.params.id);
    const [enr] = await db
      .select()
      .from(pathEnrollments)
      .where(eq(pathEnrollments.id, enrollmentId))
      .limit(1);
    if (!enr || enr.pathId !== pathId || enr.userId !== actorId(req)) {
      res.status(404).json({ status: "error", message: "Enrollment tidak ditemukan", data: null });
      return;
    }
    const ok = await isCourseAvailableInPath(enrollmentId, courseId);
    if (!ok) {
      res.status(403).json({
        status: "error",
        message: "Course terkunci: selesaikan prasyarat / pilih cabang dulu",
        code: "PATH_LOCKED",
        data: null,
      });
      return;
    }
    const completion = await getCourseCompletionInPath(enrollmentId, courseId);
    res.json({ status: "success", message: "OK", data: { available: true, completion } });
  } catch (e) {
    sendError(res, e);
  }
};

export const claimCertHandler = async (req: AuthenticatedRequest, res: Response) => {
  try {
    const out = await claimPathCourseCertificate(
      Number(req.params.id),
      Number(req.params.courseId),
      Number(req.params.enrollmentId),
      actorId(req),
      roleOf(req)
    );
    res.status(out.created ? 201 : 200).json({
      status: "success",
      message: out.created ? "Sertifikat Path diterbitkan" : "Sertifikat sudah ada (idempoten)",
      data: out,
    });
  } catch (e) {
    sendError(res, e);
  }
};
