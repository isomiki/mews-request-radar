import { Router } from "express";
import { sseHub } from "../sseHub";
import { getSimState } from "../scheduler";
import { formatHHMM } from "../utils/time";

const router = Router();

// GET /events -- server-sent events stream.
router.get("/", (req, res) => {
  const id = sseHub.attach(res);
  // Send the current sim state immediately so a fresh client doesn't have to
  // wait for the next tick to know whether sim is paused.
  const s = getSimState();
  res.write(
    `event: sim:tick\ndata: ${JSON.stringify({
      simNowMs: s.simNowMs,
      simNowHHMM: formatHHMM(s.simNowMs),
      paused: s.paused,
    })}\n\n`,
  );

  req.on("close", () => sseHub.detach(id));
});

export default router;
