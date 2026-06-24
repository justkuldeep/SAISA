/**
 * FacultySubject model
 *
 * Maps a faculty member to the subject(s) they teach for a specific
 * branch + semester combination.
 *
 * One document = one teaching assignment.
 * A faculty can have multiple assignments (e.g. teaches two subjects).
 */

import mongoose from "mongoose";

const facultySubjectSchema = new mongoose.Schema(
  {
    faculty: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    subject: {
      type: String,
      required: true,
      trim: true,
    },
    classType: {
      type: String,
      enum: ["theory", "practical"],
      default: "theory",
    },
    semester: {
      type: Number,
      required: true,
      min: 1,
      max: 8,
    },
    branch: {
      type: String,
      required: true,
      trim: true,
      uppercase: true,  // AIML, CS, DS, EC, IT
    },
    isActive: {
      type: Boolean,
      default: true,
    },
  },
  { timestamps: true }
);

// One faculty can teach multiple subjects in the same branch/semester (allowed),
// but the same subject should not be assigned twice to the same faculty in the same class.
facultySubjectSchema.index(
  { faculty: 1, subject: 1, semester: 1, branch: 1 },
  { unique: true }
);
facultySubjectSchema.index({ faculty: 1 });
facultySubjectSchema.index({ semester: 1, branch: 1 });

const FacultySubject = mongoose.model("FacultySubject", facultySubjectSchema);
export default FacultySubject;
