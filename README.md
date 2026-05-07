# Request Radar Prototype

Demo system for pre-arrival hotel guest requests. The backend scores each request with OpenAI, applies deterministic risk guardrails, creates a notification schedule, and sends Android push notifications through Firebase Cloud Messaging. The Flutter app lets staff assign, acknowledge, complete, and debug each request against a simulated clock.

Single user, single Android phone, all running locally from a PC.

```
┌────────────────────────┐               ┌─────────────────────────────┐
│ Flutter Request Radar  │  HTTP + SSE   │ Express on the PC (port     │
│ on Android phone       │ ────────────▶ │ 3000): in-memory store,     │
│                        │ ◀──────────── │ sim clock, scheduler, OpenAI│
│                        │   FCM push    │ scoring, FCM dispatch       │
└────────────────────────┘               └─────────────────────────────┘
                ▲                                     │
                │ push via Google FCM                 │ HTTPS
                └─────────────────────────────────────┘
```

## Repo Layout

- `backend_express/` - Node 20 + TypeScript + Express 5
- `frontend_flutter/` - Flutter 3.38 (`fvm` pinned in `.fvmrc`)

## One-Time Setup

### 1. OpenAI Key

Edit `backend_express/.env` and set `OPENAI_API_KEY=sk-...`. The model defaults to `gpt-4o-mini`.

### 2. Firebase Project

You need two different JSON files from the same Firebase project.

| File                           | Where it goes                                                                                              | What it is                                                                                                                                                   |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Admin SDK service-account JSON | `backend_express/serviceAccountKey.json` by default, or whatever `FIREBASE_SERVICE_ACCOUNT_PATH` points to | Server-only secret. Has `"type": "service_account"`. Generate at Firebase Console -> Project Settings -> Service Accounts -> Generate new private key.       |
| Android `google-services.json` | `frontend_flutter/android/app/google-services.json`                                                        | Android client config. Does not have `"type": "service_account"`. Download from Firebase Console -> Project Settings -> General -> Your apps -> Android app. |

The Android app id currently configured in Gradle is `com.marinbelec.requestradar`.

Both Firebase files are ignored by git.

### 3. Backend Dependencies

```bash
cd backend_express
npm install
```

### 4. Flutter Dependencies

```bash
cd frontend_flutter
fvm flutter pub get
```

## Running The Demo

Use two terminals.

### Terminal A: Backend

```bash
cd backend_express
npm run dev
```

Expected logs:

```text
[server] listening on http://0.0.0.0:3000
[sched] sim clock initialized at 07:00 (paused).
[fcm] firebase-admin initialized.
```

The backend seeds five scripted scenarios on boot: allergy, anniversary, wheelchair, toiletries, and an ambiguous kids request.

### Terminal B: Flutter

The phone must reach the PC at `http://<PC-LAN-IP>:3000`.

```bash
cd frontend_flutter
ipconfig getifaddr en0
fvm flutter run --dart-define=API_BASE_URL=http://192.168.1.42:3000
```

Replace `192.168.1.42` with your PC's LAN IP. Phone and PC must be on the same Wi-Fi. On macOS, accept the firewall prompt for `node`.

USB fallback:

```bash
adb reverse tcp:3000 tcp:3000
fvm flutter run --dart-define=API_BASE_URL=http://localhost:3000
```

On first launch, accept the Android `POST_NOTIFICATIONS` permission.

## Risk Scoring

Each request is scored by OpenAI using a strict JSON schema:

- The model chooses a risk label first: `CRITICAL`, `HIGH`, `MEDIUM`, or `LOW`.
- The model then chooses a composite score inside that label's range.
- The backend clamps invalid scores into the final label's allowed band.
- The UI shows the composite score, five sub-scores, and the rationale verbatim.

Risk bands:

| Band       | Score Range |
| ---------- | ----------: |
| `CRITICAL` |      90-100 |
| `HIGH`     |       70-89 |
| `MEDIUM`   |       40-69 |
| `LOW`      |        0-39 |

### Deterministic Guardrails

The backend also applies keyword guardrails from `backend_express/src/scoreBands.ts` after AI scoring.

- Matching is case-insensitive.
- Matching uses substring-style matching, with word-boundary regex fallback.
- Guardrails can only raise the minimum risk label; they never lower it.
- If a guardrail raises the label, the score is clamped into the raised band's range.
- The rationale gets a short appended note, for example: `Guardrail override: keyword "allergy" requires at least CRITICAL risk.`

Current demo guardrails:

| Minimum Band | Keywords                                                                       |
| ------------ | ------------------------------------------------------------------------------ |
| `CRITICAL`   | `allergy`, `allergic`, `anaphylaxis`, `wheelchair`, `accessibility`, `medical` |
| `HIGH`       | `anniversary`, `birthday`, `honeymoon`, `crib`                                 |
| `MEDIUM`     | `towels`, `toiletries`, `minibar`                                              |

## Request Workflow

Requests now move through an assignment-gated lifecycle.

1. A request is created with room, arrival time, and request text.
2. AI scoring runs in the background.
3. Once scored, the backend creates the normal notification schedule but does not activate it yet.
4. A single assignment-required push is sent: `[LABEL · NEW] request requires assignment: [preview]`.
5. Staff assigns an owner department.
6. The normal risk-based notification schedule becomes active.
7. Staff acknowledges the request once someone is working on it.
8. Acknowledgement stops the normal schedule.
9. Critical/high incomplete requests can still get one final near-arrival escalation reminder, even if they are new, assigned, or acknowledged.
10. Only acknowledged requests can be marked fulfilled/completed.

Owner departments:

- `Housekeeping`
- `Front Office`
- `F&B`
- `Maintenance`

Completion is enforced by the backend. `POST /requests/:id/fulfill` returns `409` if the request has not been acknowledged.

## Status Labels

The app and notifications show a lifecycle status label alongside the risk label.

| State                                                | Status Label   |
| ---------------------------------------------------- | -------------- |
| Active and unassigned                                | `New`          |
| Assigned but not acknowledged                        | `Assigned`     |
| Acknowledged and still outside final reminder window | `Acknowledged` |
| Incomplete critical request within 15 min of arrival | `At risk`      |
| Incomplete high request within 10 min of arrival     | `Urgent`       |
| Fulfilled                                            | `Completed`    |

Examples:

- Allergy request: `CRITICAL · New` -> `CRITICAL · Assigned` -> `CRITICAL · Acknowledged` -> `CRITICAL · At risk` -> `CRITICAL · Completed`
- If the allergy request is still new or assigned at 15 min before arrival, it also shows `CRITICAL · At risk`.
- Medium request: `MEDIUM · New` -> `MEDIUM · Assigned` -> `MEDIUM · Acknowledged` -> `MEDIUM · Completed`

## Notification Scheduling

Normal notification schedules are deterministic by risk band:

| Band       | Lead-Times Before Arrival   |
| ---------- | --------------------------- |
| `CRITICAL` | 240, 120, 60, 30, 15, 5 min |
| `HIGH`     | 120, 60, 30, 10 min         |
| `MEDIUM`   | 60, 20 min                  |
| `LOW`      | 30 min                      |

Important behavior:

- Normal schedule slots are created after scoring.
- Normal schedule slots do not send pushes while the request is unassigned.
- After assignment, only future schedule slots can fire.
- After acknowledgement, the normal schedule stops.
- The final near-arrival escalation reminder is separate from the normal schedule and can fire for any incomplete critical/high request.
- Fulfilled/completed requests send no more notifications.
- Every notification fire auto-pauses the sim clock so demos do not run past the event.
- Rewinding the slider before a previously fired slot clears that slot so it can be replayed.

Final escalation reminders for incomplete requests:

| Band       | Final Reminder        |
| ---------- | --------------------- |
| `CRITICAL` | 15 min before arrival |
| `HIGH`     | 10 min before arrival |
| `MEDIUM`   | none                  |
| `LOW`      | none                  |

## Simulated Clock

- The sim starts paused at 07:00.
- 1 simulated minute = 1 real second while running.
- The Simulation tab can play/pause and jump the clock with a 00:00-23:59 slider.
- The scheduler evaluates against simulated time, not wall-clock time.

## App Tabs

### Requests

- Sorted by composite score descending, then arrival time ascending.
- Unscored/failed active requests are pinned at the top.
- Each row shows risk badge + lifecycle status badge.
- Tap a row to open details.
- Swipe left to delete.
- AppBar toggle switches between active and fulfilled requests.

### Request Detail

- Shows room, arrival time, countdown, risk badge, and status badge.
- Shows full request text.
- Shows owner dropdown: unassigned, Housekeeping, Front Office, F&B, Maintenance.
- Acknowledge button is disabled until the request is assigned.
- Mark fulfilled button is disabled until the request is acknowledged.
- Shows AI sub-scores and rationale.
- Shows notification schedule and final reminder status.

### Simulation

- Large simulated time display and running/paused chip.
- Slider, previous/next minute chevrons, and play/pause controls.
- Add reservation form with room, arrival time, and request text.

### Debug

- Sim state and SSE connection status.
- Reset/reseed/refresh buttons.
- Recent notification fires with fire kind: assignment, schedule, final reminder.
- Per-request timeline showing owner, acknowledgement, schedule slots, and due/fired state.

## Backend API Reference

| Method   | Path                                          | Purpose                                                      |
| -------- | --------------------------------------------- | ------------------------------------------------------------ | ------------- |
| `GET`    | `/health`                                     | Sanity ping                                                  |
| `GET`    | `/requests?include_fulfilled=<true or false>` |                                                              | List requests |
| `GET`    | `/requests/:id`                               | Get one request                                              |
| `POST`   | `/requests` `{room, arrival_today, text}`     | Create request; scoring runs in background                   |
| `POST`   | `/requests/:id/assign` `{owner_department}`   | Assign or unassign owner department. Use `null` to unassign. |
| `POST`   | `/requests/:id/acknowledge`                   | Mark assigned request as acknowledged                        |
| `POST`   | `/requests/:id/fulfill`                       | Mark fulfilled; requires acknowledgement                     |
| `POST`   | `/requests/:id/unfulfill`                     | Move fulfilled request back to active                        |
| `POST`   | `/requests/:id/rescore`                       | Re-run AI scoring and guardrails                             |
| `DELETE` | `/requests/:id`                               | Delete request                                               |
| `GET`    | `/sim/state`                                  | Get `{simNowMs, simNowHHMM, paused}`                         |
| `POST`   | `/sim/time` `{hhmm}`                          | Jump sim clock, seconds zeroed                               |
| `POST`   | `/sim/play`                                   | Resume sim clock                                             |
| `POST`   | `/sim/pause`                                  | Pause sim clock                                              |
| `POST`   | `/devices` `{fcm_token}`                      | Register/refresh Android FCM token                           |
| `POST`   | `/admin/reset`                                | Clear requests and reseed                                    |
| `POST`   | `/admin/seed`                                 | Seed if empty                                                |
| `GET`    | `/events`                                     | SSE stream                                                   |

SSE events:

- `request:created`
- `request:updated`
- `request:deleted`
- `sim:tick`
- `notif:fired`
- `admin:reset`

The SSE stream sends a `: ping` heartbeat every 15 seconds.

## Common Gotchas

- `Backend unreachable` in the app means the phone cannot reach `API_BASE_URL`; check LAN IP, macOS firewall, Wi-Fi, or `adb reverse`.
- No push notifications means the device token may not be registered; check backend logs for `[devices] registered token ...` and make sure Android notification permission is enabled.
- `[fcm] Service account file not found` means `FIREBASE_SERVICE_ACCOUNT_PATH` points to a missing file.
- `[fcm] File at ... is not a service-account JSON` means the Android client `google-services.json` was placed on the backend by mistake.
- `OPENAI_API_KEY is missing` means scoring cannot run; failed/unscored requests can be retried from the UI after setting the key.

## Out Of Scope

- iOS support.
- Auth, roles, and multi-user assignment.
- Persistent storage; state is in memory and resets on backend restart.
- Production dispatch queues, retries, audit logs, or escalations beyond the demo final-reminder rule.
- Human review prompt for low confidence risk assessment.
