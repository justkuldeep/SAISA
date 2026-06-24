/**
 * Correction (Attendance Issue Solver) routes — Feature 1.
 *
 *   POST   /api/corrections              student         → raise a correction
 *   GET    /api/corrections/mine         student         → own requests
 *   GET    /api/corrections/inbox        faculty/coord   → assigned inbox
 *   PATCH  /api/corrections/:id/approve  canReviewRequest
 *   PATCH  /api/corrections/:id/reject   canReviewRequest
 *
 * The per-request canReviewRequest guard lives in the controller (it needs the
 * resource); the route-level requireRole is a coarse pre-filter.
 */

import { Router } from "express";
import {
  createCorrection,
  getInbox,
  getMyCorrections,
  approveCorrection,
  rejectCorrection,
} from "../controllers/correctionController.js";
import { protect } from "../middleware/auth.js";
import { requireRole, loadRoles } from "../middleware/rbac.js";

const router = Router();

router.use(protect, loadRoles);

// Student
router.post("/", requireRole("student"), createCorrection);
router.get("/mine", requireRole("student"), getMyCorrections);

// Faculty / coordinator
router.get("/inbox", requireRole("faculty", "class_coordinator"), getInbox);
router.patch("/:id/approve", requireRole("faculty", "class_coordinator"), approveCorrection);
router.patch("/:id/reject", requireRole("faculty", "class_coordinator"), rejectCorrection);

export default router;
