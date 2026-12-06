# Crea un acceso directo en el Escritorio hacia StudyPlanner.vbs
$ErrorActionPreference = "Stop"

$packRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
# Si se ejecuta desde packaging/ en el repo, el usuario debe usarlo tras package-windows.ps1
# Si esta dentro de release/StudyPlanner/, packRoot es la carpeta de distribucion.
$vbs = Join-Path $packRoot "StudyPlanner.vbs"

if (-not (Test-Path $vbs)) {
  Write-Error "No se encontro StudyPlanner.vbs en $packRoot. Ejecuta antes scripts/package-windows.ps1 y usa el script copiado en release\StudyPlanner."
}

$desktop = [Environment]::GetFolderPath("Desktop")
$lnkPath = Join-Path $desktop "StudyPlanner.lnk"

$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($lnkPath)
$sc.TargetPath = $vbs
$sc.WorkingDirectory = $packRoot
$sc.WindowStyle = 7
$sc.Description = "StudyPlanner - planificacion de estudios"
# Icono del ejecutable si existe
$exe = Join-Path $packRoot "StudyPlanner.exe"
if (Test-Path $exe) {
  $sc.IconLocation = "$exe,0"
}
$sc.Save()

Write-Host "Acceso directo creado en: $lnkPath"
