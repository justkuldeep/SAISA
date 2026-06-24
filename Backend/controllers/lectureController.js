/**
 * Lecture Attendance Controller
 *
 * Routes (all protected + require eventfaculty/coordinator):
 *   GET  /api/lecture/students?semester=6&branch=AIML
 *   GET  /api/lecture/branches?semester=6
 *   GET  /api/lecture/my-subject?semester=6&branch=AIML   ← auto-fill subject
 *   GET  /api/lecture/subject-list?semester=6&branch=AIML  ← suggestion list
 *   GET  /api/lecture/session?subject=&classType=&date=&semester=
 *   POST /api/lecture/session
 *   GET  /api/lecture/history
 *   GET  /api/lecture/subjects
 */

import Attendance     from "../models/Attendance.js";
import User           from "../models/User.js";
import Notification   from "../models/Notification.js";
import FacultySubject from "../models/FacultySubject.js";
import asyncHandler   from "../utils/asyncHandler.js";
import { successResponse, errorResponse } from "../utils/response.js";

// ── Branch → enrollment number pattern ───────────────────────────────────────

const BRANCH_ENROLL_MAP = {
  AIML: ["AL", "CL"],
  CS:   ["CS"],
  DS:   ["CD"],
  EC:   ["EC"],
  IT:   ["IT"],
};

function getBranchFromEnrollment(enrollmentNumber) {
  if (!enrollmentNumber) return null;
  const e = enrollmentNumber.toUpperCase();
  if (e.includes("CL") || e.includes("AL")) return "AIML";
  if (e.includes("CS")) return "CS";
  if (e.includes("CD")) return "DS";
  if (e.includes("EC")) return "EC";
  if (e.includes("IT")) return "IT";
  return null;
}

// ── Predefined subject suggestions (fallback when no DB assignment) ───────────

const SUBJECT_LIST = {
  6: {
    AIML: [
      "Cloud Computing",
      "Computer Network",
      "Minor Project",
      "Theory of Computation",
      "Image and Video Processing",
      "Machine Learning",
      "Deep Learning",
      "Natural Language Processing",
      "Big Data Analytics",
      "Professional Elective",
      "Open Elective",
    ],
    CS:  ["Compiler Design", "Computer Networks", "Software Engineering", "Information Security", "Minor Project"],
    DS:  ["Data Warehousing & Mining", "Distributed Systems", "NoSQL Databases", "Business Intelligence", "Minor Project"],
    EC:  ["VLSI Design", "Digital Communication", "Embedded Systems", "Signal Processing", "Minor Project"],
    IT:  ["Web Technologies", "Mobile Computing", "Information Security", "ERP Systems", "Minor Project"],
  },
  5: {
    AIML: ["Artificial Intelligence", "Database Management Systems", "Computer Graphics", "Software Testing"],
    CS:   ["Theory of Computation", "Operating Systems", "Computer Architecture", "Data Mining"],
  },
};

// ── GET /api/lecture/students ─────────────────────────────────────────────────

export const getStudentsForSemester = asyncHandler(async (req, res) => {
  const { semester, branch } = req.query;
  if (!semester) return errorResponse(res, 400, "semester is required.");

  const filter = { role: "student", isActive: true, semester: Number(semester) };

  if (branch && BRANCH_ENROLL_MAP[branch.toUpperCase()]) {
    const codes = BRANCH_ENROLL_MAP[branch.toUpperCase()];
    filter.enrollmentNumber = {
      $regex:   codes.map((c) => `(${c})`).join("|"),
      $options: "i",
    };
  }

  const students = await User.find(filter)
    .select("_id name enrollmentNumber department")
    .sort({ enrollmentNumber: 1, name: 1 })
    .lean();

  const enriched = students.map((s, i) => ({
    ...s,
    branch:      getBranchFromEnrollment(s.enrollmentNumber),
    serialIndex: i + 1,
  }));

  return successResponse(res, 200, "Students fetched.", { students: enriched });
});

// ── GET /api/lecture/branches ─────────────────────────────────────────────────

export const getBranches = asyncHandler(async (req, res) => {
  const { semester } = req.query;
  const filter = { role: "student", isActive: true };
  if (semester) filter.semester = Number(semester);

  const students = await User.find(filter).select("enrollmentNumber").lean();

  const branchCounts = {};
  for (const s of students) {
    const b = getBranchFromEnrollment(s.enrollmentNumber);
    if (b) branchCounts[b] = (branchCounts[b] || 0) + 1;
  }

  const branches = Object.entries(branchCounts)
    .map(([name, count]) => ({ name, count }))
    .sort((a, b) => a.name.localeCompare(b.name));

  return successResponse(res, 200, "Branches fetched.", { branches });
});

// ── GET /api/lecture/my-subject ───────────────────────────────────────────────
// Returns the subject(s) assigned to the logged-in faculty for semester+branch.
// Used to auto-fill and lock the subject field in the attendance form.

export const getMySubjectAssignment = asyncHandler(async (req, res) => {
  const { semester, branch } = req.query;
  if (!semester || !branch) {
    return errorResponse(res, 400, "semester and branch are required.");
  }

  const assignments = await FacultySubject.find({
    faculty:  req.user._id,
    semester: Number(semester),
    branch:   branch.toUpperCase(),
    isActive: true,
  }).lean();

  return successResponse(res, 200, "Subject assignment fetched.", {
    assignments: assignments.map((a) => ({
      subject:   a.subject,
      classType: a.classType,
      semester:  a.semester,
      branch:    a.branch,
    })),
    hasAssignment: assignments.length > 0,
  });
});

// ── GET /api/lecture/subject-list ─────────────────────────────────────────────
// Returns predefined subject suggestions for a semester+branch (fallback list).

export const getSubjectList = asyncHandler(async (req, res) => {
  const { semester, branch } = req.query;

  const semKey    = semester ? Number(semester) : null;
  const branchKey = branch?.toUpperCase();

  let subjects = [];

  if (semKey && branchKey && SUBJECT_LIST[semKey]?.[branchKey]) {
    subjects = SUBJECT_LIST[semKey][branchKey];
  } else if (semKey && SUBJECT_LIST[semKey]) {
    const all = new Set();
    Object.values(SUBJECT_LIST[semKey]).forEach((list) =>
      list.forEach((s) => all.add(s))
    );
    subjects = [...all].sort();
  }

  return successResponse(res, 200, "Subject list fetched.", { subjects });
});

// ── GET /api/lecture/session ──────────────────────────────────────────────────

export const getSession = asyncHandler(async (req, res) => {
  const { subject, classType = "theory", date, semester } = req.query;
  if (!subject || !date || !semester) {
    return errorResponse(res, 400, "subject, date, and semester are required.");
  }

  const d        = new Date(date);
  const dayStart = new Date(d.setHours(0, 0, 0, 0));
  const dayEnd   = new Date(d.setHours(23, 59, 59, 999));

  const records = await Attendance.find({
    subject, classType, semester: Number(semester), type: "class",
    date: { $gte: dayStart, $lte: dayEnd },
  })
    .populate("student", "name enrollmentNumber")
    .sort({ "student.enrollmentNumber": 1 })
    .lean();

  const ownSession = records.some(
    (r) => r.markedBy?.toString() === req.user._id.toString()
  );

  return successResponse(res, 200, "Session fetched.", {
    records, alreadyMarked: records.length > 0, ownSession,
    date, subject, classType, semester: Number(semester),
  });
});

// ── POST /api/lecture/session ─────────────────────────────────────────────────

export const saveSession = asyncHandler(async (req, res) => {
  const { subject, classType = "theory", date, semester, records } = req.body;

  if (!subject || !date || !semester) {
    return errorResponse(res, 400, "subject, date, and semester are required.");
  }
  if (!Array.isArray(records) || records.length === 0) {
    return errorResponse(res, 400, "records array is required.");
  }

  const attendanceDate = new Date(date);
  const dayStart = new Date(new Date(date).setHours(0, 0, 0, 0));
  const dayEnd   = new Date(new Date(date).setHours(23, 59, 59, 999));

  const conflict = await Attendance.findOne({
    subject, classType, semester: Number(semester), type: "class",
    date: { $gte: dayStart, $lte: dayEnd },
    markedBy: { $ne: req.user._id },
  }).lean();

  if (conflict) {
    return errorResponse(res, 409, "This session was already marked by another faculty member.");
  }

  await Attendance.deleteMany({
    subject, classType, semester: Number(semester), type: "class",
    date: { $gte: dayStart, $lte: dayEnd },
    markedBy: req.user._id,
  });

  const io            = req.app.get("io");
  const saved         = [];
  const notifications = [];

  for (const rec of records) {
    const { studentId, status = "present", remarks = "" } = rec;
    const student = await User.findOne({ _id: studentId, role: "student" })
      .select("_id semester name").lean();
    if (!student) continue;

    const att = new Attendance({
      student: studentId, markedBy: req.user._id, type: "class",
      subject, classType, date: attendanceDate,
      status, semester: Number(semester), remarks: remarks || "",
    });
    await att.save();
    saved.push(att);

    if (status === "absent" || status === "late") {
      notifications.push({
        recipient: studentId,
        title:   status === "absent" ? "Absent Marked" : "Late Marked",
        message: `You were marked ${status} in ${subject} (${classType}) on ${new Date(attendanceDate).toLocaleDateString()}.`,
        type:    "attendance",
        relatedId:    att._id,
        relatedModel: "Attendance",
      });
      if (io) {
        io.to(`student_${studentId}`).emit("attendance:new",
          { subject, classType, date: attendanceDate, status });
      }
    }
  }

  if (notifications.length > 0) await Notification.insertMany(notifications);

  if (io) {
    io.to("role_coordinator").emit("attendance:bulk_marked", {
      count: saved.length, subject, classType,
      date: attendanceDate, markedBy: req.user.name,
    });
  }

  return successResponse(res, 201, `Session saved. ${saved.length} records.`, {
    count:   saved.length,
    present: saved.filter((r) => r.status === "present").length,
    absent:  saved.filter((r) => r.status === "absent").length,
    late:    saved.filter((r) => r.status === "late").length,
  });
});

// ── GET /api/lecture/history ──────────────────────────────────────────────────

export const getLectureHistory = asyncHandler(async (req, res) => {
  const { subject, classType, semester, page = 1, limit = 20 } = req.query;

  const filter = { markedBy: req.user._id, type: "class" };
  if (subject)   filter.subject   = subject;
  if (classType) filter.classType = classType;
  if (semester)  filter.semester  = Number(semester);

  const sessions = await Attendance.aggregate([
    { $match: filter },
    {
      $group: {
        _id: {
          subject:   "$subject",
          classType: "$classType",
          date:      { $dateToString: { format: "%Y-%m-%d", date: "$date" } },
          semester:  "$semester",
        },
        total:   { $sum: 1 },
        present: { $sum: { $cond: [{ $eq: ["$status", "present"] }, 1, 0] } },
        absent:  { $sum: { $cond: [{ $eq: ["$status", "absent"] }, 1, 0] } },
        late:    { $sum: { $cond: [{ $eq: ["$status", "late"] }, 1, 0] } },
        rawDate: { $first: "$date" },
      },
    },
    { $sort: { rawDate: -1 } },
    {
      $facet: {
        data:  [{ $skip: (Number(page) - 1) * Number(limit) }, { $limit: Number(limit) }],
        total: [{ $count: "count" }],
      },
    },
  ]);

  const data  = sessions[0]?.data  || [];
  const total = sessions[0]?.total[0]?.count || 0;

  return successResponse(res, 200, "Lecture history fetched.", {
    sessions: data.map((s) => ({
      subject:    s._id.subject,
      classType:  s._id.classType,
      date:       s._id.date,
      semester:   s._id.semester,
      total:      s.total,
      present:    s.present,
      absent:     s.absent,
      late:       s.late,
      percentage: s.total > 0
        ? Math.round(((s.present + s.late) / s.total) * 100) : 0,
    })),
    pagination: { page: Number(page), limit: Number(limit), total },
  });
});

// ── GET /api/lecture/subjects ─────────────────────────────────────────────────

export const getMySubjects = asyncHandler(async (req, res) => {
  const { semester } = req.query;
  const match = { markedBy: req.user._id, type: "class" };
  if (semester) match.semester = Number(semester);

  const subjects = await Attendance.aggregate([
    { $match: match },
    { $group: { _id: { subject: "$subject", classType: "$classType", semester: "$semester" } } },
    { $project: { _id: 0, subject: "$_id.subject", classType: "$_id.classType", semester: "$_id.semester" } },
    { $sort: { subject: 1 } },
  ]);

  return successResponse(res, 200, "Subjects fetched.", { subjects });
});
