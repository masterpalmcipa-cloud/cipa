# Atalho: executa o deploy real em cipa_denuncias/scripts/
$ErrorActionPreference = "Stop"
$Inner = Join-Path $PSScriptRoot "..\cipa_denuncias\scripts\deploy_cipa.ps1"
if (-not (Test-Path $Inner)) {
    Write-Error "Nao encontrado: $Inner. Confirme que o projeto esta em cipa_denuncias."
}
& $Inner
