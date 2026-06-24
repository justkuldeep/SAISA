/**
 * reportWorker — Feature 4: async CSV report generation.
 *
 * A ReportJob is enqueued by the controller; this worker drains it:
 *   queued → running → (completed | failed)
 *
 * It aggregates the precomputed AttendanceSummary (no live attendance scan) for
 * every student in the scope (group or section) and writes a CSV to disk. The
 * job's fileUrl points at the download route.
 *
 * Columns: Enrollment, Name, Overall %, Class %, Activity %,
 *          <Subject> Theory %, <Subject> Lab % (per subject), Defaulter.
 */

import fs from "fs";
import path from "path";
import ReportJob from "../models/ReportJob.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import User from "../models/User.js";
import StudentGroup from "../models/StudentGroup.js";
import { resolveTerm } from "../utils/term.js";

export const REPORTS_DIR = path.join(process.cwd(), "reports");

export function reportFilePath(jobId) {
  return path.join(REPORTS_DIR, `${jobId}.csv`);
}

const csvEsc = (v) => `"${String(v ?? "").replace(/"/g, '""')}"`;

async function resolveStudents(scope) {
  if (scope.groupId) {
    return User.find({ userType: "student", "student.groupId": scope.groupId })
      .select("name enrollmentNumber student.groupId student.enrollmentNumber")
      .lean();
  }
  if (scope.sectionId) {
    const groups = await StudentGroup.find({ sectionId: scope.sectionId })
      .select("_id")
      .lean();
    const groupIds = groups.map((g) => g._id);
    return User.find({ userType: "student", "student.groupId": { $in: groupIds } })
      .select("name enrollmentNumber student.groupId student.enrollmentNumber")
      .lean();
  }
  return [];
}

/**
 * Build the CSV string for a scope/term. Exported so verify scripts can call it
 * directly without going through the queue.
 */
export async function buildReportCsv(scope, termArg) {
  const term = resolveTerm(termArg);
  const students = await resolveStudents(scope);
  const ids = students.map((s) => s._id);

  const overalls = await AttendanceSummary.find({
    term,
    scope: "overall",
    studentId: { $in: ids },
  }).lean();
  const overallByStudent = new Map(overalls.map((o) => [String(o.studentId), o]));

  const subjectDocs = await AttendanceSummary.find({
    term,
    scope: "subject",
    studentId: { $in: ids },
  })
    .populate("subjectId", "name")
    .lean();

  // studentId -> { "Subject": { theory: pct, lab: pct } }
  const perStudent = new Map();
  const subjectNames = new Set();
  for (const d of subjectDocs) {
    const name = d.subjectId?.name || "Unknown";
    subjectNames.add(name);
    const sid = String(d.studentId);
    if (!perStudent.has(sid)) perStudent.set(sid, {});
    const bag = perStudent.get(sid);
    if (!bag[name]) bag[name] = {};
    bag[name][d.component] = d.pct;
  }
  const subjects = [...subjectNames].sort();

  // Header
  const header = ["Enrollment", "Name", "Overall %", "Class %", "Activity %"];
  for (const s of subjects) header.push(`${s} Theory %`, `${s} Lab %`);
  header.push("Defaulter");

  const lines = [header.map(csvEsc).join(",")];

  // Stable row order by enrollment.
  students.sort((a, b) =>
    String(a.enrollmentNumber || a.student?.enrollmentNumber || "").localeCompare(
      String(b.enrollmentNumber || b.student?.enrollmentNumber || "")
    )
  );

  for (const stu of students) {
    const o = overallByStudent.get(String(stu._id));
    const bag = perStudent.get(String(stu._id)) || {};
    const row = [
      stu.enrollmentNumber || stu.student?.enrollmentNumber || "",
      stu.name || "",
      o?.overallPct ?? "",
      o?.classPct ?? "",
      o?.activityPct ?? "",
    ];
    for (const s of subjects) {
      row.push(bag[s]?.theory ?? "", bag[s]?.lab ?? "");
    }
    row.push(o?.isDefaulter ? "YES" : "No");
    lines.push(row.map(csvEsc).join(","));
  }

  return { csv: lines.join("\n"), rowCount: students.length };
}

/**
 * Process a single queued job to completion. Safe to call from a route
 * (fire-and-forget) or directly from a verify script (awaited).
 */
export async function processReportJob(jobId) {
  const job = await ReportJob.findById(jobId);
  if (!job) return null;
  if (job.status === "completed") return job;

  job.status = "running";
  await job.save();

  try {
    const { csv, rowCount } = await buildReportCsv(
      { groupId: job.scope.groupId, sectionId: job.scope.sectionId },
      job.scope.term
    );

    fs.mkdirSync(REPORTS_DIR, { recursive: true });
    fs.writeFileSync(reportFilePath(job._id), csv, "utf8");

    job.status = "completed";
    job.rowCount = rowCount;
    job.fileUrl = `/api/reports/${job._id}/download`;
    job.completedAt = new Date();
    await job.save();
  } catch (err) {
    job.status = "failed";
    job.error = err.message;
    await job.save();
  }
  return job;
}
