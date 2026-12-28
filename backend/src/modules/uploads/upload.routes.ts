import { Router } from "express";
import { authenticate, optionalAuthenticate } from "../../middlewares/auth.middleware";
import { publicReadLimiter, uploadLimiter } from "../../middlewares/rate-limit.middleware";
import { uploadFile, serveFile } from "./upload.controller";

export const uploadsRouter = Router();
export const filesRouter = Router();

// POST /api/v1/uploads — unggah berkas (teacher/admin untuk aset kursus,
// semua peran terautentikasi untuk tugas). Body JSON + base64.
// Dibatasi: cegah spam unggahan base64 15MB.
uploadsRouter.post("/", authenticate, uploadLimiter(), uploadFile);

// GET /api/v1/files/:id/content — serve byte berkas.
// Aset kursus (image/audio/pdf/cover): publik. Tugas (assignment):
// hanya pemilik, teacher, atau admin.
filesRouter.get("/:id/content", optionalAuthenticate, publicReadLimiter(), serveFile);
