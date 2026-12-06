# Genera release\StudyPlanner\ con el .exe, static, lanzadores y guia.
# Uso (desde la raiz del repo):
#   $env:Path = "C:\ghcup\msys64\usr\bin;" + $env:Path
#   .\scripts\package-windows.ps1

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $root

$msys = "C:\ghcup\msys64\usr\bin"
if (Test-Path (Join-Path $msys "sh.exe")) {
  if ($env:Path -notlike "*$msys*") {
    $env:Path = "$msys;$env:Path"
  }
}

Write-Host "==> cabal build exe:studyplanner"
cabal build exe:studyplanner
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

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
Copy-Item (Join-Path $root "static\css\style.css") (Join-Path $out "static\css\style.css")
Copy-Item (Join-Path $root "packaging\StudyPlanner.vbs") (Join-Path $out "StudyPlanner.vbs")
Copy-Item (Join-Path $root "packaging\StopStudyPlanner.vbs") (Join-Path $out "StopStudyPlanner.vbs")
Copy-Item (Join-Path $root "packaging\README-USUARIO.txt") (Join-Path $out "README-USUARIO.txt")
Copy-Item (Join-Path $root "packaging\CreateDesktopShortcut.ps1") (Join-Path $out "CreateDesktopShortcut.ps1")

# Semilla vacia (no copia datos personales del desarrollador)
Set-Content -Path (Join-Path $out "data\subjects.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $out "data\tasks.json") -Value "[]`n" -Encoding utf8
Set-Content -Path (Join-Path $out "data\availability.json") -Value "{`"monday`":2,`"tuesday`":2,`"wednesday`":2,`"thursday`":2,`"friday`":2,`"saturday`":0,`"sunday`":0}`n" -Encoding utf8
Set-Content -Path (Join-Path $out "data\.gitkeep") -Value "" -Encoding utf8

Write-Host ""
Write-Host "Distribucion lista en:"
Write-Host "  $out"
Write-Host "Ejecutable:"
Write-Host "  $(Join-Path $out 'StudyPlanner.exe')"
Write-Host "Inicio recomendado: doble clic en StudyPlanner.vbs"
