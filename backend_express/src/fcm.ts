import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import admin from "firebase-admin";
import { config } from "./config";
import { FINAL_REMINDER_LEADS } from "./scoreBands";
import { store } from "./store";
import { formatHHMM } from "./utils/time";
import type { RequestRecord } from "./types";

let initialized = false;
let initWarningLogged = false;

function maybeInit(): boolean {
  if (initialized) return true;
  const path = resolve(process.cwd(), config.firebaseServiceAccountPath);
  if (!existsSync(path)) {
    if (!initWarningLogged) {
      console.warn(
        `[fcm] Service account file not found at ${path}. Push notifications disabled.`,
      );
      console.warn(
        "[fcm] Place your Firebase Admin SDK service-account JSON there (NOT the android client config).",
      );
      initWarningLogged = true;
    }
    return false;
  }
  try {
    const raw = JSON.parse(readFileSync(path, "utf8"));
    if (raw.type !== "service_account") {
      if (!initWarningLogged) {
        console.warn(
          `[fcm] File at ${path} is not a service-account JSON (missing "type": "service_account"). Push disabled.`,
        );
        console.warn(
          "[fcm] You probably have the android google-services.json client config. Generate a new service account at Firebase Console -> Project Settings -> Service Accounts.",
        );
        initWarningLogged = true;
      }
      return false;
    }
    admin.initializeApp({
      credential: admin.credential.cert(raw),
    });
    initialized = true;
    console.log("[fcm] firebase-admin initialized.");
    return true;
  } catch (e) {
    if (!initWarningLogged) {
      console.warn("[fcm] Failed to init firebase-admin:", e);
      initWarningLogged = true;
    }
    return false;
  }
}

function snippet(text: string, max = 60): string {
  const t = text.replace(/\s+/g, " ").trim();
  return t.length <= max ? t : `${t.slice(0, max - 1)}\u2026`;
}

function lifecycleStatus(req: RequestRecord, simNow: number): string {
  if (req.status === "fulfilled") return "COMPLETED";
  if (req.scoring) {
    const lead = FINAL_REMINDER_LEADS[req.scoring.label];
    if (lead !== null && simNow >= req.arrivalEpochMs - lead * 60_000) {
      if (req.scoring.label === "CRITICAL") return "AT RISK";
      if (req.scoring.label === "HIGH") return "URGENT";
    }
  }

  if (!req.ownerDepartment) return "NEW";
  if (!req.acknowledgedAtSimMs) return "ASSIGNED";
  return "ACKNOWLEDGED";
}

function riskAndStatus(req: RequestRecord, simNow: number): string {
  const label = req.scoring?.label ?? "UNSCORED";
  return `${label} \u00b7 ${lifecycleStatus(req, simNow)}`;
}

async function sendToAll(
  req: RequestRecord,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<void> {
  if (!maybeInit()) return;

  const tokens = store.listDeviceTokens();
  if (tokens.length === 0) {
    console.warn(
      `[fcm] No registered devices; skipping push for request ${req.id}.`,
    );
    return;
  }

  for (const token of tokens) {
    try {
      const messageId = await admin.messaging().send({
        token,
        notification: { title, body },
        data,
        android: {
          priority: "high",
          notification: {
            channelId: "request_due",
            // Title/body inside `notification` are duplicated for OS-level
            // display when the app is killed. The data payload still arrives.
            title,
            body,
          },
        },
      });
      console.log(
        `[fcm] sent to ${token.slice(-8)}: ${title} (messageId=${messageId})`,
      );
    } catch (e) {
      const errAny = e as { code?: string; errorInfo?: { code?: string } };
      const code = errAny?.code ?? errAny?.errorInfo?.code ?? "";
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        console.warn(`[fcm] Removing stale token ${token.slice(0, 12)}...`);
        store.removeDevice(token);
      } else {
        console.warn(`[fcm] send error for token ${token.slice(0, 12)}...:`, e);
      }
    }
  }
}

export async function sendNotificationForFire(
  req: RequestRecord,
  leadMinutes: number,
  simNow: number,
): Promise<void> {
  const status = lifecycleStatus(req, simNow);
  await sendToAll(req, `Room ${req.room} \u2014 ${riskAndStatus(req, simNow)}`, `${req.arrivalToday} \u00b7 ${snippet(req.text)}`, {
    request_id: req.id,
    type: "request_due",
    lead_minutes: String(leadMinutes),
    fired_at_sim: formatHHMM(simNow),
    status_label: status,
  });
}

export async function sendAssignmentNotification(
  req: RequestRecord,
  simNow: number,
): Promise<void> {
  const preview = snippet(req.text, 80);
  const status = lifecycleStatus(req, simNow);
  await sendToAll(
    req,
    `[${riskAndStatus(req, simNow)}] request requires assignment: ${preview}`,
    `Room ${req.room} \u00b7 arrival ${req.arrivalToday}`,
    {
      request_id: req.id,
      type: "request_assignment_required",
      fired_at_sim: formatHHMM(simNow),
      status_label: status,
    },
  );
}

export async function sendFinalReminderNotification(
  req: RequestRecord,
  leadMinutes: number,
  simNow: number,
): Promise<void> {
  const owner = req.ownerDepartment ?? "unassigned";
  const status = lifecycleStatus(req, simNow);
  await sendToAll(
    req,
    `Room ${req.room} \u2014 ${riskAndStatus(req, simNow)}`,
    `${owner}: ${req.arrivalToday} arrival \u00b7 ${snippet(req.text)}`,
    {
      request_id: req.id,
      type: "request_final_reminder",
      lead_minutes: String(leadMinutes),
      fired_at_sim: formatHHMM(simNow),
      status_label: status,
    },
  );
}
