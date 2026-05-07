import "dotenv/config";

export const config = {
  port: Number(process.env.PORT ?? 3000),
  openaiApiKey: process.env.OPENAI_API_KEY ?? "",
  openaiModel: process.env.OPENAI_MODEL ?? "gpt-4o-mini",
  firebaseServiceAccountPath:
    process.env.FIREBASE_SERVICE_ACCOUNT_PATH ?? "./serviceAccountKey.json",
  // Sim ticks every second of real time; 1 real second = 1 simulated minute.
  simTickIntervalMs: 1000,
  simMinutesPerRealSecond: 1,
  // Initial sim time: today at 07:00:00 local. Set on boot (paused).
  simInitialHour: 7,
  simInitialMinute: 0,
  // Verbose scheduler logging.
  verboseScheduler: (process.env.VERBOSE_SCHEDULER ?? "true") === "true",
};

export function assertOpenAiKey(): void {
  if (!config.openaiApiKey) {
    throw new Error(
      "OPENAI_API_KEY is missing. Set it in backend_express/.env"
    );
  }
}
