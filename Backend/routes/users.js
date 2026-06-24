import { Router } from "express";
import {
  getStudents,
  getStudentById,
  updateProfile,
} from "../controllers/userController.js";
import { protect } from "../middleware/auth.js";
import { authorize } from "../middleware/rbac.js";

const router = Router();

router.use(protect);

router.get("/students", authorize("coordinator", "eventfaculty"), getStudents);
router.get("/students/:id", authorize("coordinator", "eventfaculty"), getStudentById);
router.put("/profile", updateProfile);

export default router;
