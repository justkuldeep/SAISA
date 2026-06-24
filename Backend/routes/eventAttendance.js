import { Router } from "express";
import multer from "multer";
import {
  getMyActivityAttendance,
  submitVerificationRequest,
  getVerificationRequests,
  approveVerificationRequest,
  rejectVerificationRequest,
  markEventAttendanceManual,
  uploadExcelAttendance,
  getEventAttendance,
  getCoordinatorActivityOverview,
} from "../controllers/eventAttendanceController.js";
import { protect } from "../middleware/auth.js";
import { authorize } from "../middleware/rbac.js";

const router = Router();
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 5 * 1024 * 1024 } });

router.use(protect);

// Student
router.get("/my", authorize("student"), getMyActivityAttendance);
router.post("/verify-request", authorize("student"), submitVerificationRequest);

// Faculty
router.get("/verification-requests", authorize("eventfaculty"), getVerificationRequests);
router.put("/verification-requests/:id/approve", authorize("eventfaculty"), approveVerificationRequest);
router.put("/verification-requests/:id/reject", authorize("eventfaculty"), rejectVerificationRequest);
router.post("/mark", authorize("eventfaculty"), markEventAttendanceManual);
router.post(
  "/upload-excel",
  authorize("eventfaculty"),
  upload.single("file"),
  uploadExcelAttendance
);

// Faculty + Coordinator
router.get("/event/:eventId", authorize("eventfaculty", "coordinator"), getEventAttendance);

// Coordinator + eventfaculty (dual-role)
router.get("/coordinator/overview", authorize("coordinator", "eventfaculty"), getCoordinatorActivityOverview);

export default router;
