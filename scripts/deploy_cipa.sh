#!/usr/bin/env bash
# Atalho: executa o deploy real em cipa_denuncias/scripts/
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$ROOT/../cipa_denuncias/scripts/deploy_cipa.sh"
