/**
 * Migração: preenche `empresaId` em `usuarios_admin` a partir do primeiro item de `empresaIds` (legado).
 *
 * Projeto obrigatório: masterpalm-cipa (aborta se diferente).
 * Não remove `empresaIds`. Demais campos preservados (merge só em `empresaId`).
 *
 * Uso:
 *   cd firebase/scripts && npx tsx migrar_empresa_id_usuarios_admin.ts --dry-run
 *   cd firebase/scripts && npx tsx migrar_empresa_id_usuarios_admin.ts --apply
 *
 * Credenciais: mesmo padrão de seed_cipa.ts (service-account.local.json ou GOOGLE_APPLICATION_CREDENTIALS).
 */

import { applicationDefault, cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
const LOCAL_SERVICE_ACCOUNT_JSON = join(SCRIPT_DIR, "service-account.local.json");
const EXPECTED_PROJECT_ID = "masterpalm-cipa";

const BATCH_SIZE = 400;
const MAX_USUARIOS_ABORT = 5000;
const MAX_EMPRESA_IDS_LEN_ABORT = 100;

type RowKind =
  | "already_has_empresaId"
  | "already_has_empresaId_empresa_inexistente"
  | "migrar_de_empresaIds"
  | "sem_dados_suficientes"
  | "migracao_pulada_empresa_alvo_inexistente";

interface AnaliseDoc {
  uid: string;
  kind: RowKind;
  empresaIdAtual?: string;
  primeiroLegado?: string;
  nota?: string;
}

interface Relatorio {
  projetoEsperado: string;
  projetoAtivo: string;
  modo: "dry-run" | "apply";
  timestampIso: string;
  totais: {
    usuariosAdmin: number;
    jaComEmpresaId: number;
    jaComEmpresaIdEmpresaInexistente: number;
    elegiveisMigracao: number;
    semDadosSuficientes: number;
    puladosEmpresaAlvoInexistente: number;
    atualizadosApply: number;
  };
  detalhes: AnaliseDoc[];
  atualizadosUids: string[];
  ignoradosUids: string[];
  erros: string[];
}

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
      if (typeof json.project_id === "string" && json.project_id !== EXPECTED_PROJECT_ID) {
        console.error(
          `[ABORT] O JSON de credenciais indica project_id="${json.project_id}", esperado "${EXPECTED_PROJECT_ID}".`,
        );
        process.exit(1);
      }
      return initializeApp({
        credential: cert(json as Parameters<typeof cert>[0]),
        projectId: (json.project_id as string) || projectId,
      });
    }
    throw new Error(`Credenciais inexistentes: ${p}`);
  }

  return initializeApp({
    credential: applicationDefault(),
    projectId,
  });
}

function assertProjectoEsperado(app: App): void {
  const pid = app.options.projectId ?? "";
  console.log(`[projeto] Firebase ativo: ${pid}`);
  if (pid !== EXPECTED_PROJECT_ID) {
    console.error(`[ABORT] Esperado apenas o projeto "${EXPECTED_PROJECT_ID}".`);
    process.exit(1);
  }
}

function empresaIdStringValido(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const t = v.trim();
  return t.length > 0 ? t : null;
}

function primeiroEmpresaIdLegado(data: Record<string, unknown>): string | null {
  const raw = data["empresaIds"];
  if (!Array.isArray(raw) || raw.length === 0) return null;
  const first = raw[0];
  if (typeof first === "string" && first.trim().length > 0) return first.trim();
  if (first != null && typeof first !== "object") return String(first).trim() || null;
  return null;
}

async function carregarIdsEmpresas(db: Firestore): Promise<Set<string>> {
  const snap = await db.collection("empresas").select().get();
  return new Set(snap.docs.map((d) => d.id));
}

async function main(): Promise<void> {
  const argv = process.argv.slice(2);
  const dry = argv.includes("--dry-run");
  const apply = argv.includes("--apply");
  if (dry === apply) {
    console.error("Use exatamente um modo: --dry-run OU --apply");
    process.exit(1);
  }

  applyLocalServiceAccountFallback();
  await assertGoogleCredentials();
  const app = initFirebase();
  assertProjectoEsperado(app);
  const db = getFirestore(app);

  const modo: "dry-run" | "apply" = dry ? "dry-run" : "apply";
  const timestampIso = new Date().toISOString();

  const usuariosSnap = await db.collection("usuarios_admin").get();
  if (usuariosSnap.size > MAX_USUARIOS_ABORT) {
    console.error(
      `[ABORT] Coleção usuarios_admin com ${usuariosSnap.size} docs — acima do limite de segurança (${MAX_USUARIOS_ABORT}).`,
    );
    process.exit(1);
  }

  const empresaIdsExistentes = await carregarIdsEmpresas(db);

  const detalhes: AnaliseDoc[] = [];
  const toUpdate: { uid: string; empresaId: string }[] = [];
  let jaComEmpresaId = 0;
  let jaComEmpresaIdOrfao = 0;
  let elegiveis = 0;
  let semDados = 0;
  let puladosAlvoInexistente = 0;

  for (const doc of usuariosSnap.docs) {
    const uid = doc.id;
    const data = doc.data() as Record<string, unknown>;

    const rawIds = data["empresaIds"];
    if (Array.isArray(rawIds) && rawIds.length > MAX_EMPRESA_IDS_LEN_ABORT) {
      console.error(
        `[ABORT] Documento ${uid} tem empresaIds.length=${rawIds.length} (limite ${MAX_EMPRESA_IDS_LEN_ABORT}).`,
      );
      process.exit(1);
    }

    const atual = empresaIdStringValido(data["empresaId"]);

    if (atual != null) {
      jaComEmpresaId++;
      const okEmp = empresaIdsExistentes.has(atual);
      if (!okEmp) {
        jaComEmpresaIdOrfao++;
        detalhes.push({
          uid,
          kind: "already_has_empresaId_empresa_inexistente",
          empresaIdAtual: atual,
          nota: "empresaId já preenchido; documento em empresas/ não encontrado — não alterado",
        });
      } else {
        detalhes.push({ uid, kind: "already_has_empresaId", empresaIdAtual: atual });
      }
      continue;
    }

    const primeiro = primeiroEmpresaIdLegado(data);
    if (primeiro == null) {
      semDados++;
      detalhes.push({
        uid,
        kind: "sem_dados_suficientes",
        nota: "sem empresaId e sem empresaIds utilizável",
      });
      continue;
    }

    elegiveis++;
    if (!empresaIdsExistentes.has(primeiro)) {
      puladosAlvoInexistente++;
      detalhes.push({
        uid,
        kind: "migracao_pulada_empresa_alvo_inexistente",
        primeiroLegado: primeiro,
        nota: "primeiro empresaIds não existe em empresas/ — não gravar empresaId órfão",
      });
      continue;
    }

    detalhes.push({
      uid,
      kind: "migrar_de_empresaIds",
      primeiroLegado: primeiro,
    });
    toUpdate.push({ uid, empresaId: primeiro });
  }

  console.log("\n=== Relatório (pré-escrita) ===");
  console.log(`Total usuarios_admin: ${usuariosSnap.size}`);
  console.log(`Já com empresaId (não alterar): ${jaComEmpresaId}`);
  console.log(`  └─ empresaId apontando para empresas/ inexistente (só relatório): ${jaComEmpresaIdOrfao}`);
  console.log(`Elegíveis (sem empresaId + legado válido + empresa existe): ${toUpdate.length}`);
  console.log(`Sem dados suficientes: ${semDados}`);
  console.log(`Pulados (primeiro id não existe em empresas/): ${puladosAlvoInexistente}`);

  let atualizadosApply = 0;
  const erros: string[] = [];
  const atualizadosUids: string[] = [];

  if (modo === "apply" && toUpdate.length > 0) {
    for (let i = 0; i < toUpdate.length; i += BATCH_SIZE) {
      const chunk = toUpdate.slice(i, i + BATCH_SIZE);
      const batch = db.batch();
      for (const { uid, empresaId } of chunk) {
        const ref = db.collection("usuarios_admin").doc(uid);
        batch.set(ref, { empresaId }, { merge: true });
      }
      try {
        await batch.commit();
        atualizadosApply += chunk.length;
        for (const c of chunk) atualizadosUids.push(c.uid);
        console.log(`[apply] Batch commit: ${chunk.length} documento(s).`);
      } catch (e: unknown) {
        const msg = e instanceof Error ? e.message : String(e);
        erros.push(`batch ${i}: ${msg}`);
        console.error(`[erro] batch: ${msg}`);
      }
    }
  } else if (modo === "dry-run") {
    console.log("\n[DRY-RUN] Nenhuma escrita realizada.");
    for (const u of toUpdate) {
      console.log(`  → atualizaria uid=${u.uid} empresaId=${u.empresaId}`);
    }
  }

  const rel: Relatorio = {
    projetoEsperado: EXPECTED_PROJECT_ID,
    projetoAtivo: app.options.projectId ?? "",
    modo,
    timestampIso,
    totais: {
      usuariosAdmin: usuariosSnap.size,
      jaComEmpresaId,
      jaComEmpresaIdEmpresaInexistente: jaComEmpresaIdOrfao,
      elegiveisMigracao: elegiveis,
      semDadosSuficientes: semDados,
      puladosEmpresaAlvoInexistente: puladosAlvoInexistente,
      atualizadosApply,
    },
    detalhes,
    atualizadosUids,
    ignoradosUids: [
      ...detalhes.filter((d) => d.kind === "sem_dados_suficientes").map((d) => d.uid),
      ...detalhes.filter((d) => d.kind === "migracao_pulada_empresa_alvo_inexistente").map((d) => d.uid),
    ],
    erros,
  };

  const reportsDir = join(SCRIPT_DIR, "migration-reports");
  mkdirSync(reportsDir, { recursive: true });
  const safeTs = timestampIso.replace(/[:.]/g, "-");
  const outFile = join(reportsDir, `migrar_empresa_id_usuarios_admin_${modo}_${safeTs}.json`);
  writeFileSync(outFile, JSON.stringify(rel, null, 2), "utf8");
  console.log(`\nRelatório JSON: ${outFile}`);

  if (modo === "apply" && toUpdate.length > 0 && atualizadosUids.length > 0) {
    console.log("\n=== Validação pós-migração (amostra) ===");
    for (const uid of atualizadosUids.slice(0, 20)) {
      const snap = await db.collection("usuarios_admin").doc(uid).get();
      const eid = snap.data()?.["empresaId"];
      console.log(`  uid=${uid} empresaId=${JSON.stringify(eid)}`);
    }
    if (atualizadosUids.length > 20) {
      console.log(`  ... e mais ${atualizadosUids.length - 20} uid(s).`);
    }

    const preexistentes = new Set(
      detalhes.filter((d) => d.kind === "already_has_empresaId" || d.kind === "already_has_empresaId_empresa_inexistente").map((d) => d.uid),
    );
    let alteradosPreexistentes = 0;
    for (const uid of preexistentes) {
      const snap = await db.collection("usuarios_admin").doc(uid).get();
      const eid = empresaIdStringValido(snap.data()?.["empresaId"]);
      const esperado = detalhes.find((x) => x.uid === uid)?.empresaIdAtual;
      if (esperado != null && eid !== esperado) alteradosPreexistentes++;
    }
    console.log(
      `\n[validação] Documentos que já tinham empresaId antes: ${preexistentes.size}; alterados indevidamente: ${alteradosPreexistentes}`,
    );
  }

  console.log("\nConcluído.");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
