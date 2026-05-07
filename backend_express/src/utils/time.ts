// Helpers for "today at HH:MM" math. Always uses the host machine's local TZ,
// which is fine because the demo runs entirely on one Mac.

export function todayAtHHMM(hhmm: string): number {
  const m = /^([0-9]{1,2}):([0-9]{2})$/.exec(hhmm.trim());
  if (!m) throw new Error(`Invalid HH:MM string: ${hhmm}`);
  const hour = Number(m[1]);
  const minute = Number(m[2]);
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    throw new Error(`Invalid HH:MM string: ${hhmm}`);
  }
  const d = new Date();
  d.setHours(hour, minute, 0, 0);
  return d.getTime();
}

export function formatHHMM(ms: number): string {
  const d = new Date(ms);
  const hh = String(d.getHours()).padStart(2, "0");
  const mm = String(d.getMinutes()).padStart(2, "0");
  return `${hh}:${mm}`;
}

// Truncate a timestamp to its containing minute (zero-out seconds & ms).
export function zeroSeconds(ms: number): number {
  const d = new Date(ms);
  d.setSeconds(0, 0);
  return d.getTime();
}
