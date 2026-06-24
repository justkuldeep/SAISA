import { Router } from "express";
import {
  createEvent,
  getAllEvents,
  getEventById,
  updateEvent,
  registerForEvent,
  markEventAttendance,
  getMyEvents,
} from "../controllers/eventController.js";
import { protect } from "../middleware/auth.js";
import { authorize } from "../middleware/rbac.js";

const router = Router();

router.use(protect);

router.get("/", getAllEvents);
router.post("/", authorize("eventfaculty"), createEvent);
router.get("/my", authorize("eventfaculty"), getMyEvents);
router.get("/:id", getEventById);
router.put("/:id", authorize("eventfaculty"), updateEvent);
router.post("/:id/register", authorize("student"), registerForEvent);
router.post("/:id/attendance", authorize("eventfaculty"), markEventAttendance);

export default router;
