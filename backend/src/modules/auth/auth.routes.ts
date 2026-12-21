import { Router } from "express";
import {
  forgotPasswordHandler,
  login,
  logoutHandler,
  me,
  refreshHandler,
  register,
  resendVerificationHandler,
  resetPasswordHandler,
  uniraLoginHandler,
  uniraPhotoHandler,
  verifyEmailHandler,
  verifyResetCodeHandler,
} from "./auth.controller";
import {
  authenticate,
  optionalAuthenticate,
} from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  loginLimiter,
  otpLimiter,
  publicReadLimiter,
  sensitiveIpLimiter,
} from "../../middlewares/rate-limit.middleware";

const router = Router();

router.post("/register", otpLimiter(), register);
router.post("/verify-email", otpLimiter(), verifyEmailHandler);
router.post("/resend-verification", otpLimiter(), resendVerificationHandler);
router.post("/forgot-password", otpLimiter(), forgotPasswordHandler);
router.post("/verify-reset-code", otpLimiter(), verifyResetCodeHandler);
router.post("/reset-password", otpLimiter(), resetPasswordHandler);
router.post("/login", loginLimiter(), login);
router.post("/unira/login", loginLimiter(), uniraLoginHandler);
// Foto SIMAT per-user (proxy same-origin anti-CORB; pola keterbukaan sama
// seperti serve berkas avatar /files/:id/content — <img> tanpa token).
router.get(
  "/unira/photo/:userId",
  optionalAuthenticate,
  publicReadLimiter(),
  uniraPhotoHandler
);
router.post("/refresh", sensitiveIpLimiter(), refreshHandler);
router.post("/logout", authenticate, authenticatedWriteLimiter(), logoutHandler);
router.get("/me", authenticate, authenticatedReadLimiter(), me);

export default router;
