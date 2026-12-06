# Asegura que `sh` de MSYS2 (GHCup) esté en el PATH antes de cabal build/test/run.
# Uso:
#   .\scripts\with-msys.ps1 cabal build all
#   .\scripts\with-msys.ps1 cabal test
#   .\scripts\with-msys.ps1 cabal run studyplanner

$msysBin = "C:\ghcup\msys64\usr\bin"
if (-not (Test-Path (Join-Path $msysBin "sh.exe"))) {
  Write-Error "No se encontró sh.exe en $msysBin. Instala MSYS2 vía GHCup o Git for Windows."
  exit 1
}

if ($env:Path -notlike "*$msysBin*") {
  $env:Path = "$msysBin;$env:Path"
}

if ($args.Count -eq 0) {
  Write-Host "PATH actualizado con MSYS2. Ejemplo: .\scripts\with-msys.ps1 cabal build all"
  exit 0
}

& $args[0] @($args | Select-Object -Skip 1)
exit $LASTEXITCODE
