import mongoose from "mongoose";

const eventAttendanceSchema = new mongoose.Schema(
  {
    student: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    event: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      required: true,
    },
    day: {
      type: Number,
      required: true,
      min: 1,
      default: 1,
    },
    status: {
      type: String,
      enum: ["present", "absent"],
      required: true,
      default: "absent",
    },
    markedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    source: {
      type: String,
      enum: ["manual", "excel", "verification_approved"],
      default: "manual",
    },
    verificationRequest: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "VerificationRequest",
      default: null,
    },
  },
  { timestamps: true }
);

// One record per student per event per day
eventAttendanceSchema.index({ student: 1, event: 1, day: 1 }, { unique: true });
eventAttendanceSchema.index({ event: 1, day: 1 });
eventAttendanceSchema.index({ student: 1, event: 1 });
eventAttendanceSchema.index({ markedBy: 1 });

const EventAttendance = mongoose.model("EventAttendance", eventAttendanceSchema);
export default EventAttendance;
