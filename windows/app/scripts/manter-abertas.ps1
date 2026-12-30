# Reabre as contas do Claude marcadas em "Manter aberta" quando algo que não foi a pessoa as
# fechou: atualização, fim da sessão do Windows, reinício. A tarefa agendada que chama este
# script a cada 2 minutos só existe enquanto houver conta marcada.
#
# Quem fechou sai do log do próprio Claude (medido em 30/12/2026 nos logs desta máquina):
#   - Sair pela bandeja escreve "beforeQuit: handler fired" e "willQuit: handler fired";
#   - a atualização escreve "going down for update", e a Store ou o Windows encerrando a
#     sessão, "Windows session ending (...)".
# Sem nenhuma dessas linhas no fim do log (o processo foi encerrado à força), nada é reaberto:
# não dá para saber se foi de propósito.

. (Join-Path $PSScriptRoot 'comum.ps1')

function Get-MomentoLog($linha) { try { return [datetime]::ParseExact("$linha".Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $null) } catch { return $null } }

# 'forcado', 'pessoa' ou $null
function Get-Fechamento($log) {
    if (-not $log) { return $null }
    $linhas = @(Get-Content $log -Tail 400 -Encoding UTF8 -EA SilentlyContinue)
    $forcado = $null; $pessoa = $null; $fim = $null
    foreach ($l in $linhas) {
        $t = Get-MomentoLog $l; if (-not $t) { continue }
        $fim = $t
        if ($l -match 'Windows session ending|going down for update') { $forcado = $t }
        elseif ($l -match '(beforeQuit|willQuit): handler fired') { $pessoa = $t }
    }
    # O sinal só vale se o log acaba nele; senão é de uma sessão anterior
    if ($forcado -and ($fim - $forcado).TotalMinutes -gt 2) { $forcado = $null }
    if ($pessoa -and ($fim - $pessoa).TotalMinutes -gt 2) { $pessoa = $null }
    if (-not $forcado) { return $(if ($pessoa) { 'pessoa' }) }
    # O fechamento pelo sistema pode passar também pela saída comum logo depois
    if ($pessoa -and ($pessoa - $forcado).TotalSeconds -gt 10) { return 'pessoa' }
    return 'forcado'
}

$contas = @(Read-Contas | Where-Object { $_.ManterAberta -and $_.Plataforma -eq 'claude' })
if (-not $contas -or -not (Get-ExePlataforma 'claude')) { exit 0 }
# No meio de um login pelo Google a pasta padrão está trocada
if (Test-Path (Join-Path $Estado 'login-google')) { exit 0 }
# Store ainda instalando: abrir agora falharia, a próxima passada cuida
$destino = Get-VersaoDestinoClaude
if ($destino -and (Get-VersaoClaude) -notlike "$destino *") { exit 0 }

$arq = Join-Path $Estado 'reabertas.json'; $vistas = @{}
try { (Get-Content $arq -Raw -EA Stop | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $vistas[$_.Name] = [string]$_.Value } } catch { }
$mudou = $false
foreach ($c in $contas) {
    if (Get-ProcessoDaConta $c) { continue }
    $log = if ($c.Principal) { Get-LogPrincipalClaude } else { Get-LogClaude $c.Nome }
    if ((Get-Fechamento $log) -ne 'forcado') { continue }
    # Conta que fecha de novo logo depois de reaberta não entra em repetição
    $antes = [datetime]::MinValue
    if ($vistas[$c.Nome]) { [void][datetime]::TryParse($vistas[$c.Nome], [ref]$antes) }
    if (((Get-Date) - $antes).TotalMinutes -lt 10) { continue }
    if (Start-Conta $c) {
        $vistas[$c.Nome] = (Get-Date).ToString('s'); $mudou = $true
        Add-Content (Join-Path $Registros 'configurar.log') ("[{0}]   [reaberta] {1}, marcada em Manter aberta" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), (Get-TituloConta $c)) -Encoding UTF8
    }
}
if ($mudou) { [IO.File]::WriteAllText($arq, ($vistas | ConvertTo-Json), (New-Object Text.UTF8Encoding $false)) }
