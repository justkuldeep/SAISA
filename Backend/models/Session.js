/**
 * Session model — the daily lecture/lab ledger.
 *
 * One document = one class ACTUALLY held (or cancelled) for a section + subject
 * + component + period. This is what makes the 75% threshold math exact: the
 * denominator is `count(sessions: status=held)`, not an estimate.
 *
 * DailyAttendance rows reference a session.
 */

import mongoose from "mongoose";

const sessionSchema = new mongoose.Schema(
  {
    subjectId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Subject",
      required: true,
    },
    component: {
      type: String,
      enum: ["theory", "lab"],
      required: true,
      default: "theory",
    },
    sectionId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Section",
      required: true,
    },
    facultyId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    date: {
      type: Date,
      required: true,
    },
    periodNo: {
      type: Number,
      default: null,
    },
    status: {
      type: String,
      enum: ["held", "cancelled"],
      default: "held",
    },
    // Snapshot of enrolled strength at the time the session was held — gives a
    // stable denominator even if the roster changes later.
    totalEnrolled: {
      type: Number,
      default: 0,
    },
    // Future QR attendance hook (token + expiry); unused until QR ships.
    qrToken: {
      type: String,
      default: null,
    },
    qrExpiresAt: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

sessionSchema.index({ sectionId: 1, subjectId: 1, component: 1, date: -1 });
sessionSchema.index({ facultyId: 1, date: -1 });
sessionSchema.index({ qrToken: 1 }, { sparse: true });

const Session = mongoose.model("Session", sessionSchema);
export default Session;
