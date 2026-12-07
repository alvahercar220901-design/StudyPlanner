# Genera release\StudyPlanner\ con el .exe, static, lanzadores y guia.
# Uso (desde la raiz del repo):
#   .\scripts\package-windows.ps1
#
# Requisitos: GHC/Cabal en PATH (ghcup). No copia datos personales de ./data.

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $root

# Toolchain: cabal (ghcup) + MSYS sh (necesario en algunos entornos Windows)
$ghcupBin = "C:\ghcup\bin"
if (Test-Path (Join-Path $ghcupBin "cabal.exe")) {
  if ($env:Path -notlike "*$ghcupBin*") {
    $env:Path = "$ghcupBin;$env:Path"
  }
}
$msys = "C:\ghcup\msys64\usr\bin"
if (Test-Path (Join-Path $msys "sh.exe")) {
  if ($env:Path -notlike "*$msys*") {
    $env:Path = "$msys;$env:Path"
  }
}

$cssSrc = Join-Path $root "static\css\style.css"
if (-not (Test-Path $cssSrc)) {
  Write-Error "Falta el recurso estatico: $cssSrc"
}

Write-Host "==> cabal build exe:studyplanner"
cabal build exe:studyplanner
if ($LASTEXITCODE -ne 0) {
  Write-Error "cabal build fallo (codigo $LASTEXITCODE). Empaquetado abortado."
  exit $LASTEXITCODE
}

$exeSrc = (cabal list-bin studyplanner).Trim()
if (-not (Test-Path $exeSrc)) {
  Write-Error "No se encontro el ejecutable: $exeSrc"
}

$out = Join-Path $root "release\StudyPlanner"
if (Test-Path $out) {
  Remove-Item -Recurse -Force $out
}
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $out "static\css") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $out "data") | Out-Null

Copy-Item $exeSrc (Join-Path $out "StudyPlanner.exe")
Copy-Item $cssSrc (Join-Path $out "static\css\style.css")
Copy-Item (Join-Path $root "packaging\StudyPlanner.vbs") (Join-Path $out "StudyPlanner.vbs")
Copy-Item (Join-Path $root "packaging\StopStudyPlanner.vbs") (Join-Path $out "StopStudyPlanner.vbs")
Copy-Item (Join-Path $root "packaging\README-USUARIO.txt") (Join-Path $out "README-USUARIO.txt")
Copy-Item (Join-Path $root "packaging\CreateDesktopShortcut.ps1") (Join-Path $out "CreateDesktopShortcut.ps1")

# Semilla vacia junto a la distribucion (NO copia ./data del desarrollador).
# prepareUserDataDir solo copia semillas si faltan en %LOCALAPPDATA%; nunca sobrescribe.
$seed = Join-Path $out "data"
Set-Content -Path (Join-Path $seed "subjects.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "tasks.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "availability.json") -Value "{`"monday`":2,`"tuesday`":2,`"wednesday`":2,`"thursday`":2,`"friday`":2,`"saturday`":0,`"sunday`":0}`n" -Encoding utf8
# Colecciones esquema 2 (vacias); initializeStorage/migrate completa meta si falta.
Set-Content -Path (Join-Path $seed "subtasks.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "tags.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "time_entries.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "sessions.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed "history.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $seed ".gitkeep") -Value "" -Encoding utf8

$exeOut = Join-Path $out "StudyPlanner.exe"
$cssOut = Join-Path $out "static\css\style.css"
$exeSize = (Get-Item $exeOut).Length
$cssSize = (Get-Item $cssOut).Length

Write-Host ""
Write-Host "Distribucion lista en:"
Write-Host "  $out"
Write-Host "Ejecutable:"
Write-Host "  $exeOut  ($exeSize bytes)"
Write-Host "CSS:"
Write-Host "  $cssOut  ($cssSize bytes)"
Write-Host "Inicio recomendado: doble clic en StudyPlanner.vbs"
Write-Host "Datos de usuario (no incluidos aqui): %LOCALAPPDATA%\StudyPlanner\data"
