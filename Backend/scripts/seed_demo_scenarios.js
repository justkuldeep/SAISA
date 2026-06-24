/**
 * seed_demo_scenarios.js
 *
 * The real AIML-S6 cohort has uniformly high attendance, so there are no natural
 * defaulters and no genuine "high-activity / low-class" anomalies to demo
 * Features 2–5 against. This script crafts two clearly-labeled scenarios by
 * adjusting the DERIVED AttendanceSummary cache (which is rebuildable from raw
 * data via backfill_summaries.js — re-running that restores the true values).
 *
 *   • DEFAULTER  : Kuldeep Soni (0818CL231037) — all subjects scaled to ~60%
 *                  → classPct < 75, isDefaulter = true (not an anomaly).
 *   • ANOMALY    : Aaradhya Rassay (0818CL231001) — class scaled to ~30% and
 *                  activity forced to ~90% → activityPct>80 AND classPct<40.
 *
 * Non-destructive to raw data. Idempotent (sets absolute values + recompute).
 * Dry-run by default; APPLY=YES writes. Report → scripts/_demo_scenarios_out.txt.
 */

import "dotenv/config";
import fs from "fs";
import mongoose from "mongoose";

import User from "../models/User.js";
import AttendanceSummary from "../models/AttendanceSummary.js";
import {
  pctOf,
  consecutiveToReach75,
  canMissWhileAbove75,
  recomputeOverall,
} from "../services/summaryService.js";
import { CURRENT_TERM } from "../utils/term.js";

const APPLY = process.env.APPLY === "YES";
const TERM = CURRENT_TERM;
const out = [];
const log = (...a) =>
  out.push(a.map((x) => (typeof x === "string" ? x : JSON.stringify(x))).join(" "));
const plan = (...a) => log(APPLY ? "[APPLY]" : "[DRY ]", ...a);

async function scaleSubjects(studentId, ratio) {
  const subs = await AttendanceSummary.find({ studentId, term: TERM, scope: "subject" });
  for (const d of subs) {
    const attended = Math.max(0, Math.floor(d.held * ratio));
    plan(`  subject ${d.subjectId}/${d.component}: ${d.attended}/${d.held} -> ${attended}/${d.held}`);
    if (APPLY) {
      d.attended = attended;
      d.pct = pctOf(attended, d.held);
      d.consecutiveToReach75 = consecutiveToReach75(d.held, attended);
      d.canMissWhileAbove75 = canMissWhileAbove75(d.held, attended);
      d.lastComputedAt = new Date();
      await d.save();
    }
  }
  return subs.length;
}

async function setActivity(studentId, total, attended, groupId, sectionId) {
  plan(`  activity -> ${attended}/${total}`);
  if (APPLY) {
    await AttendanceSummary.updateOne(
      { studentId, term: TERM, scope: "overall", subjectId: null, component: null },
      { $set: { activityTotal: total, activityAttended: attended, groupId, sectionId } },
      { upsert: true }
    );
  }
}

async function main() {
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 5000 });
  log(`Mode: ${APPLY ? "APPLY" : "DRY RUN"} | term=${TERM}`);

  const scenarios = [
    { enroll: "0818CL231037", role: "DEFAULTER", classRatio: 0.6, activity: null },
    { enroll: "0818CL231001", role: "ANOMALY", classRatio: 0.3, activity: { total: 10, attended: 9 } },
  ];

  for (const sc of scenarios) {
    const stu = await User.findOne({ enrollmentNumber: sc.enroll })
      .select("name enrollmentNumber student")
      .lean();
    if (!stu) {
      log(`! ${sc.enroll} not found — skipping ${sc.role}`);
      continue;
    }
    const groupId = stu.student?.groupId || null;
    log(`\n${sc.role}: ${stu.name} (${sc.enroll})`);
    const n = await scaleSubjects(stu._id, sc.classRatio);
    log(`  scaled ${n} subject summaries to ~${Math.round(sc.classRatio * 100)}%`);
    if (sc.activity) await setActivity(stu._id, sc.activity.total, sc.activity.attended, groupId, null);

    if (APPLY) {
      const o = await recomputeOverall(stu._id, TERM, { groupId });
      log(
        `  => classPct=${o.classPct} activityPct=${o.activityPct} overallPct=${o.overallPct} defaulter=${o.isDefaulter} anomaly=${o.isAnomaly}`
      );
    }
  }

  log(`\n${APPLY ? "APPLIED." : "DRY RUN complete. Re-run with APPLY=YES."}`);
  await mongoose.disconnect();
  fs.writeFileSync("scripts/_demo_scenarios_out.txt", out.join("\n"), "utf8");
}

main().catch((e) => {
  fs.writeFileSync("scripts/_demo_scenarios_out.txt", out.join("\n") + "\nERROR: " + e.stack, "utf8");
  process.exit(1);
});
