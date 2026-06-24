/**
 * Event Attendance Anomaly Detection — rule-based engine
 *
 * Detects events whose attendance patterns deviate significantly from the
 * cohort average.  Uses two complementary checks:
 *
 *   1. Z-score outlier — event's attendance % is > 1.5 std-devs below mean
 *   2. Absolute threshold — event attendance is below LOW_ABSOLUTE_THRESHOLD
 *      regardless of the cohort average (catches the case where all events are low)
 *
 * Exported:
 *   detectAnomalies()  → Array of anomaly objects (frontend-ready)
 *   runAnomalyJob(io)  → Computes + notifies coordinator(s)
 */

import mongoose from "mongoose";
import Event from "../models/Event.js";
import EventAttendance from "../models/EventAttendance.js";
import VerificationRequest from "../models/VerificationRequest.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import { resolveTerm } from "../utils/term.js";

// ── New-model student anomaly detection (Feature 3) ───────────────────────────
//
// Flags students whose activity attendance is high while class attendance is
// low — `activityPct > 80 AND classPct < 40` — by reading the precomputed
// overall AttendanceSummary (no live aggregation). The flag is maintained on
// write by summaryService; this re-affirms it and returns a frontend-ready list
// scoped to a group/section.
export async function detectStudentAnomalies({ groupId, sectionId, term } = {}) {
  const t = resolveTerm(term);
  const match = { term: t, scope: "overall", isAnomaly: true };
  if (groupId) match.groupId = new mongoose.Types.ObjectId(groupId);
  if (sectionId) match.sectionId = new mongoose.Types.ObjectId(sectionId);

  const docs = await AttendanceSummary.find(match)
    .populate("studentId", "name email enrollmentNumber")
    .sort({ classPct: 1 })
    .lean();

  return docs.map((d) => ({
    student: d.studentId
      ? {
          _id: d.studentId._id,
          name: d.studentId.name,
          enrollmentNumber: d.studentId.enrollmentNumber,
          email: d.studentId.email,
        }
      : { _id: d.studentId },
    term: d.term,
    classPct: d.classPct,
    activityPct: d.activityPct,
    overallPct: d.overallPct,
    explanation: `Activity attendance (${d.activityPct}%) is high while class attendance (${d.classPct}%) is critically low.`,
  }));
}

// ── Thresholds ────────────────────────────────────────────────────────────────

/** Minimum events in cohort before statistical comparison is meaningful */
const MIN_EVENTS_FOR_STATS = 3;

/** Events below this % are always flagged regardless of cohort average */
const LOW_ABSOLUTE_THRESHOLD = 40;

/** How many std-devs below mean triggers a statistical flag */
const Z_SCORE_THRESHOLD = 1.5;

/** Minimum participants for an event to be included in analysis */
const MIN_PARTICIPANTS = 3;

// ── Core engine ───────────────────────────────────────────────────────────────

function mean(values) {
  if (values.length === 0) return 0;
  return values.reduce((s, v) => s + v, 0) / values.length;
}

function stdDev(values, avg) {
  if (values.length < 2) return 0;
  const variance =
    values.reduce((s, v) => s + Math.pow(v - avg, 2), 0) / (values.length - 1);
  return Math.sqrt(variance);
}

/**
 * Computes anomaly analysis for all completed/ongoing events.
 *
 * Returns:
 * {
 *   anomalies: [
 *     {
 *       event: { _id, title, date, status },
 *       attendancePct: number,
 *       cohortAvgPct: number,
 *       zScore: number,
 *       reasons: string[],          // human-readable reasons
 *       severity: 'high' | 'medium',
 *       pendingVerifications: number,
 *       totalParticipants: number,
 *     }
 *   ],
 *   cohortAvgPct: number,
 *   totalAnalyzed: number,
 * }
 */
export async function detectAnomalies() {
  // Only analyse events that have attendance data (completed or ongoing)
  const events = await Event.find({
    status: { $in: ["completed", "ongoing"] },
  })
    .populate("createdBy", "name")
    .populate("assignedFaculty", "name")
    .lean();

  if (events.length === 0) {
    return { anomalies: [], cohortAvgPct: 0, totalAnalyzed: 0 };
  }

  // Compute per-event stats in parallel
  const eventStats = await Promise.all(
    events.map(async (evt) => {
      const days = evt.durationDays || 1;
      const totalParticipants = evt.participants?.length || 0;
      if (totalParticipants < MIN_PARTICIPANTS) return null; // skip tiny events

      const records = await EventAttendance.find({ event: evt._id }).lean();
      const presentCount = records.filter((r) => r.status === "present").length;
      const maxPossible = totalParticipants * days;
      const attendancePct = maxPossible > 0
        ? Math.round((presentCount / maxPossible) * 100)
        : 0;

      const pendingVerifications = await VerificationRequest.countDocuments({
        event: evt._id,
        status: "pending",
      });

      return {
        event: {
          _id: evt._id,
          title: evt.title,
          date: evt.date,
          status: evt.status,
          faculty: evt.assignedFaculty?.name || evt.createdBy?.name || "Unknown",
        },
        attendancePct,
        totalParticipants,
        presentCount,
        maxPossible,
        pendingVerifications,
      };
    })
  );

  const valid = eventStats.filter(Boolean);
  if (valid.length === 0) {
    return { anomalies: [], cohortAvgPct: 0, totalAnalyzed: 0 };
  }

  const pcts = valid.map((e) => e.attendancePct);
  const cohortAvg = mean(pcts);
  const cohortStd = stdDev(pcts, cohortAvg);

  const anomalies = [];

  for (const stat of valid) {
    const reasons = [];
    let severity = null;

    // Z-score check (only meaningful when we have enough events)
    const zScore =
      cohortStd > 0
        ? (cohortAvg - stat.attendancePct) / cohortStd
        : 0;

    if (valid.length >= MIN_EVENTS_FOR_STATS && zScore >= Z_SCORE_THRESHOLD) {
      reasons.push(
        `Attendance (${stat.attendancePct}%) is ${zScore.toFixed(1)} std-devs below cohort average (${Math.round(cohortAvg)}%)`
      );
      severity = zScore >= 2.5 ? "high" : "medium";
    }

    // Absolute low threshold check
    if (stat.attendancePct <= LOW_ABSOLUTE_THRESHOLD) {
      reasons.push(
        `Attendance is critically low at ${stat.attendancePct}% (threshold: ${LOW_ABSOLUTE_THRESHOLD}%)`
      );
      severity = severity === "high" || stat.attendancePct <= 25 ? "high" : "medium";
    }

    // High pending verifications relative to participants
    const pendingRatio =
      stat.totalParticipants > 0
        ? stat.pendingVerifications / stat.totalParticipants
        : 0;
    if (stat.pendingVerifications >= 3 && pendingRatio >= 0.2) {
      reasons.push(
        `${stat.pendingVerifications} pending verification request${stat.pendingVerifications > 1 ? "s" : ""} — ${Math.round(pendingRatio * 100)}% of participants`
      );
      if (!severity) severity = "medium";
    }

    if (reasons.length > 0 && severity) {
      anomalies.push({
        event: stat.event,
        attendancePct: stat.attendancePct,
        cohortAvgPct: Math.round(cohortAvg),
        zScore: Math.round(zScore * 10) / 10,
        reasons,
        severity,
        pendingVerifications: stat.pendingVerifications,
        totalParticipants: stat.totalParticipants,
      });
    }
  }

  // Sort: high severity first, then by lowest attendance
  anomalies.sort((a, b) => {
    if (a.severity !== b.severity) {
      return a.severity === "high" ? -1 : 1;
    }
    return a.attendancePct - b.attendancePct;
  });

  return {
    anomalies,
    cohortAvgPct: Math.round(cohortAvg),
    totalAnalyzed: valid.length,
  };
}

/**
 * Scheduled job: detect anomalies and notify all coordinators.
 * Deduplicates: one notification per coordinator per anomalous event per day.
 */
export async function runAnomalyJob(io) {
  console.log("[AnomalyJob] Starting event anomaly scan…");

  const { anomalies } = await detectAnomalies();
  if (anomalies.length === 0) {
    console.log("[AnomalyJob] No anomalies detected.");
    return 0;
  }

  const coordinators = await User.find({ role: "coordinator", isActive: true })
    .select("_id")
    .lean();

  if (coordinators.length === 0) return 0;

  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const tomorrow = new Date(today);
  tomorrow.setDate(tomorrow.getDate() + 1);

  let notified = 0;

  for (const anomaly of anomalies) {
    const title = `Anomaly Detected: ${anomaly.event.title}`;
    const message =
      `${anomaly.event.title} has ${anomaly.attendancePct}% attendance` +
      (anomaly.cohortAvgPct > 0
        ? ` vs cohort avg ${anomaly.cohortAvgPct}%.`
        : ".") +
      ` ${anomaly.reasons[0]}`;

    for (const coord of coordinators) {
      const alreadySent = await Notification.exists({
        recipient: coord._id,
        type: "alert",
        title: { $regex: anomaly.event.title.substring(0, 20), $options: "i" },
        createdAt: { $gte: today, $lt: tomorrow },
      });
      if (alreadySent) continue;

      const notif = await Notification.create({
        recipient: coord._id,
        title,
        message,
        type: "alert",
        relatedId: anomaly.event._id,
        relatedModel: "Event",
      });

      if (io) {
        io.to(`student_${coord._id}`).emit("notification:new", { notification: notif });
      }

      notified++;
    }
  }

  console.log(`[AnomalyJob] Done. Sent ${notified} anomaly notifications.`);
  return notified;
}
