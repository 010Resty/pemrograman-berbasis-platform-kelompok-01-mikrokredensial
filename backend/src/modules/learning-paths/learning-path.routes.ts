import { Router } from "express";
import { authenticate, optionalAuthenticate, requireRole } from "../../middlewares/auth.middleware";
import { publicReadLimiter } from "../../middlewares/rate-limit.middleware";
import {
  accessHandler,
  addEdgeHandler,
  addNodeHandler,
  addStageCourseHandler,
  archiveHandler,
  assignTeacherHandler,
  claimCertHandler,
  courseAccessHandler,
  createGroupHandler,
  createHandler,
  createOptionHandler,
  createStageHandler,
  createStageLaneHandler,
  detailHandler,
  enrollHandler,
  historyHandler,
  leaveHandler,
  listHandler,
  myEnrollmentsHandler,
  patchHandler,
  patchNodeHandler,
  progressHandler,
  publishHandler,
  removeEdgeHandler,
  removeGroupHandler,
  removeNodeHandler,
  removeStageCourseHandler,
  removeStageHandler,
  removeStageLaneHandler,
  selectHandler,
  selectionsHandler,
  stagedTreeHandler,
  unassignTeacherHandler,
  updateGroupHandler,
  updateStageCourseHandler,
  updateStageHandler,
  updateStageLaneHandler,
} from "./learning-path.controller";

const router = Router();
const admin = [authenticate, requireRole("admin")];

// Katalog publik (hanya published untuk anonim; admin/wali lihat semua via token opsional)
router.get("/learning-paths", publicReadLimiter(), optionalAuthenticate, listHandler);
router.get("/learning-paths/:id", publicReadLimiter(), optionalAuthenticate, detailHandler);

// Kelola Admin (publish langsung, tanpa approval)
router.post("/admin/paths", ...admin, createHandler);
router.patch("/admin/paths/:id", ...admin, patchHandler);
router.post("/admin/paths/:id/publish", ...admin, publishHandler);
router.post("/admin/paths/:id/archive", ...admin, archiveHandler);
router.post("/admin/paths/:id/courses", ...admin, addNodeHandler);
router.patch("/admin/paths/:id/nodes/:nodeId", ...admin, patchNodeHandler);
router.delete("/admin/paths/:id/nodes/:nodeId", ...admin, removeNodeHandler);
router.post("/admin/paths/:id/graph/edges", ...admin, addEdgeHandler);
router.delete("/admin/paths/:id/graph/edges/:edgeId", ...admin, removeEdgeHandler);
router.post("/admin/paths/:id/branches/groups", ...admin, createGroupHandler);
router.post("/admin/paths/:id/branches/groups/:groupId/options", ...admin, createOptionHandler);
router.delete("/admin/paths/:id/branches/groups/:groupId", ...admin, removeGroupHandler);
router.patch("/admin/paths/:id/branches/groups/:groupId", ...admin, updateGroupHandler);

// Tahap (model staged; builder vertikal)
router.post("/admin/paths/:id/stages", ...admin, createStageHandler);
router.get("/admin/paths/:id/stages", ...admin, stagedTreeHandler);
router.patch("/admin/paths/:id/stages/:stageId", ...admin, updateStageHandler);
router.delete("/admin/paths/:id/stages/:stageId", ...admin, removeStageHandler);
router.post("/admin/paths/:id/stages/:stageId/lanes", ...admin, createStageLaneHandler);
router.patch("/admin/paths/:id/lanes/:laneId", ...admin, updateStageLaneHandler);
router.delete("/admin/paths/:id/lanes/:laneId", ...admin, removeStageLaneHandler);
router.post("/admin/paths/:id/stages/:stageId/courses", ...admin, addStageCourseHandler);
router.patch("/admin/paths/:id/stages/:stageId/courses/:itemId", ...admin, updateStageCourseHandler);
router.delete("/admin/paths/:id/stages/:stageId/courses/:itemId", ...admin, removeStageCourseHandler);
router.post("/admin/paths/:id/teachers", ...admin, assignTeacherHandler);
router.delete("/admin/paths/:id/teachers/:userId", ...admin, unassignTeacherHandler);

// Peserta: enroll + akses + progres (backend sumber kebenaran)
router.post("/paths/:id/enroll", authenticate, enrollHandler);
router.get("/me/path-enrollments", authenticate, myEnrollmentsHandler);
router.get("/paths/:id/access", authenticate, accessHandler);
router.get("/paths/:id/progress", authenticate, progressHandler);
router.get("/paths/:id/enrollments/:enrollmentId/courses/:courseId/access", authenticate, courseAccessHandler);
router.post("/paths/:id/enrollments/:enrollmentId/courses/:courseId/certificate", authenticate, claimCertHandler);

// Cabang: pilih banyak, tinggalkan (ditolak bila sudah ada Course completed), riwayat append-only
router.post("/paths/:id/enrollments/:enrollmentId/branches/select", authenticate, selectHandler);
router.post("/paths/:id/enrollments/:enrollmentId/branches/leave", authenticate, leaveHandler);
router.get("/paths/:id/enrollments/:enrollmentId/branches/selections", authenticate, selectionsHandler);
router.get("/paths/:id/enrollments/:enrollmentId/branches/history", authenticate, historyHandler);

export default router;
