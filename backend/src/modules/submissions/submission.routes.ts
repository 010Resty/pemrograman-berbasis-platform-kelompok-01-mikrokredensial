import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  detailHandler,
  gradeHandler,
  listHandler,
  queueHandler,
  statusHandler,
  submitHandler,
} from "./submission.controller";

const router = Router();

const gradeRead = [authenticate, requireRole("teacher", "admin"), authenticatedReadLimiter()];
const gradeWrite = [authenticate, requireRole("teacher", "admin"), authenticatedWriteLimiter()];

// Antrean penilaian pengelola (agregat satu respons).
router.get("/instructor/review-queue", ...gradeRead, queueHandler);

// Pengumpulan + riwayat milik sendiri (peserta berhak akses).
router.post("/materials/:id/submissions", authenticate, authenticatedWriteLimiter(), submitHandler);
router.get("/materials/:id/submissions", authenticate, authenticatedReadLimiter(), listHandler);
// Status kelulusan — daftarkan sebelum :subId agar tidak tertelan.
router.get("/materials/:id/submissions/status", authenticate, authenticatedReadLimiter(), statusHandler);
router.get("/materials/:id/submissions/:subId", authenticate, authenticatedReadLimiter(), detailHandler);

// Penilaian: hanya teacher pengelola kursus + admin.
router.post("/materials/:id/submissions/:subId/grade", ...gradeWrite, gradeHandler);

export default router;
