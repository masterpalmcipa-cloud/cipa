<#
.SYNOPSIS
    Pipeline completo: Flutter (APK + Web), ícones, branding estático, Cloud Functions (build),
    e deploy Firebase (Firestore rules + índices, Storage rules, Functions, Hosting).

.DESCRIPTION
    - Site / PWA = Firebase Hosting (pasta build/web apos flutter build web).
    - "Hive" nao existe neste repo; Hosting e o site no Firebase.
    - Requer: Flutter SDK, Node.js 20+, firebase-tools (`npm i -g firebase-tools`), login (`firebase login`).

.PARAMETER Deploy
    Se definido, executa `firebase deploy` apos os builds. Sem isso, apenas gera artefatos localmente.

.PARAMETER Clean
    flutter clean, apaga build/, flutter pub get.

.PARAMETER SkipIcons
    Nao executa `dart run flutter_launcher_icons`.

.PARAMETER SkipFunctions
    Nao faz npm build em firebase/functions e exclui functions do deploy (so firestore, storage, hosting).

.PARAMETER SkipAnalyze
    Pula `flutter analyze`.

.PARAMETER SkipTests
    Pula `flutter test`.

.PARAMETER HostingOnly
    Com -Deploy: publica apenas Hosting (build/web). Ignorado se -SkipFunctions nao importa; use para hotfix so no site.

.EXAMPLE
    .\deploy_completo.ps1
    # Builds locais apenas.

.EXAMPLE
    .\deploy_completo.ps1 -Clean -Deploy
    # Limpeza, rebuild completo e publicacao Firebase.

.EXAMPLE
    .\deploy_completo.ps1 -Deploy -HostingOnly
    # So reenvia o site (exige build/web atual ou rode sem HostingOnly antes).
#>

param(
    [switch]$Deploy,
    [switch]$Clean,
    [switch]$SkipIcons,
    [switch]$SkipFunctions,
    [switch]$SkipAnalyze,
    [switch]$SkipTests,
    [switch]$HostingOnly
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Write-Step {
    param([string]$Message)
    Write-Host ">> $Message" -ForegroundColor Cyan
}

function Assert-Command {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Comando obrigatorio nao encontrado no PATH: $Name"
    }
}

Assert-Command 'flutter'
Assert-Command 'firebase'

Write-Host ''
Write-Host '=== MasterPalm CIPA — deploy completo ===' -ForegroundColor Yellow
Write-Host "Raiz: $Root" -ForegroundColor DarkGray
Write-Host ''

if ($Clean) {
    Write-Step 'flutter clean + remover build/'
    flutter clean
    $buildDir = Join-Path $Root 'build'
    if (Test-Path $buildDir) {
        Remove-Item -Recurse -Force $buildDir
    }
    flutter pub get
}
else {
    Write-Step 'flutter pub get'
    flutter pub get
}

if (-not $SkipIcons) {
    Write-Step 'dart run flutter_launcher_icons (Android + Web favicons/icons)'
    dart run flutter_launcher_icons
}

# Imagem de marca para OG / splash em index.html (web/branding)
$brandSrc = Join-Path $Root 'assets/images/masterpalm_cipa_brand.png'
$brandDir = Join-Path $Root 'web/branding'
$brandWeb = Join-Path $brandDir 'masterpalm_cipa_brand.png'
if (Test-Path $brandSrc) {
    New-Item -ItemType Directory -Force -Path $brandDir | Out-Null
    Copy-Item -Force $brandSrc $brandWeb
    Write-Host ">> Branding sincronizado: web/branding/masterpalm_cipa_brand.png" -ForegroundColor Green
}
else {
    Write-Host ">> Aviso: $brandSrc nao encontrado (OG / splash podem ficar desatualizados)." -ForegroundColor DarkYellow
}

if (-not $SkipAnalyze) {
    Write-Step 'flutter analyze (infos nao falham o script)'
    flutter analyze --no-fatal-infos
    if ($LASTEXITCODE -ne 0) {
        throw "flutter analyze falhou (exit $LASTEXITCODE). Corrija ou use -SkipAnalyze."
    }
}

if (-not $SkipTests) {
    Write-Step 'flutter test'
    flutter test
    if ($LASTEXITCODE -ne 0) {
        throw "flutter test falhou (exit $LASTEXITCODE). Corrija ou use -SkipTests."
    }
}

# Windows: evita PathExistsException ao copiar assets (ex.: masterpalm_cipa_brand.png) para flutter_assets — errno 183.
$flutterIntermediates = Join-Path $Root 'build/app/intermediates/flutter'
if (Test-Path $flutterIntermediates) {
    Write-Step 'Removendo build/app/intermediates/flutter (workaround asset bundle Windows)'
    Remove-Item -Recurse -Force $flutterIntermediates
}

Write-Step 'flutter build apk --release'
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build apk falhou.' }

$apkSrc = Join-Path $Root 'build/app/outputs/flutter-apk/app-release.apk'
if (-not (Test-Path $apkSrc)) {
    throw "APK nao encontrado: $apkSrc"
}

Write-Step 'flutter build web --release'
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build web falhou.' }

$dl = Join-Path $Root 'build/web/downloads'
New-Item -ItemType Directory -Force -Path $dl | Out-Null
$apkOut = Join-Path $dl 'MasterPalmCipa.apk'
Copy-Item -Force $apkSrc $apkOut
$mb = [math]::Round((Get-Item $apkOut).Length / 1MB, 2)
Write-Host ">> APK em build/web/downloads/MasterPalmCipa.apk ($mb MB)" -ForegroundColor Green

if (-not $SkipFunctions) {
    Assert-Command 'npm'
    $fn = Join-Path $Root 'firebase/functions'
    Write-Step 'Cloud Functions: npm ci + npm run build'
    Push-Location $fn
    try {
        if (Test-Path (Join-Path $fn 'package-lock.json')) {
            npm ci
        }
        else {
            npm install
        }
        npm run build
        $idx = Join-Path $fn 'lib/index.js'
        if (-not (Test-Path $idx)) {
            throw "Build Functions nao gerou lib/index.js em $fn"
        }
    }
    finally {
        Pop-Location
    }
}

if ($Deploy) {
    if ($HostingOnly) {
        Write-Step 'firebase deploy --only hosting'
        firebase deploy --only hosting
    }
    elseif ($SkipFunctions) {
        Write-Step 'firebase deploy --only firestore,storage,hosting (sem functions)'
        firebase deploy --only firestore,storage,hosting
    }
    else {
        Write-Step 'firebase deploy --only firestore,storage,functions,hosting'
        firebase deploy --only firestore,storage,functions,hosting
    }
    if ($LASTEXITCODE -ne 0) {
        throw 'firebase deploy falhou. Dica: atualize firebase-tools (npm i -g firebase-tools@latest) ou tente -Clean.'
    }
    Write-Host ''
    Write-Host '>> Apos deploy: se a UI publica parecer antiga, teste em janela anonima ou Ctrl+Shift+R (PWA/service worker e cache do navegador).' -ForegroundColor DarkYellow
}
else {
    Write-Host ''
    Write-Host 'Builds concluidos localmente. Para publicar no Firebase:' -ForegroundColor Yellow
    Write-Host '  .\tools\deploy_completo.ps1 -Deploy' -ForegroundColor White
    Write-Host 'Opcoes uteis: -Clean  -HostingOnly  -SkipFunctions  -SkipIcons  -SkipAnalyze  -SkipTests' -ForegroundColor DarkGray
}

Write-Host ''
Write-Host '=== Concluido ===' -ForegroundColor Green
