import * as admin from "firebase-admin";

/**
 * Cria um documento em `empresas/` com ID automático (Firestore) e slug derivado do ID (único).
 * Cadastro do painel sem convite — cada administrador recebe sua própria empresa.
 */
export async function criarEmpresaPadraoNovoAdmin(
  db: admin.firestore.Firestore,
  nomeAdministrador: string,
): Promise<string> {
  const ref = db.collection("empresas").doc();
  const empresaId = ref.id;
  const slug = `e${empresaId.toLowerCase()}`;

  const nomeBase = nomeAdministrador.trim().slice(0, 80);
  const nome = nomeBase ? `Empresa — ${nomeBase}` : "Minha empresa CIPA";

  await ref.set({
    nome: nome.slice(0, 120),
    slug,
    whatsapp: "",
    ativo: true,
    permitirAnonima: true,
    permitirIdentificada: true,
    mensagemAcolhimento:
      "Canal CIPA — denúncias e apoio. Personalize esta mensagem e o WhatsApp em Configuração / Empresa.",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  return empresaId;
}
