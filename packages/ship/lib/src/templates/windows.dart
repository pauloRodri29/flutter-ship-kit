/// Instalador Inno Setup, script de build e trechos do runner Windows.
library;

const innoLanguageFile = {
  'brazilianportuguese': r'compiler:Languages\BrazilianPortuguese.isl',
  'english': r'compiler:Default.isl',
  'portuguese': r'compiler:Languages\Portuguese.isl',
  'spanish': r'compiler:Languages\Spanish.isl',
};

/// Texto "feche o app" do instalador, por idioma.
const innoCloseAppMessage = {
  'brazilianportuguese':
      'O @@app_name@@ está aberto. Feche o programa e clique em OK para continuar.',
  'portuguese':
      'O @@app_name@@ está aberto. Feche o programa e clique em OK para continuar.',
  'english': '@@app_name@@ is open. Close it and click OK to continue.',
  'spanish':
      '@@app_name@@ está abierto. Ciérrelo y haga clic en Aceptar para continuar.',
};

const innoOpenAppLabel = {
  'brazilianportuguese': 'Abrir o @@app_name@@',
  'portuguese': 'Abrir o @@app_name@@',
  'english': 'Open @@app_name@@',
  'spanish': 'Abrir @@app_name@@',
};

const issTemplate =
    r'''; Instalador do @@app_name@@ (Windows). Gerado pelo flutter-ship-kit
; ("ship add release"). Gere com installer\build_installer.ps1.
;
; REGRAS QUE NÃO PODEM MUDAR (valores vêm do ship.yaml)
; - AppId (windows.installer_guid): identifica a instalação. Trocar faz o
;   Windows tratar como outro programa (instala em paralelo em vez de
;   atualizar).
; - AppMutexName (windows.mutex): igual a kSingleInstanceMutex em
;   windows/runner/main.cpp; é como o instalador sabe que o app está aberto.
; - Nada aqui toca nos dados do app em {userappdata} e {localappdata}
;   (banco local, preferências e {localappdata}\@@data_folder@@\updates,
;   onde ficam os downloads da atualização): nem instalação, nem
;   atualização, nem desinstalação.

#define AppName "@@app_name@@"
#define AppExeName "@@binary@@.exe"
#define AppMutexName "@@mutex@@"
#define SetupPrefix "@@setup_prefix@@"

#ifndef AppVersion
  #error Informe a versão: /DAppVersion=1.0.0 (use build_installer.ps1)
#endif
#ifndef AppBuild
  #define AppBuild "0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

[Setup]
AppId={{@@installer_guid@@}
AppName={#AppName}
AppVersion={#AppVersion}+{#AppBuild}
AppVerName={#AppName} {#AppVersion}
AppPublisher=@@publisher@@
VersionInfoVersion={#AppVersion}.{#AppBuild}
VersionInfoProductVersion={#AppVersion}

; Instalação por usuário: não pede admin nem UAC, e a atualização silenciosa
; funciona sem ninguém por perto.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=
DefaultDirName={localappdata}\Programs\{#AppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
UsePreviousAppDir=yes

; x64. Em Windows ARM roda por emulação.
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

; App aberto: ver [Code] (espera o app fechar). O que sobrar é fechado pelo
; Restart Manager, e o app reabre no final via [Run].
; NÃO use a diretiva AppMutex: em modo silencioso ela CANCELA a instalação se
; o app ainda estiver aberto, o que quebra a atualização (o app abre o
; instalador e fecha logo em seguida).
CloseApplications=force
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no

OutputDir={#OutputDir}
OutputBaseFilename={#SetupPrefix}-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=no

[Languages]
Name: "@@language@@"; MessagesFile: "@@language_file@@"

[InstallDelete]
; Remove assets da versão anterior (só dentro da pasta do programa), para não
; sobrar arquivo antigo do Flutter misturado com o novo.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; \
  Excludes: "*.exp,*.lib,*.pdb"; \
  Flags: ignoreversion recursesubdirs createallsubdirs
#ifdef VCRuntimeDir
; Runtime do Visual C++ ao lado do exe (app-local): máquinas novas podem não
; ter o Visual C++ Redistributable instalado.
Source: "{#VCRuntimeDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#VCRuntimeDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#VCRuntimeDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion
#endif

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"

[Run]
; Sem skipifsilent: também roda na atualização silenciosa (/SILENT), que é
; como o app reabre sozinho depois de atualizar.
Filename: "{app}\{#AppExeName}"; Description: "@@open_app_label@@"; \
  Flags: nowait postinstall

[UninstallDelete]
; Só a pasta do programa. Os dados do app são preservados.
Type: filesandordirs; Name: "{app}\data"

; Extras do projeto (ícones, arquivos, registro...): installer\setup.extra.iss,
; arquivo SEU. Fica antes do [Code] para nenhuma seção vir depois do script.
#include "setup.extra.iss"

[Code]
const
  AppMutexName = '{#AppMutexName}';

function AppIsRunning(): Boolean;
begin
  Result := CheckForMutexes(AppMutexName);
end;

{ Espera até Seconds segundos o app fechar. True se fechou. }
function WaitForAppToClose(Seconds: Integer): Boolean;
var
  I: Integer;
begin
  for I := 1 to Seconds * 2 do
  begin
    if not AppIsRunning() then
    begin
      Result := True;
      exit;
    end;
    Sleep(500);
  end;
  Result := not AppIsRunning();
end;

{ Instalação manual: pede para o usuário fechar o app. }
function AskUserToCloseApp(): Boolean;
begin
  Result := True;
  while AppIsRunning() do
    if MsgBox('@@close_app_message@@',
      mbInformation, MB_OKCANCEL) = IDCANCEL then
    begin
      Result := False;
      exit;
    end;
end;

function InitializeSetup(): Boolean;
begin
  Result := True;
  if not AppIsRunning() then
    exit;
  if WizardSilent() then
  begin
    { Atualização: o app fecha sozinho logo depois de abrir o instalador. Se
      não fechar a tempo, segue: o Restart Manager (CloseApplications=force)
      fecha o que sobrar. }
    WaitForAppToClose(30);
    exit;
  end;
  Result := AskUserToCloseApp();
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  if not AppIsRunning() then
    exit;
  if UninstallSilent() then
    { Desinstalação silenciosa com o app aberto: aborta em vez de forçar. }
    Result := WaitForAppToClose(30)
  else
    Result := AskUserToCloseApp();
end;
''';

/// Nome do arquivo seu de extras do instalador, ao lado do `setup.iss`.
const issExtraFile = 'setup.extra.iss';

/// `installer/setup.extra.iss`: arquivo do projeto, criado uma vez (UTF-8 com
/// BOM e CRLF, como o `setup.iss`).
const issExtraTemplate =
    r'''; Extras do instalador do @@app_name@@. Arquivo SEU: o ship cria uma vez e
; não mexe mais. O setup.iss (gerado, não edite) inclui este arquivo antes da
; seção [Code], então tudo aqui vale como se estivesse lá.
; Guia: docs/08-referencia-arquivos.md do kit.
;
; Pode usar: [Files], [Icons], [Run], [Registry], [Dirs], [Tasks],
; [InstallDelete], [UninstallDelete]... Seções repetidas somam com as do
; setup.iss. Constantes prontas: {#AppName}, {#AppExeName}, {app}.
;
; NÃO coloque aqui:
; - [Setup] com AppId ou AppMutexName (vêm do ship.yaml; trocar o AppId faz
;   o Windows tratar como outro programa);
; - a diretiva AppMutex (cancela a atualização silenciosa);
; - [Code] (o setup.iss já tem InitializeSetup e InitializeUninstall);
; - nada que apague {userappdata} ou {localappdata} (dados do app).
;
; Mantenha este arquivo em UTF-8 com BOM: sem o BOM, o Inno Setup lê os
; acentos errado.

; [Files]
; Source: "..\assets\manual.pdf"; DestDir: "{app}"; Flags: ignoreversion

; [Icons]
; Name: "{autoprograms}\{#AppName} (manual)"; Filename: "{app}\manual.pdf"

; [Run]
; Sem "skipifsilent", roda também em cada atualização silenciosa.
; Filename: "{app}\ferramenta.exe"; Parameters: "--registrar"; \
;   Flags: runhidden skipifsilent

; [Registry]
; Root: HKCU; Subkey: "Software\@@publisher@@\@@app_name@@"; \
;   ValueType: string; ValueName: "Instalado"; ValueData: "{#AppVersion}"; \
;   Flags: uninsdeletekey
''';

const buildInstallerTemplate = r'''<#
.SYNOPSIS
  Gera o instalador do @@app_name@@ (dist\@@setup_prefix@@-Setup-<versão>.exe).
  Gerado pelo flutter-ship-kit ("ship add release").

.DESCRIPTION
  1. Lê a versão do pubspec.yaml (ou usa -Version/-BuildNumber, como faz o
     pipeline a partir da tag git).
  2. Roda flutter build windows com essa versão (pule com -SkipBuild).
  3. Localiza o runtime do Visual C++ (msvcp140/vcruntime140) no Visual Studio
     para ir junto com o app.
  4. Compila installer\setup.iss com o Inno Setup 6 e mostra o SHA-256.

  Atualização interna: o app só verifica versões novas se for compilado com
  -DistRepo (ou a variável de ambiente UPDATE_DIST_REPO). Sem isso, o build
  funciona normalmente, mas não se atualiza sozinho.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1
  powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1 -SkipBuild
  powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1 -DistRepo dono/app-dist
#>
param(
  [string]$Version,
  [string]$BuildNumber,
  [switch]$SkipBuild,
  [string]$IsccPath,
  [string]$VCRuntimeDir,
  [string]$DistRepo = $env:UPDATE_DIST_REPO,
  [string]$Channel = $(if ($env:UPDATE_CHANNEL) { $env:UPDATE_CHANNEL } else { 'stable' }),
  [string]$RtdbUrl = $env:UPDATE_RTDB_URL,
  [string]$RtdbPath = $env:UPDATE_RTDB_PATH,
  # Só para ensaio local. NUNCA em instalador distribuído.
  [string]$RehearsalUrl
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$exeName = '@@binary@@.exe'
$setupPrefix = '@@setup_prefix@@'

# 1. Versão --------------------------------------------------------------------
if (-not $Version) {
  $line = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(\d+\.\d+\.\d+)(\+(\d+))?' |
    Select-Object -First 1
  if (-not $line) { throw 'Não encontrei "version:" no pubspec.yaml' }
  $Version = $line.Matches[0].Groups[1].Value
  if (-not $BuildNumber) { $BuildNumber = $line.Matches[0].Groups[3].Value }
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Versão inválida: $Version (use X.Y.Z)" }
if (-not $BuildNumber) { $BuildNumber = '0' }
if ($BuildNumber -notmatch '^\d+$') { throw "Build number inválido: $BuildNumber" }
Write-Host "Versão: $Version+$BuildNumber"

# 2. Build ---------------------------------------------------------------------
$sourceDir = Join-Path $root 'build\windows\x64\runner\Release'
if (-not $SkipBuild) {
  if ($DistRepo -and $DistRepo -notmatch '^[\w.-]+/[\w.-]+$') { throw "DistRepo inválido: $DistRepo (use DONO/NOME)" }
  if ($RtdbUrl -and $RtdbUrl -notmatch '^https://') { throw "RtdbUrl precisa ser https: $RtdbUrl" }
  $defines = @(
    "--dart-define=UPDATE_DIST_REPO=$DistRepo",
    "--dart-define=UPDATE_CHANNEL=$Channel",
    "--dart-define=UPDATE_RTDB_URL=$RtdbUrl",
    "--dart-define=UPDATE_RTDB_PATH=$RtdbPath"
  )
  if ($RehearsalUrl) {
    if ($RehearsalUrl -notmatch '^http://(127\.0\.0\.1|localhost)(:\d+)?(/.*)?$') { throw "RehearsalUrl precisa ser local: $RehearsalUrl" }
    $defines += "--dart-define=UPDATE_REHEARSAL_URL=$RehearsalUrl"
    Write-Warning "BUILD DE ENSAIO: atualiza a partir de $RehearsalUrl. NÃO distribua este instalador."
  }
  elseif ($DistRepo) { Write-Host "Atualização interna: $DistRepo ($Channel)" }
  else { Write-Warning 'Sem -DistRepo: este build NÃO vai se atualizar sozinho.' }
  # Falha conhecida e passageira: o antivírus trava um header que o cppwinrt
  # está gerando ("Failed to run cppwinrt.exe"). Tentar de novo resolve.
  for ($attempt = 1; $attempt -le 3; $attempt++) {
    & flutter build windows --release --build-name=$Version --build-number=$BuildNumber @defines
    if ($LASTEXITCODE -eq 0) { break }
    if ($attempt -eq 3) { throw 'flutter build windows falhou' }
    Write-Warning "flutter build windows falhou (tentativa $attempt); tentando de novo..."
    Start-Sleep -Seconds 5
  }
}
$exe = Join-Path $sourceDir $exeName
if (-not (Test-Path $exe)) { throw "Build não encontrado: $exe" }
$exeVersion = (Get-Item $exe).VersionInfo.ProductVersion
if ($exeVersion -ne "$Version+$BuildNumber") {
  throw "O $exeName é da versão $exeVersion, esperado $Version+$BuildNumber. Rode sem -SkipBuild."
}

# 3. Runtime do Visual C++ -----------------------------------------------------
if (-not $VCRuntimeDir) {
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -property installationPath
    $crt = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT') -Directory -ErrorAction SilentlyContinue |
      Sort-Object FullName -Descending | Select-Object -First 1
    if ($crt) { $VCRuntimeDir = $crt.FullName }
  }
}
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  if (-not $VCRuntimeDir -or -not (Test-Path (Join-Path $VCRuntimeDir $dll))) {
    throw "Runtime do Visual C++ não encontrado ($dll). Informe -VCRuntimeDir."
  }
}
Write-Host "Runtime VC++: $VCRuntimeDir"

# 4. Inno Setup ----------------------------------------------------------------
if (-not $IsccPath) {
  $candidates = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
  )
  $IsccPath = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $IsccPath) { throw 'Inno Setup 6 (ISCC.exe) não encontrado. Instale ou informe -IsccPath.' }

# Compila numa pasta temporária e depois move para dist\: o antivírus pode
# travar o .exe enquanto o ISCC grava ícone/versão dentro da pasta do projeto
# (erro "EndUpdateResource failed (110)").
$stagingDir = Join-Path $env:TEMP ("ship_setup_" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $stagingDir | Out-Null
try {
  & $IsccPath /Q `
    "/DAppVersion=$Version" `
    "/DAppBuild=$BuildNumber" `
    "/DSourceDir=$sourceDir" `
    "/DOutputDir=$stagingDir" `
    "/DVCRuntimeDir=$VCRuntimeDir" `
    (Join-Path $PSScriptRoot 'setup.iss')
  if ($LASTEXITCODE -ne 0) { throw 'ISCC falhou' }

  $outputDir = Join-Path $root 'dist'
  New-Item -ItemType Directory -Force $outputDir | Out-Null
  $setup = Join-Path $outputDir "$setupPrefix-Setup-$Version.exe"
  Move-Item -Force (Join-Path $stagingDir "$setupPrefix-Setup-$Version.exe") $setup
} finally {
  Remove-Item -Recurse -Force $stagingDir -ErrorAction SilentlyContinue
}
$hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToLower()
$size = (Get-Item $setup).Length
Write-Host ''
Write-Host "Instalador: $setup"
Write-Host "Tamanho:    $size bytes"
Write-Host "SHA-256:    $hash"
''';

/// Constante + função colocadas antes do `wWinMain`.
const mainCppDeclarations =
    r'''// Nome do mutex de instância única (ship.yaml: windows.mutex). O instalador
// (installer/setup.iss, AppMutexName) usa o MESMO nome para saber se o app
// está aberto: não altere um sem alterar o outro. [flutter-ship-kit]
static const wchar_t kSingleInstanceMutex[] = L"@@mutex@@";

// Traz para frente a janela da instância que já está rodando.
static void FocusRunningInstance() {
  HWND hwnd = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"@@window_title@@");
  if (hwnd == nullptr) {
    return;
  }
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  }
  ::SetForegroundWindow(hwnd);
}

''';

/// Primeiras linhas do `wWinMain`.
const mainCppGuard = r'''
  // Instância única: impede abrir duas vezes (duas instâncias escrevendo nos
  // mesmos dados) e é como o instalador detecta o app aberto. O handle fica
  // aberto até o processo terminar; o Windows libera sozinho.
  HANDLE single_instance =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutex);
  if (single_instance != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusRunningInstance();
    ::CloseHandle(single_instance);
    return EXIT_SUCCESS;
  }
''';

/// Linha para o windows/CMakeLists.txt quando há `webview_windows` (o MSVC
/// do Visual Studio 2026 recusa o `<experimental/coroutine>` do plugin).
const cmakeCoroutineDefine = '''
# webview_windows usa <experimental/coroutine>, que o MSVC 14.5x (Visual
# Studio 2026) recusa sem esta definição (erro C2338 STL1011). [flutter-ship-kit]
add_definitions(-D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)''';
