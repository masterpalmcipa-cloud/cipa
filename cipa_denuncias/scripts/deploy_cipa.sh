#!/usr/bin/env bash
# Deploy Firebase - MasterPalm CIPA (bash)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PROJECT="${FIREBASE_PROJECT:-masterpalm-cipa}"

echo "=== MasterPalm CIPA - deploy Firebase ==="
echo "Projeto: $PROJECT (export FIREBASE_PROJECT para outro)"
echo "Diretorio: $ROOT"
echo ""
echo "Pre-requisitos:"
echo "  - Storage: ativar no Console (Get Started) antes do passo 2, se ainda nao fez."
echo "  - Cloud Functions v2: projeto no plano BLAZE (Spark nao permite deploy)."
echo "    https://console.firebase.google.com/project/${PROJECT}/usage/details"
echo "  - Opcional: export CIPA_SKIP_FUNCTIONS=1 para pular apenas o passo 3."

echo ""
echo "[1/4] Firestore rules + indexes..."
firebase deploy --only firestore:rules,firestore:indexes --project "$PROJECT"

echo ""
echo "[2/4] Storage rules..."
set +e
firebase deploy --only storage --project "$PROJECT"
STORAGE_EXIT=$?
set -e
if [ "$STORAGE_EXIT" -ne 0 ]; then
  echo "[AVISO] Storage ainda nao foi ativado ou o deploy falhou."
  echo "  1) Abra: https://console.firebase.google.com/project/${PROJECT}/storage"
  echo "  2) Clique em Get Started e conclua o assistente."
  echo "  3) Rode: firebase deploy --only storage --project $PROJECT"
  echo "Continuando com os proximos passos..."
fi

echo ""
echo "[3/4] Cloud Functions (build + deploy)..."
if [ "${CIPA_SKIP_FUNCTIONS:-}" = "1" ]; then
  echo "[PULADO] CIPA_SKIP_FUNCTIONS=1"
else
  (cd "$ROOT/firebase/functions" && npm ci && npm run build)
  if ! firebase deploy --only functions --project "$PROJECT"; then
    echo ""
    echo "[ERRO] Deploy de Functions falhou. Causa comum: projeto ainda no plano Spark."
    echo "  Atualize para Blaze: https://console.firebase.google.com/project/${PROJECT}/usage/details"
    exit 1
  fi
fi

echo ""
echo "[4/4] Hosting (opcional)"
echo "O hosting NAO e executado automaticamente. Quando o Web estiver pronto:"
echo "  cd \"$ROOT\""
echo "  flutter build web --release"
echo "  firebase deploy --only hosting --project $PROJECT"

echo ""
echo "Concluido."
