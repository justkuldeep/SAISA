/**
 * seed_aiml_sem6_coordinators.js
 *
 * SCOPED migration — touches ONLY AIML / Semester 6 data. Leaves every other
 * branch/semester untouched.
 *
 * Creates:
 *   - Section  B1 (AIML, sem 6)
 *   - StudentGroup "AIML S6 - Group 1"  coordinated by Sukrati Agrawal
 *       (enrollment 0818CL231001 .. 0818CL231039)
 *   - StudentGroup "AIML S6 - Group 2"  coordinated by Sheetal Mandaloi
 *       (enrollment 0818CL231040 .. 0818CL231078)
 *   - RoleAssignments:
 *       coordinators -> faculty(global) + class_coordinator(group)
 *       students     -> student(global)
 *   - Assigns each in-range AIML/sem6 student to their group (student.groupId).
 *
 * Coordinators are matched by EXACT email to avoid name collisions (there is an
 * unrelated student "SHEETAL KHEDIA").
 *
 * SAFETY: dry-run by default; writes only when APPLY=YES. Idempotent. Never
 * deletes. Writes a human-readable report to scripts/_seed_aiml_out.txt.
 *
 *   node scripts/seed_aiml_sem6_coordinators.js              # preview
 *   APPLY=YES node scripts/seed_aiml_sem6_coordinators.js    # write
 */

import "dotenv/config";
import fs from "fs";
import mongoose from "mongoose";

import User from "../models/User.js";
import Section from "../models/Section.js";
import StudentGroup from "../models/StudentGroup.js";
import RoleAssignment from "../models/RoleAssignment.js";

const APPLY = process.env.APPLY === "YES";
const lines = [];
const log = (...a) =>
  lines.push(a.map((x) => (typeof x === "string" ? x : JSON.stringify(x))).join(" "));
const plan = (...a) => log(APPLY ? "[APPLY]" : "[DRY ]", ...a);

const BRANCH = "AIML";
const SEMESTER = 6;
const ADMISSION_YEAR = 2023;
const SECTION_CODE = "B1";

const GROUPS = [
  {
    label: "AIML S6 - Group 1",
    coordinatorEmail: "sukrati.agrawal@iist.com",
    range: { from: "0818CL231001", to: "0818CL231039" },
  },
  {
    label: "AIML S6 - Group 2",
    coordinatorEmail: "sheetal.mandaloi@iist.com",
    range: { from: "0818CL231040", to: "0818CL231078" },
  },
];

const isAimlSem6 = (s) => {
  const dept = (s.department || "").toUpperCase();
  const sem = s.semester ?? s.student?.currentSemester;
  return (dept.includes("AIML") || dept.includes("AI & ML") || dept.includes("AI&ML")) && sem === SEMESTER;
};
const inRange = (e, r) => e && e >= r.from && e <= r.to;

async function ensureRoleAssignment(userId, role, scope) {
  const q = {
    userId,
    role,
    "scope.type": scope.type,
    "scope.sectionId": scope.sectionId ?? null,
    "scope.groupId": scope.groupId ?? null,
    "scope.subjectId": scope.subjectId ?? null,
  };
  if (await RoleAssignment.findOne(q)) return false;
  plan(`  RoleAssignment user=${userId} role=${role} scope=${scope.type}`);
  if (APPLY) await RoleAssignment.create({ userId, role, scope });
  return true;
}

async function main() {
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 5000 });
  log(`Mode: ${APPLY ? "APPLY (writing)" : "DRY RUN (no writes)"}`);

  // ── Section ────────────────────────────────────────────────────────────
  let section = await Section.findOne({ code: SECTION_CODE });
  if (!section) {
    plan(`create Section ${SECTION_CODE} (${BRANCH}, sem ${SEMESTER})`);
    section = APPLY
      ? await Section.create({ code: SECTION_CODE, branch: BRANCH, admissionYear: ADMISSION_YEAR, currentSemester: SEMESTER })
      : { _id: new mongoose.Types.ObjectId(), code: SECTION_CODE };
  } else {
    log(`Section ${SECTION_CODE} already exists (${section._id})`);
  }

  // ── Coordinators + Groups ────────────────────────────────────────────────
  const resolvedGroups = [];
  for (const g of GROUPS) {
    const coord = await User.findOne({ email: g.coordinatorEmail });
    if (!coord) {
      log(`! Coordinator ${g.coordinatorEmail} NOT FOUND — skipping group "${g.label}"`);
      continue;
    }

    // userType backfill for the coordinator (non-destructive; keeps legacy role).
    if (!coord.userType) {
      plan(`coordinator ${coord.email} -> userType=faculty`);
      if (APPLY) await User.updateOne({ _id: coord._id }, { $set: { userType: "faculty" } });
    }

    let group = await StudentGroup.findOne({ sectionId: section._id, label: g.label });
    if (!group) {
      plan(`create StudentGroup "${g.label}" coord=${coord.name} [${g.range.from}-${g.range.to}]`);
      group = APPLY
        ? await StudentGroup.create({
            sectionId: section._id,
            label: g.label,
            coordinatorId: coord._id,
            rollRangeHint: g.range,
          })
        : { _id: new mongoose.Types.ObjectId(), label: g.label };
    } else {
      log(`StudentGroup "${g.label}" already exists (${group._id})`);
      if (APPLY && String(group.coordinatorId) !== String(coord._id)) {
        plan(`  update coordinatorId of "${g.label}" -> ${coord.name}`);
        await StudentGroup.updateOne({ _id: group._id }, { $set: { coordinatorId: coord._id } });
      }
    }

    // Coordinator role grants
    await ensureRoleAssignment(coord._id, "faculty", { type: "global" });
    await ensureRoleAssignment(coord._id, "class_coordinator", { type: "group", groupId: group._id });

    resolvedGroups.push({ ...g, groupId: group._id, coordName: coord.name });
  }

  // ── Students ─────────────────────────────────────────────────────────────
  const allStudents = await User.find({ role: "student" })
    .select("name email role enrollmentNumber department semester student")
    .lean();
  const cohort = allStudents.filter(isAimlSem6);
  log(`\nAIML sem${SEMESTER} cohort: ${cohort.length} students`);

  const counts = { g1: 0, g2: 0, unmatched: 0 };
  const unmatched = [];

  for (const s of cohort) {
    const enroll = s.enrollmentNumber || s.student?.enrollmentNumber;
    const target = resolvedGroups.find((g) => inRange(enroll, g.range));
    if (!target) {
      counts.unmatched++;
      unmatched.push(`${enroll || "(no enroll)"}  ${s.name}`);
      continue;
    }
    counts[target.label.includes("Group 1") ? "g1" : "g2"]++;

    const set = {
      userType: "student",
      "student.enrollmentNumber": enroll,
      "student.groupId": target.groupId,
      "student.admissionYear": ADMISSION_YEAR,
      "student.currentSemester": SEMESTER,
    };
    plan(`student ${enroll} (${s.name}) -> ${target.label} / ${target.coordName}`);
    if (APPLY) {
      await User.updateOne({ _id: s._id }, { $set: set });
      await ensureRoleAssignment(s._id, "student", { type: "global" });
    }
  }

  // Refresh denormalized group member counts.
  if (APPLY) {
    for (const g of resolvedGroups) {
      const c = await User.countDocuments({ "student.groupId": g.groupId });
      await StudentGroup.updateOne({ _id: g.groupId }, { $set: { memberCount: c } });
    }
  }

  log("\n── Summary ───────────────────────────────────────────────────");
  log(`Group 1 (Sukrati): ${counts.g1} students`);
  log(`Group 2 (Sheetal): ${counts.g2} students`);
  log(`Unmatched (outside ranges — left ungrouped): ${counts.unmatched}`);
  if (unmatched.length) log("Unmatched list:\n  " + unmatched.join("\n  "));
  log(`\n${APPLY ? "APPLIED." : "DRY RUN complete. Re-run with APPLY=YES to write."}`);

  await mongoose.disconnect();
  fs.writeFileSync("scripts/_seed_aiml_out.txt", lines.join("\n"), "utf8");
}

main().catch((e) => {
  fs.writeFileSync("scripts/_seed_aiml_out.txt", "ERROR: " + e.stack, "utf8");
  process.exit(1);
});
