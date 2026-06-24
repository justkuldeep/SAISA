/**
 * Section model — the physical classroom / academic unit.
 *
 * For 3rd year: A1, A2, A3, A4, B1, B2, B3, B4.
 * Branch mapping: A1/A2/A3 = CSE, A4 = IT, B1 = AIML, B2 = Data Science,
 *                 B3 = EC, B4 = IoT.
 *
 * A section is the unit that subjects, sessions and faculty assignments attach
 * to. Coordinators do NOT attach here directly — they attach to StudentGroups
 * (the half-classroom each coordinator owns).
 */

import mongoose from "mongoose";

const sectionSchema = new mongoose.Schema(
  {
    code: {
      type: String,
      required: true,
      unique: true,
      uppercase: true,
      trim: true, // "A1", "B3", ...
    },
    branch: {
      type: String,
      required: true,
      uppercase: true,
      trim: true, // CSE, IT, AIML, DS, EC, IOT
    },
    admissionYear: {
      type: Number,
      required: true,
    },
    currentSemester: {
      type: Number,
      min: 1,
      max: 8,
    },
    strength: {
      type: Number,
      default: 0, // denormalized member count, refreshed on roster changes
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

sectionSchema.index({ branch: 1, admissionYear: 1 });

const Section = mongoose.model("Section", sectionSchema);
export default Section;
