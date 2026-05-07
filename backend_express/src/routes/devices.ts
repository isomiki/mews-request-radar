import { Router } from "express";
import { store } from "../store";

const router = Router();

// POST /devices { fcm_token }
router.post("/", (req, res) => {
  const body = req.body as Partial<{ fcm_token: unknown }>;
  const token = typeof body.fcm_token === "string" ? body.fcm_token.trim() : "";
  if (!token) {
    res.status(400).json({ error: "fcm_token is required" });
    return;
  }
  store.upsertDevice(token, Date.now());
  console.log(
    `[devices] registered token (suffix=${token.slice(-8)}); count=${store.listDeviceTokens().length}`,
  );
  res.json({ ok: true });
});

export default router;
