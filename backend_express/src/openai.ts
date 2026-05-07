import OpenAI from "openai";
import { config, assertOpenAiKey } from "./config";
import {
  BAND_RANGES,
  clampScoreToBand,
  findRiskGuardrailMatch,
  higherRiskLabel,
} from "./scoreBands";
import type { Label, Scoring, SubScores } from "./types";

let client: OpenAI | null = null;
function getClient(): OpenAI {
  if (!client) {
    assertOpenAiKey();
    client = new OpenAI({ apiKey: config.openaiApiKey });
  }
  return client;
}

// JSON schema enforced via OpenAI Structured Outputs (strict mode).
// We make the model commit to a label first, then a score in that band's range.
const responseSchema = {
  type: "object",
  additionalProperties: false,
  required: ["label", "composite_score", "sub_scores", "rationale"],
  properties: {
    label: {
      type: "string",
      enum: ["CRITICAL", "HIGH", "MEDIUM", "LOW"],
      description:
        "Risk band. Pick this FIRST. CRITICAL=safety/health or near-irreversible failure; HIGH=major guest impact or tight time; MEDIUM=meaningful but recoverable; LOW=cosmetic/easy.",
    },
    composite_score: {
      type: "integer",
      description:
        "Composite risk 0-100. MUST lie inside the chosen label's range: CRITICAL 90-100, HIGH 70-89, MEDIUM 40-69, LOW 0-39.",
    },
    sub_scores: {
      type: "object",
      additionalProperties: false,
      required: [
        "guest_impact",
        "time_sensitivity",
        "operational_complexity",
        "failure_risk",
        "revenue_loyalty_impact",
      ],
      properties: {
        guest_impact: {
          type: "integer",
          description:
            "Harm or delight potential 0-100. Allergies/accessibility/child-baby/VIP push this up. 0=trivial, 100=safety/health.",
        },
        time_sensitivity: {
          type: "integer",
          description:
            "How time-bound the action is 0-100. 0=any time, 100=narrow critical window.",
        },
        operational_complexity: {
          type: "integer",
          description:
            "Coordination cost 0-100. 0=single team trivial action, 100=multi-team handovers.",
        },
        failure_risk: {
          type: "integer",
          description:
            "Chance staff misexecute due to ambiguity or handovers 0-100. 0=crystal clear, 100=very ambiguous.",
        },
        revenue_loyalty_impact: {
          type: "integer",
          description:
            "Lifetime-value/upsell stakes 0-100. 0=none, 100=major loyalty signal.",
        },
      },
    },
    rationale: {
      type: "string",
      description:
        "1-3 sentence plain-language explanation of the scores. Will be shown verbatim to staff.",
    },
  },
} as const;

const systemPrompt = `You are a hotel operations risk assessor for guest pre-arrival requests.
Your job is to predict the operational and guest-experience risk of NOT executing the request well.

Decision procedure (follow exactly):
  1. Read the request carefully.
  2. FIRST decide the risk band by picking ONE label:
       CRITICAL  - safety/health hazards (e.g. severe allergies, medical, accessibility blockers), or commitments whose failure would be ~irreversible (e.g. cancelled anniversary surprise the guest will never get back).
       HIGH      - major guest impact, tight time window, or coordination across teams; not life/safety but a serious miss.
       MEDIUM    - meaningful but recoverable miss; ambiguous but probably-fine requests live here.
       LOW       - cosmetic / easy / "nice to have" items.
  3. THEN choose composite_score INSIDE the band's numeric range (CRITICAL 90-100, HIGH 70-89, MEDIUM 40-69, LOW 0-39). Pick a value that reflects severity within the band.
  4. Score each of the 5 sub-dimensions independently 0-100. They do NOT have to average to composite_score.
  5. Write a short rationale (1-3 sentences) the staff can act on.

Sub-score rubric:
  - guest_impact: harm or delight potential. Allergies, accessibility, anniversaries, children, VIPs raise this.
  - time_sensitivity: how narrow is the action window? Pre-arrival prep, before cleaning, before dinner, etc.
  - operational_complexity: how many teams/handovers? Housekeeping vs F&B vs maintenance vs front desk.
  - failure_risk: ambiguity in the wording, chained dependencies, vague phrasing. Higher = more likely to be misexecuted.
  - revenue_loyalty_impact: upsell, VIP, repeat-guest stakes. Honeymoon/anniversary/birthday raise this.

Be concise and decisive.`;

export async function scoreRequest(
  room: string,
  arrivalToday: string,
  text: string,
): Promise<Scoring> {
  const c = getClient();

  const userPrompt = `Score this request:
Room: ${room}
Arrival today: ${arrivalToday}
Request: ${text}`;

  const completion = await c.chat.completions.create({
    model: config.openaiModel,
    messages: [
      { role: "system", content: systemPrompt },
      { role: "user", content: userPrompt },
    ],
    response_format: {
      type: "json_schema",
      json_schema: {
        name: "RequestRiskAssessment",
        strict: true,
        schema: responseSchema,
      },
    },
  });

  const choice = completion.choices[0];
  const content = choice?.message?.content;
  if (!content) {
    throw new Error("OpenAI returned empty content");
  }

  // Strict mode guarantees JSON-parseable content matching the schema.
  const parsed = JSON.parse(content) as {
    label: Label;
    composite_score: number;
    sub_scores: SubScores;
    rationale: string;
  };

  const guardrail = findRiskGuardrailMatch(text);
  const finalLabel = guardrail
    ? higherRiskLabel(parsed.label, guardrail.label)
    : parsed.label;

  // Defensive clamping. The schema doesn't enforce numeric ranges (strict
  // mode doesn't support minimum/maximum), so we enforce them here. Guardrails
  // can only raise the minimum label; the score is then clamped into that band.
  const range = BAND_RANGES[finalLabel];
  const inBand =
    parsed.composite_score >= range.min &&
    parsed.composite_score <= range.max;
  const score = inBand
    ? parsed.composite_score
    : clampScoreToBand(parsed.composite_score, finalLabel);
  const clamp01_100 = (n: number) =>
    Math.max(0, Math.min(100, Math.round(Number.isFinite(n) ? n : 0)));

  const guardrailRationale =
    guardrail && finalLabel !== parsed.label
      ? ` Guardrail override: keyword "${guardrail.keyword}" requires at least ${guardrail.label} risk.`
      : "";

  return {
    label: finalLabel,
    composite_score: score,
    sub_scores: {
      guest_impact: clamp01_100(parsed.sub_scores.guest_impact),
      time_sensitivity: clamp01_100(parsed.sub_scores.time_sensitivity),
      operational_complexity: clamp01_100(
        parsed.sub_scores.operational_complexity,
      ),
      failure_risk: clamp01_100(parsed.sub_scores.failure_risk),
      revenue_loyalty_impact: clamp01_100(
        parsed.sub_scores.revenue_loyalty_impact,
      ),
    },
    rationale: `${parsed.rationale}${guardrailRationale}`,
  };
}
