import { Router } from "express";
import { authenticate } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import { listHandler, markHandler, summaryHandler, unmarkHandler } from "./progress.controller";

const router = Router();

// Semua endpoint progres memakai JWT (semua peran); identitas pengguna
// selalu dari token — tidak ada userId dari klien.
router.post("/materials/:id/progress", authenticate, authenticatedWriteLimiter(), markHandler);
router.delete("/materials/:id/progress", authenticate, authenticatedWriteLimiter(), unmarkHandler);
router.get("/me/progress/summary", authenticate, authenticatedReadLimiter(), summaryHandler);
router.get("/me/progress", authenticate, authenticatedReadLimiter(), listHandler);

export default router;
