import nodemailer from "nodemailer";
import type { Transporter } from "nodemailer";

/**
 * Infraestrutura SMTP única das Cloud Functions.
 * Fonte oficial: segredos `EMAIL_SMTP_URL` + `EMAIL_FROM` (URL no formato aceito pelo Nodemailer).
 */
export function tryCreateSmtpTransport(
  smtpUrl: string,
): { ok: true; transporter: Transporter } | { ok: false; error: string } {
  const u = String(smtpUrl ?? "").trim();
  if (!u) {
    return { ok: false, error: "SMTP URL vazia (configure EMAIL_SMTP_URL)." };
  }
  try {
    const transporter = nodemailer.createTransport(u);
    return { ok: true, transporter };
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : String(e);
    return { ok: false, error: msg };
  }
}

export async function sendSmtpMail(opts: {
  transporter: Transporter;
  from: string;
  to: string;
  subject: string;
  text: string;
  html?: string;
}): Promise<{ messageId?: string }> {
  const r = await opts.transporter.sendMail({
    from: opts.from,
    to: opts.to,
    subject: opts.subject,
    text: opts.text,
    html: opts.html,
  });
  return { messageId: r.messageId };
}
