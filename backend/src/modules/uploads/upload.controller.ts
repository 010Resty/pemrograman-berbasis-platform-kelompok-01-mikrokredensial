import { Response, NextFunction } from "express";
import { createReadStream } from "node:fs";
import {
  AuthenticatedRequest,
} from "../../middlewares/auth.middleware";
import {
  uploadBodySchema,
  UploadValidationError,
  saveUpload,
  resolveFileForServe,
  getFileOwner,
} from "./upload.service";
import { teacherCanAccessFile } from "../submissions/submission.service";
import { canManageCourse } from "../courses/course.service";

// POST /api/v1/uploads — body JSON { filename, mimeType, kind, data(base64) }.
export const uploadFile = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const userId = req.user ? Number(req.user.id) : NaN;
    if (!Number.isInteger(userId) || userId <= 0) {
      res.status(401).json({
        status: "error",
        message: "Token autentikasi diperlukan",
        data: null,
      });
      return;
    }

    const parsed = uploadBodySchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({
        status: "error",
        message: "Data unggahan tidak valid",
        errors: parsed.error.issues.map((i) => ({
          field: i.path.length > 0 ? String(i.path[0]) : "body",
          message: i.message,
        })),
        data: null,
      });
      return;
    }

    // Aset kursus (image/audio/pdf/cover) hanya teacher/admin.
    // Tanpa ini, peserta terautentikasi bisa menaruh berkas publik
    // sembarang. Tugas + berkas pelamar + avatar/sampul profil tetap boleh
    // semua peran terautentikasi (jalur masing-masing).
    if (
      ["image", "audio", "pdf", "cover"].includes(parsed.data.kind) &&
      req.user?.role !== "teacher" &&
      req.user?.role !== "admin"
    ) {
      res.status(403).json({
        status: "error",
        message: "Hanya instruktur yang dapat mengunggah aset kursus",
        data: null,
      });
      return;
    }

    const saved = await saveUpload(userId, parsed.data);
    res.status(201).json({
      status: "success",
      message: "Berkas berhasil diunggah",
      data: saved,
    });
  } catch (error) {
    if (error instanceof UploadValidationError) {
      res.status(400).json({
        status: "error",
        message: error.message,
        code: error.code,
        data: null,
      });
      return;
    }
    next(error);
  }
};

// GET /api/v1/files/:id/content — stream byte berkas.
// Aset kursus (image/audio/pdf/cover): publik. Tugas: pemilik, teacher
// (via submission terkait), admin. Berkas pelamar + bukti bayar
// (payment_proof): pemilik + admin saja.
export const serveFile = async (
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      res.status(404).json({
        status: "error",
        message: "Berkas tidak ditemukan",
        data: null,
      });
      return;
    }

    const meta = await getFileOwner(id);
    // Varian responsif opsional (?w=lebar): server memilih varian terkecil
    // yang >= lebar diminta, atau berkas asli bila tak ada yang cocok.
    // Nilai tak valid diabaikan (jatuh ke berkas asli), bukan error.
    const rawWidth = Array.isArray(req.query.w) ? req.query.w[0] : req.query.w;
    const width = typeof rawWidth === "string" && /^\d+$/.test(rawWidth) ? Number(rawWidth) : undefined;
    const resolved = await resolveFileForServe(id, width);
    if (!meta || !resolved) {
      res.status(404).json({
        status: "error",
        message: "Berkas tidak ditemukan",
        data: null,
      });
      return;
    }

    if (!resolved.isPublic) {
      const requesterId = req.user ? Number(req.user.id) : NaN;
      const role = req.user?.role;
      // Pemilik dan admin selalu boleh. Teacher hanya bila mengampu kursus
      // yang mempunyai submission menautkan berkas ini (bukan semua teacher).
      let allowed =
        Number.isInteger(requesterId) &&
        (requesterId === meta.ownerUserId || role === "admin");
      if (
        !allowed &&
        Number.isInteger(requesterId) &&
        role === "teacher" &&
        (await teacherCanAccessFile(requesterId, role, id))
      ) {
        allowed = true;
      }
      // Aset kursus draft: pengelola kursus terkait boleh melihat pratinjau.
      if (
        !allowed &&
        Number.isInteger(requesterId) &&
        (role === "admin" || role === "teacher") &&
        resolved.coverCourseIds.length > 0
      ) {
        for (const cid of resolved.coverCourseIds) {
          if (await canManageCourse(requesterId, role ?? "", cid)) {
            allowed = true;
            break;
          }
        }
      }
      // Aset kursus draft: pengelola kursus terkait boleh melihat pratinjau
      // (cover/dokumen kursus yang belum terbit) — publik tetap ditolak.
      if (!allowed && Number.isInteger(requesterId) && resolved.coverCourseIds.length > 0) {
        for (const cid of resolved.coverCourseIds) {
          if (await canManageCourse(requesterId, role ?? "", cid)) {
            allowed = true;
            break;
          }
        }
      }
      if (!allowed) {
        res.status(403).json({
          status: "error",
          message: "Akses ditolak untuk peran ini",
          data: null,
        });
        return;
      }
      res.set("Cache-Control", "private, no-store");
    } else {
      res.set("Cache-Control", "public, max-age=31536000, immutable");
      // Aset publik di-embed lintas origin (<img>/<audio>/<video> dari frontend
      // yang beda origin). Tanpa ini, default Helmet (same-origin) membuat
      // browser menolak meski status 200 (ERR_BLOCKED_BY_RESPONSE).
      res.set("Cross-Origin-Resource-Policy", "cross-origin");
    }

    res.set("Content-Type", resolved.mimeType);
    res.set("Content-Length", String(resolved.sizeBytes));
    createReadStream(resolved.path).pipe(res);
  } catch (error) {
    next(error);
  }
};
