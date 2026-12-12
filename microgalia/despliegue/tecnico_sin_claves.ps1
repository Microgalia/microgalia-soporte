# tecnico_sin_claves.ps1 <base.exe> <salida.exe>
# Crea el instalador del Tecnico SIN contrasenas a partir del ejecutable base: anade el
# bloque MGCFGv01 (mismo formato que generar_instalador.ps1) con modo "tecnico".
param([Parameter(Mandatory)][string]$Base, [Parameter(Mandatory)][string]$Salida)
$ErrorActionPreference = 'Stop'
$secreto = [Text.Encoding]::ASCII.GetBytes('Microgalia-Soporte/instalador/2026')
$magic = [Text.Encoding]::ASCII.GetBytes('MGCFGv01')
$b = [IO.File]::ReadAllBytes($Base)
if ([Text.Encoding]::ASCII.GetString($b, $b.Length - 8, 8) -eq 'MGCFGv01') { throw 'el base ya lleva configuracion' }
$datos = [Text.Encoding]::UTF8.GetBytes('{"modo":"tecnico","password":"","clave_config":"","cliente":"Tecnico Microgalia"}')
$nonce = New-Object byte[] 16
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($nonce)
$sha = [Security.Cryptography.SHA256]::Create()
$out = New-Object byte[] $datos.Length
for ($i = 0; $i -lt $datos.Length; $i += 32) {
    $k = $sha.ComputeHash([byte[]]($secreto + $nonce + [BitConverter]::GetBytes([uint32]($i / 32))))
    for ($j = 0; $j -lt [Math]::Min(32, $datos.Length - $i); $j++) { $out[$i + $j] = $datos[$i + $j] -bxor $k[$j] }
}
$cif = [byte[]]($nonce + $out)
$fs = [IO.File]::Create($Salida)
$fs.Write($b, 0, $b.Length); $fs.Write($cif, 0, $cif.Length)
$len = [BitConverter]::GetBytes([uint32]$cif.Length); $fs.Write($len, 0, 4); $fs.Write($magic, 0, 8)
$fs.Close()
"ok $Salida $((Get-Item $Salida).Length)"
