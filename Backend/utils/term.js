/**
 * Term helper — single source of truth for the "current academic term".
 *
 * Every new-model collection (AttendanceSummary, and the feature code that reads
 * it) keys on a `term` string so multiple terms can coexist without deleting
 * history. Centralised here so we never hard-code "2025-ODD" in ten places.
 *
 * Override at runtime with env `SAISA_TERM` (e.g. for backfilling an old term).
 */

export const CURRENT_TERM = process.env.SAISA_TERM || "2025-ODD";

/** Resolve a term value, falling back to the current term. */
export const resolveTerm = (t) => (t && String(t).trim()) || CURRENT_TERM;
