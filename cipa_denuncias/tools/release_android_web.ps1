# 1) APK release  2) build web  3) copia APK para build/web/downloads (Flutter nao copia .apk de web/ por causa do gitignore)
# URL fixa: https://<dominio>/downloads/MasterPalmCipa.apk (MarketingUrls.downloadAppAndroidPadrao)

param(
  [switch]$DeployHosting
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

Write-Host '>> flutter build apk --release' -ForegroundColor Cyan
flutter build apk --release

$apkSrc = Join-Path $Root 'build/app/outputs/flutter-apk/app-release.apk'
if (-not (Test-Path $apkSrc)) {
  throw "APK nao encontrado: $apkSrc"
}

Write-Host '>> flutter build web --release' -ForegroundColor Cyan
flutter build web --release

$dl = Join-Path $Root 'build/web/downloads'
New-Item -ItemType Directory -Force -Path $dl | Out-Null
$apkOut = Join-Path $dl 'MasterPalmCipa.apk'
Copy-Item -Force $apkSrc $apkOut
$mb = [math]::Round((Get-Item $apkOut).Length / 1MB, 2)
Write-Host ">> APK copiado para build/web/downloads/MasterPalmCipa.apk ($mb MB) - sera publicado no hosting." -ForegroundColor Green

if ($DeployHosting) {
  Write-Host '>> firebase deploy --only hosting' -ForegroundColor Cyan
  firebase deploy --only hosting
}

Write-Host ''
Write-Host 'Concluido. Sempre que repetir este fluxo + deploy, o site passa a servir o APK mais recente no mesmo URL.' -ForegroundColor Yellow
