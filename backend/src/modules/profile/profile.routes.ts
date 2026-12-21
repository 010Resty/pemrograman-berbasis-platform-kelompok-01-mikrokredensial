import { Router } from "express";
import { authenticate } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  myProfileHandler,
  removeAvatarHandler,
  updateProfileHandler,
} from "./profile.controller";

const router = Router();

// Profil milik sendiri (semua peran yang terautentikasi).
router.get("/me/profile", authenticate, authenticatedReadLimiter(), myProfileHandler);
router.patch("/me/profile", authenticate, authenticatedWriteLimiter(), updateProfileHandler);
router.delete("/me/profile/avatar", authenticate, authenticatedWriteLimiter(), removeAvatarHandler);

export default router;
