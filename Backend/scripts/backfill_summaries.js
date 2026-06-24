/**
 * backfill_summaries.js
 *
 * Bootstraps the NEW read model from the legacy data so Features 2–5 have real
 * data to read. Touches ONLY the AIML-S6 migrated cohort (userType:"student").
 *
 * Builds:
 *   1. Subject catalog  — normalizes legacy free-text subject strings
 *      ("Cloud Computing" + "Cloud Computing Lab") into one Subject with
 *      theory/lab components (branch AIML, sem 6).
 *   2. AttendanceSummary (scope:"subject")  — held/attended/pct + threshold
 *      helpers, aggregated from legacy Attendance (type:"class").
 *   3. AttendanceSummary (scope:"overall")  — class + activity rollup, defaulter
 *      and anomaly flags, via summaryService.recomputeOverall.
 *   4. Optional: fills EMPTY student.parent contact with a deterministic demo
 *      guardian so Feature 5 (parent messages) is demonstrable. (--parents)
 *
 * Additive / non-destructive. Subjects & summaries are upserted (idempotent).
 * Dry-run by default; APPLY=YES writes. Report → scripts/_backfill_out.txt.
 *
 *   node scripts/backfill_summaries.js              # preview
 *   APPLY=YES node scripts/backfill_summaries.js    # write summaries + subjects
 *   APPLY=YES PARENTS=YES node scripts/backfill_summaries.js   # also fill parents
 */

import "dotenv/config";
import fs from "fs";
import mongoose from "mongoose";

import User from "../models/User.js";
import StudentGroup from "../models/StudentGroup.js";
import Attendance from "../models/Attendance.js";
import EventAttendance from "../models/EventAttendance.js";
import Subject from "../models/Subject.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import {
  pctOf,
  consecutiveToReach75,
  canMissWhileAbove75,
  recomputeOverall,
} from "../services/summaryService.js";
import { CURRENT_TERM } from "../utils/term.js";

const APPLY = process.env.APPLY === "YES";
const PARENTS = process.env.PARENTS === "YES";
const BRANCH = "AIML";
const SEMESTER = 6;
const TERM = CURRENT_TERM;

const out = [];
const log = (...a) =>
  out.push(a.map((x) => (typeof x === "string" ? x : JSON.stringify(x))).join(" "));
const plan = (...a) => log(APPLY ? "[APPLY]" : "[DRY ]", ...a);

// Normalize a legacy (subject, classType) into { baseName, component }.
function normalize(subject, classType) {
  const component = classType === "practical" ? "lab" : "theory";
  let baseName = (subject || "Unknown").trim();
  if (component === "lab") baseName = baseName.replace(/\s*lab\s*$/i, "").trim();
  if (!baseName) baseName = "Unknown";
  return { baseName, component };
}

function makeCode(baseName, used) {
  let code = baseName.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12) || "SUB";
  let c = code;
  let i = 1;
  while (used.has(c)) c = `${code}${i++}`.slice(0, 14);
  used.add(c);
  return c;
}

async function main() {
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 5000 });
  log(`Mode: ${APPLY ? "APPLY (writing)" : "DRY RUN"} | term=${TERM} | parents=${PARENTS}`);

  // ── Cohort ────────────────────────────────────────────────────────────────
  const cohort = await User.find({ userType: "student" })
    .select("name email enrollmentNumber student")
    .lean();
  const cohortIds = cohort.map((s) => s._id);
  log(`Cohort (userType=student): ${cohort.length}`);

  // ── 1. Subject catalog ──────────────────────────────────────────────────────
  const pairs = await Attendance.aggregate([
    { $match: { student: { $in: cohortIds }, type: "class" } },
    { $group: { _id: { subject: "$subject", classType: "$classType" } } },
  ]);

  // baseName -> Set(components)
  const subjectComponents = new Map();
  // (subject||classType) -> { baseName, component }
  const normMap = new Map();
  for (const p of pairs) {
    const { subject, classType } = p._id;
    const { baseName, component } = normalize(subject, classType);
    normMap.set(`${subject}||${classType || "theory"}`, { baseName, component });
    if (!subjectComponents.has(baseName)) subjectComponents.set(baseName, new Set());
    subjectComponents.get(baseName).add(component);
  }
  log(`\nDistinct legacy (subject,classType) pairs: ${pairs.length}`);
  log(`Normalized subjects: ${subjectComponents.size}`);

  const usedCodes = new Set();
  const subjectByName = new Map(); // baseName -> subject doc/lean
  for (const [baseName, comps] of subjectComponents) {
    const components = [...comps].map((type) => ({
      type,
      credits: 0,
      minAttendancePct: 75,
    }));
    let doc = await Subject.findOne({ name: baseName, branch: BRANCH, semester: SEMESTER });
    if (doc) {
      // Merge any newly-seen components.
      const have = new Set(doc.components.map((c) => c.type));
      const toAdd = [...comps].filter((t) => !have.has(t));
      if (toAdd.length && APPLY) {
        doc.components.push(...toAdd.map((type) => ({ type, credits: 0, minAttendancePct: 75 })));
        await doc.save();
      }
      log(`  Subject exists: ${baseName} [${[...have, ...toAdd].join("+")}]`);
    } else {
      const code = makeCode(baseName, usedCodes);
      plan(`create Subject ${code} "${baseName}" [${[...comps].join("+")}]`);
      doc = APPLY
        ? await Subject.create({ code, name: baseName, branch: BRANCH, semester: SEMESTER, components })
        : { _id: new mongoose.Types.ObjectId(), name: baseName, components };
    }
    subjectByName.set(baseName, doc);
  }

  // ── 2. Subject summaries (per student per subject-component) ─────────────────
  const classAgg = await Attendance.aggregate([
    { $match: { student: { $in: cohortIds }, type: "class" } },
    {
      $group: {
        _id: { student: "$student", subject: "$subject", classType: "$classType" },
        held: { $sum: 1 },
        attended: {
          $sum: { $cond: [{ $in: ["$status", ["present", "late"]] }, 1, 0] },
        },
      },
    },
  ]);

  const groupCache = new Map();
  async function sectionOf(groupId) {
    if (!groupId) return null;
    const k = String(groupId);
    if (groupCache.has(k)) return groupCache.get(k);
    const g = await StudentGroup.findById(groupId).select("sectionId").lean();
    const sec = g?.sectionId || null;
    groupCache.set(k, sec);
    return sec;
  }
  const studentById = new Map(cohort.map((s) => [String(s._id), s]));

  let subjectDocsWritten = 0;
  for (const row of classAgg) {
    const { student, subject, classType } = row._id;
    const norm = normMap.get(`${subject}||${classType || "theory"}`);
    if (!norm) continue;
    const subjectDoc = subjectByName.get(norm.baseName);
    if (!subjectDoc) continue;

    const stu = studentById.get(String(student));
    const groupId = stu?.student?.groupId || null;
    const sectionId = await sectionOf(groupId);

    const held = row.held;
    const attended = row.attended;
    plan(
      `summary ${stu?.enrollmentNumber || student} ${norm.baseName}/${norm.component} ${attended}/${held} (${pctOf(attended, held)}%)`
    );
    if (APPLY) {
      await AttendanceSummary.updateOne(
        {
          studentId: student,
          term: TERM,
          scope: "subject",
          subjectId: subjectDoc._id,
          component: norm.component,
        },
        {
          $set: {
            groupId,
            sectionId,
            held,
            attended,
            pct: pctOf(attended, held),
            consecutiveToReach75: consecutiveToReach75(held, attended),
            canMissWhileAbove75: canMissWhileAbove75(held, attended),
            lastComputedAt: new Date(),
          },
        },
        { upsert: true }
      );
      subjectDocsWritten++;
    }
  }
  log(`\nSubject summaries written: ${subjectDocsWritten}`);

  // ── 3. Activity counters + overall rollup ───────────────────────────────────
  const actAgg = await EventAttendance.aggregate([
    { $match: { student: { $in: cohortIds } } },
    {
      $group: {
        _id: "$student",
        total: { $sum: 1 },
        attended: { $sum: { $cond: [{ $eq: ["$status", "present"] }, 1, 0] } },
      },
    },
  ]);
  const activityByStudent = new Map(actAgg.map((a) => [String(a._id), a]));

  let overallWritten = 0;
  if (APPLY) {
    for (const stu of cohort) {
      const groupId = stu.student?.groupId || null;
      const sectionId = await sectionOf(groupId);
      const act = activityByStudent.get(String(stu._id));
      // Seed activity counters first (recomputeOverall reads them).
      await AttendanceSummary.updateOne(
        { studentId: stu._id, term: TERM, scope: "overall", subjectId: null, component: null },
        {
          $set: {
            groupId,
            sectionId,
            activityTotal: act?.total || 0,
            activityAttended: act?.attended || 0,
          },
        },
        { upsert: true }
      );
      await recomputeOverall(stu._id, TERM, { groupId, sectionId });
      overallWritten++;
    }
  }
  log(`Overall rollups written: ${overallWritten}`);

  // ── 4. Optional parent backfill (fills EMPTY contacts only) ─────────────────
  let parentsFilled = 0;
  if (PARENTS) {
    for (const stu of cohort) {
      const hasParent = stu.student?.parent?.phone;
      if (hasParent) continue;
      const enroll = stu.enrollmentNumber || stu.student?.enrollmentNumber || "";
      const digits = (enroll.match(/\d/g) || []).join("").slice(-10).padStart(10, "9");
      const firstName = (stu.name || "Student").trim().split(/\s+/)[0];
      const parent = {
        name: `Guardian of ${firstName}`,
        phone: `+91${digits}`,
        email: stu.email ? `parent.${stu.email}` : "",
      };
      plan(`parent ${enroll} -> ${parent.name} ${parent.phone}`);
      if (APPLY) {
        await User.updateOne({ _id: stu._id }, { $set: { "student.parent": parent } });
        parentsFilled++;
      }
    }
  }
  if (PARENTS) log(`Parent contacts filled: ${parentsFilled}`);

  // ── Distribution snapshot ───────────────────────────────────────────────────
  if (APPLY) {
    const overall = await AttendanceSummary.find({ term: TERM, scope: "overall" }).lean();
    const defaulters = overall.filter((o) => o.isDefaulter).length;
    const anomalies = overall.filter((o) => o.isAnomaly).length;
    log(`\n── Distribution (overall docs: ${overall.length}) ──`);
    log(`Defaulters (classPct<75): ${defaulters}`);
    log(`Anomalies (activity>80 & class<40): ${anomalies}`);
  }

  log(`\n${APPLY ? "APPLIED." : "DRY RUN complete. Re-run with APPLY=YES."}`);
  await mongoose.disconnect();
  fs.writeFileSync("scripts/_backfill_out.txt", out.join("\n"), "utf8");
}

main().catch((e) => {
  fs.writeFileSync("scripts/_backfill_out.txt", out.join("\n") + "\nERROR: " + e.stack, "utf8");
  process.exit(1);
});
