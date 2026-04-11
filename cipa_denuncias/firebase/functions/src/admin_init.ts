/**
 * Deve ser importado antes de qualquer módulo que use `admin.firestore()` no topo.
 * O deploy do Firebase carrega todo o grafo de imports antes de executar o corpo de index.ts.
 */
import * as admin from "firebase-admin";

if (admin.apps.length === 0) {
  admin.initializeApp();
}
