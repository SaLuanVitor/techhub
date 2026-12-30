# Gera, a partir do desenho em windows\app\scripts\comum.ps1, o .icns do macOS e o PNG do README.
# O .icns é um contêiner simples: cada imagem é um PNG com tipo e tamanho na frente.
#   powershell -NoProfile -ExecutionPolicy Bypass -File ferramentas\gerar-icones.ps1

$raiz = Split-Path $PSScriptRoot -Parent
. (Join-Path $raiz 'windows\app\scripts\comum.ps1')
Add-Type -AssemblyName System.Drawing
function Get-Tamanho([int]$n) { $b = [BitConverter]::GetBytes($n); [Array]::Reverse($b); return , $b }   # big-endian

$corpo = New-Object IO.MemoryStream
foreach ($t in @('ic07', 128), @('ic08', 256), @('ic09', 512), @('ic10', 1024)) {
    [byte[]]$png = New-DesenhoTechHub $t[1]
    $corpo.Write([Text.Encoding]::ASCII.GetBytes($t[0]), 0, 4); $corpo.Write((Get-Tamanho ($png.Length + 8)), 0, 4); $corpo.Write($png, 0, $png.Length)
}
$saida = New-Object IO.MemoryStream
$saida.Write([Text.Encoding]::ASCII.GetBytes('icns'), 0, 4); $saida.Write((Get-Tamanho ($corpo.Length + 8)), 0, 4); $corpo.WriteTo($saida)
[IO.File]::WriteAllBytes((Join-Path $raiz 'macos\app\recursos\icone-techhub.icns'), $saida.ToArray())
[IO.File]::WriteAllBytes((Join-Path $raiz 'docs\imagens\icone.png'), (New-DesenhoTechHub 256))
