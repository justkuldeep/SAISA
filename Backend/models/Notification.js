import mongoose from "mongoose";

const notificationSchema = new mongoose.Schema(
  {
    recipient: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    title: {
      type: String,
      required: true,
      trim: true,
      maxlength: 150,
    },
    message: {
      type: String,
      required: true,
      trim: true,
      maxlength: 500,
    },
    type: {
      type: String,
      enum: ["attendance", "event", "system", "alert"],
      default: "system",
    },
    isRead: {
      type: Boolean,
      default: false,
    },
    relatedId: {
      type: mongoose.Schema.Types.ObjectId,
      default: null,
    },
    relatedModel: {
      type: String,
      enum: [
        "Attendance",
        "Event",
        "EventAttendance",
        "VerificationRequest",
        "CorrectionRequest",
        "ReportJob",
        "AttendanceSummary",
        null,
      ],
      default: null,
    },

    // ── Audience + delivery (Feature 5: automated parent messages) ────────────
    // "student" (default, in-app) or "parent" (out-of-band: sms/email/whatsapp).
    audience: {
      type: String,
      enum: ["student", "parent"],
      default: "student",
    },
    channel: {
      type: String,
      enum: ["in_app", "sms", "email", "whatsapp"],
      default: "in_app",
    },
    // For parent messages the recipient User is the student; the real contact
    // (phone/email) of the guardian is captured here for the delivery worker.
    parentContact: {
      name: { type: String, default: "" },
      phone: { type: String, default: "" },
      email: { type: String, default: "" },
    },
    deliveryStatus: {
      type: String,
      enum: ["pending", "sent", "failed", "skipped"],
      default: "sent", // in-app notifications are "delivered" immediately
    },
    deliveredAt: { type: Date, default: null },
    // De-dupe key so the nightly job never double-messages a guardian per term.
    dedupeKey: { type: String, default: null },
  },
  {
    timestamps: true,
  }
);

notificationSchema.index({ recipient: 1, isRead: 1 });
notificationSchema.index({ recipient: 1, createdAt: -1 });
// Delivery worker drains pending out-of-band messages.
notificationSchema.index({ audience: 1, deliveryStatus: 1, createdAt: 1 });
// Idempotency for the nightly parent-message job.
notificationSchema.index(
  { dedupeKey: 1 },
  { unique: true, partialFilterExpression: { dedupeKey: { $type: "string" } } }
);

const Notification = mongoose.model("Notification", notificationSchema);
export default Notification;
