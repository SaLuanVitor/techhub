# Instala ou atualiza o TechHub para o usuário atual, sem administrador.
#
# Copia a pasta app\ para %LOCALAPPDATA%\Programs\ClaudeMulticonta (a pasta
# baixada pode ser apagada depois), cria o atalho "TechHub", que abre
# a janela de escolha de conta, e abre a janela de cadastro das contas.
#
# Atualizar é rodar de novo: contas.txt, ícones, registros e estado são preservados.
# Uma instalação da versão com tudo solto na raiz é reorganizada nas pastas.

param([switch]$SemJanela)

$ErrorActionPreference = 'Stop'
$origem  = Join-Path $PSScriptRoot 'app'
$destino = if ($env:CMC_DESTINO) { $env:CMC_DESTINO } else { Join-Path $env:LOCALAPPDATA 'Programs\ClaudeMulticonta' }

# Arquivo baixado da internet vem marcado; sem isto o Windows pergunta a cada abertura
Get-ChildItem $PSScriptRoot -Recurse -File | Unblock-File -EA SilentlyContinue

foreach ($d in 'scripts', 'recursos', 'icones', 'registros', 'estado') { New-Item -ItemType Directory -Force -Path (Join-Path $destino $d) | Out-Null }
$pastaEstado = Get-Item (Join-Path $destino 'estado') -Force
$pastaEstado.Attributes = $pastaEstado.Attributes -bor [IO.FileAttributes]::Hidden

# --- Layout antigo: scripts, imagens, registros e marcas soltos na raiz ---
$antigo = @{
    'claude-multiconta.ico' = 'recursos'; 'claude-base.png' = 'recursos'; 'configurar.log' = 'registros'
    '.contas-aplicadas' = 'estado\contas-aplicadas'; '.login-google' = 'estado\login-google'
}
foreach ($k in $antigo.Keys) {
    $de = Join-Path $destino $k
    if (Test-Path $de) {
        $para = Join-Path $destino $antigo[$k]
        if (Test-Path $para -PathType Container) { $para = Join-Path $para $k }
        Move-Item $de $para -Force
    }
}
Get-ChildItem $destino -File -Filter 'conversas-copiadas-*.txt' | Move-Item -Destination (Join-Path $destino 'registros') -Force
Get-ChildItem $destino -File -Force -Filter '.nao-trazer-*' | ForEach-Object { Move-Item $_.FullName (Join-Path $destino "estado\$($_.Name.Substring(1))") -Force }
Get-ChildItem $destino -File -Filter '*.ps1' | Remove-Item -Force

# --- Copia a versão nova ---
Get-ChildItem (Join-Path $origem 'scripts') -File | ForEach-Object { Copy-Item $_.FullName (Join-Path $destino "scripts\$($_.Name)") -Force }
Get-ChildItem (Join-Path $origem 'recursos') -File | ForEach-Object { Copy-Item $_.FullName (Join-Path $destino "recursos\$($_.Name)") -Force }
Copy-Item (Join-Path $origem 'LEIA-ME.md') (Join-Path $destino 'LEIA-ME.md') -Force

. (Join-Path $destino 'scripts\comum.ps1')

# --- Atalhos das versões anteriores ---
# Três formas, da mais antiga para a mais nova:
#   1. feitos à mão pelo guia: destino claude.exe, argumento --user-data-dir="%APPDATA%\Claude-<Nome>";
#   2. versão de agosto (%USERPROFILE%\ClaudeMultiConta): destino claude-perfil.cmd, argumento <Nome>;
#   3. esta ferramenta: argumentos com abrir-conta.ps1.
# Nas formas 1 e 2 a conta é a pasta %APPDATA%\Claude-<Nome>, a mesma que esta versão usa,
# então login e conversas seguem. Pasta de perfil fora desse padrão não entra: o atalho
# fica como está, e a lista não ganha uma conta que abriria vazia.
$shell = New-Object -ComObject WScript.Shell
$locaisAtalho = @($Desktop, $Programas)
if (-not $env:CMC_DESKTOP) { $locaisAtalho += Join-Path $env:PUBLIC 'Desktop' }
$atalhosAntigos = @(); $foraDoPadrao = @()
foreach ($dir in $locaisAtalho) {
    Get-ChildItem $dir -Filter '*.lnk' -Recurse -EA SilentlyContinue | ForEach-Object {
        $l = $shell.CreateShortcut($_.FullName); $nome = $null
        if ($l.Arguments -match 'abrir-conta\.ps1') { $atalhosAntigos += [pscustomobject]@{ Arquivo = $_; Nome = $null }; return }
        if ($l.TargetPath -match 'claude-perfil\.cmd$') { $nome = $l.Arguments.Trim().Trim('"') }
        elseif ($l.TargetPath -match '\\claude\.exe$' -and $l.Arguments -match '--user-data-dir=("?)([^"]+)\1') {
            $pasta = [Environment]::ExpandEnvironmentVariables($Matches[2]).TrimEnd('\')
            if ((Split-Path $pasta -Parent) -eq $RaizPerfis.TrimEnd('\') -and (Split-Path $pasta -Leaf) -match '^Claude-(.+)$') { $nome = $Matches[1] }
            else { $foraDoPadrao += "$($_.Name) ($pasta)"; return }
        }
        else { return }
        if ($nome -and (Format-NomeConta $nome) -ceq $nome) { $atalhosAntigos += [pscustomobject]@{ Arquivo = $_; Nome = $nome } }
        else { $foraDoPadrao += "$($_.Name) (nome '$nome')" }
    }
}

# Sem lista nesta pasta, o contas.txt da versão de agosto vem primeiro, porque traz os e-mails
if (-not (Test-Path $ArqContasJson) -and -not (Test-Path $ArqContas)) {
    $pastaAgosto = if ($env:CMC_PASTA_ANTIGA) { $env:CMC_PASTA_ANTIGA } else { Join-Path $env:USERPROFILE 'ClaudeMultiConta' }
    $txtAgosto = Join-Path $pastaAgosto 'contas.txt'
    if (Test-Path $txtAgosto) { Copy-Item $txtAgosto $ArqContas; Write-Host "Lista de contas trazida de $txtAgosto" }
}

# Conta de atalho antigo que não está na lista entra nela. Sem isso, o configurar
# apagaria o atalho como conta fora da lista, e a pessoa perderia o caminho até ela.
$contas = @(Read-Contas)
$novas = @($atalhosAntigos | Where-Object Nome | ForEach-Object Nome | Sort-Object -Unique |
    Where-Object { $n = $_; -not ($contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Nome -ieq $n }) })
if ($novas.Count -gt 0) {
    Write-Contas @($contas + @($novas | ForEach-Object { [pscustomobject]@{ Plataforma = 'claude'; Nome = $_; Email = ''; Principal = $false; Navegador = '' } }))
    Write-Host "Contas trazidas dos atalhos antigos: $($novas -join ', ')"
}
foreach ($f in $foraDoPadrao) { Write-Host "Atalho mantido como está (pasta de perfil fora de $RaizPerfis\Claude-<Nome>): $f" -ForegroundColor Yellow }

# Quem já usava um atalho por conta continua com eles; instalação nova fica só
# com o atalho "TechHub", que abre a janela de escolha
$opcao = Join-Path $Estado 'atalhos-por-conta'
if (-not (Test-Path $opcao) -and $atalhosAntigos.Count -gt 0) { Set-Content $opcao 'mantido na atualização' }
& (Join-Path $Scripts 'configurar.ps1') -Silencioso

# O atalho antigo de mesmo nome já foi regravado pelo configurar. O de nome diferente
# (por exemplo "Trabalho.lnk" para a pasta Claude-Trabalho) abriria a mesma conta em
# duplicata: sai, agora que o atalho novo existe.
if (Test-Path $opcao) {
    foreach ($a in $atalhosAntigos | Where-Object Nome) {
        if (-not (Test-Path $a.Arquivo.FullName)) { continue }
        $l = $shell.CreateShortcut($a.Arquivo.FullName)
        if ($l.Arguments -match 'abrir-conta\.ps1') { continue }   # já é o atalho novo
        $novo = Join-Path $Desktop "Claude $($a.Nome).lnk"
        if (Test-Path $novo) {
            try { Remove-Item $a.Arquivo.FullName -ErrorAction Stop; Write-Host "Atalho antigo substituído: $($a.Arquivo.FullName)" }
            catch { Write-Host "Atalho antigo mantido (sem permissão para apagar): $($a.Arquivo.FullName)" -ForegroundColor Yellow }
        }
    }
}
Write-Host "TechHub $Versao instalado em $destino" -ForegroundColor Green

if (-not $SemJanela) { $cmd = Get-ComandoOculto 'gerenciador.ps1'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args }
