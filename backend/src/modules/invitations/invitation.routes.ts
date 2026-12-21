import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  sensitiveIpLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  acceptHandler,
  createHandler,
  listHandler,
  reissueHandler,
  revokeHandler,
  validateHandler,
} from "./invitation.controller";

const router = Router();
const adminRead = [authenticate, requireRole("admin"), authenticatedReadLimiter()];
const adminWrite = [authenticate, requireRole("admin"), authenticatedWriteLimiter()];

// Kelola undangan (admin).
router.post("/admin/invitations", ...adminWrite, createHandler);
router.get("/admin/invitations", ...adminRead, listHandler);
router.post("/admin/invitations/:id/revoke", ...adminWrite, revokeHandler);
router.post("/admin/invitations/:id/reissue", ...adminWrite, reissueHandler);

// Alur aktivasi (publik, dibatasi per IP agar token tidak bisa di-spam).
router.get("/invitations/validate", sensitiveIpLimiter(), validateHandler);
router.post("/invitations/accept", sensitiveIpLimiter(), acceptHandler);

export default router;
