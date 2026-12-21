import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  adminPublishRequestsHandler,
  approvePublishHandler,
  markSeenPublishHandler,
  myPublishRequestsHandler,
  rejectPublishHandler,
  requestPublishHandler,
} from "./publish-request.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];
const instructorRead = [authenticate, requireRole("teacher", "admin"), authenticatedReadLimiter()];
const instructorWrite = [authenticate, requireRole("teacher", "admin"), authenticatedWriteLimiter()];

// Instruktur: minta kursus draft-nya diterbitkan + lihat pengajuannya.
router.post("/instructor/courses/:courseId/publish-request", ...instructorWrite, requestPublishHandler);
router.get("/instructor/publish-requests", ...instructorRead, myPublishRequestsHandler);
router.post("/instructor/publish-requests/seen", ...instructorWrite, markSeenPublishHandler);

// Admin: antrean pengajuan + putusan (approve = kursus terbit).
router.get("/admin/publish-requests", ...adminRead, adminPublishRequestsHandler);
router.post("/admin/publish-requests/:id/approve", ...adminWrite, approvePublishHandler);
router.post("/admin/publish-requests/:id/reject", ...adminWrite, rejectPublishHandler);

export default router;
