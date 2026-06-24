import "dotenv/config";
import { writeFileSync } from "fs";
import { parseAttendanceWithGemini } from "../services/geminiService.js";

const students = [
  { _id: "1",  name: "AARADHYA RASSAY",     enrollmentNumber: "0818CL231001" },
  { _id: "2",  name: "ADARSH TIWARI",        enrollmentNumber: "0818CL231002" },
  { _id: "3",  name: "ADEESH JAIN",          enrollmentNumber: "0818CL231003" },
  { _id: "4",  name: "ADITYA CHOUKSEY",      enrollmentNumber: "0818CL231004" },
  { _id: "5",  name: "ADITYA SINGH RAJPUT",  enrollmentNumber: "0818CL231005" },
  { _id: "6",  name: "ALKESH PATIDAR",       enrollmentNumber: "0818CL231007" },
  { _id: "7",  name: "ANSHIKA PUNASE",       enrollmentNumber: "0818CL231008" },
  { _id: "8",  name: "KULDEEP SONI",         enrollmentNumber: "0818CL231037" },
  { _id: "9",  name: "ARPIT MISHRA",         enrollmentNumber: "0818CL231010" },
  { _id: "10", name: "ARYAN THAKUR",         enrollmentNumber: "0818CL231011" },
];

const log = [];

const tests = [
  "Only Kuldeep, Arpit, and roll 5 are present",
  "Absent: Anshika, 7, 0818CL231004",
  "Late: 1, 2, 3",
];

for (const prompt of tests) {
  log.push(`\nPrompt: "${prompt}"`);
  try {
    const r = await parseAttendanceWithGemini(students, prompt);
    log.push(`  Mode:      ${r.mode}`);
    log.push(`  Present:   ${r.present?.join(", ") || "—"}`);
    log.push(`  Absent:    ${r.absent?.join(", ")  || "—"}`);
    log.push(`  Late:      ${r.late?.join(", ")    || "—"}`);
    log.push(`  Unresolved:${r.unresolved?.join(", ") || "none"}`);
    log.push(`  Reasoning: ${r.reasoning}`);
  } catch (err) {
    log.push(`  ERROR: ${err.message}`);
  }
}

writeFileSync("scripts/gemini_result.txt", log.join("\n") + "\n");
