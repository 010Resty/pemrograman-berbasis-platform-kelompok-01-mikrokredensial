import { Request, Response, NextFunction } from "express";
import { AuthenticatedRequest } from "../../middlewares/auth.middleware";
import {
  createCourseSchema,
  updateCourseSchema,
  courseListQuerySchema,
  CourseError,
  createCourse,
  getCourseById,
  listCourses,
  listRankings,
  listMyCourses,
  updateCourse,
  deleteCourse,
  parseCoverFileId,
  canManageCourse,
} from "./course.service";
import { deleteFileById } from "../uploads/upload.service";
import { setCatalogCacheHeaders } from "../../utils/http-cache";

const toFieldErrors = (
  issues: Array<{ path: Array<string | number>; message: string }>
) => issues.map((i) => ({ field: i.path.length > 0 ? String(i.path[0]) : "body", message: i.message }));

const courseError = (res: Response, e: unknown): boolean => {
  if (e instanceof CourseError) {
    res.status(e.http).json({
      status: "error",
      message: e.message,
      code: e.code,
      errors: [{ field: "category", message: e.code }],
      data: null,
    });
    return true;
  }
  return false;
};

// POST /api/v1/courses — buat kursus (admin saja, K-01 kurikulum). Selalu draft.
export const create = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const userId = Number(req.user?.id);
    if (!Number.isInteger(userId) || userId <= 0) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const parsed = createCourseSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({
        status: "error",
        message: "Data kursus tidak valid",
        errors: toFieldErrors(parsed.error.issues),
        data: null,
      });
      return;
    }
    const course = await createCourse(userId, parsed.data);
    res.status(201).json({ status: "success", message: "Kursus berhasil dibuat", data: course });
  } catch (error) {
    if (!courseError(res, error)) next(error);
  }
};

// GET /api/v1/courses — katalog publik (published + archived; draft tidak bocor).
// Mendukung ?category ?period ?q ?status(published|archived) ?limit ?page ?sort.
export const listPublic = async (
  req: Request,
  res: Response,
  next: NextFunction
) => {
  try {
    const parsed = courseListQuerySchema.safeParse(req.query);
    const q = parsed.success
      ? parsed.data
      : { limit: 20 as number, page: 1 as number, sort: "newest" as const };
    const status =
      typeof req.query.status === "string" &&
      (req.query.status === "published" || req.query.status === "archived")
        ? req.query.status
        : undefined;
    const data = await listCourses(
      {
        category: typeof req.query.category === "string" ? req.query.category : undefined,
        period: typeof req.query.period === "string" ? req.query.period : undefined,
        q: typeof req.query.q === "string" ? req.query.q : undefined,
        status,
      },
      true,
      { limit: q.limit, page: q.page, sort: q.sort }
    );
    setCatalogCacheHeaders(req, res, true);
    res.status(200).json({ status: "success", message: "Daftar kursus", data });
  } catch (error) {
    next(error);
  }
};

// GET /api/v1/courses/rankings — peringkat publik per jumlah peserta (tanpa rating).
// WAJIB di atas "/:id" agar tidak tertelan param id.
export const listRankingsPublic = async (req: Request, res: Response, next: NextFunction) => {
  try {
    const raw = Array.isArray(req.query.limit) ? req.query.limit[0] : req.query.limit;
    const limit = typeof raw === "string" && /^\d+$/.test(raw) ? Number(raw) : 10;
    const data = await listRankings(limit);
    setCatalogCacheHeaders(req, res, true);
    res.status(200).json({ status: "success", message: "Peringkat kursus", data });
  } catch (error) {
    next(error);
  }
};

// GET /api/v1/instructor/courses — milik saya (teacher) / semua (admin + ?scope=all).
export const listMine = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const userId = Number(req.user?.id);
    const role = req.user?.role;
    if (!Number.isInteger(userId) || userId <= 0) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    let data;
    const parsed = courseListQuerySchema.safeParse(req.query);
    const pg = parsed.success
      ? { limit: parsed.data.limit, page: parsed.data.page, sort: parsed.data.sort }
      : undefined;
    if (role === "admin" && req.query.scope !== "mine") {
      const status =
        typeof req.query.status === "string" &&
        ["draft", "published", "archived"].includes(req.query.status)
          ? (req.query.status as "draft" | "published" | "archived")
          : undefined;
      data = await listCourses(
        {
          category: typeof req.query.category === "string" ? req.query.category : undefined,
          period: typeof req.query.period === "string" ? req.query.period : undefined,
          q: typeof req.query.q === "string" ? req.query.q : undefined,
          status,
        },
        false,
        pg
      );
    } else {
      data = await listMyCourses(userId, pg);
    }
    res.status(200).json({ status: "success", message: "Daftar kursus saya", data });
  } catch (error) {
    next(error);
  }
};

// GET /api/v1/courses/:id — detail (+daftar pengampu).
// Published/archived: publik. Draft: hanya admin/pengelola (404 bagi asing).
export const detail = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    const course = await getCourseById(id);
    if (!course) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    if (course.status !== "published" && course.status !== "archived") {
      const userId = Number(req.user?.id);
      const role = req.user?.role ?? "";
      if (!Number.isInteger(userId) || !(await canManageCourse(userId, role, id))) {
        res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
        return;
      }
    }
    setCatalogCacheHeaders(req, res, course.status === "published");
    res.status(200).json({ status: "success", message: "Detail kursus", data: course });
  } catch (error) {
    next(error);
  }
};

// PATCH /api/v1/courses/:id — ubah info + status (admin saja; guru ubah via modul/materi).
export const update = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    const userId = Number(req.user?.id);
    const role = req.user?.role ?? "";
    // Defense-in-depth: route sudah requireRole(admin), controller tetap tolak non-admin
    // agar teacher pengelola tidak bisa lolos bila route berubah.
    if (!Number.isInteger(userId) || role !== "admin") {
      const exists = await getCourseById(id);
      res
        .status(exists ? 403 : 404)
        .json({
          status: "error",
          message: exists ? "Akses ditolak untuk peran ini" : "Kursus tidak ditemukan",
          data: null,
        });
      return;
    }
    const parsed = updateCourseSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({
        status: "error",
        message: "Data kursus tidak valid",
        errors: toFieldErrors(parsed.error.issues),
        data: null,
      });
      return;
    }
    const course = await updateCourse(id, parsed.data, userId);
    if (!course) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    res.status(200).json({ status: "success", message: "Kursus berhasil diubah", data: course });
  } catch (error) {
    if (!courseError(res, error)) next(error);
  }
};

// DELETE /api/v1/courses/:id — hapus kursus + tree (admin saja).
// Cover internal ikut dibersihkan best-effort agar tidak yatim di disk.
export const remove = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    const userId = Number(req.user?.id);
    const role = req.user?.role ?? "";
    // Defense-in-depth: hanya admin, konsisten dengan POST/PATCH + route requireRole(admin).
    if (!Number.isInteger(userId) || role !== "admin") {
      const exists = await getCourseById(id);
      res
        .status(exists ? 403 : 404)
        .json({
          status: "error",
          message: exists ? "Akses ditolak untuk peran ini" : "Kursus tidak ditemukan",
          data: null,
        });
      return;
    }
    const { coverUrl } = await deleteCourse(id, userId);
    const coverFileId = parseCoverFileId(coverUrl);
    if (coverFileId !== null) {
      await deleteFileById(coverFileId, userId);
    }
    res.status(200).json({ status: "success", message: "Kursus dihapus", data: null });
  } catch (error) {
    next(error);
  }
};
