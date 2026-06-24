import mongoose from "mongoose";

const eventSchema = new mongoose.Schema(
  {
    title: {
      type: String,
      required: [true, "Event title is required"],
      trim: true,
      maxlength: [150, "Title cannot exceed 150 characters"],
    },
    description: {
      type: String,
      trim: true,
      maxlength: [1000, "Description cannot exceed 1000 characters"],
      default: "",
    },
    createdBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    date: {
      type: Date,
      required: [true, "Event date is required"],
    },
    venue: {
      type: String,
      trim: true,
      default: "TBD",
    },
    participants: [
      {
        type: mongoose.Schema.Types.ObjectId,
        ref: "User",
      },
    ],
    status: {
      type: String,
      enum: ["upcoming", "ongoing", "completed", "cancelled"],
      default: "upcoming",
    },
    attendanceMarked: {
      type: Boolean,
      default: false,
    },
    maxParticipants: {
      type: Number,
      default: null,
    },
    durationDays: {
      type: Number,
      default: 1,
      min: 1,
      max: 30,
    },
    assignedFaculty: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
  },
  {
    timestamps: true,
  }
);

eventSchema.index({ createdBy: 1 });
eventSchema.index({ date: -1 });
eventSchema.index({ status: 1 });

const Event = mongoose.model("Event", eventSchema);
export default Event;
