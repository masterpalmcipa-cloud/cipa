# 1) APK release  2) build web  3) copia APK para build/web/downloads (Flutter nao copia .apk de web/ por causa do gitignore)
# URL fixa: https://<dominio>/downloads/MasterPalmCipa.apk (MarketingUrls.downloadAppAndroidPadrao)
#
# Se `firebase deploy` falhar com "content hash doesn't match content": rode com -Clean e tente de novo;
# atualize firebase-tools: npm i -g firebase-tools@latest
#
# Pipeline completo (Firestore, Storage, Functions, Hosting, icones, testes): veja deploy_completo.ps1

param(
  [switch]$DeployHosting,
  [switch]$Clean
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

if ($Clean) {
  Write-Host '>> flutter clean + remover build/' -ForegroundColor Yellow
  flutter clean
  if (Test-Path (Join-Path $Root 'build')) {
    Remove-Item -Recurse -Force (Join-Path $Root 'build')
  }
  flutter pub get
}

# Windows: evita PathExistsException (errno 183) ao empacotar flutter_assets em builds incrementais.
$flutterIntermediates = Join-Path $Root 'build/app/intermediates/flutter'
if (Test-Path $flutterIntermediates) {
  Write-Host '>> Removendo build/app/intermediates/flutter (workaround Windows)' -ForegroundColor DarkYellow
  Remove-Item -Recurse -Force $flutterIntermediates
}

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
