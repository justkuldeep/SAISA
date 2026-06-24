/**
 * Attendance Risk Predictor — rule-based engine
 *
 * Computes, for every active student × subject, how many more absences
 * they can afford before falling below the 75% threshold, and flags
 * those who are already at risk or will breach with the next absence.
 *
 * Exported:
 *   computeRiskReport()  → Array of risk records
 *   runRiskJob(io)       → Computes + persists notifications for at-risk students
 */

import Attendance from "../models/Attendance.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";

const THRESHOLD = 0.75; // 75% required attendance

/**
 * For a given present/total pair:
 *   canMiss  = floor(present / 0.75 - total)   — classes still missable
 *   mustAttend = ceil((0.75*total - present) / 0.25)  — to recover if below
 *   predictedPctAfterOneMore = present / (total + 1) * 100
 */
export function computeSubjectRisk({ present, total }) {
  const currentPct = total > 0 ? (present / total) * 100 : 100;
  const canMiss = Math.max(0, Math.floor(present / THRESHOLD - total));
  const mustAttend = currentPct >= THRESHOLD * 100
    ? 0
    : Math.max(0, Math.ceil((THRESHOLD * total - present) / (1 - THRESHOLD)));
  const predictedPctAfterOneMore =
    total > 0 ? (present / (total + 1)) * 100 : 100;

  // Risk levels:
  //   critical  — already below 75%
  //   warning   — will breach on the NEXT absence (canMiss === 0 but still above)
  //   caution   — canMiss <= 2 (getting close)
  //   safe      — canMiss > 2
  let riskLevel;
  if (currentPct < THRESHOLD * 100) {
    riskLevel = "critical";
  } else if (canMiss === 0) {
    riskLevel = "warning";
  } else if (canMiss <= 2) {
    riskLevel = "caution";
  } else {
    riskLevel = "safe";
  }

  return {
    currentPct: Math.round(currentPct),
    canMiss,
    mustAttend,
    predictedPctAfterOneMore: Math.round(predictedPctAfterOneMore),
    riskLevel,
  };
}

/**
 * Compute risk for all active students across all subjects.
 * Returns an array of:
 * {
 *   student: { _id, name, enrollmentNumber, semester },
 *   subjects: [
 *     { subject, classType, present, total, currentPct, canMiss,
 *       mustAttend, predictedPctAfterOneMore, riskLevel }
 *   ],
 *   atRiskSubjects: [...] // only critical/warning/caution
 *   overallRiskLevel: 'critical' | 'warning' | 'caution' | 'safe'
 * }
 */
export async function computeRiskReport() {
  // Fetch all active students
  const students = await User.find({ role: "student", isActive: true })
    .select("_id name enrollmentNumber semester classCoordinator")
    .lean();

  if (students.length === 0) return [];

  const studentIds = students.map((s) => s._id);

  // Aggregate attendance per student × subject × classType in one query
  const agg = await Attendance.aggregate([
    { $match: { student: { $in: studentIds }, type: "class" } },
    {
      $group: {
        _id: {
          student: "$student",
          subject: { $ifNull: ["$subject", "Unknown"] },
          classType: { $ifNull: ["$classType", "theory"] },
        },
        total: { $sum: 1 },
        present: {
          $sum: { $cond: [{ $in: ["$status", ["present", "late"]] }, 1, 0] },
        },
      },
    },
  ]);

  // Build a map: studentId → [{subject, classType, present, total, ...risk}]
  const studentMap = {};
  for (const row of agg) {
    const sid = row._id.student.toString();
    if (!studentMap[sid]) studentMap[sid] = [];
    const risk = computeSubjectRisk({ present: row.present, total: row.total });
    studentMap[sid].push({
      subject: row._id.subject,
      classType: row._id.classType,
      present: row.present,
      total: row.total,
      ...risk,
    });
  }

  // Priority order for overall risk level
  const rankOf = { critical: 3, warning: 2, caution: 1, safe: 0 };

  const report = students.map((student) => {
    const subjects = (studentMap[student._id.toString()] || []).sort((a, b) =>
      a.subject.localeCompare(b.subject)
    );
    const atRiskSubjects = subjects.filter((s) => s.riskLevel !== "safe");

    const worstRank = atRiskSubjects.reduce(
      (max, s) => Math.max(max, rankOf[s.riskLevel] ?? 0),
      0
    );
    const overallRiskLevel =
      Object.keys(rankOf).find((k) => rankOf[k] === worstRank) || "safe";

    return {
      student: {
        _id: student._id,
        name: student.name,
        enrollmentNumber: student.enrollmentNumber,
        semester: student.semester,
        classCoordinator: student.classCoordinator,
      },
      subjects,
      atRiskSubjects,
      overallRiskLevel,
    };
  });

  return report;
}

/**
 * Scheduled job: compute risks, notify students who are critical/warning,
 * and notify coordinators of students under their watch.
 *
 * Deduplication: we only send one notification per student × subject × day
 * by checking if an identical alert notification was already sent today.
 */
export async function runRiskJob(io) {
  console.log("[RiskJob] Starting attendance risk scan…");

  const report = await computeRiskReport();
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const tomorrow = new Date(today);
  tomorrow.setDate(tomorrow.getDate() + 1);

  let notified = 0;

  for (const entry of report) {
    const { student, atRiskSubjects } = entry;
    if (atRiskSubjects.length === 0) continue;

    for (const sub of atRiskSubjects) {
      if (sub.riskLevel === "safe") continue;

      // Dedup: skip if a similar notification was sent today for this student+subject
      const alreadySent = await Notification.exists({
        recipient: student._id,
        type: "alert",
        title: { $regex: sub.subject, $options: "i" },
        createdAt: { $gte: today, $lt: tomorrow },
      });
      if (alreadySent) continue;

      let title, message;
      if (sub.riskLevel === "critical") {
        title = `⚠️ Low Attendance: ${sub.subject}`;
        message = `Your attendance in ${sub.subject} (${sub.classType}) is ${sub.currentPct}% — below the 75% requirement. You must attend ${sub.mustAttend} more consecutive class${sub.mustAttend === 1 ? "" : "es"} to recover.`;
      } else if (sub.riskLevel === "warning") {
        title = `🔔 Attendance Warning: ${sub.subject}`;
        message = `One more absence in ${sub.subject} (${sub.classType}) will drop you below 75%. Current: ${sub.currentPct}%.`;
      } else {
        // caution
        title = `📊 Attendance Caution: ${sub.subject}`;
        message = `You can miss only ${sub.canMiss} more class${sub.canMiss === 1 ? "" : "es"} in ${sub.subject} (${sub.classType}) before falling below 75%. Current: ${sub.currentPct}%.`;
      }

      // Notify student
      const notif = await Notification.create({
        recipient: student._id,
        title,
        message,
        type: "alert",
      });

      // Real-time push to student
      if (io) {
        io.to(`student_${student._id}`).emit("notification:new", { notification: notif });
      }

      notified++;
    }

    // Notify coordinator if this student has one and has critical subjects
    const criticalSubs = atRiskSubjects.filter((s) => s.riskLevel === "critical");
    if (criticalSubs.length > 0 && student.classCoordinator) {
      const coordAlreadySent = await Notification.exists({
        recipient: student.classCoordinator,
        type: "alert",
        message: { $regex: student.name, $options: "i" },
        createdAt: { $gte: today, $lt: tomorrow },
      });
      if (!coordAlreadySent) {
        const subList = criticalSubs.map((s) => `${s.subject} (${s.currentPct}%)`).join(", ");
        const coordNotif = await Notification.create({
          recipient: student.classCoordinator,
          title: `Student At Risk: ${student.name}`,
          message: `${student.name} (${student.enrollmentNumber || "N/A"}) has fallen below 75% in: ${subList}.`,
          type: "alert",
        });
        if (io) {
          io.to(`student_${student.classCoordinator}`).emit("notification:new", {
            notification: coordNotif,
          });
        }
      }
    }
  }

  console.log(`[RiskJob] Done. Sent ${notified} risk notifications.`);
  return notified;
}
