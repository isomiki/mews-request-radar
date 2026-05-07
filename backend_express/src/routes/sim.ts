import { Router } from "express";
import { getSimState, pause, play, setSimTime } from "../scheduler";
import { formatHHMM } from "../utils/time";

const router = Router();

function stateBody() {
  const s = getSimState();
  return { simNowMs: s.simNowMs, simNowHHMM: formatHHMM(s.simNowMs), paused: s.paused };
}

// GET /sim/state
router.get("/state", (_req, res) => {
  res.json(stateBody());
});

// POST /sim/time { hhmm: "HH:MM" }
router.post("/time", (req, res) => {
  const body = req.body as Partial<{ hhmm: unknown }>;
  const hhmm = typeof body.hhmm === "string" ? body.hhmm : "";
  if (!hhmm) {
    res.status(400).json({ error: "hhmm (HH:MM) is required" });
    return;
  }
  try {
    setSimTime(hhmm);
  } catch (e) {
    res.status(400).json({ error: (e as Error).message });
    return;
  }
  res.json(stateBody());
});

// POST /sim/play
router.post("/play", (_req, res) => {
  play();
  res.json(stateBody());
});

// POST /sim/pause
router.post("/pause", (_req, res) => {
  pause();
  res.json(stateBody());
});

export default router;
