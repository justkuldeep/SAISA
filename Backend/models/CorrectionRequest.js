/**
 * CorrectionRequest model — generalized attendance-issue request (Feature 1).
 *
 * Supersedes VerificationRequest by handling BOTH attendance types through one
 * `requestType` discriminator:
 *
 *   requestType: "daily" -> subjectId + component + sessionId/attendanceDate
 *   requestType: "event" -> eventId + day
 *
 * `assignedTo` is resolved at creation time from the student's group/section so
 * the faculty/coordinator inbox is a single indexed query. On approval the
 * controller appends a DailyAttendance (or EventAttendance) row with
 * source/"verification_approved" and bumps the summary.
 */

import mongoose from "mongoose";

const correctionRequestSchema = new mongoose.Schema(
  {
    studentId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    requestType: {
      type: String,
      enum: ["daily", "event"],
      required: true,
    },

    // ── daily fields ──────────────────────────────────────────────────────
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
    sessionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Session",
      default: null,
    },
    attendanceDate: {
      type: Date,
      default: null,
    },

    // ── event fields ──────────────────────────────────────────────────────
    eventId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      default: null,
    },
    day: {
      type: Number,
      default: null,
    },

    reason: {
      type: String,
      trim: true,
      maxlength: [500, "Reason cannot exceed 500 characters"],
      default: "",
    },
    status: {
      type: String,
      enum: ["pending", "approved", "rejected"],
      default: "pending",
    },
    // Inbox owner (coordinator or subject faculty), resolved at creation.
    assignedTo: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
    reviewedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
    reviewedAt: {
      type: Date,
      default: null,
    },
    facultyNote: {
      type: String,
      trim: true,
      maxlength: [300, "Note cannot exceed 300 characters"],
      default: "",
    },
  },
  { timestamps: true }
);

// Faculty / coordinator inbox.
correctionRequestSchema.index({ assignedTo: 1, status: 1, createdAt: -1 });
// Student's own request list.
correctionRequestSchema.index({ studentId: 1, status: 1, createdAt: -1 });
// Duplicate detection for daily requests.
correctionRequestSchema.index({
  studentId: 1,
  requestType: 1,
  subjectId: 1,
  component: 1,
  attendanceDate: 1,
});

const CorrectionRequest = mongoose.model(
  "CorrectionRequest",
  correctionRequestSchema
);
export default CorrectionRequest;
