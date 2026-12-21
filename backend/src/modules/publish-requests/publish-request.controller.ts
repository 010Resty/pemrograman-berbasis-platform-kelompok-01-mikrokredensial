import { Response, NextFunction } from "express";
import { AuthenticatedRequest } from "../../middlewares/auth.middleware";
import {
  PublishRequestError,
  approvePublishRequest,
  createPublishRequest,
  listMyPublishRequests,
  listPublishRequestsAdmin,
  markPublishRequestsSeen,
  rejectPublishRequest,
  rejectPublishSchema,
  requestPublishSchema,
} from "./publish-request.service";

const toFieldErrors = (
  issues: Array<{ path: Array<string | number>; message: string }>
) =>
  issues.map((i) => ({
    field: i.path.length > 0 ? String(i.path[0]) : "body",
    message: i.message,
  }));

const publishRequestError = (res: Response, e: unknown): boolean => {
  if (e instanceof PublishRequestError) {
    res.status(e.http).json({
      status: "error",
      message: e.message,
      code: e.code,
      data: null,
    });
    return true;
  }
  if (e !== null && typeof e === "object" && "issues" in e) {
    res.status(400).json({
      status: "error",
      message: "Data pengajuan penerbitan tidak valid",
      errors: toFieldErrors(
        (e as { issues: Array<{ path: Array<string | number>; message: string }> }).issues
      ),
      data: null,
    });
    return true;
  }
  return false;
};

const uid = (req: AuthenticatedRequest): number | null => {
  const id = Number(req.user?.id);
  return Number.isInteger(id) && id > 0 ? id : null;
};

// ---------- Instruktur ----------

export const requestPublishHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const actorId = uid(req);
    if (actorId === null) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const courseId = Number(req.params.courseId);
    if (!Number.isInteger(courseId) || courseId <= 0) {
      res.status(404).json({ status: "error", message: "Kursus tidak ditemukan", data: null });
      return;
    }
    const parsed = requestPublishSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({
        status: "error",
        message: "Data pengajuan tidak valid",
        errors: toFieldErrors(parsed.error.issues),
        data: null,
      });
      return;
    }
    const role = String(req.user?.role ?? "");
    const data = await createPublishRequest(actorId, role, courseId, parsed.data);
    res.status(201).json({ status: "success", message: "Pengajuan terkirim, menunggu persetujuan admin", data });
  } catch (e) {
    if (publishRequestError(res, e)) return;
    next(e);
  }
};

export const myPublishRequestsHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const actorId = uid(req);
    if (actorId === null) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const data = await listMyPublishRequests(actorId);
    res.status(200).json({ status: "success", message: "Daftar pengajuan penerbitanku", data });
  } catch (e) {
    next(e);
  }
};

/** Tandai keputusan atas pengajuanku sudah dibaca (badge nav hilang). */
export const markSeenPublishHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const actorId = uid(req);
    if (actorId === null) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const data = await markPublishRequestsSeen(actorId);
    res.status(200).json({ status: "success", message: "Keputusan penerbitan ditandai dibaca", data });
  } catch (e) {
    next(e);
  }
};

// ---------- Admin ----------

export const adminPublishRequestsHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const q = req.query as Record<string, unknown>;
    const data = await listPublishRequestsAdmin({
      status: typeof q.status === "string" ? q.status : undefined,
    });
    res.status(200).json({ status: "success", message: "Daftar pengajuan penerbitan", data });
  } catch (e) {
    next(e);
  }
};

export const approvePublishHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const actorId = uid(req);
    if (actorId === null) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const requestId = Number(req.params.id);
    if (!Number.isInteger(requestId) || requestId <= 0) {
      res.status(404).json({ status: "error", message: "Pengajuan tidak ditemukan", data: null });
      return;
    }
    const data = await approvePublishRequest(actorId, requestId);
    res.status(200).json({ status: "success", message: "Pengajuan disetujui, kursus diterbitkan", data });
  } catch (e) {
    if (publishRequestError(res, e)) return;
    next(e);
  }
};

export const rejectPublishHandler = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const actorId = uid(req);
    if (actorId === null) {
      res.status(401).json({ status: "error", message: "Token autentikasi diperlukan", data: null });
      return;
    }
    const requestId = Number(req.params.id);
    if (!Number.isInteger(requestId) || requestId <= 0) {
      res.status(404).json({ status: "error", message: "Pengajuan tidak ditemukan", data: null });
      return;
    }
    const parsed = rejectPublishSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({
        status: "error",
        message: "Alasan penolakan wajib diisi (minimal 3 karakter)",
        errors: toFieldErrors(parsed.error.issues),
        data: null,
      });
      return;
    }
    const data = await rejectPublishRequest(actorId, requestId, parsed.data.note);
    res.status(200).json({ status: "success", message: "Pengajuan ditolak", data });
  } catch (e) {
    if (publishRequestError(res, e)) return;
    next(e);
  }
};
