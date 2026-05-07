import express from "express";
import cors from "cors";
import { config } from "./config";
import { startScheduler } from "./scheduler";
import { seedScenarios, DEMO_ROOMS } from "./seeds";
import requestsRouter from "./routes/requests";
import simRouter from "./routes/sim";
import devicesRouter from "./routes/devices";
import adminRouter from "./routes/admin";
import eventsRouter from "./routes/events";

const app = express();

app.use(cors());
app.use(express.json({ limit: "256kb" }));

app.get("/health", (_req, res) => {
  res.json({ ok: true, demoRooms: DEMO_ROOMS });
});

app.use("/requests", requestsRouter);
app.use("/sim", simRouter);
app.use("/devices", devicesRouter);
app.use("/admin", adminRouter);
app.use("/events", eventsRouter);

const server = app.listen(config.port, "0.0.0.0", () => {
  console.log(`[server] listening on http://0.0.0.0:${config.port}`);
  startScheduler();
  // Seed once on startup. Idempotent so manual restarts don't duplicate.
  seedScenarios({ idempotent: true });
});

// SSE clients keep the connection alive; bump default timeouts so they don't
// get reaped during a slow demo.
server.headersTimeout = 0;
server.requestTimeout = 0;
server.keepAliveTimeout = 120_000;
