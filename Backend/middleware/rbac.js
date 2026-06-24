/**
 * RBAC middleware.
 *
 * Two layers, intentionally kept side-by-side during the legacy→RBAC transition:
 *
 *   authorize(...legacyRoles)   — UNCHANGED sync guard reading req.user.role.
 *                                 Existing routes (insights, reports, events…)
 *                                 still call this. The legacy `role` field is
 *                                 retained on every user, so it keeps working.
 *
 *   requireRole(...rbacRoles)   — NEW async guard resolving RoleAssignment
 *                                 (with legacy fallback). Use for new feature
 *                                 routes. Admin always passes.
 *
 *   loadRoles                   — attaches effective roles to req.user._rbacRoles.
 */

import { errorResponse } from "../utils/response.js";
import {
  getEffectiveRoles,
  hasRole,
  isAdmin,
} from "../services/rbacService.js";

// ── Legacy guard (do not change signature — existing routes depend on it) ──────
export const authorize = (...roles) => {
  return (req, res, next) => {
    if (!req.user) {
      return errorResponse(res, 401, "Not authenticated.");
    }
    if (!roles.includes(req.user.role)) {
      return errorResponse(
        res,
        403,
        `Role '${req.user.role}' is not authorized for this action.`
      );
    }
    next();
  };
};

// ── Resolve + cache effective RBAC roles on the request ───────────────────────
export const loadRoles = async (req, res, next) => {
  try {
    if (!req.user) return errorResponse(res, 401, "Not authenticated.");
    req.user._rbacRoles = await getEffectiveRoles(req.user);
    next();
  } catch (err) {
    next(err);
  }
};

/**
 * requireRole("faculty", "class_coordinator", …) — passes if the user holds ANY
 * of the listed RBAC roles (admin always passes). Resolves RoleAssignment with
 * legacy fallback, so non-migrated users are still authorized correctly.
 */
export const requireRole = (...rbacRoles) => {
  return async (req, res, next) => {
    try {
      if (!req.user) return errorResponse(res, 401, "Not authenticated.");
      const roles = await getEffectiveRoles(req.user);
      if (isAdmin(roles) || rbacRoles.some((r) => hasRole(roles, r))) {
        return next();
      }
      return errorResponse(
        res,
        403,
        `Not authorized. Requires one of: ${rbacRoles.join(", ")}.`
      );
    } catch (err) {
      next(err);
    }
  };
};
