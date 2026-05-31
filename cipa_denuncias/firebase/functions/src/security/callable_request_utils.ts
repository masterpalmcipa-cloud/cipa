import type { CallableRequest } from "firebase-functions/v2/https";

/** IP do cliente (quando disponível) — nunca logar em texto claro em produção. */
export function callableClientIp(request: CallableRequest): string {
  const raw = request.rawRequest as
    | { ip?: string; headers?: Record<string, string | string[] | undefined> }
    | undefined;
  if (raw?.ip && String(raw.ip).trim()) return String(raw.ip).trim();
  const fwd = raw?.headers?.["x-forwarded-for"];
  if (typeof fwd === "string" && fwd.trim()) {
    return fwd.split(",")[0]?.trim() ?? "";
  }
  if (Array.isArray(fwd) && fwd[0]) return String(fwd[0]).trim();
  return "";
}
