/**
 * notificationService — Feature 5: Automated Parent Messages.
 *
 * Two stages, kept separate so generation is idempotent and delivery is
 * retryable:
 *
 *   generateParentDefaulterMessages({term})
 *     Scans the precomputed overall AttendanceSummary for defaulters
 *     (classPct < 75) and creates ONE pending parent Notification per student
 *     per term (deduped via dedupeKey). No live attendance scan.
 *
 *   deliverPendingParentMessages({limit})
 *     A delivery worker that drains audience:"parent", deliveryStatus:"pending"
 *     notifications over the chosen channel (sms/email — stubbed here) and marks
 *     them sent/failed.
 *
 * The actual SMS/email gateway is stubbed (logged) — wiring a real provider is a
 * drop-in replacement in `dispatch()`.
 */

import AttendanceSummary from "../models/AttendanceSummary.js";
import User from "../models/User.js";
import Notification from "../models/Notification.js";
import ActivityLog from "../models/ActivityLog.js";
import { resolveTerm } from "../utils/term.js";

const MIN_PCT = 75;

function pickChannel(parent) {
  if (parent?.phone) return "sms";
  if (parent?.email) return "email";
  return null;
}

function buildBody(studentName, classPct) {
  return (
    `Dear Parent, this is an attendance alert from IIST. Your ward ${studentName} ` +
    `currently has ${classPct}% class attendance, which is below the required ` +
    `${MIN_PCT}%. Please ensure regular attendance.`
  ).slice(0, 500);
}

/**
 * Create pending parent notifications for all current defaulters in scope.
 * @returns {Promise<{created:number, skipped:number, total:number}>}
 */
export async function generateParentDefaulterMessages({ term, groupId } = {}) {
  const t = resolveTerm(term);
  const match = { term: t, scope: "overall", isDefaulter: true };
  if (groupId) match.groupId = groupId;

  const defaulters = await AttendanceSummary.find(match)
    .select("studentId classPct")
    .lean();

  let created = 0;
  let skipped = 0;

  for (const d of defaulters) {
    const student = await User.findById(d.studentId)
      .select("name enrollmentNumber student.parent")
      .lean();
    if (!student) {
      skipped++;
      continue;
    }
    const parent = student.student?.parent;
    const channel = pickChannel(parent);
    if (!channel) {
      skipped++; // no guardian contact on file
      continue;
    }

    const dedupeKey = `parent-defaulter:${d.studentId}:${t}`;
    try {
      const notif = await Notification.create({
        recipient: d.studentId, // the student User; guardian contact in parentContact
        title: "Attendance Alert (Parent)",
        message: buildBody(student.name, d.classPct),
        type: "attendance",
        relatedId: null,
        relatedModel: "AttendanceSummary",
        audience: "parent",
        channel,
        parentContact: {
          name: parent.name || "",
          phone: parent.phone || "",
          email: parent.email || "",
        },
        deliveryStatus: "pending",
        dedupeKey,
      });
      created++;
      await ActivityLog.create({
        performedBy: d.studentId, // system-generated; attribute to the student record
        action: "parent_message.generate",
        targetType: "Notification",
        targetId: notif._id,
        metadata: { term: t, classPct: d.classPct, channel },
      });
    } catch (e) {
      // Duplicate dedupeKey → already generated this term. Not an error.
      if (e.code === 11000) {
        skipped++;
        continue;
      }
      throw e;
    }
  }

  return { created, skipped, total: defaulters.length };
}

// Stubbed gateway. Replace with a real SMS/email provider call.
async function dispatch(notification) {
  const to =
    notification.channel === "sms"
      ? notification.parentContact?.phone
      : notification.parentContact?.email;
  if (!to) return { ok: false, error: "no contact" };
  console.log(
    `[parentMsg] (${notification.channel}) -> ${to}: ${notification.message.slice(0, 60)}…`
  );
  return { ok: true };
}

/**
 * Drain pending parent notifications.
 * @returns {Promise<{sent:number, failed:number}>}
 */
export async function deliverPendingParentMessages({ limit = 500 } = {}) {
  const pending = await Notification.find({
    audience: "parent",
    deliveryStatus: "pending",
  })
    .sort({ createdAt: 1 })
    .limit(limit);

  let sent = 0;
  let failed = 0;
  for (const notif of pending) {
    const result = await dispatch(notif);
    if (result.ok) {
      notif.deliveryStatus = "sent";
      notif.deliveredAt = new Date();
      sent++;
    } else {
      notif.deliveryStatus = "failed";
      failed++;
    }
    await notif.save();
  }
  return { sent, failed };
}

/**
 * Nightly orchestration: generate then attempt delivery.
 */
export async function runParentMessageJob(opts = {}) {
  const gen = await generateParentDefaulterMessages(opts);
  const del = await deliverPendingParentMessages(opts);
  console.log(
    `[parentMsgJob] generated=${gen.created} skipped=${gen.skipped} sent=${del.sent} failed=${del.failed}`
  );
  return { ...gen, ...del };
}
