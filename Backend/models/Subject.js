/**
 * Subject model — normalized subject catalog.
 *
 * Replaces the free-text `subject` string used on Attendance/FacultySubject.
 * A subject carries its theory/lab components, credits and the per-component
 * minimum-attendance threshold (defaults to 75%).
 */

import mongoose from "mongoose";

const componentSchema = new mongoose.Schema(
  {
    type: {
      type: String,
      enum: ["theory", "lab"],
      required: true,
    },
    credits: {
      type: Number,
      default: 0,
    },
    minAttendancePct: {
      type: Number,
      default: 75,
    },
  },
  { _id: false }
);

const subjectSchema = new mongoose.Schema(
  {
    code: {
      type: String,
      required: true,
      uppercase: true,
      trim: true, // "CS302"
    },
    name: {
      type: String,
      required: true,
      trim: true,
    },
    branch: {
      type: String,
      required: true,
      uppercase: true,
      trim: true,
    },
    semester: {
      type: Number,
      required: true,
      min: 1,
      max: 8,
    },
    components: {
      type: [componentSchema],
      default: () => [{ type: "theory", credits: 0, minAttendancePct: 75 }],
    },
    isActive: {
      type: Boolean,
      default: true,
    },
    deletedAt: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

// A subject code is unique within a branch+semester offering.
subjectSchema.index({ code: 1, branch: 1, semester: 1 }, { unique: true });
subjectSchema.index({ branch: 1, semester: 1, isActive: 1 });

const Subject = mongoose.model("Subject", subjectSchema);
export default Subject;
