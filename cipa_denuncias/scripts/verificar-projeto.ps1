# Verificação local completa — Flutter (analyze + test) e Firebase Functions (build).
# Uso (PowerShell):
#   cd "caminho\para\cipa_denuncias"
#   .\scripts\verificar-projeto.ps1
#
# Ou a partir de qualquer pasta:
#   powershell -ExecutionPolicy Bypass -File "...\cipa_denuncias\scripts\verificar-projeto.ps1"

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjRoot = Split-Path -Parent $ScriptDir
$FunctionsDir = Join-Path $ProjRoot "firebase\functions"

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "=== $Message ===" -ForegroundColor Cyan
}

Set-Location $ProjRoot
Write-Host "Projeto: $ProjRoot" -ForegroundColor Gray

Write-Step "flutter pub get"
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Step "flutter analyze"
flutter analyze
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Step "flutter test"
flutter test
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (-not (Test-Path $FunctionsDir)) {
    Write-Host "Aviso: pasta firebase\functions não encontrada — pulando npm build." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Concluído com sucesso." -ForegroundColor Green
    exit 0
}

Write-Step "npm ci (Cloud Functions)"
Push-Location $FunctionsDir
try {
    npm ci
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Step "npm run build (tsc)"
    npm run build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
finally {
    Pop-Location
}

Write-Host ""
Write-Host "Concluído com sucesso (Flutter + Functions)." -ForegroundColor Green
exit 0
