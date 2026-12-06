<#
.SYNOPSIS
  Instala Microgalia Soporte en modo DESATENDIDO (servidores / equipos gestionados).

.DESCRIPTION
  - Instala la aplicacion como servicio de Windows (arranca con el equipo).
  - Fija la contrasena permanente indicada (no va dentro del ejecutable).
  - Solo admite conexiones con esa contrasena y sin ventana de aceptacion.
  - Muestra el ID del equipo al terminar.

.EXAMPLE
  Ejecutar como administrador, en la carpeta donde este el instalador:
    powershell -ExecutionPolicy Bypass -File .\instalar_servidor.ps1
  La contrasena se pide por teclado (no queda en el historial).

  Desatendido total (por ejemplo desde una GPO o RMM):
    powershell -ExecutionPolicy Bypass -File .\instalar_servidor.ps1 -Password "XXXX" -Instalador .\MicrogaliaSoporte-1.5.3-x86_64.exe
#>
param(
    [string]$Instalador,
    [string]$Password
)

$ErrorActionPreference = 'Stop'
$App = 'MicrogaliaSoporte'
$Destino = Join-Path $env:ProgramFiles "$App\$App.exe"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Ejecuta este script como administrador.'
}

if (-not $Instalador) {
    $Instalador = Get-ChildItem -Path $PSScriptRoot -Filter "$App-*.exe" |
        Where-Object { $_.Name -notmatch '-qs' } | Sort-Object LastWriteTime -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $Instalador -or -not (Test-Path $Instalador)) { throw "No encuentro el instalador $App-*.exe junto al script." }

if (-not $Password) {
    $s1 = Read-Host 'Contrasena permanente para este equipo' -AsSecureString
    $s2 = Read-Host 'Repite la contrasena' -AsSecureString
    $p1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s1))
    $p2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s2))
    if ($p1 -ne $p2) { throw 'Las contrasenas no coinciden.' }
    $Password = $p1
}
if ($Password.Length -lt 8) { throw 'Usa una contrasena de al menos 8 caracteres.' }

Write-Host "Instalando $App desde $Instalador ..."
Start-Process -FilePath $Instalador -ArgumentList '--silent-install' -Wait

$limite = (Get-Date).AddMinutes(3)
while (-not ((Test-Path $Destino) -and (Get-Service -Name $App -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running'))) {
    if ((Get-Date) -gt $limite) { throw "La instalacion no ha terminado en 3 minutos (no existe $Destino o el servicio $App no arranca)." }
    Start-Sleep -Seconds 3
}
Start-Sleep -Seconds 5   # el servicio necesita unos segundos para abrir su canal IPC

function Invoke-App([string[]]$Argumentos) {
    $out = & $Destino @Argumentos | Out-String
    return $out.Trim()
}

$r = Invoke-App @('--password', $Password)
if ($r -notmatch 'Done') { throw "No se pudo fijar la contrasena: $r" }
Invoke-App @('--option', 'verification-method', 'use-permanent-password') | Out-Null
Invoke-App @('--option', 'approve-mode', 'password') | Out-Null

$id = Invoke-App @('--get-id')
Write-Host ''
Write-Host '=============================================' -ForegroundColor Green
Write-Host " $App instalado en modo desatendido" -ForegroundColor Green
Write-Host " Equipo : $env:COMPUTERNAME"
Write-Host " ID     : $id"
Write-Host '=============================================' -ForegroundColor Green
Write-Host 'Anota el ID en vuestra libreta de direcciones junto al nombre del equipo.'
