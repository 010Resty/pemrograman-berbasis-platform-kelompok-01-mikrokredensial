import { Router } from "express";
import { authenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  sensitiveUserLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  earningsHandler,
  getSettingsHandler,
  listPayoutsHandler,
  myPayoutsHandler,
  processPayoutHandler,
  requestPayoutHandler,
  updateSettingsHandler,
} from "./revenue.controller";

const router = Router();
const admin = [authenticate, requireRole("admin")];
const adminRead = [...admin, authenticatedReadLimiter()];
const teacher = [authenticate, requireRole("teacher")];
const teacherRead = [...teacher, authenticatedReadLimiter()];

// Bagi hasil instruktur: persen global milik admin, pendapatan milik instruktur.
// Aksi sensitif (settings/payout) dibatasi per pengguna, baca per pengguna.
router.get("/admin/revenue-settings", ...adminRead, getSettingsHandler);
router.put("/admin/revenue-settings", ...admin, sensitiveUserLimiter(), updateSettingsHandler);
router.get("/admin/payouts", ...adminRead, listPayoutsHandler);
router.post("/admin/payouts/:id/process", ...admin, sensitiveUserLimiter(), processPayoutHandler);

router.get("/me/earnings", ...teacherRead, earningsHandler);
router.get("/me/payouts", ...teacherRead, myPayoutsHandler);
router.post("/me/payouts", ...teacher, sensitiveUserLimiter(), requestPayoutHandler);

export default router;
