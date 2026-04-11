/**
 * Seed mínimo — MasterPalm CIPA (Firebase Admin SDK).
 *
 * Pré-requisitos:
 * - Credenciais Admin (uma das opções):
 *   - Coloque o JSON em `firebase/scripts/service-account.local.json` (gitignored), ou
 *   - Variável GOOGLE_APPLICATION_CREDENTIALS apontando para esse JSON, ou
 *   - `gcloud auth application-default login` (Google Cloud SDK).
 * - Projeto: defina GOOGLE_CLOUD_PROJECT ou FIREBASE_PROJECT_ID (padrão: masterpalm-cipa).
 *
 * Uso:
 *   cd firebase/scripts && npm install && npm run seed
 *   npm run seed -- --with-denuncia   # opcional: cria denúncia de teste (dispara trigger WhatsApp se functions ativas)
 *
 * Manual se não quiser criar usuário por script: crie o usuário em Authentication e defina CIPA_ADMIN_UID.
 */

import { applicationDefault, cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { GoogleAuth } from "google-auth-library";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
const LOCAL_SERVICE_ACCOUNT_JSON = join(SCRIPT_DIR, "service-account.local.json");
const EXPECTED_PROJECT_ID = "masterpalm-cipa";

function authErrorCode(err: unknown): string {
  if (err && typeof err === "object" && "code" in err) {
    return String((err as { code: unknown }).code);
  }
  return "";
}

function isServiceUsageIamError(message: string): boolean {
  return (
    message.includes("serviceusage.serviceUsageConsumer") ||
    message.includes("serviceusage.services.use") ||
    message.includes("USER_PROJECT_DENIED")
  );
}

function printAuthIamHelp(projectId: string): void {
  console.error(
    "\n[Falha no Firebase Authentication — permissão IAM]\n" +
      "A conta de serviço do JSON consegue usar o Firestore, mas não tem permissão para a API de Authentication\n" +
      "(Identity Toolkit) neste projeto.\n\n" +
      "Correção no Google Cloud Console:\n" +
      `  1. Abra: https://console.cloud.google.com/iam-admin/iam?project=${projectId}\n` +
      '  2. Localize a linha cujo e-mail é o campo "client_email" do seu service-account.local.json\n' +
      '  3. Editar principal (lápis) → "Adicionar papel" → procure e adicione:\n' +
      "     • Service Usage Consumer  (Consumidor do uso de serviços)\n" +
      "     — ou, para homologação, pode usar Editor / Administrador do Firebase.\n" +
      "  4. Salve, aguarde 2–5 minutos e rode: npm run seed\n\n" +
      "Se a chave foi criada em outro lugar que não o Firebase, prefira gerar de novo em:\n" +
      "  Firebase → Configurações → Contas de serviço → Gerar nova chave privada\n\n" +
      "Atalho sem corrigir IAM: crie o usuário em Authentication (Console), copie o UID e rode:\n" +
      '  $env:CIPA_ADMIN_UID="cole_o_uid_aqui"\n' +
      "  npm run seed\n",
  );
}

/** Se não houver GOOGLE_APPLICATION_CREDENTIALS, usa JSON local (facilita Windows). */
function applyLocalServiceAccountFallback(): void {
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim()) return;
  if (!existsSync(LOCAL_SERVICE_ACCOUNT_JSON)) return;
  process.env.GOOGLE_APPLICATION_CREDENTIALS = LOCAL_SERVICE_ACCOUNT_JSON;
  console.log("Credenciais: arquivo local service-account.local.json");
}

/** Falha cedo com instruções em português (evita stack trace genérico do ADC no Windows). */
async function assertGoogleCredentials(): Promise<void> {
  const credPath = process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim();
  if (credPath) {
    const p = resolve(credPath);
    if (!existsSync(p)) {
      console.error(
        "GOOGLE_APPLICATION_CREDENTIALS aponta para um arquivo que não existe:\n" +
          `  ${p}\n\n` +
          "Corrija o caminho. No PowerShell use barras ou escape; exemplo:\n" +
          '  $env:GOOGLE_APPLICATION_CREDENTIALS="C:\\Users\\Voce\\Downloads\\projeto-firebase-adminsdk.json"\n',
      );
      process.exit(1);
    }
    return;
  }

  const auth = new GoogleAuth({
    scopes: ["https://www.googleapis.com/auth/cloud-platform"],
  });
  try {
    await auth.getClient();
  } catch {
    console.error(
      "Nenhuma credencial do Google Cloud foi encontrada.\n\n" +
        'A página "Uso e faturamento" NÃO gera chave. Use Configurações do projeto → Contas de serviço.\n\n' +
        "Opção A — JSON de conta de serviço (recomendado no Windows):\n" +
      "  1. Abra: https://console.firebase.google.com/project/masterpalm-cipa/settings/serviceaccounts/adminsdk\n" +
        "     (ou: engrenagem → Configurações do projeto → aba Contas de serviço)\n" +
        '  2. "Gerar nova chave privada" — salve o .json\n' +
        "  3. Copie o arquivo para esta pasta com o nome exato:\n" +
        `     ${LOCAL_SERVICE_ACCOUNT_JSON}\n` +
        "     Depois: npm run seed   (sem variáveis de ambiente)\n\n" +
        "  Ou defina no PowerShell:\n" +
        '     $env:GOOGLE_APPLICATION_CREDENTIALS="C:\\caminho\\completo\\arquivo.json"\n' +
        '     $env:FIREBASE_PROJECT_ID="masterpalm-cipa"\n' +
        "     npm run seed\n\n" +
        "Opção B — Google Cloud SDK:\n" +
        "    gcloud auth application-default login\n" +
        "  Depois: npm run seed\n",
    );
    process.exit(1);
  }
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
      if (typeof json.project_id === "string" && json.project_id !== EXPECTED_PROJECT_ID) {
        console.error(
          `[ABORT] JSON de credenciais: project_id="${json.project_id}", esperado "${EXPECTED_PROJECT_ID}".`,
        );
        process.exit(1);
      }
      return initializeApp({
        credential: cert(json as Parameters<typeof cert>[0]),
        projectId: (json.project_id as string) || projectId,
      });
    }
    throw new Error(
      `Arquivo de credenciais inexistente (GOOGLE_APPLICATION_CREDENTIALS): ${p}`,
    );
  }

  return initializeApp({
    credential: applicationDefault(),
    projectId,
  });
}

async function main(): Promise<void> {
  applyLocalServiceAccountFallback();
  await assertGoogleCredentials();
  const app = initFirebase();
  if (app.options.projectId !== EXPECTED_PROJECT_ID) {
    console.error(`[ABORT] Projeto Firebase ativo é "${app.options.projectId}", esperado "${EXPECTED_PROJECT_ID}".`);
    process.exit(1);
  }
  const db = getFirestore(app);
  const auth = getAuth(app);

  const slug = process.env.CIPA_EMPRESA_SLUG?.trim() || "homologacao";
  const empresaNome = process.env.CIPA_EMPRESA_NOME?.trim() || "Empresa homologação CIPA";
  const whatsapp = process.env.CIPA_EMPRESA_WHATSAPP?.trim() || "5511999999999";

  const adminEmail = process.env.CIPA_ADMIN_EMAIL?.trim() || "admin.homologacao@example.com";
  const adminPassword = process.env.CIPA_ADMIN_PASSWORD?.trim() || "AltereEstaSenha123!";
  const adminNome = process.env.CIPA_ADMIN_NOME?.trim() || "Administrador homologação";

  const withDenuncia = process.argv.includes("--with-denuncia");

  console.log("Projeto Firebase:", app.options.projectId);
  console.log("Slug empresa:", slug);

  const empresasSnap = await db.collection("empresas").where("slug", "==", slug).limit(1).get();
  let empresaRef = empresasSnap.empty ? db.collection("empresas").doc() : empresasSnap.docs[0]!.ref;

  if (empresasSnap.empty) {
    await empresaRef.set({
      nome: empresaNome,
      slug,
      whatsapp,
      ativo: true,
      permitirAnonima: true,
      permitirIdentificada: true,
      mensagemAcolhimento:
        "Canal CIPA — ambiente de homologação. Esta mensagem pode ser alterada no painel.",
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    console.log("Empresa criada:", empresaRef.id);
  } else {
    await empresaRef.set(
      {
        nome: empresaNome,
        whatsapp,
        ativo: true,
        permitirAnonima: true,
        permitirIdentificada: true,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    console.log("Empresa já existia (atualizada):", empresaRef.id);
  }

  const empresaId = empresaRef.id;

  let uid = process.env.CIPA_ADMIN_UID?.trim();
  if (uid) {
    console.log("Usando CIPA_ADMIN_UID (Firestore apenas):", uid);
  } else {
    const projectId = app.options.projectId ?? EXPECTED_PROJECT_ID;
    try {
      try {
        const existing = await auth.getUserByEmail(adminEmail);
        uid = existing.uid;
        console.log("Usuário Auth já existia:", adminEmail, uid);
      } catch (lookupErr: unknown) {
        if (authErrorCode(lookupErr) !== "auth/user-not-found") {
          throw lookupErr;
        }
        const created = await auth.createUser({
          email: adminEmail,
          password: adminPassword,
          emailVerified: false,
          displayName: adminNome,
        });
        uid = created.uid;
        console.log("Usuário Auth criado:", adminEmail, uid);
        console.log(
          "IMPORTANTE: altere a senha padrão em produção (ou defina CIPA_ADMIN_PASSWORD antes do primeiro run).",
        );
      }
    } catch (authErr: unknown) {
      const raw = authErr instanceof Error ? authErr.message : String(authErr);
      if (isServiceUsageIamError(raw)) {
        printAuthIamHelp(projectId);
        process.exit(1);
      }
      throw authErr;
    }
  }

  if (!uid) {
    throw new Error("Sem UID de administrador.");
  }

  await db
    .collection("usuarios_admin")
    .doc(uid)
    .set(
      {
        email: adminEmail,
        nome: adminNome,
        empresaId,
        planoContrato: "free",
        assinaturaStatus: "gratuito",
        role: "admin",
        ativo: true,
      },
      { merge: true },
    );
  console.log("usuarios_admin atualizado:", uid);

  if (withDenuncia) {
    console.warn(
      "AVISO: --with-denuncia cria documento em `denuncias` e pode disparar onDenunciaCreatedWhatsapp (mensagem real se secrets configurados).",
    );
    const protocolo = `SEED-${Date.now()}`;
    const denRef = await db.collection("denuncias").add({
      empresaId,
      empresaSlug: slug,
      protocolo,
      tipo: "anonima",
      nome: null,
      telefone: null,
      email: null,
      categoria: "seguranca",
      prioridade: "media",
      local: null,
      mensagem:
        "Denúncia gerada pelo script seed_cipa.ts para testes de homologação. Texto com mais de dez caracteres.",
      imagemUrl: null,
      status: "recebida",
      observacaoInterna: null,
      origemQr: "qr",
      notificacaoWhatsappStatus: "pendente",
      notificacaoWhatsappErro: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    console.log("Denúncia de teste:", denRef.id, "protocolo:", protocolo);
  }

  console.log("\nPróximos passos:");
  console.log("- Login admin:", adminEmail, "(senha: variável CIPA_ADMIN_PASSWORD ou a que você definiu)");
  console.log("- URL pública:", `/d/${slug}`);
  console.log("- Se usou usuário existente, confira se usuarios_admin tem empresaId =", empresaId);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
