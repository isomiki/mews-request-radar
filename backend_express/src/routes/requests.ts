import { Router } from "express";
import { v4 as uuidv4 } from "uuid";
import { store } from "../store";
import { scoreRequest } from "../openai";
import { sseHub } from "../sseHub";
import { attachSchedule, getSimNowMs } from "../scheduler";
import { todayAtHHMM, zeroSeconds } from "../utils/time";
import type { OwnerDepartment, RequestRecord } from "../types";

const router = Router();

const OWNER_DEPARTMENTS = new Set<OwnerDepartment>([
  "Housekeeping",
  "Front Office",
  "F&B",
  "Maintenance",
]);

// Helper: kick off (or restart) async scoring for a request.
async function scoreInBackground(id: string): Promise<void> {
  const req = store.getRequest(id);
  if (!req) return;
  try {
    const scoring = await scoreRequest(req.room, req.arrivalToday, req.text);
    const fresh = store.getRequest(id);
    if (!fresh) return; // deleted while we were scoring
    fresh.scoring = scoring;
    fresh.scoringState = "ok";
    attachSchedule(fresh, getSimNowMs());
    sseHub.broadcast("request:updated", fresh);
  } catch (e) {
    console.warn(`[scoring] request ${id} failed:`, e);
    const fresh = store.getRequest(id);
    if (!fresh) return;
    fresh.scoringState = "failed";
    fresh.scoring = null;
    fresh.fires = [];
    sseHub.broadcast("request:updated", fresh);
  }
}

// POST /requests
router.post("/", (req, res) => {
  const body = req.body as Partial<{
    room: unknown;
    arrival_today: unknown;
    text: unknown;
  }>;
  const room = typeof body.room === "string" ? body.room.trim() : "";
  const arrivalToday =
    typeof body.arrival_today === "string" ? body.arrival_today.trim() : "";
  const text = typeof body.text === "string" ? body.text.trim() : "";

  if (!room || !arrivalToday || !text) {
    res
      .status(400)
      .json({ error: "room, arrival_today (HH:MM), and text are required" });
    return;
  }
  let arrivalEpochMs: number;
  try {
    arrivalEpochMs = zeroSeconds(todayAtHHMM(arrivalToday));
  } catch (e) {
    res.status(400).json({ error: (e as Error).message });
    return;
  }

  const simNow = getSimNowMs();
  const record: RequestRecord = {
    id: uuidv4(),
    room,
    arrivalToday,
    arrivalEpochMs,
    text,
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

  // Fire-and-forget scoring.
  void scoreInBackground(record.id);

  res.status(201).json(record);
});

// GET /requests?include_fulfilled=true|false
router.get("/", (req, res) => {
  const includeFulfilled =
    String(req.query.include_fulfilled ?? "false").toLowerCase() === "true";
  const all = store.listRequests();
  const filtered = includeFulfilled
    ? all
    : all.filter((r) => r.status !== "fulfilled");
  res.json(filtered);
});

// GET /requests/:id
router.get("/:id", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  res.json(r);
});

// POST /requests/:id/fulfill
router.post("/:id/fulfill", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  if (!r.acknowledgedAtSimMs) {
    res.status(409).json({ error: "Request must be acknowledged before it can be fulfilled" });
    return;
  }
  r.status = "fulfilled";
  sseHub.broadcast("request:updated", r);
  res.json(r);
});

// POST /requests/:id/unfulfill
router.post("/:id/unfulfill", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  r.status = "active";
  sseHub.broadcast("request:updated", r);
  res.json(r);
});

// POST /requests/:id/assign { owner_department: "Housekeeping" | ... | null }
router.post("/:id/assign", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  const body = req.body as Partial<{ owner_department: unknown }>;
  const raw = body.owner_department;
  if (raw === null || raw === "") {
    r.ownerDepartment = null;
    r.assignedAtSimMs = null;
    r.acknowledgedAtSimMs = null;
    r.finalReminderFiredAtSimMs = null;
    sseHub.broadcast("request:updated", r);
    res.json(r);
    return;
  }
  if (typeof raw !== "string" || !OWNER_DEPARTMENTS.has(raw as OwnerDepartment)) {
    res.status(400).json({ error: "owner_department must be Housekeeping, Front Office, F&B, Maintenance, or null" });
    return;
  }
  r.ownerDepartment = raw as OwnerDepartment;
  r.assignedAtSimMs = getSimNowMs();
  sseHub.broadcast("request:updated", r);
  res.json(r);
});

// POST /requests/:id/acknowledge
router.post("/:id/acknowledge", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  if (!r.ownerDepartment) {
    res.status(409).json({ error: "Request must be assigned before it can be acknowledged" });
    return;
  }
  if (!r.acknowledgedAtSimMs) {
    r.acknowledgedAtSimMs = getSimNowMs();
  }
  sseHub.broadcast("request:updated", r);
  res.json(r);
});

// POST /requests/:id/rescore
router.post("/:id/rescore", (req, res) => {
  const r = store.getRequest(req.params.id);
  if (!r) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  r.scoringState = "pending";
  r.scoring = null;
  r.fires = [];
  if (!r.ownerDepartment) {
    r.assignmentNotificationFiredAtSimMs = null;
  }
  r.finalReminderFiredAtSimMs = null;
  sseHub.broadcast("request:updated", r);
  void scoreInBackground(r.id);
  res.json(r);
});

// DELETE /requests/:id
router.delete("/:id", (req, res) => {
  const id = req.params.id;
  const ok = store.deleteRequest(id);
  if (!ok) {
    res.status(404).json({ error: "Not found" });
    return;
  }
  sseHub.broadcast("request:deleted", { id });
  res.json({ ok: true });
});

export default router;
