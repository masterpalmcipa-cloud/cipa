# Deploy Firebase - MasterPalm CIPA (PowerShell)
# Executar a partir de cipa_denuncias; o script usa esta pasta como raiz do app.
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$Project = if ($env:FIREBASE_PROJECT) { $env:FIREBASE_PROJECT } else { "masterpalm-cipa" }

Write-Host "=== MasterPalm CIPA - deploy Firebase ===" -ForegroundColor Cyan
Write-Host "Projeto: $Project (defina FIREBASE_PROJECT para outro)"
Write-Host "Diretorio: $Root"
Write-Host ""
Write-Host "Pre-requisitos:" -ForegroundColor DarkGray
Write-Host "  - Storage: ativar no Console (Get Started) antes do passo 2, se ainda nao fez." -ForegroundColor DarkGray
Write-Host "  - Cloud Functions v2: projeto no plano BLAZE (Spark nao permite deploy)." -ForegroundColor DarkGray
Write-Host "    https://console.firebase.google.com/project/$Project/usage/details" -ForegroundColor DarkGray
Write-Host "  - Opcional: defina CIPA_SKIP_FUNCTIONS=1 para pular apenas o passo 3." -ForegroundColor DarkGray

Write-Host "`n[1/4] Firestore rules + indexes..." -ForegroundColor Yellow
firebase deploy --only firestore:rules,firestore:indexes --project $Project
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "`n[2/4] Storage rules..." -ForegroundColor Yellow
firebase deploy --only storage --project $Project
if ($LASTEXITCODE -ne 0) {
  Write-Host "[AVISO] Storage ainda nao foi ativado ou o deploy falhou." -ForegroundColor Yellow
  Write-Host "  1) Abra: https://console.firebase.google.com/project/$Project/storage"
  Write-Host "  2) Clique em Get Started e conclua o assistente."
  Write-Host "  3) Rode: firebase deploy --only storage --project $Project"
  Write-Host "Continuando com os proximos passos..." -ForegroundColor Yellow
}

Write-Host "`n[3/4] Cloud Functions (build + deploy)..." -ForegroundColor Yellow
if ($env:CIPA_SKIP_FUNCTIONS -eq "1") {
  Write-Host "[PULADO] CIPA_SKIP_FUNCTIONS=1" -ForegroundColor Yellow
} else {
  Push-Location (Join-Path $Root "firebase\functions")
  npm ci
  npm run build
  Pop-Location
  # Functions v2: filtro functions:nome costuma falhar no CLI; sobe todas as exportadas em firebase/functions
  firebase deploy --only functions --project $Project
  if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "[ERRO] Deploy de Functions falhou. Causa comum: projeto ainda no plano Spark." -ForegroundColor Red
    Write-Host "  Atualize para Blaze: https://console.firebase.google.com/project/$Project/usage/details" -ForegroundColor Yellow
    Write-Host "  Depois rode de novo este script ou: firebase deploy --only functions --project $Project" -ForegroundColor Yellow
    exit $LASTEXITCODE
  }
}

Write-Host "`n[4/4] Hosting (opcional)" -ForegroundColor Yellow
Write-Host "O hosting NAO e executado automaticamente. Quando o Web estiver pronto:"
Write-Host "  cd `"$Root`""
Write-Host "  flutter build web --release"
Write-Host "  firebase deploy --only hosting --project $Project"

Write-Host "`nConcluido." -ForegroundColor Green
