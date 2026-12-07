<#
.SYNOPSIS
  Genera un instalador de Microgalia Soporte con la contrasena incluida (estilo Supremo).

.DESCRIPTION
  Copia el ejecutable base y le anade, cifrados, la contrasena de acceso, la contrasena
  de configuracion y el nombre del cliente. Al ejecutarlo en el equipo:
    - pide permisos de administrador (aviso de Windows) y se instala como servicio;
    - fija la contrasena de acceso (convive con la de un solo uso);
    - protege la configuracion con la contrasena de configuracion;
    - muestra el ID del equipo al terminar.

  Modo "equipo": equipos de clientes y servidores (ventana de solo ID y contrasena).
  Modo "tecnico": PCs de los tecnicos (aplicacion completa, en los dos sentidos).

  El ejecutable generado NO se envia al cliente: lo ejecuta el tecnico y despues se borra.
  Se guarda en la carpeta "secretos" junto con un registro de clientes y contrasenas.

.EXAMPLE
  .\generar_instalador.ps1 -Cliente "Garcia" -Aleatoria
  .\generar_instalador.ps1 -Cliente "Garcia" -Password "LaComun2026!"
  .\generar_instalador.ps1 -Cliente "Tecnico1" -Modo tecnico
#>
param(
    [Parameter(Mandatory = $true)][string]$Cliente,
    [ValidateSet('equipo', 'tecnico')][string]$Modo = 'equipo',
    [string]$Password,
    [switch]$Aleatoria,
    [string]$ClaveConfig,
    [ValidateSet('x64', 'arm64')][string]$Arquitectura = 'x64',
    [string]$Base,
    [string]$Secretos = 'C:\Users\Administracion\CHATS IA\Rustdesk\secretos'
)

$ErrorActionPreference = 'Stop'
$SECRETO = [Text.Encoding]::ASCII.GetBytes('Microgalia-Soporte/instalador/2026')
$MAGIC = [Text.Encoding]::ASCII.GetBytes('MGCFGv01')

function Read-Clave([string]$texto) {
    $s1 = Read-Host $texto -AsSecureString
    $s2 = Read-Host 'Repitela' -AsSecureString
    $b = { param($s) [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)) }
    $p1 = & $b $s1; $p2 = & $b $s2
    if ($p1 -ne $p2) { throw 'Las contrasenas no coinciden.' }
    return $p1
}

function New-ClaveAleatoria([int]$n = 12) {
    $alfabeto = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $bytes = New-Object byte[] $n
    $rng.GetBytes($bytes)
    -join ($bytes | ForEach-Object { $alfabeto[$_ % $alfabeto.Length] })
}

function Protect-Datos([byte[]]$datos) {
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $nonce = New-Object byte[] 16
    $rng.GetBytes($nonce)
    $sha = [Security.Cryptography.SHA256]::Create()
    $out = New-Object byte[] $datos.Length
    for ($i = 0; $i -lt $datos.Length; $i += 32) {
        $bloque = [BitConverter]::GetBytes([uint32]($i / 32))   # little-endian en Windows
        $k = $sha.ComputeHash([byte[]]($SECRETO + $nonce + $bloque))
        for ($j = 0; $j -lt 32 -and ($i + $j) -lt $datos.Length; $j++) {
            $out[$i + $j] = $datos[$i + $j] -bxor $k[$j]
        }
    }
    return [byte[]]($nonce + $out)
}

# --- ejecutable base
if (-not $Base) {
    $sufijo = if ($Arquitectura -eq 'arm64') { 'aarch64' } else { 'x86_64' }
    $Base = Join-Path $PSScriptRoot "MicrogaliaSoporte-base-$sufijo.exe"
}
if (-not (Test-Path $Base)) { throw "No encuentro el ejecutable base: $Base" }

# --- nombre del cliente (solo letras, numeros, - y _ : el nombre del archivo importa)
$nombre = ($Cliente -replace '[^A-Za-z0-9_-]', '')
if (-not $nombre) { throw 'El nombre del cliente debe tener letras o numeros (sin acentos ni espacios se usa tal cual).' }

# --- contrasena de acceso
if ($Aleatoria) { $Password = New-ClaveAleatoria 12 }
elseif (-not $Password) { $Password = Read-Clave "Contrasena de acceso para $Cliente" }
if ($Password.Length -lt 8) { throw 'La contrasena de acceso debe tener al menos 8 caracteres.' }

# --- contrasena de configuracion (por defecto la comun guardada en secretos)
$ficheroConfig = Join-Path $Secretos 'clave_configuracion.txt'
if (-not $ClaveConfig) {
    if (Test-Path $ficheroConfig) {
        $ClaveConfig = (Get-Content $ficheroConfig -Raw).Trim()
        Write-Host "Usando la contrasena de configuracion comun de $ficheroConfig"
    } else {
        $ClaveConfig = Read-Clave 'Contrasena de configuracion (comun para todos; se guarda en secretos)'
        if ($ClaveConfig.Length -lt 8) { throw 'La contrasena de configuracion debe tener al menos 8 caracteres.' }
        New-Item -ItemType Directory -Force $Secretos | Out-Null
        Set-Content -Path $ficheroConfig -Value $ClaveConfig -Encoding ASCII
    }
}
if ($ClaveConfig.Length -lt 8) { throw 'La contrasena de configuracion debe tener al menos 8 caracteres.' }

# --- bloque cifrado
$json = [ordered]@{ modo = $Modo; password = $Password; clave_config = $ClaveConfig; cliente = $Cliente } |
    ConvertTo-Json -Compress
$cifrado = Protect-Datos ([Text.Encoding]::UTF8.GetBytes($json))
$bloque = [byte[]]($cifrado + [BitConverter]::GetBytes([uint32]$cifrado.Length) + $MAGIC)

# --- salida
$dirSalida = Join-Path $Secretos 'instaladores'
New-Item -ItemType Directory -Force $dirSalida | Out-Null
$sufArq = if ($Arquitectura -eq 'arm64') { '-arm64' } else { '' }
$salida = Join-Path $dirSalida "MicrogaliaSoporte-$Modo-$nombre$sufArq.exe"
$fs = [IO.File]::OpenRead((Resolve-Path $Base))
try {
    $cola = New-Object byte[] 8
    [void]$fs.Seek(-8, 'End'); [void]$fs.Read($cola, 0, 8)
} finally { $fs.Close() }
if ([Text.Encoding]::ASCII.GetString($cola) -eq 'MGCFGv01') {
    throw 'El ejecutable base ya lleva una configuracion: usa el base original.'
}
Copy-Item -LiteralPath (Resolve-Path $Base) -Destination $salida -Force
$fs = [IO.File]::Open($salida, 'Append', 'Write')
try { $fs.Write($bloque, 0, $bloque.Length) } finally { $fs.Close() }

# --- registro
$registro = Join-Path $Secretos 'clientes_generados.csv'
if (-not (Test-Path $registro)) {
    'Fecha;Cliente;Modo;Arquitectura;Archivo;ContrasenaAcceso;ContrasenaConfiguracion' |
        Set-Content -Path $registro -Encoding UTF8
}
"{0};{1};{2};{3};{4};{5};{6}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $Cliente, $Modo, $Arquitectura,
    (Split-Path $salida -Leaf), $Password, $ClaveConfig | Add-Content -Path $registro -Encoding UTF8

Write-Host ''
Write-Host '=============================================' -ForegroundColor Green
Write-Host " Instalador generado ($Modo)" -ForegroundColor Green
Write-Host " Cliente               : $Cliente"
Write-Host " Archivo               : $salida"
Write-Host " Contrasena de acceso  : $Password"
Write-Host " Registro              : $registro"
Write-Host '=============================================' -ForegroundColor Green
Write-Host 'Ejecutalo en el equipo del cliente y borralo despues. No lo envies por correo.'
