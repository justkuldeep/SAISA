import mongoose from "mongoose";

const verificationRequestSchema = new mongoose.Schema(
  {
    student: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    // Discriminates an activity/event request from a daily-class request.
    kind: {
      type: String,
      enum: ["event", "class"],
      default: "event",
    },
    event: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      // Required only for activity (event) requests; class requests have none.
      required: function () {
        return this.kind === "event";
      },
      default: null,
    },
    day: {
      type: Number,
      required: true,
      min: 1,
      default: 1,
    },
    // ── Class-attendance request fields (kind === "class") ──────────────────
    subject: {
      type: String,
      trim: true,
      default: "",
    },
    classType: {
      type: String,
      enum: ["theory", "practical"],
      default: "theory",
    },
    semester: {
      type: Number,
      min: 1,
      max: 8,
    },
    branch: {
      type: String,
      trim: true,
      uppercase: true,
      default: "",
    },
    // The date of the class the student is requesting attendance for.
    attendanceDate: {
      type: Date,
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

// One pending request per student per event per day at a time
verificationRequestSchema.index({ student: 1, event: 1, day: 1 });
verificationRequestSchema.index({ event: 1, status: 1 });
verificationRequestSchema.index({ student: 1, status: 1 });
// Class-attendance request lookups (faculty inbox + duplicate detection)
verificationRequestSchema.index({ kind: 1, subject: 1, semester: 1, status: 1 });
verificationRequestSchema.index({ student: 1, kind: 1, subject: 1, classType: 1, attendanceDate: 1 });

const VerificationRequest = mongoose.model("VerificationRequest", verificationRequestSchema);
export default VerificationRequest;
