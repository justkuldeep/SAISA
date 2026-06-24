/**
 * migrate_to_rbac.js
 *
 * One-time, IDEMPOTENT migration from the legacy single-role User model to the
 * SAISA multi-role architecture:
 *
 *   1. Seed Sections (A1..B4) + 2 StudentGroups per section (the coordinator
 *      halves), using enrollment-range hints ONLY as an import seed.
 *   2. Backfill users: derive `userType`, populate the `student` sub-document
 *      from legacy top-level fields, and assign each student to a StudentGroup
 *      by matching their enrollment number against a group's rollRangeHint.
 *   3. Create RoleAssignment docs from the legacy `role`:
 *        student      -> { role:"student",  scope:global }
 *        eventfaculty -> { role:"faculty",  scope:global }
 *        coordinator  -> { role:"faculty",  scope:global }
 *                      + { role:"class_coordinator", scope:group } (best effort)
 *        admin*       -> { role:"admin",    scope:global }   (*if any exist)
 *
 * SAFETY:
 *   - DRY RUN by default. It only writes when APPLY=YES is set.
 *   - Idempotent: re-running makes no further changes (upserts + unique guards).
 *   - Never deletes. The legacy `role` field is left intact for back-compat.
 *
 * USAGE:
 *   node scripts/migrate_to_rbac.js            # dry run, prints a plan
 *   APPLY=YES node scripts/migrate_to_rbac.js  # actually writes
 */

import "dotenv/config";
import mongoose from "mongoose";

import User from "../models/User.js";
import Section from "../models/Section.js";
import StudentGroup from "../models/StudentGroup.js";
import RoleAssignment from "../models/RoleAssignment.js";

const APPLY = process.env.APPLY === "YES";
const log = (...a) => console.log(...a);
const plan = (...a) => console.log(APPLY ? "[APPLY]" : "[DRY ]", ...a);

/**
 * Classroom + coordinator-half definitions for 3rd year.
 *
 * EDIT the `groups[].range` values to match each classroom's real enrollment
 * halves before running with APPLY=YES. Ranges marked null are skipped for
 * auto group-assignment (students there must be grouped manually later).
 */
const ADMISSION_YEAR = 2023;
const CURRENT_SEMESTER = 5;

const SECTIONS = [
  { code: "A1", branch: "CSE", groups: [
    { label: "A1 - Group 1", range: { from: "0818CL231001", to: "0818CL231039" } },
    { label: "A1 - Group 2", range: { from: "0818CL231040", to: "0818CL231078" } },
  ]},
  { code: "A2", branch: "CSE",  groups: [{ label: "A2 - Group 1", range: null }, { label: "A2 - Group 2", range: null }] },
  { code: "A3", branch: "CSE",  groups: [{ label: "A3 - Group 1", range: null }, { label: "A3 - Group 2", range: null }] },
  { code: "A4", branch: "IT",   groups: [{ label: "A4 - Group 1", range: null }, { label: "A4 - Group 2", range: null }] },
  { code: "B1", branch: "AIML", groups: [{ label: "B1 - Group 1", range: null }, { label: "B1 - Group 2", range: null }] },
  { code: "B2", branch: "DS",   groups: [{ label: "B2 - Group 1", range: null }, { label: "B2 - Group 2", range: null }] },
  { code: "B3", branch: "EC",   groups: [{ label: "B3 - Group 1", range: null }, { label: "B3 - Group 2", range: null }] },
  { code: "B4", branch: "IOT",  groups: [{ label: "B4 - Group 1", range: null }, { label: "B4 - Group 2", range: null }] },
];

// Enrollment numbers compare correctly as fixed-width strings.
const inRange = (enroll, range) =>
  range && enroll && enroll >= range.from && enroll <= range.to;

/** Phase 1 — seed sections + groups (idempotent upserts). */
async function seedSectionsAndGroups() {
  log("\n── Phase 1: Sections + StudentGroups ─────────────────────────");
  const groupSeeds = []; // { groupDoc-ish, range } for phase 2

  for (const s of SECTIONS) {
    let section = await Section.findOne({ code: s.code });
    if (!section) {
      plan(`create Section ${s.code} (${s.branch})`);
      if (APPLY) {
        section = await Section.create({
          code: s.code,
          branch: s.branch,
          admissionYear: ADMISSION_YEAR,
          currentSemester: CURRENT_SEMESTER,
        });
      } else {
        section = { _id: `dryrun-${s.code}`, code: s.code };
      }
    } else {
      log(`Section ${s.code} already exists`);
    }

    for (const g of s.groups) {
      let group = await StudentGroup.findOne({
        sectionId: section._id,
        label: g.label,
      });
      if (!group) {
        plan(`  create StudentGroup "${g.label}"` + (g.range ? ` [${g.range.from}-${g.range.to}]` : " [no range]"));
        if (APPLY) {
          group = await StudentGroup.create({
            sectionId: section._id,
            label: g.label,
            rollRangeHint: g.range || { from: "", to: "" },
          });
        }
      } else {
        log(`  StudentGroup "${g.label}" already exists`);
      }
      if (g.range) groupSeeds.push({ groupId: group?._id, sectionId: section._id, range: g.range });
    }
  }
  return groupSeeds;
}

/** Phase 2 — backfill user identity + group membership. */
async function backfillUsers(groupSeeds) {
  log("\n── Phase 2: User identity + group assignment ─────────────────");
  const users = await User.find({}).select("+password").lean(false);
  let typed = 0, grouped = 0;

  for (const u of users) {
    let dirty = false;

    // userType from legacy role
    if (!u.userType) {
      u.userType =
        u.role === "student" ? "student" : u.role === "admin" ? "admin" : "faculty";
      dirty = true;
    }

    if (u.userType === "student") {
      const enroll = u.enrollmentNumber || u.student?.enrollmentNumber;
      // populate student sub-doc from legacy top-level fields
      if (!u.student) {
        u.student = {
          enrollmentNumber: enroll,
          admissionYear: ADMISSION_YEAR,
          currentSemester: u.semester || CURRENT_SEMESTER,
        };
        dirty = true;
      }
      // assign group by enrollment range (the one-time use of ranges)
      if (!u.student.groupId && enroll) {
        const match = groupSeeds.find((g) => inRange(enroll, g.range));
        if (match?.groupId) {
          u.student.groupId = match.groupId;
          dirty = true;
          grouped++;
        }
      }
    }

    if (dirty) {
      typed++;
      plan(`user ${u.email} -> userType=${u.userType}` +
        (u.student?.groupId ? `, groupId=${u.student.groupId}` : ""));
      // Skip the password-hash pre-save hook (password already hashed).
      if (APPLY) await u.save({ validateModifiedOnly: true });
    }
  }
  log(`Phase 2: ${typed} users updated, ${grouped} students auto-grouped.`);
}

/** Phase 3 — create RoleAssignments from legacy role (idempotent). */
async function createRoleAssignments() {
  log("\n── Phase 3: RoleAssignments ──────────────────────────────────");
  const users = await User.find({}).lean();
  let created = 0;

  const ensure = async (userId, role, scope) => {
    const q = {
      userId,
      role,
      "scope.type": scope.type,
      "scope.sectionId": scope.sectionId ?? null,
      "scope.groupId": scope.groupId ?? null,
      "scope.subjectId": scope.subjectId ?? null,
    };
    const exists = await RoleAssignment.findOne(q);
    if (exists) return;
    created++;
    plan(`  RoleAssignment user=${userId} role=${role} scope=${scope.type}`);
    if (APPLY) await RoleAssignment.create({ userId, role, scope });
  };

  for (const u of users) {
    switch (u.role) {
      case "student":
        await ensure(u._id, "student", { type: "global" });
        break;
      case "admin":
        await ensure(u._id, "admin", { type: "global" });
        break;
      case "eventfaculty":
        await ensure(u._id, "faculty", { type: "global" });
        break;
      case "coordinator": {
        await ensure(u._id, "faculty", { type: "global" });
        // Best-effort: bind coordinator to the group(s) they are denormalized on.
        const groups = await StudentGroup.find({ coordinatorId: u._id }).lean();
        if (groups.length === 0) {
          log(`  ! coordinator ${u.email} has no StudentGroup.coordinatorId set — ` +
              `assign manually, then re-run to create the group-scoped grant.`);
        }
        for (const g of groups) {
          await ensure(u._id, "class_coordinator", { type: "group", groupId: g._id });
        }
        break;
      }
      default:
        log(`  ? user ${u.email} has unknown role "${u.role}" — skipped.`);
    }
  }
  log(`Phase 3: ${created} role assignments ${APPLY ? "created" : "to create"}.`);
}

async function main() {
  const uri = process.env.MONGO_URI;
  if (!uri) {
    console.error("MONGO_URI missing in environment.");
    process.exit(1);
  }
  await mongoose.connect(uri, { serverSelectionTimeoutMS: 5000 });
  log(`Connected. Mode: ${APPLY ? "APPLY (writing)" : "DRY RUN (no writes)"}`);

  const groupSeeds = await seedSectionsAndGroups();
  await backfillUsers(groupSeeds);
  await createRoleAssignments();

  log("\nMigration " + (APPLY ? "complete." : "dry-run complete. Set APPLY=YES to write."));
  await mongoose.disconnect();
}

main().catch(async (err) => {
  console.error("migrate_to_rbac failed:", err);
  try { await mongoose.disconnect(); } catch { /* ignore */ }
  process.exit(1);
});
