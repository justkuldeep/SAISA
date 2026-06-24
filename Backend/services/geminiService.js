/**
 * Gemini AI Service
 * Uses @google/genai SDK with AIzaSy API key from Google AI Studio.
 */

import { GoogleGenAI } from "@google/genai";

function getClient() {
  const apiKey = process.env.GEMINI_API_KEY;
  if (!apiKey || apiKey === "your_gemini_api_key_here") {
    throw new Error("GEMINI_API_KEY is not configured in .env");
  }
  return new GoogleGenAI({ apiKey });
}

function buildSystemInstruction() {
  return `You are an AI attendance assistant for a college ERP system.
Your ONLY job is to parse a faculty member's natural-language attendance instruction
and map it to a structured JSON decision.

You will receive:
1. A numbered student roster (index, name, enrollment number)
2. The faculty's free-text prompt

Rules:
- A student can be referenced by: serial number (1, 01, 001), partial name, full name,
  enrollment number (full or last 3-5 digits), nickname, or typo of their name.
- Be tolerant of typos, partial names, and mixed case.
- Detect the INTENT:
    "present_list"  -> faculty listed ONLY the students who ARE present (all others are absent)
    "absent_list"   -> faculty listed students who are ABSENT (all others are present)
    "late_list"     -> faculty listed students who are LATE (all others are present)
    "full_list"     -> faculty provided explicit status for every student
- Return ONLY valid JSON. No explanation, no markdown, no code fences.
- The JSON schema is exactly:
{
  "mode": "present_list" | "absent_list" | "late_list" | "full_list",
  "present": ["<enrollment_number>"],
  "absent":  ["<enrollment_number>"],
  "late":    ["<enrollment_number>"],
  "unresolved": ["<token_that_could_not_be_matched>"],
  "reasoning": "<one sentence explaining what you understood>"
}
- Always use the exact enrollment_number strings from the roster.
- If a token matches no student, add it to unresolved.
- Never invent students not on the roster.`;
}

function buildUserMessage(students, prompt) {
  const roster = students
    .map((s, i) => `${i + 1}. ${s.name} | ${s.enrollmentNumber || "N/A"}`)
    .join("\n");

  return `STUDENT ROSTER (${students.length} students):\n${roster}\n\nFACULTY INSTRUCTION:\n"${prompt}"\n\nRespond with JSON only.`;
}

export async function parseAttendanceWithGemini(students, prompt) {
  const ai = getClient();

  const response = await ai.models.generateContent({
    model: "gemini-2.5-flash-lite",
    config: {
      systemInstruction: buildSystemInstruction(),
      temperature: 0.1,
      maxOutputTokens: 1024,
    },
    contents: buildUserMessage(students, prompt),
  });

  const raw = response.text.trim();

  // Strip markdown code fences if Gemini adds them
  const cleaned = raw
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/i, "")
    .trim();

  let parsed;
  try {
    parsed = JSON.parse(cleaned);
  } catch {
    throw new Error(`Gemini returned invalid JSON: ${raw.substring(0, 300)}`);
  }

  if (!parsed.mode || !Array.isArray(parsed.present)) {
    throw new Error("Gemini response missing required fields.");
  }

  return parsed;
}
