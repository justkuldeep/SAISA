import mongoose from "mongoose";

const attendanceSchema = new mongoose.Schema(
  {
    student: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    markedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    type: {
      type: String,
      enum: ["class", "event"],
      required: true,
    },
    event: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      default: null,
    },
    subject: {
      type: String,
      trim: true,
    },
    classType: {
      type: String,
      enum: ["theory", "practical"],
      default: "theory",
    },
    date: {
      type: Date,
      required: true,
      default: Date.now,
    },
    status: {
      type: String,
      enum: ["present", "absent", "late"],
      required: true,
      default: "present",
    },
    semester: {
      type: Number,
      min: 1,
      max: 8,
    },
    remarks: {
      type: String,
      maxlength: 200,
      default: "",
    },
    verified: {
      type: Boolean,
      default: false,
    },
    verifiedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
    verifiedAt: {
      type: Date,
      default: null,
    },
  },
  {
    timestamps: true,
  }
);

attendanceSchema.index({ student: 1, date: -1 });
attendanceSchema.index({ student: 1, type: 1 });
attendanceSchema.index({ markedBy: 1, date: -1 });
attendanceSchema.index({ event: 1 }, { sparse: true });
attendanceSchema.index({ date: -1 });

const Attendance = mongoose.model("Attendance", attendanceSchema);
export default Attendance;
