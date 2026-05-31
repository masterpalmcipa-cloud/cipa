/**
 * Testes unitários das regras Firestore — psico_sessoes / mensagens.
 * Requer @firebase/rules-unit-testing (emulador Firestore em memória).
 */
const { readFileSync } = require("fs");
const { resolve } = require("path");
const { describe, it, before, after, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");

const RULES_PATH = resolve(__dirname, "../../firestore.rules");
const PROJECT_ID = "demo-masterpalm-psico-rules";

function firestoreEmulatorEndpoint() {
  const raw = (process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080").trim();
  const idx = raw.lastIndexOf(":");
  if (idx <= 0) return { host: "127.0.0.1", port: 8080 };
  return {
    host: raw.slice(0, idx),
    port: parseInt(raw.slice(idx + 1), 10) || 8080,
  };
}

const SESSION_ID = "sess-test-001";
const EMPRESA_ID = "emp-test-001";
const ADMIN_UID = "admin-test-uid";

async function seedPsicoFixture(context) {
  const db = context.firestore();
  await db.collection("empresas").doc(EMPRESA_ID).set({
    slug: "empresa-teste",
    ativo: true,
    nome: "Empresa Teste Rules",
  });
  await db.collection("usuarios_admin").doc(ADMIN_UID).set({
    ativo: true,
    empresaId: EMPRESA_ID,
    email: "admin@empresa-teste.local",
    role: "admin",
  });
  await db.collection("psico_sessoes").doc(SESSION_ID).set({
    empresaId: EMPRESA_ID,
    empresaSlug: "empresa-teste",
    protocolo: "PS-TEST-001",
    status: "aberta",
    pinHash: "deadbeef".repeat(8),
    pinSalt: "cafebabe".repeat(8),
    pinTentativasInvalidas: 0,
    createdAt: new Date(),
    updatedAt: new Date(),
  });
  await db
    .collection("psico_sessoes")
    .doc(SESSION_ID)
    .collection("mensagens")
    .doc("msg-001")
    .set({
      texto: "mensagem sensível",
      autor: "visitante",
      createdAt: new Date(),
    });
}

let testEnv;

describe("firestore.rules — psico_sessoes", () => {
  before(async () => {
    const rules = readFileSync(RULES_PATH, "utf8");
    const { host, port } = firestoreEmulatorEndpoint();
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: { rules, host, port },
    });
  });

  after(async () => {
    if (testEnv) await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await seedPsicoFixture(context);
    });
  });

  it("visitante não autenticado não lê sessão (get)", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(
      ctx.firestore().collection("psico_sessoes").doc(SESSION_ID).get(),
    );
  });

  it("visitante não autenticado não lista sessões", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(ctx.firestore().collection("psico_sessoes").get());
  });

  it("visitante não autenticado não lê mensagens", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(
      ctx
        .firestore()
        .collection("psico_sessoes")
        .doc(SESSION_ID)
        .collection("mensagens")
        .doc("msg-001")
        .get(),
    );
  });

  it("visitante não autenticado não lista mensagens", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(
      ctx
        .firestore()
        .collection("psico_sessoes")
        .doc(SESSION_ID)
        .collection("mensagens")
        .get(),
    );
  });

  it("usuário autenticado sem usuarios_admin não lê sessão (pinHash inacessível)", async () => {
    const ctx = testEnv.authenticatedContext("random-user", {
      email: "random@example.com",
      email_verified: true,
    });
    await assertFails(
      ctx.firestore().collection("psico_sessoes").doc(SESSION_ID).get(),
    );
  });

  it("admin autorizado da empresa lê sessão", async () => {
    const ctx = testEnv.authenticatedContext(ADMIN_UID, {
      email: "admin@empresa-teste.local",
      email_verified: true,
    });
    const snap = await assertSucceeds(
      ctx.firestore().collection("psico_sessoes").doc(SESSION_ID).get(),
    );
    assert.equal(snap.exists, true);
    assert.equal(snap.data().empresaId, EMPRESA_ID);
  });

  it("admin autorizado lê mensagens da sessão", async () => {
    const ctx = testEnv.authenticatedContext(ADMIN_UID, {
      email: "admin@empresa-teste.local",
      email_verified: true,
    });
    const snap = await assertSucceeds(
      ctx
        .firestore()
        .collection("psico_sessoes")
        .doc(SESSION_ID)
        .collection("mensagens")
        .doc("msg-001")
        .get(),
    );
    assert.equal(snap.data().texto, "mensagem sensível");
  });

  it("admin de outra empresa não lê sessão", async () => {
    const otherAdmin = "admin-outra-empresa";
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await context.firestore().collection("usuarios_admin").doc(otherAdmin).set({
        ativo: true,
        empresaId: "emp-outra",
        email: "outro@empresa.local",
      });
    });
    const ctx = testEnv.authenticatedContext(otherAdmin, {
      email: "outro@empresa.local",
      email_verified: true,
    });
    await assertFails(
      ctx.firestore().collection("psico_sessoes").doc(SESSION_ID).get(),
    );
  });

  it("visitante não cria sessão no Firestore", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(
      ctx.firestore().collection("psico_sessoes").add({
        empresaId: EMPRESA_ID,
        pinHash: "x",
        pinSalt: "y",
        status: "aberta",
      }),
    );
  });

  it("visitante não cria mensagem no Firestore", async () => {
    const ctx = testEnv.unauthenticatedContext();
    await assertFails(
      ctx
        .firestore()
        .collection("psico_sessoes")
        .doc(SESSION_ID)
        .collection("mensagens")
        .add({
          texto: "spam",
          autor: "visitante",
          createdAt: new Date(),
        }),
    );
  });
});
