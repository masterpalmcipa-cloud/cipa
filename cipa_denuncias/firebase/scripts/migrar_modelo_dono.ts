/**
 * Migração / provisionamento — modelo com dono MasterPalm.
 *
 * - Garante usuário no Firebase Authentication: masterpalm26@gmail.com (cria se não existir).
 * - Atualiza ou cria `usuarios_admin/{uid}` com role `dono`, e-mail alinhado e campos mínimos.
 * - Garante documento inicial `config/app` (textos globais; merge sem apagar chaves existentes).
 *
 * O e-mail do dono deve ser o mesmo de `lib/core/constants/masterpalm_dono.dart` e das firestore.rules.
 *
 * Uso (PowerShell):
 *   cd firebase/scripts
 *   npx tsx migrar_modelo_dono.ts --dry-run
 *   $env:CIPA_DONO_PASSWORD="SenhaSegura123!"   # obrigatório na primeira criação do Auth
 *   $env:CIPA_DONO_EMPRESA_ID="id_do_doc_empresas"
 *   npx tsx migrar_modelo_dono.ts --apply
 *
 * Variáveis opcionais:
 *   CIPA_DONO_NOME          — padrão: "MasterPalm (Dono)"
 *   CIPA_DONO_EMPRESA_ID    — ID em empresas/ (obrigatório no --apply se não houver nenhuma empresa)
 *   CIPA_DONO_PASSWORD      — senha inicial se o usuário Auth for criado agora
 *
 * Credenciais: service-account.local.json nesta pasta ou GOOGLE_APPLICATION_CREDENTIALS (como seed_cipa.ts).
 */

import { applicationDefault, cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore, type Firestore } from "firebase-admin/firestore";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
const LOCAL_SERVICE_ACCOUNT_JSON = join(SCRIPT_DIR, "service-account.local.json");
const EXPECTED_PROJECT_ID = "masterpalm-cipa";

/** Igual ao app Dart `MasterpalmDono.email` e às regras `isDonoMasterPalm`. */
const DONO_EMAIL = "masterpalm26@gmail.com";

function applyLocalServiceAccountFallback(): void {
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim()) return;
  if (!existsSync(LOCAL_SERVICE_ACCOUNT_JSON)) return;
  process.env.GOOGLE_APPLICATION_CREDENTIALS = LOCAL_SERVICE_ACCOUNT_JSON;
  console.log("[credenciais] Usando service-account.local.json nesta pasta.");
}

async function assertGoogleCredentials(): Promise<void> {
  const credPath = process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim();
  if (credPath) {
    const p = resolve(credPath);
    if (!existsSync(p)) {
      console.error(`GOOGLE_APPLICATION_CREDENTIALS inexistente: ${p}`);
      process.exit(1);
    }
    return;
  }
  console.error(
    "Defina GOOGLE_APPLICATION_CREDENTIALS ou coloque service-account.local.json em firebase/scripts/",
  );
  process.exit(1);
}

function initFirebase(): App {
  const projectId =
    process.env.GOOGLE_CLOUD_PROJECT?.trim() ||
    process.env.FIREBASE_PROJECT_ID?.trim() ||
    EXPECTED_PROJECT_ID;

  if (getApps().length > 0) {
    return getApps()[0]!;
  }

  const credPath = process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim();
  if (credPath) {
    const p = resolve(credPath);
    if (existsSync(p)) {
      const raw = readFileSync(p, "utf8");
      const json = JSON.parse(raw) as Record<string, unknown>;
      return initializeApp({
        credential: cert(json as Parameters<typeof cert>[0]),
        projectId: (typeof json.project_id === "string" ? json.project_id : null) || projectId,
      });
    }
    throw new Error(`Arquivo de credenciais inexistente: ${p}`);
  }

  return initializeApp({
    credential: applicationDefault(),
    projectId,
  });
}

function authErrorCode(err: unknown): string {
  if (err && typeof err === "object" && "code" in err) {
    return String((err as { code: unknown }).code);
  }
  return "";
}

async function resolverEmpresaId(db: Firestore, explicit: string | undefined): Promise<string> {
  const trimmed = explicit?.trim();
  if (trimmed) {
    const snap = await db.collection("empresas").doc(trimmed).get();
    if (!snap.exists) {
      throw new Error(`CIPA_DONO_EMPRESA_ID="${trimmed}" — documento não existe em empresas/.`);
    }
    return trimmed;
  }
  const first = await db.collection("empresas").limit(1).get();
  if (first.empty) {
    throw new Error(
      "Não há empresas no Firestore. Crie uma (ex.: npm run seed) ou defina CIPA_DONO_EMPRESA_ID.",
    );
  }
  const id = first.docs[0]!.id;
  console.log("[empresa] Usando primeira empresa encontrada:", id);
  return id;
}

async function main(): Promise<void> {
  const dryRun = process.argv.includes("--dry-run");
  const apply = process.argv.includes("--apply");
  if (!dryRun && !apply) {
    console.error("Informe --dry-run ou --apply");
    process.exit(1);
  }
  if (dryRun && apply) {
    console.error("Use apenas um: --dry-run ou --apply");
    process.exit(1);
  }

  applyLocalServiceAccountFallback();
  await assertGoogleCredentials();
  const app = initFirebase();
  if (app.options.projectId !== EXPECTED_PROJECT_ID) {
    console.error(
      `[ABORT] Projeto ativo é "${app.options.projectId}", esperado "${EXPECTED_PROJECT_ID}".`,
    );
    process.exit(1);
  }

  const db = getFirestore(app);
  const auth = getAuth(app);

  const nomeDono = process.env.CIPA_DONO_NOME?.trim() || "MasterPalm (Dono)";
  const senha = process.env.CIPA_DONO_PASSWORD?.trim() || "";
  const empresaIdEnv = process.env.CIPA_DONO_EMPRESA_ID?.trim();

  console.log("Modo:", dryRun ? "DRY-RUN (nada será gravado)" : "APPLY");
  console.log("Projeto:", app.options.projectId);
  console.log("E-mail dono:", DONO_EMAIL);

  let uid: string | undefined;
  let authExisted = false;

  try {
    const existing = await auth.getUserByEmail(DONO_EMAIL);
    uid = existing.uid;
    authExisted = true;
    console.log("[Auth] Usuário já existe:", DONO_EMAIL, "uid=", uid);
  } catch (e: unknown) {
    if (authErrorCode(e) !== "auth/user-not-found") {
      throw e;
    }
    if (dryRun) {
      console.log("[Auth] Usuário NÃO existe — em --apply será criado (exige CIPA_DONO_PASSWORD).");
      uid = "(novo-uid)";
    } else {
      if (senha.length < 8) {
        throw new Error(
          "Usuário Auth não existe. Defina CIPA_DONO_PASSWORD com pelo menos 8 caracteres para criar.",
        );
      }
      const created = await auth.createUser({
        email: DONO_EMAIL,
        password: senha,
        emailVerified: false,
        displayName: nomeDono,
      });
      uid = created.uid;
      console.log("[Auth] Usuário criado:", DONO_EMAIL, "uid=", uid);
    }
  }

  const empresaId = await resolverEmpresaId(db, empresaIdEnv);
  console.log("[Firestore] empresaId vinculado ao dono:", empresaId);

  const patchUsuarioAdmin: Record<string, unknown> = {
    email: DONO_EMAIL,
    nome: nomeDono,
    empresaId,
    role: "dono",
    ativo: true,
    planoContrato: "free",
    assinaturaStatus: "gratuito",
    updatedAt: FieldValue.serverTimestamp(),
  };

  const patchConfigApp: Record<string, unknown> = {
    textoAjudaPlanos:
      "Escolha o plano no cadastro. Planos pagos incluem 7 dias de trial antes da cobrança (integração futura).",
    emailSuporte: DONO_EMAIL,
    observacoesDono: "Documento criado/atualizado pelo script migrar_modelo_dono.ts",
    updatedAt: FieldValue.serverTimestamp(),
  };

  if (dryRun) {
    console.log("\n[DRY-RUN] usuarios_admin/{uid} — merge:");
    console.log(
      JSON.stringify({ ...patchUsuarioAdmin, updatedAt: "<serverTimestamp>" }, null, 2),
    );
    console.log(
      "[DRY-RUN] createdAt será definido só se o documento ainda não existir (no --apply).",
    );
    console.log("\n[DRY-RUN] config/app — merge:");
    console.log(JSON.stringify({ ...patchConfigApp, updatedAt: "<serverTimestamp>" }, null, 2));
    if (authExisted && uid) {
      console.log("\n[DRY-RUN] Auth: atualizar displayName para:", nomeDono, "(opcional em apply)");
    }
    console.log("\nNenhuma alteração aplicada. Rode com --apply para executar.");
    return;
  }

  if (!uid || uid === "(novo-uid)") {
    throw new Error("UID inválido após Auth.");
  }

  await auth.updateUser(uid, { displayName: nomeDono });

  const uaRef = db.collection("usuarios_admin").doc(uid);
  const uaSnap = await uaRef.get();
  if (!uaSnap.exists) {
    patchUsuarioAdmin.createdAt = FieldValue.serverTimestamp();
  }

  await uaRef.set(patchUsuarioAdmin, { merge: true });

  console.log("[Firestore] usuarios_admin atualizado:", uid);

  await db.collection("config").doc("app").set(patchConfigApp, { merge: true });
  console.log("[Firestore] config/app atualizado (merge).");

  /** Opcional: quem não é o dono mas tinha role dono no Firestore — rebaixa para admin. */
  const outrosDono = await db.collection("usuarios_admin").where("role", "==", "dono").get();
  let demoted = 0;
  for (const d of outrosDono.docs) {
    if (d.id === uid) continue;
    const em = (d.data().email as string | undefined)?.trim().toLowerCase();
    if (em === DONO_EMAIL.toLowerCase()) continue;
    await d.ref.set(
      { role: "admin", updatedAt: FieldValue.serverTimestamp() },
      { merge: true },
    );
    demoted++;
    console.log("[Firestore] role ajustada admin (não era o e-mail dono):", d.id);
  }
  if (demoted > 0) {
    console.log("[Firestore] Documentos rebaixados de 'dono' para 'admin':", demoted);
  }

  console.log("\nConcluído.");
  if (!authExisted) {
    console.log("Altere a senha em produção após o primeiro login (ou defina antes via variável).");
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
