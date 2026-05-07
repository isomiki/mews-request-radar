import { v4 as uuidv4 } from "uuid";
import { store } from "./store";
import { sseHub } from "./sseHub";
import { scoreRequest } from "./openai";
import { attachSchedule, getSimNowMs } from "./scheduler";
import { todayAtHHMM, zeroSeconds } from "./utils/time";
import type { RequestRecord } from "./types";

export const DEMO_ROOMS = [
  "101",
  "117",
  "205",
  "218",
  "305",
  "412",
  "510",
  "612",
  "707",
  "815",
];

interface Seed {
  room: string;
  arrivalToday: string;
  text: string;
}

export const SEED_SCENARIOS: Seed[] = [
  {
    room: "412",
    arrivalToday: "13:30",
    text: "Severe nut allergy \u2014 please ensure no nut-based snacks in the minibar and brief the F&B team.",
  },
  {
    room: "305",
    arrivalToday: "18:00",
    text: "It's our 10th wedding anniversary \u2014 please place a card and the bottle of champagne we ordered earlier.",
  },
  {
    room: "218",
    arrivalToday: "14:00",
    text: "Guest uses a wheelchair; please ensure the room is accessible and remove the desk chair to make space.",
  },
  {
    room: "510",
    arrivalToday: "16:00",
    text: "Could we get extra bath towels and toiletries?",
  },
  {
    room: "117",
    arrivalToday: "17:00",
    text: "Something nice for the kids please?",
  },
];

async function scoreSeed(id: string): Promise<void> {
  const req = store.getRequest(id);
  if (!req) return;
  try {
    const scoring = await scoreRequest(req.room, req.arrivalToday, req.text);
    const fresh = store.getRequest(id);
    if (!fresh) return;
    fresh.scoring = scoring;
    fresh.scoringState = "ok";
    attachSchedule(fresh, getSimNowMs());
    sseHub.broadcast("request:updated", fresh);
  } catch (e) {
    console.warn(`[seeds] scoring ${id} failed:`, e);
    const fresh = store.getRequest(id);
    if (!fresh) return;
    fresh.scoringState = "failed";
    fresh.scoring = null;
    fresh.fires = [];
    sseHub.broadcast("request:updated", fresh);
  }
}

/**
 * Add the scripted demo scenarios to the store.
 * `idempotent`: when true, skip seeding if any requests already exist.
 */
export function seedScenarios(opts: { idempotent: boolean }): void {
  if (opts.idempotent && store.listRequests().length > 0) {
    return;
  }
  const simNow = getSimNowMs();
  for (const seed of SEED_SCENARIOS) {
    const arrivalEpochMs = zeroSeconds(todayAtHHMM(seed.arrivalToday));
    const record: RequestRecord = {
      id: uuidv4(),
      room: seed.room,
      arrivalToday: seed.arrivalToday,
      arrivalEpochMs,
      text: seed.text,
      createdAtSimMs: simNow,
      status: "active",
      ownerDepartment: null,
      assignedAtSimMs: null,
      acknowledgedAtSimMs: null,
      scoring: null,
      scoringState: "pending",
      fires: [],
      assignmentNotificationFiredAtSimMs: null,
      finalReminderFiredAtSimMs: null,
    };
    store.putRequest(record);
    sseHub.broadcast("request:created", record);
    void scoreSeed(record.id);
  }
}
