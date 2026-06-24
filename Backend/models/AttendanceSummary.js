/**
 * AttendanceSummary model — the unified, DERIVED read cache.
 *
 * This is NOT a source of truth. It is rebuildable from DailyAttendance +
 * EventAttendance and exists so every read path (dashboard, 75% tracker,
 * anomaly detection, CSV, parent messages) is a single indexed lookup instead
 * of a live aggregation over hundreds of thousands of rows.
 *
 * Two scopes share the collection:
 *
 *  scope: "subject"  -> one doc per student per subject-component per term
 *                       (held / attended / pct / threshold helpers)
 *
 *  scope: "overall"  -> one rollup doc per student per term
 *                       (classPct, activityPct, overallPct, defaulter/anomaly)
 *
 * Maintained incrementally on write ($inc held/attended then recompute) and/or
 * by a scheduled rollup job.
 */

import mongoose from "mongoose";

const attendanceSummarySchema = new mongoose.Schema(
  {
    studentId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    groupId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "StudentGroup",
      default: null,
    },
    sectionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Section",
      default: null,
    },
    term: {
      type: String,
      required: true, // e.g. "2025-ODD"
    },
    scope: {
      type: String,
      enum: ["subject", "overall"],
      required: true,
    },

    // ── scope: "subject" fields ───────────────────────────────────────────
    subjectId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Subject",
      default: null,
    },
    component: {
      type: String,
      enum: ["theory", "lab", null],
      default: null,
    },
    held: { type: Number, default: 0 },
    attended: { type: Number, default: 0 },
    pct: { type: Number, default: 0 },
    // Precomputed threshold helpers (Feature 2).
    consecutiveToReach75: { type: Number, default: 0 },
    canMissWhileAbove75: { type: Number, default: 0 },

    // ── scope: "overall" fields ───────────────────────────────────────────
    classHeld: { type: Number, default: 0 },
    classAttended: { type: Number, default: 0 },
    classPct: { type: Number, default: 0 },
    activityTotal: { type: Number, default: 0 },
    activityAttended: { type: Number, default: 0 },
    activityPct: { type: Number, default: 0 },
    overallPct: { type: Number, default: 0 },
    isDefaulter: { type: Boolean, default: false }, // classPct < 75
    isAnomaly: { type: Boolean, default: false }, // activityPct > 80 AND classPct < 40

    lastComputedAt: { type: Date, default: Date.now },
  },
  { timestamps: true }
);

// Hot dashboard read + idempotent upsert key.
attendanceSummarySchema.index(
  { studentId: 1, term: 1, scope: 1, subjectId: 1, component: 1 },
  { unique: true }
);
// Defaulter / anomaly scans scoped to a coordinator's group or a section.
attendanceSummarySchema.index({ groupId: 1, term: 1, scope: 1, isDefaulter: 1 });
attendanceSummarySchema.index({ sectionId: 1, term: 1, scope: 1, isAnomaly: 1 });

const AttendanceSummary = mongoose.model(
  "AttendanceSummary",
  attendanceSummarySchema
);
export default AttendanceSummary;
