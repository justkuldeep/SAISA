/**
 * RoleAssignment model — the multi-role RBAC engine.
 *
 * One human (users doc) can have MANY role assignments. This is how a faculty
 * member who is ALSO a class coordinator is represented without duplicating
 * the user record.
 *
 *   { userId, role: "faculty",           scope: { type: "global" } }
 *   { userId, role: "class_coordinator", scope: { type: "group", groupId } }
 *
 * Permission resolution = "find active assignments for this user, match scope
 * against the resource (group / section / subject)".
 */

import mongoose from "mongoose";

const scopeSchema = new mongoose.Schema(
  {
    // global  -> applies everywhere (admin, plain faculty)
    // section -> bound to one classroom (A1..B4)
    // group   -> bound to one coordinator-half (StudentGroup)
    // subject -> bound to one subject (fine-grained faculty grant)
    type: {
      type: String,
      enum: ["global", "section", "group", "subject"],
      required: true,
      default: "global",
    },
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
    subjectId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Subject",
      default: null,
    },
  },
  { _id: false }
);

const roleAssignmentSchema = new mongoose.Schema(
  {
    userId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    role: {
      type: String,
      enum: ["student", "faculty", "class_coordinator", "admin"],
      required: true,
    },
    scope: {
      type: scopeSchema,
      required: true,
      default: () => ({ type: "global" }),
    },
    grantedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      default: null,
    },
    isActive: {
      type: Boolean,
      default: true,
    },
    // Time-bounding supports term rollover without deleting history.
    validFrom: {
      type: Date,
      default: Date.now,
    },
    validTo: {
      type: Date,
      default: null, // null = open-ended
    },
  },
  { timestamps: true }
);

// Permission resolution: "all active roles for this user".
roleAssignmentSchema.index({ userId: 1, isActive: 1 });
// Reverse lookups: "who coordinates group X / section Y".
roleAssignmentSchema.index({ role: 1, "scope.groupId": 1, isActive: 1 });
roleAssignmentSchema.index({ role: 1, "scope.sectionId": 1, isActive: 1 });
// Prevent the exact same grant twice.
roleAssignmentSchema.index(
  {
    userId: 1,
    role: 1,
    "scope.type": 1,
    "scope.sectionId": 1,
    "scope.groupId": 1,
    "scope.subjectId": 1,
  },
  { unique: true }
);

const RoleAssignment = mongoose.model("RoleAssignment", roleAssignmentSchema);
export default RoleAssignment;
