type Level = "info" | "warn" | "error" | "debug";

function line(level: Level, msg: string, meta?: Record<string, unknown>): void {
  const payload = meta ? ` ${JSON.stringify(meta)}` : "";
  const fn = level === "error" ? console.error : console.log;
  fn(`[cipa-wa] [${level}] ${msg}${payload}`);
}

/** Logger sem dados sensíveis (nunca logar token). */
export const logger = {
  info: (msg: string, meta?: Record<string, unknown>) => line("info", msg, meta),
  warn: (msg: string, meta?: Record<string, unknown>) => line("warn", msg, meta),
  error: (msg: string, meta?: Record<string, unknown>) => line("error", msg, meta),
  debug: (msg: string, meta?: Record<string, unknown>) => {
    if (process.env.DEBUG_WHATSAPP === "1") {
      line("debug", msg, meta);
    }
  },
};
