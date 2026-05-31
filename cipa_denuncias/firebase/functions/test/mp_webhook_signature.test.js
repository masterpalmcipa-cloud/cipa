const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");
const { validarAssinaturaWebhookMercadoPago } = require("../lib/saas/mp_webhook_signature");

function assinaturaMp(secret, dataId, requestId, ts) {
  const template = `id:${dataId};request-id:${requestId};ts:${ts};`;
  const v1 = crypto.createHmac("sha256", secret).update(template).digest("hex");
  return `ts=${ts},v1=${v1}`;
}

describe("mp_webhook_signature", () => {
  it("aceita HMAC válido", () => {
    const secret = "test-webhook-secret";
    const dataId = "12345";
    const requestId = "req-abc";
    const ts = "1700000000";
    const ok = validarAssinaturaWebhookMercadoPago({
      secret,
      xSignatureHeader: assinaturaMp(secret, dataId, requestId, ts),
      xRequestIdHeader: requestId,
      dataId,
    });
    assert.equal(ok, true);
  });

  it("rejeita assinatura inválida", () => {
    const ok = validarAssinaturaWebhookMercadoPago({
      secret: "secret",
      xSignatureHeader: "ts=1,v1=deadbeef",
      xRequestIdHeader: "req",
      dataId: "99",
    });
    assert.equal(ok, false);
  });

  it("secret vazio = modo legado (true)", () => {
    assert.equal(
      validarAssinaturaWebhookMercadoPago({
        secret: "",
        xSignatureHeader: "",
        xRequestIdHeader: "",
        dataId: "",
      }),
      true,
    );
  });
});
