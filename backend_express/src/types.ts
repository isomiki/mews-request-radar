export type Label = "CRITICAL" | "HIGH" | "MEDIUM" | "LOW";
export type ScoringState = "pending" | "ok" | "failed";
export type RequestStatus = "active" | "fulfilled";
export type OwnerDepartment =
  | "Housekeeping"
  | "Front Office"
  | "F&B"
  | "Maintenance";

export interface SubScores {
  guest_impact: number;
  time_sensitivity: number;
  operational_complexity: number;
  failure_risk: number;
  revenue_loyalty_impact: number;
}

export interface Scoring {
  composite_score: number; // 0-100, always inside the band of `label`
  label: Label;
  sub_scores: SubScores;
  rationale: string;
}

export interface FireSlot {
  leadMinutes: number;
  fireAtSimMs: number; // arrivalEpochMs - leadMinutes*60_000
  firedAtSimMs: number | null;
}

export interface RequestRecord {
  id: string;
  room: string;
  arrivalToday: string; // "HH:MM"
  arrivalEpochMs: number;
  text: string;
  createdAtSimMs: number;
  status: RequestStatus;
  ownerDepartment: OwnerDepartment | null;
  assignedAtSimMs: number | null;
  acknowledgedAtSimMs: number | null;
  scoring: Scoring | null;
  scoringState: ScoringState;
  fires: FireSlot[]; // empty until scored, recomputed on (re)score
  assignmentNotificationFiredAtSimMs: number | null;
  finalReminderFiredAtSimMs: number | null;
}

export interface SimState {
  simNowMs: number;
  paused: boolean;
}

export interface DeviceRecord {
  fcmToken: string;
  registeredAtMs: number;
}
