import { Router } from "express";
import { store } from "../store";
import { sseHub } from "../sseHub";
import { seedScenarios } from "../seeds";

const router = Router();

// POST /admin/reset -> clear all requests and re-seed scenarios.
router.post("/reset", (_req, res) => {
  store.clearRequests();
  sseHub.broadcast("admin:reset", {});
  seedScenarios({ idempotent: false });
  res.json({ ok: true });
});

// POST /admin/seed -> idempotent: only adds scenarios if their ids aren't present.
router.post("/seed", (_req, res) => {
  seedScenarios({ idempotent: true });
  res.json({ ok: true });
});

export default router;
