/**
 * DailyAttendance model — one row per student per session (DAILY MODULE).
 *
 * This is the immutable, append-only event log for academic attendance. It is
 * the source of truth for Class Attendance %. Corrections are appended (a new
 * row with source: "correction"), never overwritten, so the history stays
 * clean for ML / audit.
 *
 * `subjectId`, `component`, `sectionId` are denormalized from the session so
 * summary aggregation and section reports filter without a $lookup.
 *
 * Kept separate from EventAttendance on purpose — the two attendance types
 * differ on denominator, marker and cardinality. See AttendanceSummary for the
 * unified read layer.
 */

import mongoose from "mongoose";

const dailyAttendanceSchema = new mongoose.Schema(
  {
    sessionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Session",
      required: true,
    },
    studentId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    subjectId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Subject",
      required: true,
    },
    component: {
      type: String,
      enum: ["theory", "lab"],
      required: true,
    },
    sectionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Section",
      required: true,
    },
    status: {
      type: String,
      enum: ["present", "absent", "late"],
      required: true,
      default: "present",
    },
    date: {
      type: Date,
      required: true,
    },
    markedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    source: {
      type: String,
      enum: ["manual", "qr", "erp", "correction"],
      default: "manual",
    },
    correctionRequestId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "CorrectionRequest",
      default: null,
    },
  },
  { timestamps: true }
);

// No double-marking a student in the same session.
dailyAttendanceSchema.index({ sessionId: 1, studentId: 1 }, { unique: true });
// Student timeline / per-subject scans (summary rebuild, history view).
dailyAttendanceSchema.index({ studentId: 1, subjectId: 1, component: 1, date: -1 });
// Section + date range reports.
dailyAttendanceSchema.index({ sectionId: 1, date: -1 });

const DailyAttendance = mongoose.model("DailyAttendance", dailyAttendanceSchema);
export default DailyAttendance;
