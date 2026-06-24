/**
 * rbacService — multi-role authorization engine.
 *
 * Resolves a user's effective roles from the RoleAssignment collection and
 * answers scope questions ("does this user coordinate that student's group?").
 *
 * TRANSITION RULES (handoff §4): two role systems coexist.
 *   - AIML-sem6 users have real RoleAssignment docs   → use them.
 *   - Everyone else only has the legacy `role` enum    → derive synthetic roles.
 * Legacy mapping: coordinator → faculty + class_coordinator(global),
 *                 eventfaculty → faculty, student → student, admin → admin.
 *
 * NOTHING here mutates data; it only reads. Prefer RoleAssignment, fall back to
 * legacy so non-migrated cohorts keep working.
 */

import RoleAssignment from "../models/RoleAssignment.js";
import User from "../models/User.js";
import FacultySubject from "../models/FacultySubject.js";

const idStr = (v) => (v == null ? null : String(v.toString ? v.toString() : v));

/**
 * Active RoleAssignment docs for a user (term-bounded).
 * @returns {Promise<Array<{role, scope}>>}
 */
export async function getRoleAssignments(userId) {
  const now = new Date();
  const docs = await RoleAssignment.find({
    userId,
    isActive: true,
    validFrom: { $lte: now },
    $or: [{ validTo: null }, { validTo: { $gte: now } }],
  }).lean();
  return docs.map((d) => ({ role: d.role, scope: d.scope || { type: "global" } }));
}

/**
 * Map a legacy single-role user onto synthetic RBAC roles. Used only when the
 * user has NO RoleAssignment docs (non-migrated cohort).
 */
export function deriveLegacyRoles(user) {
  const roles = [];
  const legacy = user?.role;
  const utype = user?.userType;

  if (utype === "admin" || legacy === "admin") {
    roles.push({ role: "admin", scope: { type: "global" } });
  }
  if (legacy === "coordinator") {
    // Legacy coordinators were global (pre-group model).
    roles.push({ role: "faculty", scope: { type: "global" } });
    roles.push({ role: "class_coordinator", scope: { type: "global" } });
  } else if (legacy === "eventfaculty") {
    roles.push({ role: "faculty", scope: { type: "global" } });
  } else if (legacy === "student" || utype === "student") {
    roles.push({ role: "student", scope: { type: "global" } });
  }
  return roles;
}

/**
 * Effective roles for a user — RoleAssignment first, legacy fallback.
 * Caches the result on the user object so a request resolves roles once.
 */
export async function getEffectiveRoles(user) {
  if (!user) return [];
  if (user._rbacRoles) return user._rbacRoles; // request-scoped cache
  let roles = await getRoleAssignments(user._id);
  if (roles.length === 0) roles = deriveLegacyRoles(user);
  try {
    user._rbacRoles = roles;
  } catch {
    /* lean/plain object — ignore */
  }
  return roles;
}

export const hasRole = (roles, role) => roles.some((r) => r.role === role);

export const isAdmin = (roles) => hasRole(roles, "admin");

/** Group ids this user coordinates (class_coordinator + scope.type group). */
export const coordinatorGroupIds = (roles) =>
  roles
    .filter((r) => r.role === "class_coordinator" && r.scope?.type === "group")
    .map((r) => idStr(r.scope.groupId))
    .filter(Boolean);

/** True if user holds a legacy-global coordinator grant (non-migrated cohort). */
export const isGlobalCoordinator = (roles) =>
  roles.some(
    (r) => r.role === "class_coordinator" && r.scope?.type === "global"
  );

/**
 * Does this faculty teach the subject in the request? Best-effort using the
 * legacy FacultySubject catalog (the new FacultyAssignment model isn't seeded
 * yet). Matches on subject *name* since CorrectionRequest carries a Subject ref
 * whose name we resolve by the caller; here we accept a subjectName hint.
 */
export async function teachesSubject(userId, subjectName, classType) {
  if (!subjectName) return false;
  const q = { faculty: userId, subject: subjectName, isActive: true };
  if (classType) q.classType = classType;
  return !!(await FacultySubject.exists(q));
}

/**
 * canReviewRequest(user, request) — the core guard for Feature 1.
 *
 * Allowed when the reviewer is:
 *   • an admin, OR
 *   • explicitly the request's assignedTo, OR
 *   • the class coordinator of the student's group, OR
 *   • a legacy global coordinator (transition cohort), OR
 *   • the teaching faculty for the request's subject.
 *
 * A plain faculty who is none of the above is rejected (→ 403).
 *
 * @param {object} user    req.user (mongoose doc or lean)
 * @param {object} request CorrectionRequest doc/lean
 * @param {object} [opts]  { subjectName } to enable teaching-faculty check
 */
export async function canReviewRequest(user, request, opts = {}) {
  if (!user || !request) return false;
  const roles = await getEffectiveRoles(user);

  if (isAdmin(roles)) return true;
  if (request.assignedTo && idStr(request.assignedTo) === idStr(user._id)) {
    return true;
  }

  // Coordinator-of-student's-group.
  const student = await User.findById(request.studentId)
    .select("student.groupId")
    .lean();
  const studentGroupId = idStr(student?.student?.groupId);
  if (studentGroupId) {
    const coordsGroups = coordinatorGroupIds(roles);
    if (coordsGroups.includes(studentGroupId)) return true;
  }

  // Legacy global coordinator covers non-migrated cohorts during transition.
  if (isGlobalCoordinator(roles)) return true;

  // Teaching-faculty path (subject-scoped).
  if (opts.subjectName && hasRole(roles, "faculty")) {
    if (await teachesSubject(user._id, opts.subjectName, request.component)) {
      return true;
    }
  }

  return false;
}

/** Resolve the coordinator (User id) who owns a student's group. */
export async function resolveGroupCoordinator(studentId) {
  const student = await User.findById(studentId)
    .select("student.groupId")
    .lean();
  const groupId = student?.student?.groupId;
  if (!groupId) return null;
  const ra = await RoleAssignment.findOne({
    role: "class_coordinator",
    "scope.type": "group",
    "scope.groupId": groupId,
    isActive: true,
  }).lean();
  return ra?.userId || null;
}
