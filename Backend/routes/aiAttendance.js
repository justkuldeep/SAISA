import { Router } from "express";
import { parseAttendance, parseAndSave } from "../controllers/aiAttendanceController.js";
import { protect }    from "../middleware/auth.js";
import { authorize }  from "../middleware/rbac.js";

const router = Router();
router.use(protect);
router.use(authorize("eventfaculty", "coordinator"));

// Preview only — does NOT save
router.post("/parse", parseAttendance);

// Parse + save in one shot
router.post("/save",  parseAndSave);

export default router;
