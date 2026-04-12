/**
 * Agregação diária por tenant (America/Sao_Paulo) para métricas de compliance.
 * Critério alinhado ao painel: coorte por data de criação (createdAt); totais de status/prioridade/etc.
 * refletem o estado ATUAL de cada denúncia (mesma regra do cliente P1a).
 */
import * as admin from "firebase-admin";
import { FieldValue } from "firebase-admin/firestore";
import { logger } from "../utils/logger";

const SOURCE_VERSION = 1;

const spDayFmt = new Intl.DateTimeFormat("en-CA", {
  timeZone: "America/Sao_Paulo",
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
});

export function saoPauloDayKeyFromMillis(ms: number): string {
  return spDayFmt.format(new Date(ms));
}

function tsToMillis(v: unknown): number | null {
  if (v == null) return null;
  if (v instanceof admin.firestore.Timestamp) return v.toMillis();
  if (typeof v === "object" && v !== null && "toMillis" in v && typeof (v as { toMillis: () => number }).toMillis === "function") {
    return (v as admin.firestore.Timestamp).toMillis();
  }
  return null;
}

function unidadeLabel(d: Record<string, unknown>): string {
  const n = String(d.unidadeNome ?? "").trim();
  return n.length > 0 ? n : "Sem filial / unidade";
}

function isAbertaCompliance(status: string): boolean {
  return status !== "concluida" && status !== "resolvida" && status !== "arquivada";
}

function primeiraAnaliseOuTriagemMicros(etapas: Record<string, unknown> | undefined): number | null {
  if (!etapas) return null;
  const a = tsToMillis(etapas["em_analise"]);
  const t = tsToMillis(etapas["triagem"]);
  const i = tsToMillis(etapas["em_investigacao"]);
  const cands = [a, t, i].filter((x): x is number => x != null);
  if (cands.length === 0) return null;
  return Math.min(...cands);
}

function primeiraConclusaoMicros(etapas: Record<string, unknown> | undefined): number | null {
  if (!etapas) return null;
  const c = tsToMillis(etapas["concluida"]);
  const r = tsToMillis(etapas["resolvida"]);
  const cands = [c, r].filter((x): x is number => x != null);
  if (cands.length === 0) return null;
  return Math.min(...cands);
}

function arquivadaMicros(etapas: Record<string, unknown> | undefined): number | null {
  if (!etapas) return null;
  return tsToMillis(etapas["arquivada"]);
}

function diffMicros(createdMs: number, targetMs: number | null): { sum: number; n: number } {
  if (targetMs == null) return { sum: 0, n: 0 };
  const d = targetMs - createdMs;
  if (d < 0) return { sum: 0, n: 0 };
  return { sum: d, n: 1 };
}

export type DurAggDelta = {
  sumPrimeira: number;
  nPrimeira: number;
  sumConcl: number;
  nConcl: number;
  sumArq: number;
  nArq: number;
};

export function durationAggDelta(createdMs: number, data: Record<string, unknown>): DurAggDelta {
  const et = data.etapasStatusEm as Record<string, unknown> | undefined;
  const pA = primeiraAnaliseOuTriagemMicros(et);
  const pC = primeiraConclusaoMicros(et);
  const pArq = arquivadaMicros(et);
  const d1 = diffMicros(createdMs, pA);
  const d2 = diffMicros(createdMs, pC);
  const d3 = diffMicros(createdMs, pArq);
  return {
    sumPrimeira: d1.sum,
    nPrimeira: d1.n,
    sumConcl: d2.sum,
    nConcl: d2.n,
    sumArq: d3.sum,
    nArq: d3.n,
  };
}

export function addDur(a: DurAggDelta, b: DurAggDelta): DurAggDelta {
  return {
    sumPrimeira: a.sumPrimeira + b.sumPrimeira,
    nPrimeira: a.nPrimeira + b.nPrimeira,
    sumConcl: a.sumConcl + b.sumConcl,
    nConcl: a.nConcl + b.nConcl,
    sumArq: a.sumArq + b.sumArq,
    nArq: a.nArq + b.nArq,
  };
}

type DimMaps = {
  porStatusAtual: Record<string, number>;
  porPrioridadeAtual: Record<string, number>;
  porCategoriaAtual: Record<string, number>;
  porUnidadeAtual: Record<string, number>;
};

function emptyDims(): DimMaps {
  return {
    porStatusAtual: {},
    porPrioridadeAtual: {},
    porCategoriaAtual: {},
    porUnidadeAtual: {},
  };
}

function bumpMap(m: Record<string, number>, k: string, delta: number): void {
  m[k] = (m[k] ?? 0) + delta;
  if (m[k] === 0) delete m[k];
}

function dimsFromData(data: Record<string, unknown>): DimMaps {
  const st = String(data.status ?? "recebida");
  const pr = String(data.prioridade ?? "media");
  const cat = String(data.categoria ?? "seguranca");
  const uni = unidadeLabel(data);
  const o = emptyDims();
  bumpMap(o.porStatusAtual, st, 1);
  bumpMap(o.porPrioridadeAtual, pr, 1);
  bumpMap(o.porCategoriaAtual, cat, 1);
  bumpMap(o.porUnidadeAtual, uni, 1);
  return o;
}

function applyDimDelta(target: DimMaps, delta: DimMaps, sign: 1 | -1): void {
  const s = sign;
  for (const [k, v] of Object.entries(delta.porStatusAtual)) {
    bumpMap(target.porStatusAtual, k, s * v);
  }
  for (const [k, v] of Object.entries(delta.porPrioridadeAtual)) {
    bumpMap(target.porPrioridadeAtual, k, s * v);
  }
  for (const [k, v] of Object.entries(delta.porCategoriaAtual)) {
    bumpMap(target.porCategoriaAtual, k, s * v);
  }
  for (const [k, v] of Object.entries(delta.porUnidadeAtual)) {
    bumpMap(target.porUnidadeAtual, k, s * v);
  }
}

function mergeDimsInto(base: DimMaps, incoming: DimMaps): void {
  applyDimDelta(base, incoming, 1);
}

function countSummaryFromDims(d: DimMaps): { abertas: number; conclRes: number; arquiv: number } {
  let abertas = 0;
  let conclRes = 0;
  let arquiv = 0;
  for (const [st, n] of Object.entries(d.porStatusAtual)) {
    if (isAbertaCompliance(st)) abertas += n;
    if (st === "concluida" || st === "resolvida") conclRes += n;
    if (st === "arquivada") arquiv += n;
  }
  return { abertas, conclRes, arquiv };
}

export function dayDocRef(db: admin.firestore.Firestore, empresaId: string, dayKey: string) {
  return db.collection("empresas").doc(empresaId).collection("compliance_metricas_diarias").doc(dayKey);
}

async function loadOrEmpty(
  tx: admin.firestore.Transaction,
  ref: admin.firestore.DocumentReference,
): Promise<{
  criadas: number;
  dims: DimMaps;
  sumP: number;
  nP: number;
  sumC: number;
  nC: number;
  sumA: number;
  nA: number;
}> {
  const snap = await tx.get(ref);
  if (!snap.exists) {
    return {
      criadas: 0,
      dims: emptyDims(),
      sumP: 0,
      nP: 0,
      sumC: 0,
      nC: 0,
      sumA: 0,
      nA: 0,
    };
  }
  const x = snap.data() ?? {};
  return {
    criadas: Number(x.criadas ?? 0),
    dims: {
      porStatusAtual: { ...(x.porStatusAtual as Record<string, number> | undefined) },
      porPrioridadeAtual: { ...(x.porPrioridadeAtual as Record<string, number> | undefined) },
      porCategoriaAtual: { ...(x.porCategoriaAtual as Record<string, number> | undefined) },
      porUnidadeAtual: { ...(x.porUnidadeAtual as Record<string, number> | undefined) },
    },
    sumP: Number(x.sumMicrosPrimeiraAnalise ?? 0),
    nP: Number(x.nPrimeiraAnalise ?? 0),
    sumC: Number(x.sumMicrosConclusao ?? 0),
    nC: Number(x.nConclusao ?? 0),
    sumA: Number(x.sumMicrosArquivamento ?? 0),
    nA: Number(x.nArquivamento ?? 0),
  };
}

/**
 * Evita persistir contadores negativos por corrida/rebuild/dados legados.
 * Não “conserta” médias de forma sofisticada: só limita a não negativo.
 */
function sanitizeAggregateState(state: {
  criadas: number;
  dims: DimMaps;
  sumP: number;
  nP: number;
  sumC: number;
  nC: number;
  sumA: number;
  nA: number;
}): void {
  state.criadas = Math.max(0, Math.floor(Number(state.criadas) || 0));
  for (const m of [
    state.dims.porStatusAtual,
    state.dims.porPrioridadeAtual,
    state.dims.porCategoriaAtual,
    state.dims.porUnidadeAtual,
  ]) {
    for (const k of Object.keys(m)) {
      const v = Math.floor(Number(m[k]) || 0);
      if (v <= 0) delete m[k];
      else m[k] = v;
    }
  }
  state.nP = Math.max(0, Math.floor(Number(state.nP) || 0));
  state.nC = Math.max(0, Math.floor(Number(state.nC) || 0));
  state.nA = Math.max(0, Math.floor(Number(state.nA) || 0));
  state.sumP = Math.max(0, Math.floor(Number(state.sumP) || 0));
  state.sumC = Math.max(0, Math.floor(Number(state.sumC) || 0));
  state.sumA = Math.max(0, Math.floor(Number(state.sumA) || 0));
}

function writeDay(
  tx: admin.firestore.Transaction,
  ref: admin.firestore.DocumentReference,
  empresaId: string,
  dayKey: string,
  state: {
    criadas: number;
    dims: DimMaps;
    sumP: number;
    nP: number;
    sumC: number;
    nC: number;
    sumA: number;
    nA: number;
  },
): void {
  sanitizeAggregateState(state);
  const { abertas, conclRes, arquiv } = countSummaryFromDims(state.dims);
  tx.set(
    ref,
    {
      empresaId,
      dia: dayKey,
      sourceVersion: SOURCE_VERSION,
      criadas: state.criadas,
      porStatusAtual: state.dims.porStatusAtual,
      porPrioridadeAtual: state.dims.porPrioridadeAtual,
      porCategoriaAtual: state.dims.porCategoriaAtual,
      porUnidadeAtual: state.dims.porUnidadeAtual,
      sumMicrosPrimeiraAnalise: state.sumP,
      nPrimeiraAnalise: state.nP,
      sumMicrosConclusao: state.sumC,
      nConclusao: state.nC,
      sumMicrosArquivamento: state.sumA,
      nArquivamento: state.nA,
      resumoAbertas: abertas,
      resumoConclRes: conclRes,
      resumoArquivadas: arquiv,
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
}

export async function applyDenunciaCreate(
  db: admin.firestore.Firestore,
  data: Record<string, unknown>,
): Promise<void> {
  const empresaId = String(data.empresaId ?? "").trim();
  const createdMs = tsToMillis(data.createdAt);
  if (!empresaId || createdMs == null) return;

  const dayKey = saoPauloDayKeyFromMillis(createdMs);
  const ref = dayDocRef(db, empresaId, dayKey);
  const dims = dimsFromData(data);
  const dur = durationAggDelta(createdMs, data);

  await db.runTransaction(async (tx) => {
    const cur = await loadOrEmpty(tx, ref);
    cur.criadas += 1;
    mergeDimsInto(cur.dims, dims);
    cur.sumP += dur.sumPrimeira;
    cur.nP += dur.nPrimeira;
    cur.sumC += dur.sumConcl;
    cur.nC += dur.nConcl;
    cur.sumA += dur.sumArq;
    cur.nA += dur.nArq;
    writeDay(tx, ref, empresaId, dayKey, cur);
  });
}

export async function applyDenunciaDelete(
  db: admin.firestore.Firestore,
  data: Record<string, unknown>,
): Promise<void> {
  const empresaId = String(data.empresaId ?? "").trim();
  const createdMs = tsToMillis(data.createdAt);
  if (!empresaId || createdMs == null) return;

  const dayKey = saoPauloDayKeyFromMillis(createdMs);
  const ref = dayDocRef(db, empresaId, dayKey);
  const dims = dimsFromData(data);
  const dur = durationAggDelta(createdMs, data);

  await db.runTransaction(async (tx) => {
    const cur = await loadOrEmpty(tx, ref);
    cur.criadas = Math.max(0, cur.criadas - 1);
    applyDimDelta(cur.dims, dims, -1);
    cur.sumP -= dur.sumPrimeira;
    cur.nP -= dur.nPrimeira;
    cur.sumC -= dur.sumConcl;
    cur.nC -= dur.nConcl;
    cur.sumA -= dur.sumArq;
    cur.nA -= dur.nArq;
    writeDay(tx, ref, empresaId, dayKey, cur);
  });
}

function dimsEqual(a: DimMaps, b: DimMaps): boolean {
  return (
    JSON.stringify(a.porStatusAtual) === JSON.stringify(b.porStatusAtual) &&
    JSON.stringify(a.porPrioridadeAtual) === JSON.stringify(b.porPrioridadeAtual) &&
    JSON.stringify(a.porCategoriaAtual) === JSON.stringify(b.porCategoriaAtual) &&
    JSON.stringify(a.porUnidadeAtual) === JSON.stringify(b.porUnidadeAtual)
  );
}

export async function applyDenunciaUpdate(
  db: admin.firestore.Firestore,
  before: Record<string, unknown>,
  after: Record<string, unknown>,
): Promise<void> {
  const eidBefore = String(before.empresaId ?? "").trim();
  const eidAfter = String(after.empresaId ?? "").trim();
  const empresaId = eidAfter || eidBefore;
  if (!empresaId) return;

  const createdMsBefore = tsToMillis(before.createdAt);
  const createdMsAfter = tsToMillis(after.createdAt);
  if (createdMsBefore == null && createdMsAfter == null) return;

  /** create() sem createdAt no doc: create ignorou agregado — primeira gravação de createdAt deve contar como criação. */
  if (createdMsBefore == null && createdMsAfter != null) {
    await db.runTransaction(async (tx) => {
      const dayKey = saoPauloDayKeyFromMillis(createdMsAfter);
      const ref = dayDocRef(db, empresaId, dayKey);
      const cur = await loadOrEmpty(tx, ref);
      cur.criadas += 1;
      mergeDimsInto(cur.dims, dimsFromData(after));
      const dur = durationAggDelta(createdMsAfter, after);
      cur.sumP += dur.sumPrimeira;
      cur.nP += dur.nPrimeira;
      cur.sumC += dur.sumConcl;
      cur.nC += dur.nConcl;
      cur.sumA += dur.sumArq;
      cur.nA += dur.nArq;
      writeDay(tx, ref, empresaId, dayKey, cur);
    });
    return;
  }

  /** Migração rara de tenant: remove do agregado do tenant antigo e soma no novo. */
  if (eidBefore && eidAfter && eidBefore !== eidAfter) {
    await db.runTransaction(async (tx) => {
      if (createdMsBefore != null) {
        const dk = saoPauloDayKeyFromMillis(createdMsBefore);
        const refOld = dayDocRef(db, eidBefore, dk);
        const oldS = await loadOrEmpty(tx, refOld);
        oldS.criadas = Math.max(0, oldS.criadas - 1);
        applyDimDelta(oldS.dims, dimsFromData(before), -1);
        const dRm = durationAggDelta(createdMsBefore, before);
        oldS.sumP -= dRm.sumPrimeira;
        oldS.nP -= dRm.nPrimeira;
        oldS.sumC -= dRm.sumConcl;
        oldS.nC -= dRm.nConcl;
        oldS.sumA -= dRm.sumArq;
        oldS.nA -= dRm.nArq;
        writeDay(tx, refOld, eidBefore, dk, oldS);
      }
      if (createdMsAfter != null) {
        const dk = saoPauloDayKeyFromMillis(createdMsAfter);
        const refNew = dayDocRef(db, eidAfter, dk);
        const newS = await loadOrEmpty(tx, refNew);
        newS.criadas += 1;
        mergeDimsInto(newS.dims, dimsFromData(after));
        const dAdd = durationAggDelta(createdMsAfter, after);
        newS.sumP += dAdd.sumPrimeira;
        newS.nP += dAdd.nPrimeira;
        newS.sumC += dAdd.sumConcl;
        newS.nC += dAdd.nConcl;
        newS.sumA += dAdd.sumArq;
        newS.nA += dAdd.nArq;
        writeDay(tx, refNew, eidAfter, dk, newS);
      }
    });
    return;
  }

  const dimsB = dimsFromData(before);
  const dimsA = dimsFromData(after);
  const durB = durationAggDelta(createdMsBefore ?? 0, before);
  const durA = durationAggDelta(createdMsAfter ?? createdMsBefore ?? 0, after);

  const dayBefore = saoPauloDayKeyFromMillis(createdMsBefore ?? createdMsAfter ?? 0);
  const dayAfter = saoPauloDayKeyFromMillis(createdMsAfter ?? createdMsBefore ?? 0);

  if (dayBefore === dayAfter && dimsEqual(dimsB, dimsA) && JSON.stringify(durB) === JSON.stringify(durA)) {
    return;
  }

  await db.runTransaction(async (tx) => {
    if (dayBefore !== dayAfter) {
      const refOld = dayDocRef(db, empresaId, dayBefore);
      const refNew = dayDocRef(db, empresaId, dayAfter);
      const oldS = await loadOrEmpty(tx, refOld);
      oldS.criadas = Math.max(0, oldS.criadas - 1);
      applyDimDelta(oldS.dims, dimsB, -1);
      oldS.sumP -= durB.sumPrimeira;
      oldS.nP -= durB.nPrimeira;
      oldS.sumC -= durB.sumConcl;
      oldS.nC -= durB.nConcl;
      oldS.sumA -= durB.sumArq;
      oldS.nA -= durB.nArq;
      writeDay(tx, refOld, empresaId, dayBefore, oldS);

      const newS = await loadOrEmpty(tx, refNew);
      newS.criadas += 1;
      mergeDimsInto(newS.dims, dimsA);
      newS.sumP += durA.sumPrimeira;
      newS.nP += durA.nPrimeira;
      newS.sumC += durA.sumConcl;
      newS.nC += durA.nConcl;
      newS.sumA += durA.sumArq;
      newS.nA += durA.nArq;
      writeDay(tx, refNew, empresaId, dayAfter, newS);
      return;
    }

    const ref = dayDocRef(db, empresaId, dayBefore);
    const cur = await loadOrEmpty(tx, ref);
    applyDimDelta(cur.dims, dimsB, -1);
    mergeDimsInto(cur.dims, dimsA);
    cur.sumP += durA.sumPrimeira - durB.sumPrimeira;
    cur.nP += durA.nPrimeira - durB.nPrimeira;
    cur.sumC += durA.sumConcl - durB.sumConcl;
    cur.nC += durA.nConcl - durB.nConcl;
    cur.sumA += durA.sumArq - durB.sumArq;
    cur.nA += durA.nArq - durB.nArq;
    writeDay(tx, ref, empresaId, dayBefore, cur);
  });
}

type AccDay = {
  criadas: number;
  dims: DimMaps;
  sumP: number;
  nP: number;
  sumC: number;
  nC: number;
  sumA: number;
  nA: number;
};

function emptyAcc(): AccDay {
  return {
    criadas: 0,
    dims: emptyDims(),
    sumP: 0,
    nP: 0,
    sumC: 0,
    nC: 0,
    sumA: 0,
    nA: 0,
  };
}

/**
 * Reconstrói todos os documentos diários a partir da coleção `denuncias` (idempotente).
 * Apaga a subcoleção existente e recalcula — use após deploy ou para corrigir divergências.
 */
export async function rebuildComplianceMetricasDiariasForEmpresa(
  db: admin.firestore.Firestore,
  empresaId: string,
): Promise<{ denuncias: number; dias: number }> {
  const eid = empresaId.trim();
  if (!eid) return { denuncias: 0, dias: 0 };

  const sub = db.collection("empresas").doc(eid).collection("compliance_metricas_diarias");
  for (;;) {
    const snap = await sub.limit(300).get();
    if (snap.empty) break;
    const batch = db.batch();
    for (const d of snap.docs) {
      batch.delete(d.ref);
    }
    await batch.commit();
  }

  const byDay = new Map<string, AccDay>();
  let last: admin.firestore.QueryDocumentSnapshot | null = null;
  /** Documentos lidos na coleção `denuncias` (inclui sem `createdAt`). */
  let totalDocsLidos = 0;
  /** Denúncias efetivamente agregadas (`createdAt` presente). */
  let totalComCreatedAt = 0;

  for (;;) {
    const base = db.collection("denuncias").where("empresaId", "==", eid).orderBy("createdAt", "asc").limit(200);
    let snapshot: admin.firestore.QuerySnapshot;
    if (last) {
      snapshot = await base.startAfter(last).get();
    } else {
      snapshot = await base.get();
    }
    if (snapshot.empty) break;
    for (const doc of snapshot.docs) {
      totalDocsLidos++;
      const data = doc.data() as Record<string, unknown>;
      const createdMs = tsToMillis(data.createdAt);
      if (createdMs == null) continue;
      totalComCreatedAt++;
      const dayKey = saoPauloDayKeyFromMillis(createdMs);
      let acc = byDay.get(dayKey);
      if (!acc) {
        acc = emptyAcc();
        byDay.set(dayKey, acc);
      }
      acc.criadas += 1;
      mergeDimsInto(acc.dims, dimsFromData(data));
      const dur = durationAggDelta(createdMs, data);
      acc.sumP += dur.sumPrimeira;
      acc.nP += dur.nPrimeira;
      acc.sumC += dur.sumConcl;
      acc.nC += dur.nConcl;
      acc.sumA += dur.sumArq;
      acc.nA += dur.nArq;
    }
    last = snapshot.docs[snapshot.docs.length - 1]!;
    if (snapshot.size < 200) break;
  }

  let written = 0;
  const entries = [...byDay.entries()].sort((a, b) => a[0].localeCompare(b[0]));
  for (let i = 0; i < entries.length; i += 400) {
    const chunk = entries.slice(i, i + 400);
    const batch = db.batch();
    for (const [dayKey, acc] of chunk) {
      const ref = sub.doc(dayKey);
      const { abertas, conclRes, arquiv } = countSummaryFromDims(acc.dims);
      batch.set(
        ref,
        {
          empresaId: eid,
          dia: dayKey,
          sourceVersion: SOURCE_VERSION,
          criadas: acc.criadas,
          porStatusAtual: acc.dims.porStatusAtual,
          porPrioridadeAtual: acc.dims.porPrioridadeAtual,
          porCategoriaAtual: acc.dims.porCategoriaAtual,
          porUnidadeAtual: acc.dims.porUnidadeAtual,
          sumMicrosPrimeiraAnalise: acc.sumP,
          nPrimeiraAnalise: acc.nP,
          sumMicrosConclusao: acc.sumC,
          nConclusao: acc.nC,
          sumMicrosArquivamento: acc.sumA,
          nArquivamento: acc.nA,
          resumoAbertas: abertas,
          resumoConclRes: conclRes,
          resumoArquivadas: arquiv,
          updatedAt: FieldValue.serverTimestamp(),
          rebuiltAt: FieldValue.serverTimestamp(),
        },
        { merge: false },
      );
      written++;
    }
    await batch.commit();
  }

  logger.info("rebuildComplianceMetricasDiariasForEmpresa", {
    empresaId: eid,
    denunciasAgregadas: totalComCreatedAt,
    docsLidos: totalDocsLidos,
    dias: written,
  });
  return { denuncias: totalComCreatedAt, dias: written };
}
