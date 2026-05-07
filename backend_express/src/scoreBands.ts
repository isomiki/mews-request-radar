import type { Label } from "./types";

// Score range per label, inclusive on both ends.
export const BAND_RANGES: Record<Label, { min: number; max: number }> = {
  CRITICAL: { min: 90, max: 100 },
  HIGH: { min: 70, max: 89 },
  MEDIUM: { min: 40, max: 69 },
  LOW: { min: 0, max: 39 },
};

// Notification lead-times (minutes before arrival), per label.
// Earlier = bigger number. Backend fires once per lead-time per request.
export const SCHEDULES: Record<Label, number[]> = {
  CRITICAL: [240, 120, 60, 30, 15, 5],
  HIGH: [120, 60, 30, 10],
  MEDIUM: [60, 20],
  LOW: [30],
};

// Final near-arrival reminder for active, incomplete requests. null means no
// final reminder for that band.
export const FINAL_REMINDER_LEADS: Record<Label, number | null> = {
  CRITICAL: 15,
  HIGH: 10,
  MEDIUM: null,
  LOW: null,
};

export const RISK_GUARDRAILS = {
  CRITICAL: [
    "allergy",
    "allergic",
    "anaphylaxis",
    "wheelchair",
    "accessibility",
    "medical",
  ],
  HIGH: ["anniversary", "birthday", "honeymoon", "crib"],
  MEDIUM: ["towels", "toiletries", "minibar"],
};

const LABEL_RANK: Record<Label, number> = {
  LOW: 0,
  MEDIUM: 1,
  HIGH: 2,
  CRITICAL: 3,
};

export interface RiskGuardrailMatch {
  label: Label;
  keyword: string;
}

function escapeRegExp(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function matchesKeyword(text: string, keyword: string): boolean {
  const normalizedText = text.toLowerCase();
  const normalizedKeyword = keyword.toLowerCase().trim();
  if (!normalizedKeyword) return false;

  // Substring matching keeps the demo guardrails simple and catches common
  // variants; the word-boundary fallback keeps whole-word intent explicit.
  if (normalizedText.includes(normalizedKeyword)) return true;

  return new RegExp(`\\b${escapeRegExp(normalizedKeyword)}\\b`, "i").test(
    text,
  );
}

export function findRiskGuardrailMatch(text: string): RiskGuardrailMatch | null {
  let best: RiskGuardrailMatch | null = null;
  for (const [label, keywords] of Object.entries(RISK_GUARDRAILS) as Array<
    [Label, string[]]
  >) {
    for (const keyword of keywords) {
      if (!matchesKeyword(text, keyword)) continue;
      if (!best || LABEL_RANK[label] > LABEL_RANK[best.label]) {
        best = { label, keyword };
      }
    }
  }
  return best;
}

export function higherRiskLabel(a: Label, b: Label): Label {
  return LABEL_RANK[a] >= LABEL_RANK[b] ? a : b;
}

export function clampScoreToBand(score: number, label: Label): number {
  const { min, max } = BAND_RANGES[label];
  if (Number.isNaN(score)) return Math.round((min + max) / 2);
  return Math.max(min, Math.min(max, Math.round(score)));
}

export function labelFromScore(score: number): Label {
  if (score >= 90) return "CRITICAL";
  if (score >= 70) return "HIGH";
  if (score >= 40) return "MEDIUM";
  return "LOW";
}
