import { config } from "./config";
import { sseHub } from "./sseHub";
import { store } from "./store";
import { FINAL_REMINDER_LEADS, SCHEDULES } from "./scoreBands";
import {
  sendAssignmentNotification,
  sendFinalReminderNotification,
  sendNotificationForFire,
} from "./fcm";
import { formatHHMM, todayAtHHMM, zeroSeconds } from "./utils/time";
import type { FireSlot, RequestRecord, SimState } from "./types";

// --- Simulated clock ---------------------------------------------------------
// Internal model: when running, simNow = simAnchorMs + (Date.now()-realAnchor).
// When paused, simNow = pausedAtSimMs.
//
// 1 real-second == config.simMinutesPerRealSecond simulated minutes.

type ClockState =
  | { mode: "running"; realAnchorMs: number; simAnchorMs: number }
  | { mode: "paused"; pausedAtSimMs: number };

let clock: ClockState = {
  mode: "paused",
  pausedAtSimMs: 0, // placeholder until init()
};

export function getSimNowMs(): number {
  if (clock.mode === "running") {
    const elapsedRealMs = Date.now() - clock.realAnchorMs;
    const elapsedSimMs = elapsedRealMs * 60 * config.simMinutesPerRealSecond;
    return clock.simAnchorMs + elapsedSimMs;
  }
  return clock.pausedAtSimMs;
}

export function getSimState(): SimState {
  return { simNowMs: getSimNowMs(), paused: clock.mode === "paused" };
}

export function setSimTime(hhmm: string): SimState {
  const ms = zeroSeconds(todayAtHHMM(hhmm));
  return setSimMs(ms);
}

export function setSimMs(targetMs: number): SimState {
  const target = zeroSeconds(targetMs);
  const wasPaused = clock.mode === "paused";
  // After re-anchoring, evaluate; rewind reset is handled inside.
  if (wasPaused) {
    clock = { mode: "paused", pausedAtSimMs: target };
  } else {
    clock = { mode: "running", realAnchorMs: Date.now(), simAnchorMs: target };
  }
  evaluateAll(target);
  const state = getSimState();
  sseHub.broadcast("sim:tick", {
    simNowMs: state.simNowMs,
    simNowHHMM: formatHHMM(state.simNowMs),
    paused: state.paused,
  });
  return state;
}

export function play(): SimState {
  if (clock.mode === "running") return getSimState();
  clock = {
    mode: "running",
    realAnchorMs: Date.now(),
    simAnchorMs: clock.pausedAtSimMs,
  };
  const state = getSimState();
  sseHub.broadcast("sim:tick", {
    simNowMs: state.simNowMs,
    simNowHHMM: formatHHMM(state.simNowMs),
    paused: state.paused,
  });
  return state;
}

export function pause(): SimState {
  if (clock.mode === "paused") return getSimState();
  const now = getSimNowMs();
  clock = { mode: "paused", pausedAtSimMs: now };
  const state = getSimState();
  sseHub.broadcast("sim:tick", {
    simNowMs: state.simNowMs,
    simNowHHMM: formatHHMM(state.simNowMs),
    paused: state.paused,
  });
  return state;
}

// --- Fire schedule per request ----------------------------------------------

export function buildFires(req: RequestRecord): FireSlot[] {
  if (!req.scoring) return [];
  const leads = SCHEDULES[req.scoring.label];
  return leads.map((lead) => ({
    leadMinutes: lead,
    fireAtSimMs: req.arrivalEpochMs - lead * 60_000,
    firedAtSimMs: null,
  }));
}

/**
 * Called when a request gains scoring (initial or rescore). Sets up `fires`.
 * Scored but unassigned requests do not activate the normal schedule yet; they
 * get a single assignment-required notification instead.
 */
export function attachSchedule(req: RequestRecord, simNow: number): void {
  req.fires = buildFires(req);
  if (!req.ownerDepartment && !req.assignmentNotificationFiredAtSimMs) {
    req.assignmentNotificationFiredAtSimMs = simNow;
    void issueAssignmentFire(req, simNow);
    if (clock.mode === "running") pause();
  }
}

// --- Evaluation tick --------------------------------------------------------

/**
 * Inspect every active request and fire/rewind as appropriate at simNow.
 * Idempotent: safe to call many times per tick.
 */
export function evaluateAll(simNow = getSimNowMs()): void {
  const requests = store.listRequests();
  let firedThisCall = 0;

  for (const req of requests) {
    if (req.status !== "active") continue;
    if (!req.scoring) continue; // UNSCORED never auto-fires
    const isAssigned = req.ownerDepartment !== null;
    const isAcknowledged = req.acknowledgedAtSimMs !== null;

    if (isAssigned && !isAcknowledged && req.fires.length > 0) {
      const finalLead = FINAL_REMINDER_LEADS[req.scoring.label];
      for (const slot of req.fires) {
        // Rewind reset: if simNow moved back before a slot we already fired,
        // allow it to fire again on the next forward sweep.
        if (slot.firedAtSimMs !== null && simNow < slot.fireAtSimMs) {
          slot.firedAtSimMs = null;
          if (config.verboseScheduler) {
            console.log(
              `[sched] reset fire for req ${req.id} lead=${slot.leadMinutes} (rewind)`,
            );
          }
          continue;
        }
        // Forward fire: time has crossed the slot's fireAt after assignment and
        // it's still before arrival.
        if (
          slot.firedAtSimMs === null &&
          simNow >= slot.fireAtSimMs &&
          simNow < req.arrivalEpochMs &&
          slot.fireAtSimMs >= (req.assignedAtSimMs ?? 0) &&
          slot.leadMinutes !== finalLead
        ) {
          slot.firedAtSimMs = simNow;
          firedThisCall++;
          void issueFire(req, slot.leadMinutes, simNow);
        }
      }
    }

    const lead = FINAL_REMINDER_LEADS[req.scoring.label];
    if (lead !== null) {
      const fireAt = req.arrivalEpochMs - lead * 60_000;
      if (req.finalReminderFiredAtSimMs !== null && simNow < fireAt) {
        req.finalReminderFiredAtSimMs = null;
        const matchingSlot = req.fires.find((slot) => slot.leadMinutes === lead);
        if (matchingSlot) matchingSlot.firedAtSimMs = null;
      }
      if (
        req.finalReminderFiredAtSimMs === null &&
        simNow >= fireAt &&
        simNow < req.arrivalEpochMs
      ) {
        req.finalReminderFiredAtSimMs = simNow;
        const matchingSlot = req.fires.find((slot) => slot.leadMinutes === lead);
        if (matchingSlot) matchingSlot.firedAtSimMs = simNow;
        firedThisCall++;
        void issueFinalReminderFire(req, lead, simNow);
      }
    }
  }

  // Auto-pause on any fire(s) this evaluation. Triggers exactly once even if
  // multiple requests fired in the same tick.
  if (firedThisCall > 0 && clock.mode === "running") {
    pause();
  }
}

async function issueFire(
  req: RequestRecord,
  leadMinutes: number,
  simNow: number,
): Promise<void> {
  if (config.verboseScheduler) {
    console.log(
      `[sched] FIRE req=${req.id} room=${req.room} label=${req.scoring?.label} lead=${leadMinutes} simNow=${formatHHMM(simNow)}`,
    );
  }
  sseHub.broadcast("notif:fired", {
    kind: "schedule",
    requestId: req.id,
    leadMinutes,
    firedAtSimMs: simNow,
  });
  try {
    await sendNotificationForFire(req, leadMinutes, simNow);
  } catch (e) {
    console.warn("[sched] sendNotificationForFire failed:", e);
  }
}

async function issueAssignmentFire(
  req: RequestRecord,
  simNow: number,
): Promise<void> {
  if (config.verboseScheduler) {
    console.log(
      `[sched] ASSIGNMENT req=${req.id} room=${req.room} label=${req.scoring?.label} simNow=${formatHHMM(simNow)}`,
    );
  }
  sseHub.broadcast("notif:fired", {
    kind: "assignment",
    requestId: req.id,
    leadMinutes: 0,
    firedAtSimMs: simNow,
  });
  try {
    await sendAssignmentNotification(req, simNow);
  } catch (e) {
    console.warn("[sched] sendAssignmentNotification failed:", e);
  }
}

async function issueFinalReminderFire(
  req: RequestRecord,
  leadMinutes: number,
  simNow: number,
): Promise<void> {
  if (config.verboseScheduler) {
    console.log(
      `[sched] FINAL req=${req.id} room=${req.room} label=${req.scoring?.label} lead=${leadMinutes} simNow=${formatHHMM(simNow)}`,
    );
  }
  sseHub.broadcast("notif:fired", {
    kind: "final_reminder",
    requestId: req.id,
    leadMinutes,
    firedAtSimMs: simNow,
  });
  try {
    await sendFinalReminderNotification(req, leadMinutes, simNow);
  } catch (e) {
    console.warn("[sched] sendFinalReminderNotification failed:", e);
  }
}

// --- Tick loop --------------------------------------------------------------

let tickTimer: NodeJS.Timeout | null = null;

export function startScheduler(): void {
  // Initialize sim clock at 07:00 today, paused.
  const initial = zeroSeconds(
    todayAtHHMM(
      `${String(config.simInitialHour).padStart(2, "0")}:${String(
        config.simInitialMinute,
      ).padStart(2, "0")}`,
    ),
  );
  clock = { mode: "paused", pausedAtSimMs: initial };
  console.log(
    `[sched] sim clock initialized at ${formatHHMM(initial)} (paused).`,
  );

  if (tickTimer) clearInterval(tickTimer);
  tickTimer = setInterval(() => {
    const simNow = getSimNowMs();
    // If paused, only re-broadcast the tick on whole minutes to keep UI alive.
    if (clock.mode === "paused") {
      // Avoid spamming SSE: emit once at startup; the play/pause/setTime methods
      // already broadcast on user changes.
      return;
    }
    evaluateAll(simNow);
    sseHub.broadcast("sim:tick", {
      simNowMs: simNow,
      simNowHHMM: formatHHMM(simNow),
      paused: false,
    });
  }, config.simTickIntervalMs);
}

export function stopScheduler(): void {
  if (tickTimer) {
    clearInterval(tickTimer);
    tickTimer = null;
  }
}
