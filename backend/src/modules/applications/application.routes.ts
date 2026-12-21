import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  publicSubmitLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  deleteHandler,
  detailHandler,
  inviteHandler,
  listHandler,
  reviewHandler,
  submitHandler,
} from "./application.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Pengajuan minat (publik, tanpa login — pendaftar belum punya akun).
// Dibatasi rate-limit anti-spam (429 bila berlebihan).
router.post("/instructor-applications", publicSubmitLimiter(), submitHandler);

// Kelola pengajuan (admin).
router.get("/admin/instructor-applications", ...adminRead, listHandler);
router.get("/admin/instructor-applications/:id", ...adminRead, detailHandler);
router.patch("/admin/instructor-applications/:id", ...adminWrite, reviewHandler);
router.delete("/admin/instructor-applications/:id", ...adminWrite, deleteHandler);
router.post("/admin/instructor-applications/:id/invite", ...adminWrite, inviteHandler);

export default router;
