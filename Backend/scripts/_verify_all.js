/**
 * _verify_all.js — end-to-end verification of RBAC + Features 1–5.
 *
 * Drives the REAL controllers/services against the live DB using mock req/res
 * objects (so routes' middleware contracts and controller logic are exercised
 * without spinning an HTTP server). Writes a PASS/FAIL report to
 * scripts/_verify_all_out.txt (PowerShell swallows stdout).
 *
 * Prereqs (run once, in order):
 *   APPLY=YES node scripts/backfill_summaries.js
 *   APPLY=YES PARENTS=YES node scripts/backfill_summaries.js   # (or with PARENTS)
 *   APPLY=YES node scripts/seed_demo_scenarios.js
 *
 *   node scripts/_verify_all.js
 */

import "dotenv/config";
import fs from "fs";
import mongoose from "mongoose";

import User from "../models/User.js";
import RoleAssignment from "../models/RoleAssignment.js";
import StudentGroup from "../models/StudentGroup.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import CorrectionRequest from "../models/CorrectionRequest.js";
import DailyAttendance from "../models/DailyAttendance.js";
import Session from "../models/Session.js";
import ReportJob from "../models/ReportJob.js";
import Notification from "../models/Notification.js";

import { CURRENT_TERM } from "../utils/term.js";
import {
  canReviewRequest,
  getEffectiveRoles,
} from "../services/rbacService.js";
import {
  bumpDaily,
  consecutiveToReach75,
  canMissWhileAbove75,
} from "../services/summaryService.js";
import { detectStudentAnomalies } from "../services/anomalyDetectionService.js";
import { processReportJob, reportFilePath } from "../services/reportWorker.js";
import {
  generateParentDefaulterMessages,
  deliverPendingParentMessages,
} from "../services/notificationService.js";

import {
  createCorrection,
  getInbox,
  approveCorrection,
} from "../controllers/correctionController.js";
import { getThreshold } from "../controllers/insightsController.js";

const TERM = CURRENT_TERM;
const out = [];
const log = (...a) =>
  out.push(a.map((x) => (typeof x === "string" ? x : JSON.stringify(x))).join(" "));
let passed = 0;
let failed = 0;
const check = (name, cond, detail = "") => {
  (cond ? passed++ : failed++);
  log(`${cond ? "PASS" : "FAIL"}  ${name}${detail ? "  — " + detail : ""}`);
};

// Minimal Express-like req/res doubles.
function mkRes() {
  return {
    statusCode: null,
    body: null,
    status(c) {
      this.statusCode = c;
      return this;
    },
    json(o) {
      this.body = o;
      return this;
    },
    setHeader() {},
    send(o) {
      this.body = o;
      return this;
    },
  };
}
async function run(handler, req) {
  const res = mkRes();
  let err = null;
  await handler(req, res, (e) => (err = e));
  if (err) throw err;
  return res;
}
const mkReq = (user, { body = {}, params = {}, query = {} } = {}) => ({
  user,
  body,
  params,
  query,
  ip: "127.0.0.1",
  app: { get: () => null },
});

async function main() {
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 5000 });
  log(`SAISA verify — term=${TERM}\n`);

  // ── Actors ──────────────────────────────────────────────────────────────────
  const sukrati = await User.findOne({ email: "sukrati.agrawal@iist.com" });
  const sheetal = await User.findOne({ email: "sheetal.mandaloi@iist.com" });
  const group1 = await StudentGroup.findOne({ label: /Group 1/ }).lean();
  const group2 = await StudentGroup.findOne({ label: /Group 2/ }).lean();
  const kuldeep = await User.findOne({ enrollmentNumber: "0818CL231037" }); // defaulter, G1
  const aaradhya = await User.findOne({ enrollmentNumber: "0818CL231001" }); // anomaly, G1
  const adarsh = await User.findOne({ enrollmentNumber: "0818CL231002" }); // correction subject, G1
  const plainFaculty = await User.findOne({ role: "eventfaculty" });

  check("actors resolved",
    !!(sukrati && sheetal && group1 && group2 && kuldeep && aaradhya && adarsh),
    `sukrati=${!!sukrati} sheetal=${!!sheetal} kuldeep=${!!kuldeep} adarsh=${!!adarsh} faculty=${!!plainFaculty}`);

  // ═══ 0. RBAC ═══════════════════════════════════════════════════════════════
  log("\n== RBAC ==");
  const sukratiRoles = await getEffectiveRoles(sukrati);
  check("Sukrati has class_coordinator(group) role",
    sukratiRoles.some((r) => r.role === "class_coordinator" && r.scope?.type === "group"));

  // A pending request by a Group-1 student (adarsh) assigned to Sukrati.
  const probeReq = { studentId: adarsh._id, requestType: "daily", assignedTo: sukrati._id };
  check("canReviewRequest: Sukrati CAN review her Group-1 student",
    await canReviewRequest(sukrati, probeReq));
  check("canReviewRequest: Sheetal CANNOT review a Group-1 student (other group)",
    !(await canReviewRequest(sheetal, { studentId: adarsh._id, requestType: "daily" })));
  if (plainFaculty) {
    check("canReviewRequest: non-coordinator faculty rejected",
      !(await canReviewRequest(plainFaculty, { studentId: adarsh._id, requestType: "daily" })));
  }

  // ═══ 1. Summary service ════════════════════════════════════════════════════
  log("\n== Summary maintenance ==");
  // Use a subject summary belonging to a Group-2 student to avoid touching the
  // demo-scenario students; assert one bump updates subject + overall together.
  const probeStudent = await User.findOne({
    "student.groupId": group2._id,
    userType: "student",
  }).lean();
  const subjSummary = await AttendanceSummary.findOne({
    studentId: probeStudent._id,
    term: TERM,
    scope: "subject",
  }).lean();
  if (subjSummary) {
    const beforeHeld = subjSummary.held;
    const overallBefore = await AttendanceSummary.findOne({
      studentId: probeStudent._id, term: TERM, scope: "overall",
    }).lean();
    await bumpDaily({
      studentId: probeStudent._id,
      subjectId: subjSummary.subjectId,
      component: subjSummary.component,
      present: true,
      term: TERM,
    });
    const afterSubj = await AttendanceSummary.findOne({ _id: subjSummary._id }).lean();
    const overallAfter = await AttendanceSummary.findOne({
      studentId: probeStudent._id, term: TERM, scope: "overall",
    }).lean();
    check("bumpDaily increments subject held by 1",
      afterSubj.held === beforeHeld + 1, `${beforeHeld} -> ${afterSubj.held}`);
    check("bumpDaily rolls up overall classHeld in the same call",
      overallAfter.classHeld === (overallBefore?.classHeld ?? 0) + 1,
      `${overallBefore?.classHeld} -> ${overallAfter.classHeld}`);
  } else {
    check("summary probe found a subject summary", false);
  }

  // ═══ 2. Feature 1 — Issue Solver ═══════════════════════════════════════════
  log("\n== Feature 1: Issue Solver ==");
  // Clean prior runs for adarsh so create() is deterministic.
  await CorrectionRequest.deleteMany({ studentId: adarsh._id, requestType: "daily" });
  const adarshSubj = await AttendanceSummary.findOne({
    studentId: adarsh._id, term: TERM, scope: "subject", component: "theory",
  }).lean();

  const body = {
    requestType: "daily",
    subjectId: adarshSubj.subjectId,
    component: "theory",
    attendanceDate: new Date("2025-09-01"),
    reason: "Present but marked absent.",
  };
  const createRes = await run(createCorrection, mkReq(adarsh, { body }));
  check("create correction → 201", createRes.statusCode === 201, `status=${createRes.statusCode}`);
  const reqId = createRes.body?.data?.request?._id;
  check("correction assignedTo = Group-1 coordinator (Sukrati)",
    String(createRes.body?.data?.assignedTo) === String(sukrati._id));

  // Duplicate guard.
  const dupRes = await run(createCorrection, mkReq(adarsh, { body }));
  check("duplicate correction blocked → 409", dupRes.statusCode === 409, `status=${dupRes.statusCode}`);

  // Inbox shows it for Sukrati.
  const inboxRes = await run(getInbox, mkReq(sukrati, { query: { status: "pending" } }));
  const inboxHasIt = (inboxRes.body?.data?.requests || []).some(
    (r) => String(r._id) === String(reqId)
  );
  check("Sukrati inbox contains the request", inboxHasIt);

  // Sheetal (wrong coordinator) cannot approve → 403.
  const wrongApprove = await run(approveCorrection, mkReq(sheetal, { params: { id: reqId } }));
  check("Sheetal approve → 403", wrongApprove.statusCode === 403, `status=${wrongApprove.statusCode}`);

  // Sukrati approves → creates exactly one DailyAttendance(source:correction) + bumps summary.
  const heldBefore = adarshSubj.held;
  const apRes = await run(approveCorrection, mkReq(sukrati, {
    params: { id: reqId }, body: { facultyNote: "Verified on register." },
  }));
  check("Sukrati approve → 200", apRes.statusCode === 200, `status=${apRes.statusCode}`);
  const rows = await DailyAttendance.find({
    studentId: adarsh._id, source: "correction", correctionRequestId: reqId,
  }).lean();
  check("approve created exactly one correction attendance row", rows.length === 1, `rows=${rows.length}`);
  const afterApproveSubj = await AttendanceSummary.findOne({ _id: adarshSubj._id }).lean();
  check("approve bumped subject summary held by 1",
    afterApproveSubj.held === heldBefore + 1, `${heldBefore} -> ${afterApproveSubj.held}`);
  const reReq = await CorrectionRequest.findById(reqId).lean();
  check("request marked approved + facultyNote saved",
    reReq.status === "approved" && reReq.facultyNote.includes("register"));

  // Re-approve blocked.
  const reApprove = await run(approveCorrection, mkReq(sukrati, { params: { id: reqId } }));
  check("re-approve blocked → 409", reApprove.statusCode === 409, `status=${reApprove.statusCode}`);

  // ═══ 3. Feature 2 — Threshold Tracker ══════════════════════════════════════
  log("\n== Feature 2: Threshold Tracker ==");
  const thRes = await run(getThreshold, mkReq(kuldeep, { params: { studentId: String(kuldeep._id) } }));
  check("threshold self-read → 200", thRes.statusCode === 200);
  const thSubjects = thRes.body?.data?.subjects || [];
  const sample = thSubjects[0];
  check("threshold values match manual recompute",
    sample &&
      sample.mustAttend === consecutiveToReach75(sample.held, sample.attended) &&
      sample.canMiss === canMissWhileAbove75(sample.held, sample.attended),
    sample ? `subj ${sample.attended}/${sample.held} mustAttend=${sample.mustAttend} canMiss=${sample.canMiss}` : "no subjects");
  check("Kuldeep flagged defaulter in threshold overall",
    thRes.body?.data?.overall?.isDefaulter === true,
    `classPct=${thRes.body?.data?.overall?.classPct}`);
  // Coordinator can read her student; a foreign coordinator cannot.
  const thByCoord = await run(getThreshold, mkReq(sukrati, { params: { studentId: String(kuldeep._id) } }));
  check("Sukrati can read her student's threshold → 200", thByCoord.statusCode === 200);
  // Threshold READ is a faculty-wide grant (coordinators hold faculty/global per
  // seed); the coordinator-of-group restriction is enforced on the WRITE path
  // (Feature 1 corrections, asserted above). A pure student is blocked from
  // reading another student's threshold.
  const thByOtherStudent = await run(
    getThreshold,
    mkReq(adarsh, { params: { studentId: String(kuldeep._id) } })
  );
  check("a student is blocked from another student's threshold → 403",
    thByOtherStudent.statusCode === 403, `status=${thByOtherStudent.statusCode}`);

  // ═══ 4. Feature 3 — Anomaly Detection ══════════════════════════════════════
  log("\n== Feature 3: Anomaly Detection ==");
  const anomalies = await detectStudentAnomalies({ groupId: group1._id, term: TERM });
  const ids = anomalies.map((a) => String(a.student._id));
  check("known anomaly student (Aaradhya) appears", ids.includes(String(aaradhya._id)),
    `found ${anomalies.length} anomalies`);
  check("normal student (Adarsh) is NOT flagged anomaly", !ids.includes(String(adarsh._id)));

  // ═══ 5. Feature 4 — CSV Report ═════════════════════════════════════════════
  log("\n== Feature 4: CSV Report ==");
  const job = await ReportJob.create({
    requestedBy: sukrati._id,
    scope: { groupId: group1._id, sectionId: null, term: TERM },
    status: "queued",
  });
  await processReportJob(job._id);
  const doneJob = await ReportJob.findById(job._id).lean();
  check("report job completed", doneJob.status === "completed", `status=${doneJob.status} error=${doneJob.error}`);
  check("report row count = 40 (Group 1)", doneJob.rowCount === 40, `rows=${doneJob.rowCount}`);
  const fp = reportFilePath(job._id);
  const fileOk = fs.existsSync(fp);
  check("report CSV file written", fileOk, fp);
  if (fileOk) {
    const csv = fs.readFileSync(fp, "utf8");
    const header = csv.split("\n")[0];
    check("CSV header has per-subject Theory/Lab + Defaulter columns",
      header.includes("Theory %") && header.includes("Lab %") && header.includes("Defaulter"));
    const kuldeepLine = csv.split("\n").find((l) => l.includes("0818CL231037"));
    check("defaulter (Kuldeep) row marked YES", !!kuldeepLine && kuldeepLine.includes('"YES"'));
  }

  // ═══ 6. Feature 5 — Parent Messages ════════════════════════════════════════
  log("\n== Feature 5: Parent Messages ==");
  // Clean prior parent notifications for a deterministic generate.
  await Notification.deleteMany({ audience: "parent", recipient: kuldeep._id });
  const gen1 = await generateParentDefaulterMessages({ term: TERM });
  check("parent-message generation created >=1 pending", gen1.created >= 1,
    `created=${gen1.created} skipped=${gen1.skipped} total=${gen1.total}`);
  const kNotif = await Notification.findOne({
    audience: "parent", recipient: kuldeep._id,
  }).lean();
  const kFirst = (kuldeep.name || "").trim().split(/\s+/)[0];
  check("Kuldeep parent notification exists, pending, with name + % payload",
    !!kNotif && kNotif.deliveryStatus === "pending" &&
      kNotif.message.toUpperCase().includes(kFirst.toUpperCase()) &&
      /\d+(\.\d+)?%/.test(kNotif.message),
    kNotif ? `channel=${kNotif.channel} status=${kNotif.deliveryStatus} msg="${kNotif.message.slice(0, 70)}"` : "missing");
  check("parent notification carries guardian contact",
    !!kNotif?.parentContact?.phone || !!kNotif?.parentContact?.email,
    kNotif ? `${kNotif.parentContact?.phone || kNotif.parentContact?.email}` : "");

  // Idempotent re-run skips.
  const gen2 = await generateParentDefaulterMessages({ term: TERM });
  check("re-generate is idempotent (no new for same defaulters)",
    gen2.created === 0, `created=${gen2.created} skipped=${gen2.skipped}`);

  // Delivery drains pending.
  const del = await deliverPendingParentMessages({});
  check("delivery marked messages sent", del.sent >= 1, `sent=${del.sent} failed=${del.failed}`);
  const kNotif2 = await Notification.findById(kNotif?._id).lean();
  check("Kuldeep notification now sent", kNotif2?.deliveryStatus === "sent");

  // ── Summary ─────────────────────────────────────────────────────────────────
  log(`\n════════════════════════════════════════`);
  log(`RESULT: ${passed} passed, ${failed} failed`);
  log(`════════════════════════════════════════`);

  await mongoose.disconnect();
  fs.writeFileSync("scripts/_verify_all_out.txt", out.join("\n"), "utf8");
}

main().catch((e) => {
  fs.writeFileSync(
    "scripts/_verify_all_out.txt",
    out.join("\n") + "\n\nFATAL: " + e.stack,
    "utf8"
  );
  process.exit(1);
});
