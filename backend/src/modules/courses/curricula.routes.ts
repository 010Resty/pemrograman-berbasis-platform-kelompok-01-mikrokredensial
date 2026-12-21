import { Router } from "express";
import { authenticate, optionalAuthenticate, requireRole } from "../../middlewares/auth.middleware";
import {
  authenticatedReadLimiter,
  authenticatedWriteLimiter,
  courseDetailLimiter,
} from "../../middlewares/rate-limit.middleware";
import {
  createModuleHandler,
  listModulesHandler,
  getModuleHandler,
  patchModuleHandler,
  deleteModuleHandler,
  createSubModuleHandler,
  listSubModulesHandler,
  getSubModuleHandler,
  patchSubModuleHandler,
  deleteSubModuleHandler,
  createMaterialHandler,
  createMaterialFlatHandler,
  listMaterialsHandler,
  listMaterialsByModuleHandler,
  getMaterialHandler,
  patchMaterialHandler,
  deleteMaterialHandler,
  listMaterialChangesHandler,
} from "./curricula.controller";

const router = Router();

const write = [authenticate, requireRole("teacher", "admin"), authenticatedWriteLimiter()];
const read = [authenticate, requireRole("teacher", "admin"), authenticatedReadLimiter()];

// Modul di bawah kursus
router.get("/courses/:courseId/modules", optionalAuthenticate, courseDetailLimiter(), listModulesHandler);
router.post("/courses/:courseId/modules", ...write, createModuleHandler);
router.get("/modules/:mid", optionalAuthenticate, courseDetailLimiter(), getModuleHandler);
router.patch("/modules/:mid", ...write, patchModuleHandler);
router.delete("/modules/:mid", ...write, deleteModuleHandler);
router.get("/modules/:mid/submodules", optionalAuthenticate, courseDetailLimiter(), listSubModulesHandler);
router.get("/modules/:mid/materials", optionalAuthenticate, courseDetailLimiter(), listMaterialsByModuleHandler);
// Flat (Tahap 8): materi langsung di bawah modul, subModuleId NULL.
router.post("/modules/:mid/materials", ...write, createMaterialFlatHandler);

// Sub-modul
router.post("/modules/:mid/submodules", ...write, createSubModuleHandler);
router.get("/submodules/:sid", optionalAuthenticate, courseDetailLimiter(), getSubModuleHandler);
router.patch("/submodules/:sid", ...write, patchSubModuleHandler);
router.delete("/submodules/:sid", ...write, deleteSubModuleHandler);
router.get("/submodules/:sid/materials", optionalAuthenticate, courseDetailLimiter(), listMaterialsHandler);
router.post("/submodules/:sid/materials", ...write, createMaterialHandler);

// Materi
router.get("/materials/:matId", optionalAuthenticate, courseDetailLimiter(), getMaterialHandler);
router.patch("/materials/:matId", ...write, patchMaterialHandler);
router.delete("/materials/:matId", ...write, deleteMaterialHandler);
// Riwayat perubahan resmi materi (K-08) — pengelola kursus saja.
router.get("/materials/:matId/changes", ...read, listMaterialChangesHandler);

export default router;
