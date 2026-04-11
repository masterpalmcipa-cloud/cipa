import * as admin from "firebase-admin";
import type { DenunciaDoc, EmpresaDoc } from "../types/firestore_docs";
import { logger } from "../utils/logger";

export type LogEnvioPayload = {
  denunciaId: string;
  empresaId: string;
  canal: "whatsapp" | "email";
  payload: Record<string, unknown>;
  status: "sucesso" | "erro" | "parcial";
  resposta: string;
};

export class FirestoreRepository {
  constructor(private readonly db: admin.firestore.Firestore) {}

  async getEmpresa(empresaId: string): Promise<{ id: string; data: EmpresaDoc } | null> {
    const snap = await this.db.collection("empresas").doc(empresaId).get();
    if (!snap.exists) return null;
    return { id: snap.id, data: snap.data() as EmpresaDoc };
  }

  async getDenuncia(denunciaId: string): Promise<{ id: string; data: DenunciaDoc } | null> {
    const snap = await this.db.collection("denuncias").doc(denunciaId).get();
    if (!snap.exists) return null;
    return { id: snap.id, data: snap.data() as DenunciaDoc };
  }

  /**
   * Idempotência: já existe envio bem-sucedido registrado para esta denúncia?
   */
  async hasSuccessfulWhatsappLog(denunciaId: string): Promise<boolean> {
    const qs = await this.db
      .collection("logs_envio")
      .where("denunciaId", "==", denunciaId)
      .limit(40)
      .get();

    return qs.docs.some((d) => {
      const x = d.data();
      return x.canal === "whatsapp" && x.status === "sucesso";
    });
  }

  async hasSuccessfulEmailLog(denunciaId: string): Promise<boolean> {
    const qs = await this.db.collection("logs_envio").where("denunciaId", "==", denunciaId).limit(40).get();
    return qs.docs.some((d) => {
      const x = d.data();
      return x.canal === "email" && x.status === "sucesso";
    });
  }

  async updateDenunciaNotificationStatus(
    denunciaId: string,
    patch: {
      status: "pendente" | "enviado" | "erro" | "reprocessando";
      erro?: string | null;
      enviadoEm?: admin.firestore.Timestamp | null;
    },
  ): Promise<void> {
    const ref = this.db.collection("denuncias").doc(denunciaId);
    const update: Record<string, unknown> = {
      notificacaoWhatsappStatus: patch.status,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (patch.erro !== undefined) {
      update.notificacaoWhatsappErro = patch.erro;
    }
    if (patch.enviadoEm !== undefined) {
      update.notificacaoWhatsappEnviadoEm = patch.enviadoEm;
    }
    await ref.update(update);
  }

  async updateDenunciaEmailNotificationStatus(
    denunciaId: string,
    patch: {
      status: "pendente" | "enviado" | "erro" | "omitido";
      erro?: string | null;
      enviadoEm?: admin.firestore.Timestamp | null;
    },
  ): Promise<void> {
    const ref = this.db.collection("denuncias").doc(denunciaId);
    const update: Record<string, unknown> = {
      notificacaoEmailStatus: patch.status,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (patch.erro !== undefined) {
      update.notificacaoEmailErro = patch.erro;
    }
    if (patch.enviadoEm !== undefined) {
      update.notificacaoEmailEnviadoEm = patch.enviadoEm;
    }
    await ref.update(update);
  }

  async createLogEnvio(entry: LogEnvioPayload): Promise<void> {
    await this.db.collection("logs_envio").add({
      ...entry,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    logger.info("logs_envio criado", { denunciaId: entry.denunciaId, status: entry.status });
  }
}
