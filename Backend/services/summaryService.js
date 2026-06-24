/**
 * summaryService — keeps the derived AttendanceSummary cache correct.
 *
 * AttendanceSummary is NOT a source of truth; it is rebuildable from
 * DailyAttendance + EventAttendance. This service is the ONLY writer of that
 * cache, so the formulas live in exactly one place.
 *
 * Two scopes:
 *   scope "subject"  → one doc per (student, subject, component, term):
 *                      held / attended / pct + threshold helpers (Feature 2).
 *   scope "overall"  → one doc per (student, term):
 *                      classPct / activityPct / overallPct + defaulter/anomaly.
 *
 * Maintenance is incremental ($inc held/attended then recompute) with a full
 * rebuildAll(filter) for backfills.
 */

import AttendanceSummary from "../models/AttendanceSummary.js";
import User from "../models/User.js";
import StudentGroup from "../models/StudentGroup.js";
import { resolveTerm } from "../utils/term.js";

const MIN_PCT = 75;
const ANOMALY_ACTIVITY = 80; // activityPct > 80
const ANOMALY_CLASS = 40; // AND classPct < 40

// ── Pure formulas (handoff §5.3 / spec §1) ────────────────────────────────────
export const pctOf = (attended, held) =>
  held > 0 ? Math.round((attended / held) * 10000) / 100 : 0;

/** Consecutive future lectures that must be attended to reach 75%. */
export const consecutiveToReach75 = (held, attended) =>
  Math.max(0, Math.ceil((0.75 * held - attended) / 0.25));

/** Lectures that can be missed while staying at/above 75%. */
export const canMissWhileAbove75 = (held, attended) =>
  Math.max(0, Math.floor((attended - 0.75 * held) / 0.75));

// ── Scope helpers ─────────────────────────────────────────────────────────────

/** Resolve a student's group + section once (for denormalized summary fields). */
async function resolveScopeRefs(studentId, hint = {}) {
  if (hint.groupId && hint.sectionId) return hint;
  const student = await User.findById(studentId).select("student.groupId").lean();
  const groupId = hint.groupId || student?.student?.groupId || null;
  let sectionId = hint.sectionId || null;
  if (!sectionId && groupId) {
    const g = await StudentGroup.findById(groupId).select("sectionId").lean();
    sectionId = g?.sectionId || null;
  }
  return { groupId, sectionId };
}

// ── Incremental writers ───────────────────────────────────────────────────────

/**
 * bumpDaily — record one daily-class mark into the subject summary, then roll
 * the change up into the overall summary.
 *
 * @param {object} p
 * @param {ObjectId} p.studentId
 * @param {ObjectId} p.subjectId
 * @param {"theory"|"lab"} p.component
 * @param {boolean} p.present     present (or late) counts as attended
 * @param {string} [p.term]
 * @param {number} [p.heldDelta=1]
 * @param {ObjectId} [p.groupId] / [p.sectionId]
 */
export async function bumpDaily(p) {
  const term = resolveTerm(p.term);
  const { groupId, sectionId } = await resolveScopeRefs(p.studentId, {
    groupId: p.groupId,
    sectionId: p.sectionId,
  });
  const heldDelta = p.heldDelta ?? 1;
  const attendedDelta = p.present ? heldDelta : 0;

  const doc = await AttendanceSummary.findOneAndUpdate(
    {
      studentId: p.studentId,
      term,
      scope: "subject",
      subjectId: p.subjectId,
      component: p.component,
    },
    {
      $inc: { held: heldDelta, attended: attendedDelta },
      $setOnInsert: { groupId, sectionId },
    },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );

  doc.pct = pctOf(doc.attended, doc.held);
  doc.consecutiveToReach75 = consecutiveToReach75(doc.held, doc.attended);
  doc.canMissWhileAbove75 = canMissWhileAbove75(doc.held, doc.attended);
  doc.lastComputedAt = new Date();
  await doc.save();

  await recomputeOverall(p.studentId, term, { groupId, sectionId });
  return doc;
}

/**
 * bumpActivity — record one event-attendance mark into the overall summary's
 * activity counters, then recompute the overall rollup.
 */
export async function bumpActivity(p) {
  const term = resolveTerm(p.term);
  const { groupId, sectionId } = await resolveScopeRefs(p.studentId, {
    groupId: p.groupId,
    sectionId: p.sectionId,
  });
  const totalDelta = p.totalDelta ?? 1;
  const attendedDelta = p.present ? totalDelta : 0;

  await AttendanceSummary.updateOne(
    {
      studentId: p.studentId,
      term,
      scope: "overall",
      subjectId: null,
      component: null,
    },
    {
      $inc: { activityTotal: totalDelta, activityAttended: attendedDelta },
      $setOnInsert: { groupId, sectionId },
    },
    { upsert: true, setDefaultsOnInsert: true }
  );

  return recomputeOverall(p.studentId, term, { groupId, sectionId });
}

/**
 * recomputeOverall — rebuild the overall rollup for one student from their
 * subject summaries (class side) + the overall doc's activity counters.
 */
export async function recomputeOverall(studentId, termArg, hint = {}) {
  const term = resolveTerm(termArg);
  const { groupId, sectionId } = await resolveScopeRefs(studentId, hint);

  const subjectDocs = await AttendanceSummary.find({
    studentId,
    term,
    scope: "subject",
  })
    .select("held attended")
    .lean();

  const classHeld = subjectDocs.reduce((s, d) => s + (d.held || 0), 0);
  const classAttended = subjectDocs.reduce((s, d) => s + (d.attended || 0), 0);
  const classPct = pctOf(classAttended, classHeld);

  const overall = await AttendanceSummary.findOneAndUpdate(
    { studentId, term, scope: "overall", subjectId: null, component: null },
    { $setOnInsert: { groupId, sectionId } },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );

  overall.groupId = overall.groupId || groupId;
  overall.sectionId = overall.sectionId || sectionId;
  overall.classHeld = classHeld;
  overall.classAttended = classAttended;
  overall.classPct = classPct;
  overall.activityPct = pctOf(overall.activityAttended, overall.activityTotal);

  const grandHeld = classHeld + (overall.activityTotal || 0);
  const grandAttended = classAttended + (overall.activityAttended || 0);
  overall.overallPct = pctOf(grandAttended, grandHeld);

  overall.isDefaulter = classHeld > 0 && classPct < MIN_PCT;
  overall.isAnomaly =
    overall.activityPct > ANOMALY_ACTIVITY && classPct < ANOMALY_CLASS;
  overall.lastComputedAt = new Date();
  await overall.save();
  return overall;
}

/**
 * rebuildAll — recompute every overall rollup (and refresh subject helpers) for
 * the students matched by `filter` (a User query). Used by backfills and the
 * nightly maintenance job. Does not touch raw attendance.
 */
export async function rebuildAll(filter = { userType: "student" }, termArg) {
  const term = resolveTerm(termArg);
  const students = await User.find(filter).select("_id student.groupId").lean();
  let count = 0;
  for (const s of students) {
    // Refresh subject-scope helpers (in case formulas changed).
    const subs = await AttendanceSummary.find({
      studentId: s._id,
      term,
      scope: "subject",
    });
    for (const d of subs) {
      d.pct = pctOf(d.attended, d.held);
      d.consecutiveToReach75 = consecutiveToReach75(d.held, d.attended);
      d.canMissWhileAbove75 = canMissWhileAbove75(d.held, d.attended);
      await d.save();
    }
    await recomputeOverall(s._id, term, { groupId: s.student?.groupId });
    count++;
  }
  return count;
}

export default {
  bumpDaily,
  bumpActivity,
  recomputeOverall,
  rebuildAll,
  pctOf,
  consecutiveToReach75,
  canMissWhileAbove75,
};
