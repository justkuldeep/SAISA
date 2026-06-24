/**
 * Scheduler Service
 *
 * Runs periodic background jobs using native setInterval.
 * No extra dependencies — works with the existing Node.js + ES modules setup.
 *
 * Jobs:
 *   - Attendance Risk scan   — every 6 hours
 *   - Anomaly Detection      — every 12 hours
 *   - Parent defaulter msgs  — every 24 hours (Feature 5)
 *
 * Risk + anomaly also run once on startup after a short warm-up delay (30s) so
 * coordinators see fresh data immediately on first boot. The parent-message job
 * is idempotent (deduped per student per term) so re-runs are safe.
 */

import { runRiskJob } from "./attendanceRiskService.js";
import { runAnomalyJob } from "./anomalyDetectionService.js";
import { runParentMessageJob } from "./notificationService.js";

const SIX_HOURS   = 6  * 60 * 60 * 1000;
const TWELVE_HOURS = 12 * 60 * 60 * 1000;
const TWENTY_FOUR_HOURS = 24 * 60 * 60 * 1000;
const WARMUP_DELAY = 30 * 1000; // 30 seconds after server start

export function startScheduler(io) {
  console.log("[Scheduler] Initialising background jobs…");

  // ── Initial runs after warm-up ───────────────────────────────────────────
  setTimeout(async () => {
    try { await runRiskJob(io); }
    catch (err) { console.error("[Scheduler] Initial risk job failed:", err.message); }

    try { await runAnomalyJob(io); }
    catch (err) { console.error("[Scheduler] Initial anomaly job failed:", err.message); }
  }, WARMUP_DELAY);

  // ── Recurring schedules ──────────────────────────────────────────────────
  setInterval(async () => {
    try { await runRiskJob(io); }
    catch (err) { console.error("[Scheduler] Risk job failed:", err.message); }
  }, SIX_HOURS);

  setInterval(async () => {
    try { await runAnomalyJob(io); }
    catch (err) { console.error("[Scheduler] Anomaly job failed:", err.message); }
  }, TWELVE_HOURS);

  // Nightly parent-defaulter messages (Feature 5).
  setInterval(async () => {
    try { await runParentMessageJob(); }
    catch (err) { console.error("[Scheduler] Parent message job failed:", err.message); }
  }, TWENTY_FOUR_HOURS);

  console.log("[Scheduler] Risk: every 6h | Anomaly: every 12h | Parent msgs: every 24h");
}
