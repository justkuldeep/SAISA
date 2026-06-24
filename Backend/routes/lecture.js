import { Router } from "express";
import {
  getStudentsForSemester,
  getBranches,
  getMySubjectAssignment,
  getSubjectList,
  getSession,
  saveSession,
  getLectureHistory,
  getMySubjects,
} from "../controllers/lectureController.js";
import { protect }   from "../middleware/auth.js";
import { authorize } from "../middleware/rbac.js";

const router = Router();
router.use(protect);
router.use(authorize("eventfaculty", "coordinator"));

router.get("/students",     getStudentsForSemester);   // ?semester=6&branch=AIML
router.get("/branches",     getBranches);              // ?semester=6
router.get("/my-subject",   getMySubjectAssignment);   // ?semester=6&branch=AIML  ← NEW
router.get("/subject-list", getSubjectList);           // ?semester=6&branch=AIML
router.get("/session",      getSession);
router.post("/session",     saveSession);
router.get("/history",      getLectureHistory);
router.get("/subjects",     getMySubjects);

export default router;
