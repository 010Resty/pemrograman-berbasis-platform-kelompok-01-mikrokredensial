import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  accessHandler,
  enrollHandler,
  grantHandler,
  myEnrollmentsHandler,
  revokeHandler,
} from "./enrollment.controller";

const router = Router();

// Pendaftaran mandiri + status akses (peserta terautentikasi).
router.post("/courses/:id/enroll", authenticate, authenticatedWriteLimiter(), enrollHandler);
router.get("/courses/:id/access", authenticate, authenticatedReadLimiter(), accessHandler);
router.get("/me/enrollments", authenticate, authenticatedReadLimiter(), myEnrollmentsHandler);

// Pemberian / pencabutan akses manual (admin saja, alasan wajib + audit log).
router.post(
  "/admin/courses/:id/grants",
  authenticate,
  requireRole("admin"),
  authenticatedWriteLimiter(),
  grantHandler
);
router.post(
  "/admin/courses/:id/grants/:userId/revoke",
  authenticate,
  requireRole("admin"),
  authenticatedWriteLimiter(),
  revokeHandler
);

export default router;
