import { HttpsError } from "firebase-functions/v2/https";

/** Alinhado ao app Flutter (`AppConstants.maxImageBytes`). */
export const MAX_ANEXO_BYTES = 5 * 1024 * 1024;

export function imagemUrlVazia(data: Record<string, unknown>): boolean {
  const v = data.imagemUrl;
  if (v === null || v === undefined) return true;
  if (typeof v === "string" && v.trim() === "") return true;
  return false;
}

export function resolveExtAndContentType(raw: string): { pathExt: string; contentType: string } {
  const e = raw.trim().toLowerCase();
  if (e === "jpg" || e === "jpeg") {
    return { pathExt: "jpg", contentType: "image/jpeg" };
  }
  if (e === "png") {
    return { pathExt: "png", contentType: "image/png" };
  }
  if (e === "webp") {
    return { pathExt: "webp", contentType: "image/webp" };
  }
  throw new HttpsError(
    "invalid-argument",
    "Extensão não permitida. Use jpg, jpeg, png ou webp.",
  );
}
