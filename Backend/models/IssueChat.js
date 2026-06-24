import mongoose from "mongoose";

const messagSchema = new mongoose.Schema(
  {
    sender: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    senderName: { type: String, required: true },
    senderRole: {
      type: String,
      enum: ["student", "eventfaculty", "coordinator"],
      required: true,
    },
    text: {
      type: String,
      required: true,
      trim: true,
      maxlength: [1000, "Message cannot exceed 1000 characters"],
    },
    readBy: [{ type: mongoose.Schema.Types.ObjectId, ref: "User" }],
  },
  { timestamps: true }
);

const issueChatSchema = new mongoose.Schema(
  {
    // The verification request this chat belongs to
    verificationRequest: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "VerificationRequest",
      required: true,
      unique: true,   // one chat thread per request
    },
    // Denormalised for fast access-control checks (no extra DB lookups)
    student: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    faculty: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    // Class coordinator of the student (may be null if not assigned)
    classCoordinator: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
    event: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Event",
      required: true,
    },
    day: { type: Number, required: true },
    messages: [messagSchema],
    // Resolved = no more messages allowed
    resolved: { type: Boolean, default: false },
  },
  { timestamps: true }
);

issueChatSchema.index({ student: 1 });
issueChatSchema.index({ faculty: 1 });

const IssueChat = mongoose.model("IssueChat", issueChatSchema);
export default IssueChat;
