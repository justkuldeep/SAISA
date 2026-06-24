/**
 * ReportJob model — async CSV report generation (Feature 4).
 *
 * Generating a CSV for a full section (640+ students) inline would block the
 * event loop. Instead a job is queued, a worker runs the aggregation and
 * streams the file to storage, then the requester is notified.
 */

import mongoose from "mongoose";

const reportJobSchema = new mongoose.Schema(
  {
    requestedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    scope: {
      sectionId: {
        type: mongoose.Schema.Types.ObjectId,
        ref: "Section",
        default: null,
      },
      groupId: {
        type: mongoose.Schema.Types.ObjectId,
        ref: "StudentGroup",
        default: null,
      },
      term: { type: String, default: null },
    },
    status: {
      type: String,
      enum: ["queued", "running", "completed", "failed"],
      default: "queued",
    },
    fileUrl: { type: String, default: "" },
    rowCount: { type: Number, default: 0 },
    error: { type: String, default: "" },
    completedAt: { type: Date, default: null },
  },
  { timestamps: true }
);

reportJobSchema.index({ requestedBy: 1, createdAt: -1 });
reportJobSchema.index({ status: 1, createdAt: 1 });

const ReportJob = mongoose.model("ReportJob", reportJobSchema);
export default ReportJob;
