# Aplica contas.txt: perfil, ícone e atalho de cada conta, e a tarefa que
# repete isto no logon e depois de cada atualização do Claude.
#
#   configurar.ps1              mostra o resultado no console
#   configurar.ps1 -Silencioso  só grava registros\configurar.log (tarefa agendada)
#
# Não apaga conversas: tirar uma conta de contas.txt remove só o atalho.

param([switch]$Silencioso)

. (Join-Path $PSScriptRoot 'comum.ps1')
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path $Registros, $Estado | Out-Null
$log = Join-Path $Registros 'configurar.log'

function Dizer($msg, $cor = 'Gray') {
    Add-Content -Path $log -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8 -EA SilentlyContinue
    if (-not $Silencioso) { Write-Host $msg -ForegroundColor $cor }
}

$shell = New-Object -ComObject WScript.Shell

# Estilo 7 (minimizado, sem ativar) evita qualquer piscada de console; os atalhos que abrem
# janela da ferramenta usam 1, senão a janela pode nascer atrás das outras
function Set-AtalhoScript($arquivo, $script, $argumentos, $icone, $descricao, $estilo = 7) {
    $cmd = Get-ComandoOculto $script $argumentos
    $lnk = $shell.CreateShortcut($arquivo)
    $lnk.TargetPath = $cmd.Exe
    $lnk.Arguments = $cmd.Args
    $lnk.WorkingDirectory = $Pasta
    $lnk.IconLocation = "$icone,0"
    $lnk.Description = "$MarcaAtalho`: $descricao"
    $lnk.WindowStyle = $estilo
    $lnk.Save()
}
function Set-Atalho($arquivo, $conta, $icone) { Set-AtalhoScript $arquivo 'abrir-conta.ps1' "-Nome `"$($conta.Nome)`" -Plataforma $($conta.Plataforma)" $icone (Get-TituloConta $conta) }

# Atalho por conta é opcional: o padrão é um atalho só, que abre a janela de escolha
$PorConta = Test-Path (Join-Path $Estado 'atalhos-por-conta')

# ================================================================

Dizer "=== TechHub $Versao ===" 'Cyan'

$versao = Get-VersaoClaude
if ($versao) { Dizer "Claude Desktop encontrado: $versao" }
# Versão da passada anterior: se mudou, o Claude foi atualizado entre as duas
$arqVersao = Join-Path $Estado 'versao-claude'
$versaoAnterior = Get-Content $arqVersao -TotalCount 1 -EA SilentlyContinue
$atualizou = [bool]($versao -and $versaoAnterior -and "$versao" -ne "$versaoAnterior")
if ($versao) { Set-Content $arqVersao "$versao" -EA SilentlyContinue }
else { Dizer 'Claude Desktop não encontrado. Os atalhos são criados mesmo assim; instale o Claude antes de abrir.' 'Yellow' }

$contas = Read-Contas
foreach ($e in $script:ErrosContas) { Dizer "  aviso: $e" 'Yellow' }
if ($contas.Count -eq 0) { Dizer 'Nenhuma conta cadastrada ainda.' 'Yellow' }

New-Item -ItemType Directory -Force -Path $PastaIcone | Out-Null
if ($PorConta) { New-Item -ItemType Directory -Force -Path $MenuIniciar | Out-Null }

foreach ($c in $contas) {
    $perfil = Get-PastaConta $c
    $novo = -not (Test-Path $perfil)
    New-Item -ItemType Directory -Force -Path $perfil | Out-Null
    $titulo = Get-TituloConta $c

    $icone = Get-IconeConta $c
    if (-not (Test-Path $icone)) {
        try { New-Icone $c.Nome $icone $null $c.Plataforma } catch { Dizer "  aviso: ícone de $titulo não gerado: $($_.Exception.Message)" 'Yellow' }
    }

    if ($PorConta) {
        Set-Atalho (Join-Path $Desktop "$titulo.lnk") $c $icone
        Set-Atalho (Join-Path $MenuIniciar "$titulo.lnk") $c $icone
    }

    $login = Test-LogadoConta $c
    # Não chamar de $estado: o PowerShell não separa maiúsculas, e isso trocaria $Estado,
    # a pasta onde o resto deste script grava (versao-codex, contas-aplicadas)
    $situacao = if ($novo) { 'perfil novo' } elseif ($null -eq $login) { 'pronta' } elseif ($login) { 'com login' } else { 'sem login' }
    if (-not (Get-ExePlataforma $c.Plataforma)) { $situacao = 'app ausente' }
    $mail = if ($c.Email) { $c.Email } else { '(sem e-mail)' }
    Dizer ("  [OK] {0,-24} {1,-12} {2}" -f $titulo, $situacao, $mail) 'Green'
}

# O atalho principal: a janela que mostra as contas e abre a escolhida
# Desenho novo pede nome de arquivo novo: o Windows guarda a imagem do ícone pelo caminho, e
# regravar o mesmo arquivo deixava a imagem antiga na área de trabalho. Os antigos saem.
$iconeJanela = $IconeTechHub
if (-not (Test-Path $iconeJanela)) {
    New-Item -ItemType Directory -Force -Path $Recursos | Out-Null
    New-IconeTechHub $iconeJanela
}
Remove-Item (Join-Path $Recursos 'claude-multiconta.ico'), (Join-Path $Recursos 'techhub.ico'), (Join-Path $Estado 'icone-techhub') -Force -EA SilentlyContinue
foreach ($dir in $Desktop, $Programas) { Set-AtalhoScript (Join-Path $dir 'TechHub.lnk') 'escolher-conta.ps1' '' $iconeJanela 'escolher a conta' 1 }
Set-AtalhoScript (Join-Path $Programas 'Gerenciar contas do TechHub.lnk') 'gerenciador.ps1' '' $iconeJanela 'gerenciar contas' 1
# Os atalhos principais com o nome antigo saem, para não ficar dois de cada
foreach ($velho in (Join-Path $Desktop "$NomeAntigo.lnk"), (Join-Path $Programas "$NomeAntigo.lnk"), (Join-Path $Programas 'Gerenciar contas do Claude.lnk')) {
    if ((Test-Path $velho) -and (Test-AtalhoNosso ($shell.CreateShortcut($velho).Description))) {
        Remove-Item $velho; Dizer "  [removido] $velho (nome antigo da ferramenta)" 'DarkYellow'
    }
}
Dizer ("Atalho TechHub pronto; atalho por conta: {0}." -f $(if ($PorConta) { 'sim' } else { 'não' }))

# Depois de uma atualização, o Claude se reabre sozinho, mas só o sem perfil:
# as contas que ele fechou para atualizar ficariam fechadas. Reabre essas.
# Há dois jeitos de a atualização fechar a conta, e o log de cada um é diferente:
#   - o atualizador do próprio Claude escreve "going down for update";
#   - a Store fecha o app de fora, e o Claude só escreve "Windows session ending (close-app)"
#     (medido em 04/12/2026: duas contas fecharam assim, e nada as reabriu).
# A mesma linha close-app aparece quando o Windows desliga, por isso ela só conta se a
# versão do Claude mudou desde a passada anterior: sem isso, o logon reabriria as contas.
# A tarefa roda no começo da instalação (evento 855), e a Store só registra a versão nova
# um ou dois minutos depois. Rodando antes disso, a versão parecia igual, e o close-app era
# tomado por desligamento (medido em 18/12/2026: fechou às 17:19:22, a tarefa rodou às
# 17:19:54, a 19.39161.4 foi registrada às 17:21:01, e nada foi reaberto). O mesmo evento
# 855 diz para qual versão o Claude está indo: havendo um nos últimos 10 minutos, espera a
# Store registrar essa versão, por até 5 minutos.
if (-not $atualizou -and ($destino = Get-VersaoDestinoClaude) -and "$versao" -notlike "$destino *") {
    Dizer "Claude sendo atualizado para $destino; esperando a Store terminar."
    $limite = (Get-Date).AddMinutes($(if ($env:CMC_APPDATA) { 0.2 } else { 5 }))
    while ((Get-Date) -lt $limite) {
        $script:PacotesStore.Remove('Claude')
        $agora = if ($env:CMC_APPDATA) { $env:CMC_CLAUDE_INDO_PARA + ' (Microsoft Store)' } else { Get-VersaoClaude }
        if ($agora -like "$destino *") { $atualizou = $true; $versao = $agora; Set-Content $arqVersao $agora -EA SilentlyContinue; Dizer "Claude Desktop atualizado: $agora"; break }
        Start-Sleep -Seconds 5
    }
    if (-not $atualizou) { Dizer "A Store não terminou a atualização em 5 minutos; as contas fechadas não foram reabertas." 'Yellow' }
}
$padraoFechamento = if ($atualizou) { 'going down for update|Windows session ending \(close-app\)' } else { 'going down for update' }
# Nos testes (CMC_APPDATA), só com o Claude falso: nunca abrir o Claude de verdade
if ((-not $env:CMC_APPDATA -or $env:CMC_EXE_FALSO) -and ($exe = Get-ExePlataforma 'claude')) {
    foreach ($c in @($contas | Where-Object { $_.Plataforma -eq 'claude' -and -not $_.Principal })) {
        if (Get-ProcessoConta $c.Nome) { continue }
        # Nome próprio: $log é o registro desta ferramenta, usado por Dizer
        $logClaude = if ($env:CMC_APPDATA) { Join-Path $env:CMC_APPDATA "logs-Claude-$($c.Nome)\main.log" } else { Join-Path $env:LOCALAPPDATA "Claude-$($c.Nome)\logs\main.log" }
        # @() por fora: com um caminho só, o resultado vira texto, e $logs[0] seria a letra "C"
        $logs = @(@($logClaude, (Get-PastaVirtual $logClaude)) | Where-Object { $_ -and (Test-Path $_) } | Sort-Object { (Get-Item $_).LastWriteTime } -Descending)
        if (-not $logs) { continue }
        $linha = Get-Content $logs[0] -Tail 300 -EA SilentlyContinue | Where-Object { $_ -match $padraoFechamento } | Select-Object -Last 1
        if (-not $linha) { continue }
        try { $quando = [datetime]::ParseExact($linha.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $null) } catch { continue }
        if (((Get-Date) - $quando).TotalMinutes -le 10) {
            Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$(Get-PastaPerfil $c.Nome)`""
            Dizer "  [reaberta] Claude $($c.Nome), fechada pela atualização do Claude às $($quando.ToString('HH:mm'))" 'Green'
        }
    }
}

# O Codex também: a atualização troca o pacote e fecha todas as instâncias, e o app
# reabre só a que pediu a atualização (medido em 03/12/2026: sessão encerrada às 11:57:56,
# versão nova registrada às 11:57:59, nova sessão às 11:58:07). As contas extras
# ficariam fechadas. O Codex não escreve linha de fechamento na instância derrubada,
# então o sinal é outro: a versão do pacote mudou desde a passada anterior e a conta,
# que não está aberta agora, escreveu no log há menos de 10 minutos.
# Os logs de todas as contas vão para a mesma pasta, um arquivo por processo, com o id
# da sessão do app no nome. A sessão é da conta quando algum arquivo dela cita o
# CODEX_HOME da conta (o app o registra ao instalar os plugins na abertura).
$pkgCodex = if (-not $env:CMC_APPDATA) { Get-PacoteStore 'OpenAI.Codex' }
$versaoCodex = if ($env:CMC_VERSAO_CODEX) { $env:CMC_VERSAO_CODEX } elseif ($pkgCodex) { "$($pkgCodex.Version)" }
$arqVersaoCodex = Join-Path $Estado 'versao-codex'
$versaoCodexAnterior = Get-Content $arqVersaoCodex -TotalCount 1 -EA SilentlyContinue
if ($versaoCodex) { Set-Content $arqVersaoCodex $versaoCodex -EA SilentlyContinue }
$contasCodex = @($contas | Where-Object { $_.Plataforma -eq 'codex' -and -not $_.Principal })
if ($contasCodex -and $versaoCodex -and $versaoCodexAnterior -and $versaoCodex -ne $versaoCodexAnterior -and
    (-not $env:CMC_APPDATA -or $env:CMC_EXE_FALSO) -and ($exeCodex = Get-ExePlataforma 'codex')) {
    $raizesLog = if ($env:CMC_APPDATA) { @(Join-Path $env:CMC_APPDATA 'logs-Codex') } else {
        @((Join-Path $env:LOCALAPPDATA 'Codex\Logs'), $(if ($pkgCodex) { Join-Path $env:LOCALAPPDATA "Packages\$($pkgCodex.PackageFamilyName)\LocalCache\Local\Codex\Logs" })) }
    # Pastas por dia (Logs\AAAA\MM\DD): a sessão que começou dias antes tem o começo lá atrás
    $pastasLog = @(foreach ($r in $raizesLog) { foreach ($d in 0..6) { if ($r) { Join-Path $r (Get-Date).AddDays(-$d).ToString('yyyy\\MM\\dd') } } }) | Where-Object { Test-Path $_ }
    $arquivosLog = @(Get-ChildItem $pastasLog -File -Filter 'codex-desktop-*.log' -EA SilentlyContinue)
    $sessoesRecentes = @($arquivosLog | Where-Object { ((Get-Date) - $_.LastWriteTime).TotalMinutes -le 10 } |
        ForEach-Object { if ($_.Name -match '^codex-desktop-([0-9a-f-]{36})-') { $Matches[1] } } | Select-Object -Unique)
    foreach ($c in $contasCodex) {
        if (Get-ProcessoDaConta $c) { continue }
        $codexHome = (Get-AberturaConta $c).CodexHome
        $daConta = $sessoesRecentes | Where-Object { $s = $_; @($arquivosLog | Where-Object { $_.Name -like "codex-desktop-$s-*" } |
            Where-Object { Select-String -LiteralPath $_.FullName -Pattern $codexHome -SimpleMatch -Quiet }).Count -gt 0 } | Select-Object -First 1
        if (-not $daConta) { continue }
        if (Start-Conta $c) { Dizer "  [reaberta] Codex $($c.Nome), fechada pela atualização do Codex ($versaoCodexAnterior para $versaoCodex)" 'Green' }
    }
}

# Atalhos desta ferramenta (ou da versão manual antiga) cuja conta saiu da lista
$titulos = @($contas | ForEach-Object { Get-TituloConta $_ })
foreach ($dir in $Desktop, $MenuIniciar) {
    Get-ChildItem $dir -Filter '*.lnk' -EA SilentlyContinue | ForEach-Object {
        $lnk = $shell.CreateShortcut($_.FullName)
        # Na versão de agosto o claude-perfil.cmd é o destino, e o argumento é só o nome
        $alvo = "$($lnk.TargetPath) $($lnk.Arguments)"
        $nosso = (Test-AtalhoNosso $lnk.Description) -or ($alvo -match 'claude-perfil\.cmd|abrir-conta\.ps1')
        if (-not $nosso -or $alvo -notmatch 'abrir-conta\.ps1|claude-perfil\.cmd') { return }
        if ($titulos -notcontains $_.BaseName -or -not $PorConta) {
            Remove-Item $_.FullName
            Dizer "  [removido] $($_.FullName) ($(if ($PorConta) { 'conta fora da lista' } else { 'atalho por conta desligado' }); conversas preservadas)" 'DarkYellow'
        }
    }
}

# Sem atalho por conta, a pasta Claude Contas do menu Iniciar fica vazia: sai também
if (-not $PorConta -and (Test-Path $MenuIniciar) -and -not (Get-ChildItem $MenuIniciar -Force)) { Remove-Item $MenuIniciar }

# --- Tarefa: repete a configuração no logon e depois de cada atualização do app ---
if (-not $env:CMC_SEM_TAREFA) {
    $cmd = Get-ComandoOculto 'configurar.ps1' '-Silencioso'
    $acao = New-ScheduledTaskAction -Execute $cmd.Exe -Argument $cmd.Args -WorkingDirectory $Pasta
    $noLogon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $classe = Get-CimClass -Namespace Root/Microsoft/Windows/TaskScheduler -ClassName MSFT_TaskEventTrigger
    $naAtualizacao = New-CimInstance -CimClass $classe -ClientOnly
    $naAtualizacao.Enabled = $true
    $naAtualizacao.Delay = 'PT30S'
    # 854 e 855: o Windows terminou de instalar ou atualizar um pacote da Store
    $naAtualizacao.Subscription = '<QueryList><Query Id="0" Path="Microsoft-Windows-AppXDeploymentServer/Operational"><Select Path="Microsoft-Windows-AppXDeploymentServer/Operational">*[System[(EventID=854 or EventID=855)]]</Select></Query></QueryList>'
    $ajustes = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    # A tarefa do nome antigo faria o mesmo trabalho duas vezes
    Unregister-ScheduledTask -TaskName $NomeAntigo -Confirm:$false -EA SilentlyContinue
    try {
        Register-ScheduledTask -TaskName $NomeTarefa -Action $acao -Trigger $noLogon, $naAtualizacao -Settings $ajustes `
            -Description 'Recria os atalhos do TechHub a partir da lista de contas' -Force -EA Stop | Out-Null
        Dizer "Tarefa '$NomeTarefa' ativa: roda no logon e depois de cada atualização do Claude."
    } catch { Dizer "Não consegui registrar a tarefa agendada: $($_.Exception.Message)" 'Red' }

    # Só existe enquanto houver conta em "Manter aberta": confere a cada 2 minutos
    if ($contas | Where-Object ManterAberta) {
        $cmd = Get-ComandoOculto 'manter-abertas.ps1'
        $acao = New-ScheduledTaskAction -Execute $cmd.Exe -Argument $cmd.Args -WorkingDirectory $Pasta
        $aCada2 = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 2)
        try {
            Register-ScheduledTask -TaskName $NomeTarefaManter -Action $acao -Trigger $aCada2, $noLogon -Settings $ajustes `
                -Description 'Reabre as contas marcadas em Manter aberta quando algo as fecha' -Force -EA Stop | Out-Null
            Dizer "Tarefa '$NomeTarefaManter' ativa."
        } catch { Dizer "Não consegui registrar a tarefa '$NomeTarefaManter': $($_.Exception.Message)" 'Red' }
    } else { Unregister-ScheduledTask -TaskName $NomeTarefaManter -Confirm:$false -EA SilentlyContinue }

    # Atualização do próprio TechHub, só para quem ligou a instalação sozinha. Em processo à
    # parte: o instalador roda este script de novo, e a tarefa tem limite de 5 minutos
    if ((Test-Path (Join-Path $Estado 'atualizar-sozinho')) -and -not $env:TECHHUB_ATUALIZANDO) {
        $cmd = Get-ComandoOculto 'atualizar.ps1' '-Silencioso'
        Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    }
}

if (Test-Path $ArqContasJson) {
    (Get-Item $ArqContasJson).LastWriteTime.ToString('o') | Set-Content (Join-Path $Estado 'contas-aplicadas') -EA SilentlyContinue
}
Dizer 'Pronto. Abra as contas pelo atalho TechHub.' 'Cyan'
