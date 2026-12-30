# Testa instalar, configurar e desinstalar numa pasta temporária.
# Não toca na área de trabalho, no menu Iniciar, nos perfis nem nas tarefas reais.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File testes\testar.ps1

$ErrorActionPreference = 'Stop'
$pacote = Split-Path $PSScriptRoot -Parent
$raiz = Join-Path $env:TEMP ("cmc-teste-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$env:CMC_DESTINO  = Join-Path $raiz 'app'
$env:CMC_APPDATA  = Join-Path $raiz 'appdata'
$env:CMC_DESKTOP  = Join-Path $raiz 'desktop'
$env:CMC_PROGRAMS = Join-Path $raiz 'programs'
$env:CMC_PASTA_ANTIGA = Join-Path $raiz 'ClaudeMultiConta'   # nunca a pasta real da versão de agosto
$env:CMC_SEM_TAREFA = '1'
$env:CMC_SEM_JANELA = '1'
New-Item -ItemType Directory -Force -Path $env:CMC_APPDATA, $env:CMC_DESKTOP, $env:CMC_PROGRAMS | Out-Null

$falhas = 0; $total = 0
function Conferir($descricao, $condicao) {
    $script:total++
    if ($condicao) { Write-Host "  ok    $descricao" -ForegroundColor Green }
    else { Write-Host "  FALHA $descricao" -ForegroundColor Red; $script:falhas++ }
}
function Rodar($script, $argumentos = @()) {
    & (Join-Path $env:CMC_DESTINO "scripts\$script") @argumentos *>&1 | Out-String
}
# Espera os apps falsos (.cmd na pasta do teste) terminarem de anotar a chamada. Um tempo
# fixo falhava com a máquina ocupada: a anotação atrasada caía no teste seguinte
function Wait-Falsos {
    for ($i = 0; $i -lt 150; $i++) {
        if (-not (Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -like "*$raiz*" })) { return }
        Start-Sleep -Milliseconds 200
    }
}
$shell = New-Object -ComObject WScript.Shell
$menu = Join-Path $env:CMC_PROGRAMS 'Claude Contas'
# Grava contas.json a partir de "plataforma|nome|email"
function Set-Lista([string[]]$itens) {
    $lista = @($itens | ForEach-Object { $p = $_ -split '\|', 3; [ordered]@{ plataforma = $p[0]; nome = $p[1]; email = $(if ($p.Count -gt 2) { $p[2] } else { '' }) } })
    [IO.File]::WriteAllText((Join-Path $env:CMC_DESTINO 'contas.json'), ([ordered]@{ formato = 'multiconta-contas'; versao = 1; contas = $lista } | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
}

try {
    Write-Host 'Instalação sobre o layout antigo (tudo solto na raiz)'
    New-Item -ItemType Directory -Force -Path $env:CMC_DESTINO | Out-Null
    foreach ($a in 'comum.ps1', 'gerenciador.ps1', 'claude-base.png', 'claude-multiconta.ico', 'configurar.log', '.contas-aplicadas', 'conversas-copiadas-X-1.txt', '.nao-trazer-X') { Set-Content (Join-Path $env:CMC_DESTINO $a) 'antigo' }
    'Antiga = antiga@exemplo.com' | Set-Content (Join-Path $env:CMC_DESTINO 'contas.txt') -Encoding UTF8
    # Atalhos da 1.0.0, quando a ferramenta se chamava Claude Multiconta
    $velhos = (Join-Path $env:CMC_DESKTOP 'Claude Multiconta.lnk'), (Join-Path $env:CMC_PROGRAMS 'Claude Multiconta.lnk'), (Join-Path $env:CMC_PROGRAMS 'Gerenciar contas do Claude.lnk')
    foreach ($v in $velhos) { $l = $shell.CreateShortcut($v); $l.TargetPath = "$env:SystemRoot\notepad.exe"; $l.Description = 'Claude Multiconta: escolher a conta'; $l.Save() }
    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    Conferir 'tira os scripts soltos da raiz' (-not (Test-Path (Join-Path $env:CMC_DESTINO 'comum.ps1')))
    Conferir 'leva o registro antigo para registros\' ((Get-Content (Join-Path $env:CMC_DESTINO 'registros\configurar.log') -TotalCount 1) -eq 'antigo')
    Conferir 'leva a lista de conversas copiadas para registros\' (Test-Path (Join-Path $env:CMC_DESTINO 'registros\conversas-copiadas-X-1.txt'))
    Conferir 'leva as marcas para estado\' ((Test-Path (Join-Path $env:CMC_DESTINO 'estado\contas-aplicadas')) -and (Test-Path (Join-Path $env:CMC_DESTINO 'estado\nao-trazer-X')))
    $json = Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw | ConvertFrom-Json
    Conferir 'converte o contas.txt antigo em contas.json' (($json.contas | Where-Object { $_.nome -eq 'Antiga' -and $_.plataforma -eq 'claude' -and $_.email -eq 'antiga@exemplo.com' }) -ne $null)
    Conferir 'guarda o contas.txt antigo como contas.txt.antigo' ((Test-Path (Join-Path $env:CMC_DESTINO 'contas.txt.antigo')) -and -not (Test-Path (Join-Path $env:CMC_DESTINO 'contas.txt')))
    Conferir 'tira os atalhos com o nome antigo da ferramenta' (@($velhos | Where-Object { Test-Path $_ }).Count -eq 0)
    $ico = [IO.File]::ReadAllBytes((Join-Path $env:CMC_DESTINO 'recursos\icone-techhub.ico'))
    Conferir 'troca o ícone antigo pelo do TechHub, com nome novo (o Windows guarda a imagem pelo caminho)' (($ico[0] -eq 0) -and ($ico[2] -eq 1) -and -not (Test-Path (Join-Path $env:CMC_DESTINO 'recursos\claude-multiconta.ico')))
    Conferir 'a pasta estado\ fica oculta' ((Get-Item (Join-Path $env:CMC_DESTINO 'estado') -Force).Attributes -band [IO.FileAttributes]::Hidden)

    Write-Host 'Instalação'
    Conferir 'copia os scripts para scripts\' (Test-Path (Join-Path $env:CMC_DESTINO 'scripts\gerenciador.ps1'))
    Conferir 'copia o LEIA-ME para a raiz' (Test-Path (Join-Path $env:CMC_DESTINO 'LEIA-ME.md'))
    Conferir 'a raiz fica só com contas, LEIA-ME e pastas' (@(Get-ChildItem $env:CMC_DESTINO -File | Where-Object { $_.Name -notin 'LEIA-ME.md', 'contas.json', 'contas.txt.antigo' }).Count -eq 0)
    Conferir 'cria o atalho TechHub no menu Iniciar' (Test-Path (Join-Path $env:CMC_PROGRAMS 'TechHub.lnk'))
    Conferir 'cria o atalho TechHub na área de trabalho' (Test-Path (Join-Path $env:CMC_DESKTOP 'TechHub.lnk'))
    Conferir 'o atalho TechHub abre a janela de escolha' ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'TechHub.lnk')).Arguments -match 'escolher-conta\.ps1')
    Conferir 'o atalho TechHub usa o ícone novo' ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'TechHub.lnk')).IconLocation -match 'recursos\\icone-techhub\.ico')
    Conferir 'o atalho TechHub abre a janela em primeiro plano' ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'TechHub.lnk')).WindowStyle -eq 1)
    Conferir 'cria o atalho de gerenciar contas no menu Iniciar' ($shell.CreateShortcut((Join-Path $env:CMC_PROGRAMS 'Gerenciar contas do TechHub.lnk')).Arguments -match 'gerenciador\.ps1')

    Write-Host 'Atalho único (padrão de instalação nova)'
    Set-Lista 'claude|Trabalho|eu@empresa.com.br'
    $null = Rodar 'configurar.ps1'
    Conferir 'instalação nova não cria atalho por conta' (-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Claude Trabalho.lnk')))
    Conferir 'mas cria o perfil e o ícone da conta' ((Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho')) -and (Test-Path (Join-Path $env:CMC_DESTINO 'icones\Trabalho.ico')))
    Set-Content (Join-Path $env:CMC_DESTINO 'estado\atalhos-por-conta') 'sim'
    Conferir 'gera o ícone do gerenciador em recursos\' (Test-Path (Join-Path $env:CMC_DESTINO 'recursos\icone-techhub.ico'))

    Write-Host 'Contas'
    Set-Lista 'claude|Trabalho|eu@empresa.com.br', 'claude|pessoal.da.silva|pessoal.da.silva@exemplo.com', 'claude|Sem Email|', 'claude|Ruim|nao-e-email', 'claude|trabalho|repetida@x.com', 'claude||', 'inventada|Xis|'
    $saida = Rodar 'configurar.ps1'
    foreach ($n in 'Trabalho', 'pessoal.da.silva', 'Sem Email', 'Ruim') {
        Conferir "atalho na área de trabalho: Claude $n" (Test-Path (Join-Path $env:CMC_DESKTOP "Claude $n.lnk"))
        Conferir "atalho no menu Iniciar: Claude $n" (Test-Path (Join-Path $menu "Claude $n.lnk"))
        Conferir "pasta de perfil: Claude-$n" (Test-Path (Join-Path $env:CMC_APPDATA "Claude-$n"))
        Conferir "ícone: $n.ico" (Test-Path (Join-Path $env:CMC_DESTINO "icones\$n.ico"))
    }
    Conferir 'avisa o e-mail inválido' ($saida -match "e-mail inválido 'nao-e-email'")
    Conferir 'ignora o nome repetido sem diferenciar maiúscula' ($saida -match "'trabalho' repetida")
    Conferir 'ignora plataforma desconhecida' ($saida -match "plataforma desconhecida 'inventada'")
    Conferir 'não cria conta para linha sem nome' (-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Claude .lnk')))

    $lnk = $shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'Claude Trabalho.lnk'))
    Conferir 'o atalho chama abrir-conta.ps1 com o nome' ($lnk.Arguments -match 'abrir-conta\.ps1" -Nome "Trabalho"')
    Conferir 'o atalho roda sem janela de console' ($lnk.TargetPath -match 'conhost\.exe$' -and $lnk.Arguments -match '^--headless')
    Conferir 'o atalho leva a marca da ferramenta' ($lnk.Description -eq 'TechHub: Claude Trabalho')

    $ico = [IO.File]::ReadAllBytes((Join-Path $env:CMC_DESTINO 'icones\Trabalho.ico'))
    Conferir 'o ícone tem 4 tamanhos' ([BitConverter]::ToUInt16($ico, 4) -eq 4)

    Write-Host 'Situação de login'
    . (Join-Path $env:CMC_DESTINO 'scripts\comum.ps1')
    Conferir 'perfil sem config.json conta como sem login' (-not (Test-Logado 'Trabalho'))
    @{ 'oauth:tokenCacheV2' = ('x' * 44) } | ConvertTo-Json | Set-Content (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json')
    Conferir 'sessão vazia (44 caracteres) conta como sem login' (-not (Test-Logado 'Trabalho'))
    @{ 'oauth:tokenCacheV2' = ('x' * 2400) } | ConvertTo-Json | Set-Content (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json')
    Conferir 'sessão preenchida conta como com login' (Test-Logado 'Trabalho')
    $logT = Join-Path $env:CMC_APPDATA 'logs-Claude-Trabalho\main.log'; New-Item -ItemType Directory -Force (Split-Path $logT) | Out-Null
    Set-Content $logT "2026-09-24 16:31:14 [info] [account] Login-state transition (loggedOut: true → false, uuid: a → a)`n2026-12-03 13:40:35 [info] [signin] window 1 at the login page (stepUp: no; reauth=1: yes; from=logout: yes)" -Encoding UTF8
    Conferir 'token gravado mas log terminando na tela de login conta como sem login' (-not (Test-Logado 'Trabalho'))
    Add-Content $logT "2026-12-03 13:41:14 [info] [signin] window 1 left the sign in pages" -Encoding UTF8
    Conferir 'depois do login no log volta a contar como com login' (Test-Logado 'Trabalho')
    Remove-Item (Split-Path $logT) -Recurse

    Write-Host 'Login pelo Google: troca da pasta padrão'
    $env:CMC_PASTA_PADRAO = Join-Path $raiz 'local\Claude-Data\claude_teste'
    New-Item -ItemType Directory -Force -Path $env:CMC_PASTA_PADRAO | Out-Null
    Set-Content (Join-Path $env:CMC_PASTA_PADRAO 'dados-do-padrao.txt') 'original'
    Enable-PadraoNaConta 'Trabalho'
    Conferir 'a pasta padrão vira junção' (Test-Juncao $env:CMC_PASTA_PADRAO)
    Conferir 'os dados do padrão ficam guardados, não apagados' ((Get-Content (Join-Path (Get-PastaPausada) 'dados-do-padrao.txt')) -eq 'original')
    Set-Content (Join-Path $env:CMC_PASTA_PADRAO 'gravado-no-login.txt') 'x'
    Conferir 'o que o Claude grava na pasta padrão cai na conta' (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\gravado-no-login.txt'))
    $recusou = $false; try { Enable-PadraoNaConta 'Trabalho' } catch { $recusou = $true }
    Conferir 'não troca duas vezes' $recusou
    Conferir 'restaura' (Restore-PastaPadrao)
    Conferir 'a pasta padrão volta com os dados originais' ((-not (Test-Juncao $env:CMC_PASTA_PADRAO)) -and (Get-Content (Join-Path $env:CMC_PASTA_PADRAO 'dados-do-padrao.txt')) -eq 'original')
    Conferir 'a conta mantém o que ganhou no login' (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\gravado-no-login.txt'))
    Enable-PadraoNaConta 'Trabalho'
    Repair-PastaPadrao
    Conferir 'repara uma troca esquecida por login interrompido' ((-not (Test-Juncao $env:CMC_PASTA_PADRAO)) -and -not (Test-Path (Get-PastaPausada)))
    Set-Content (Join-Path $env:CMC_DESTINO 'estado\login-google') $PID
    Enable-PadraoNaConta 'Trabalho'
    Repair-PastaPadrao
    Conferir 'não repara enquanto um login está em andamento' (Test-Juncao $env:CMC_PASTA_PADRAO)
    Remove-Item (Join-Path $env:CMC_DESTINO 'estado\login-google'); [void](Restore-PastaPadrao)
    Remove-Item $env:CMC_PASTA_PADRAO -Recurse -Force
    Enable-PadraoNaConta 'Trabalho'
    Conferir 'funciona sem pasta padrão (Claude nunca aberto sem perfil)' (Test-Juncao $env:CMC_PASTA_PADRAO)
    Conferir 'e restaura deixando tudo como estava' ((Restore-PastaPadrao) -and -not (Test-Path $env:CMC_PASTA_PADRAO))
    Conferir 'a conta não perde nada na restauração' (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json'))

    Write-Host 'Trazer conversas'
    $uuid = '11111111-2222-3333-4444-555555555555'
    $org = Join-Path $env:CMC_PASTA_PADRAO "claude-code-sessions\$uuid\org-1"
    New-Item -ItemType Directory -Force -Path $org, (Join-Path $env:CMC_PASTA_PADRAO "claude-code-sessions\99999999-0000-0000-0000-000000000000") | Out-Null
    Set-Content (Join-Path $org 'local_a.json') 'do-padrao'; Set-Content (Join-Path $org 'local_b.json') 'do-padrao'
    Set-Content (Join-Path $env:CMC_PASTA_PADRAO "claude-code-sessions\99999999-0000-0000-0000-000000000000\local_x.json") 'outra-conta'
    @{ 'oauth:tokenCacheV2' = ('x' * 2400); lastKnownAccountUuid = $uuid } | ConvertTo-Json | Set-Content (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json')
    $destOrg = Join-Path $env:CMC_APPDATA "Claude-Trabalho\claude-code-sessions\$uuid\org-1"
    New-Item -ItemType Directory -Force -Path $destOrg | Out-Null; Set-Content (Join-Path $destOrg 'local_a.json') 'da-conta'
    $trazer = Get-ConversasParaTrazer 'Trabalho'
    Conferir 'acha só a conversa que falta na conta' ($trazer.Conversas -eq 1)
    [void](Copy-ConversasParaConta 'Trabalho' $trazer.Itens)
    Conferir 'copia a conversa que faltava' ((Get-Content (Join-Path $destOrg 'local_b.json')) -eq 'do-padrao')
    Conferir 'não substitui a conversa que a conta já tinha' ((Get-Content (Join-Path $destOrg 'local_a.json')) -eq 'da-conta')
    Conferir 'não traz conversa de outra conta' (-not (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\claude-code-sessions\99999999-0000-0000-0000-000000000000')))
    Conferir 'não tira nada do Claude sem perfil' ((Test-Path (Join-Path $org 'local_b.json')) -and (Test-Path (Join-Path $org 'local_a.json')))
    Conferir 'na segunda vez não há nada a trazer' ((Get-ConversasParaTrazer 'Trabalho').Conversas -eq 0)
    $outraOrg = Join-Path $env:CMC_PASTA_PADRAO "claude-code-sessions\$uuid\org-2"
    New-Item -ItemType Directory -Force -Path $outraOrg | Out-Null; Set-Content (Join-Path $outraOrg 'scheduled-tasks.json') '[]'
    $soTarefas = Get-ConversasParaTrazer 'Trabalho'
    Conferir 'lista de tarefas agendada não conta como conversa' ($soTarefas.Conversas -eq 0)
    Conferir 'e sem conversa de verdade nada é copiado' (@($soTarefas.Itens).Count -eq 0)
    Remove-Item env:CMC_PASTA_PADRAO

    Write-Host 'Outras plataformas'
    . (Join-Path $env:CMC_DESTINO 'scripts\comum.ps1')
    $anota = Join-Path $raiz 'chamadas.txt'
    $falso = Join-Path $raiz 'app-falso.cmd'
    Set-Content $falso "@echo %* ^| CODEX_HOME=%CODEX_HOME%>> `"$anota`"" -Encoding ASCII
    $env:CMC_EXE_FALSO = $falso
    $codex = [pscustomobject]@{ Plataforma = 'codex'; Nome = 'Pessoal'; Email = '' }
    $anti = [pscustomobject]@{ Plataforma = 'antigravity'; Nome = 'Estudos'; Email = '' }
    [void](Start-Conta $codex); Wait-Falsos; [void](Start-Conta $anti); Wait-Falsos
    $chamadas = if (Test-Path $anota) { (Get-Content $anota) -join "`n" } else { '' }
    $pastaCodex = Get-PastaConta $codex
    Conferir 'Codex abre com --user-data-dir próprio' ($chamadas -match [regex]::Escape("--user-data-dir=`"$pastaCodex\app`""))
    Conferir 'Codex abre com CODEX_HOME próprio, para o login ficar separado' ($chamadas -match [regex]::Escape("CODEX_HOME=$pastaCodex\codex"))
    Conferir 'o CODEX_HOME não vaza para quem abriu' (-not $env:CODEX_HOME)
    Conferir 'Antigravity abre com --user-data-dir próprio' ($chamadas -match [regex]::Escape("--user-data-dir=`"$(Get-PastaConta $anti)`""))
    Conferir 'contas de outras plataformas ficam fora das pastas do Claude' ($pastaCodex -like "$env:CMC_APPDATA\Multiconta\codex\*")
    Conferir 'Codex sem arquivo de login conta como sem login' ((Test-LogadoConta $codex) -eq $false)
    Set-Content (Join-Path $pastaCodex 'codex\auth.json') '{"tokens":{"id_token":"falso-de-teste"}}'
    Conferir 'Codex com arquivo de login conta como com login' ((Test-LogadoConta $codex) -eq $true)
    Conferir 'plataforma sem leitura de login fica em branco' ($null -eq (Test-LogadoConta $anti))
    Conferir 'título do atalho leva a plataforma' ((Get-TituloConta $codex) -eq 'Codex Pessoal')
    $web = [pscustomobject]@{ Plataforma = 'chatgpt'; Nome = 'Web'; Email = '' }
    Remove-Item $anota -EA SilentlyContinue
    [void](Start-Conta $web); Wait-Falsos
    $chamadaWeb = if (Test-Path $anota) { (Get-Content $anota) -join "`n" } else { '' }
    Conferir 'ChatGPT abre como app web com pasta própria' ($chamadaWeb -match [regex]::Escape("--user-data-dir=`"$(Get-PastaConta $web)`"") -and $chamadaWeb -match '--app=https://chatgpt.com')
    Conferir 'o app web pula a tela de primeira execução do navegador' ($chamadaWeb -match '--no-first-run')
    Set-Lista 'claude|Trabalho|eu@empresa.com.br', 'codex|Pessoal|eu@pessoal.com', 'antigravity|Estudos|'
    $null = Rodar 'configurar.ps1'
    Conferir 'atalho por conta de outra plataforma' ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'Codex Pessoal.lnk')).Arguments -match 'abrir-conta\.ps1" -Nome "Pessoal" -Plataforma codex')
    Conferir 'ícone próprio da conta de outra plataforma' (Test-Path (Join-Path $env:CMC_DESTINO 'icones\codex-Pessoal.ico'))

    Write-Host 'Navegador da pessoa'
    Conferir 'o app web usa o navegador escolhido, não um fixo' ((Get-NavegadorUsuario).Exe -eq $env:CMC_EXE_FALSO)
    Remove-Item $anota -EA SilentlyContinue
    Open-NavegadorIsolado ([pscustomobject]@{ Id = 'firefox'; Exe = $falso; Tipo = 'firefox' }) (Join-Path $raiz 'ff') 'https://exemplo.test'; Wait-Falsos
    $chamadaFf = if (Test-Path $anota) { (Get-Content $anota) -join "`n" } else { '' }
    Conferir 'Firefox abre com perfil próprio, fora da janela já aberta' ($chamadaFf -match [regex]::Escape("-profile `"$(Join-Path $raiz 'ff')`"") -and $chamadaFf -match '-no-remote')
    Remove-Item $anota -EA SilentlyContinue
    Open-NavegadorIsolado ([pscustomobject]@{ Id = 'chrome'; Exe = $falso; Tipo = 'chromium' }) (Join-Path $raiz 'cr') 'https://exemplo.test'; Wait-Falsos
    $chamadaCr = if (Test-Path $anota) { (Get-Content $anota) -join "`n" } else { '' }
    Conferir 'Chrome, Edge e afins abrem com pasta própria' ($chamadaCr -match [regex]::Escape("--user-data-dir=`"$(Join-Path $raiz 'cr')`"") -and $chamadaCr -match 'https://exemplo.test')

    Write-Host 'Contas que já estão logadas nos apps'
    function Set-LoginCodex($pasta, $email) {
        New-Item -ItemType Directory -Force -Path $pasta | Out-Null
        $carga = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("{`"email`":`"$email`"}")).TrimEnd('=').Replace('+', '-').Replace('/', '_')
        Set-Content (Join-Path $pasta ('auth' + '.json')) ('{"tokens":{"id_token":"e30.' + $carga + '.x"}}')
    }
    $env:CMC_PASTA_PADRAO = Join-Path $raiz 'padrao'
    $idb = Join-Path $env:CMC_PASTA_PADRAO 'IndexedDB\https_claude.ai_0.indexeddb.leveldb'
    New-Item -ItemType Directory -Force -Path $idb | Out-Null
    Set-Content (Join-Path $env:CMC_PASTA_PADRAO 'config.json') (@{ 'oauth:tokenCacheV2' = ('x' * 200); lastKnownAccountUuid = 'uuid-principal' } | ConvertTo-Json)
    Set-Content (Join-Path $idb '000003.log') ((1..6 | ForEach-Object { 'principal@empresa.com.br' }) -join ' ')
    $env:CMC_CODEX_PRINCIPAL = Join-Path $raiz 'codex-principal'
    Set-LoginCodex $env:CMC_CODEX_PRINCIPAL 'codex@pessoal.com'
    Set-Lista 'claude|Trabalho|eu@empresa.com.br'
    [void](Sync-Contas)
    $l = @(Read-Contas)
    Conferir 'o Claude aberto sem a ferramenta, logado, entra como conta principal' ($l | Where-Object { $_.Plataforma -eq 'claude' -and $_.Principal -and $_.Email -eq 'principal@empresa.com.br' -and $_.Nome -eq 'principal' })
    Conferir 'o Codex de sempre, logado, entra como conta principal' ($l | Where-Object { $_.Plataforma -eq 'codex' -and $_.Principal -and $_.Email -eq 'codex@pessoal.com' })
    Conferir 'a marca de principal fica no contas.json' ((Get-Content $ArqContasJson -Raw) -match '"principal":\s*true')
    Conferir 'uma segunda passada não duplica nada' ((Sync-Contas) -eq 0 -and @(Read-Contas).Count -eq 3)
    Conferir 'a exportação leva a principal como conta comum' (-not ((ConvertTo-JsonContas (Read-Contas) -Exportacao) -match '"principal":'))
    $principal = Read-Contas | Where-Object { $_.Plataforma -eq 'codex' -and $_.Principal }
    Remove-Item $anota -EA SilentlyContinue
    [void](Start-Conta $principal); Wait-Falsos
    $chamadaP = if (Test-Path $anota) { (Get-Content $anota) -join "`n" } else { '' }
    Conferir 'a principal abre o app como ele abre sozinho' ($chamadaP -and $chamadaP -notmatch 'user-data-dir' -and $chamadaP -notmatch 'CODEX_HOME=\S')
    Set-Content (Join-Path $env:CMC_DESTINO 'estado\principais-ignoradas') 'claude'
    Write-Contas @(Read-Contas | Where-Object { -not ($_.Plataforma -eq 'claude' -and $_.Principal) })
    [void](Sync-Contas)
    Conferir 'principal tirada da lista não volta sozinha' (-not (Read-Contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Principal }))
    Remove-Item (Join-Path $env:CMC_DESTINO 'estado\principais-ignoradas')
    Set-Content (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json') (@{ lastKnownAccountUuid = 'uuid-principal' } | ConvertTo-Json)
    [void](Sync-Contas)
    Conferir 'o mesmo login já numa conta da lista não vira principal' (-not (Read-Contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Principal }))

    Write-Host 'Login feito dentro do app'
    $nova = [pscustomobject]@{ Plataforma = 'codex'; Nome = 'Nova conta 101010'; Email = ''; Principal = $false; Navegador = '' }
    Write-Contas (@(Read-Contas) + $nova)
    Set-LoginCodex (Join-Path (Get-PastaConta $nova) 'codex') 'nova.pessoa@cliente.com'
    [void](Sync-Contas)
    Conferir 'conta sem nome passa a se chamar pelo e-mail do login' (Read-Contas | Where-Object { $_.Nome -eq 'nova.pessoa' -and $_.Email -eq 'nova.pessoa@cliente.com' })
    Conferir 'e a pasta dela acompanha o nome' (Test-Path (Join-Path $env:CMC_APPDATA 'Multiconta\codex\nova.pessoa\codex'))
    Set-LoginCodex (Join-Path $env:CMC_APPDATA 'Multiconta\codex\nova.pessoa\codex') 'outra@cliente.com'
    [void](Sync-Contas)
    Conferir 'trocar o login dentro do app atualiza o e-mail' ((Read-Contas | Where-Object { $_.Nome -eq 'nova.pessoa' }).Email -eq 'outra@cliente.com')

    Write-Host 'Conta que não está na lista'
    Conferir 'abrir uma conta fora da lista a inclui' ((Add-ContaSeFaltar 'cursor' 'Cliente Novo') -and (Read-Contas | Where-Object { $_.Plataforma -eq 'cursor' -and $_.Nome -eq 'Cliente Novo' }))
    Conferir 'e não inclui de novo' (-not (Add-ContaSeFaltar 'cursor' 'cliente novo'))
    Remove-Item env:CMC_PASTA_PADRAO, env:CMC_CODEX_PRINCIPAL
    Set-Lista 'claude|Trabalho|eu@empresa.com.br', 'codex|Pessoal|eu@pessoal.com', 'antigravity|Estudos|'
    Remove-Item env:CMC_EXE_FALSO

    Write-Host 'Exportar e importar'
    $lista = @(Read-Contas)
    $arqExp = Join-Path $raiz 'exportadas.json'
    Export-Contas $lista $arqExp
    $exp = Get-Content $arqExp -Raw | ConvertFrom-Json
    Conferir 'exporta as contas com plataforma, nome e e-mail' (@($exp.contas).Count -eq 3 -and ($exp.contas | Where-Object { $_.plataforma -eq 'codex' -and $_.email -eq 'eu@pessoal.com' }))
    Conferir 'a exportação não leva login nem pasta' (-not ((Get-Content $arqExp -Raw) -match 'token|auth|user-data|AppData'))
    $outra = Join-Path $raiz 'de-outro-computador.json'
    Set-Content $outra '{"contas":[{"plataforma":"codex","nome":"Pessoal","email":"x@y.com"},{"plataforma":"cursor","nome":"Cliente","email":"c@cliente.com"},{"plataforma":"zz","nome":"Ruim"}]}' -Encoding UTF8
    $r = Import-Contas $outra $lista
    Conferir 'importa só as contas novas' ($r.Novas -eq 1 -and @($r.Contas).Count -eq 4)
    Conferir 'conta repetida não é duplicada nem sobrescrita' ($r.Repetidas -eq 1 -and ($r.Contas | Where-Object { $_.Plataforma -eq 'codex' }).Email -eq 'eu@pessoal.com')
    Conferir 'importação avisa a plataforma desconhecida' (($r.Erros -join ' ') -match "desconhecida 'zz'")
    $lista2 = Import-Contas $arqExp @()
    Conferir 'uma lista exportada volta inteira numa instalação vazia' ($lista2.Novas -eq 3)
    Set-Lista 'claude|Trabalho|eu@empresa.com.br', 'claude|pessoal.da.silva|', 'claude|Sem Email|', 'claude|Ruim|'
    $null = Rodar 'configurar.ps1'

    Write-Host 'Remover conta'

    $outro = Join-Path $env:CMC_DESKTOP 'Claude Notas.lnk'
    $l = $shell.CreateShortcut($outro); $l.TargetPath = "$env:SystemRoot\notepad.exe"; $l.Save()
    Set-Lista 'claude|Trabalho|eu@empresa.com.br'
    $saida = Rodar 'configurar.ps1'
    Conferir 'apaga o atalho da conta que saiu da lista' (-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Claude Ruim.lnk')))
    Conferir 'apaga também o do menu Iniciar' (-not (Test-Path (Join-Path $menu 'Claude Ruim.lnk')))
    Conferir 'mantém a pasta de perfil (conversas)' (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Ruim'))
    Conferir 'não toca em atalho "Claude ..." de outro programa' (Test-Path $outro)
    Conferir 'mantém o atalho TechHub' (Test-Path (Join-Path $env:CMC_DESKTOP 'TechHub.lnk'))
    Remove-Item (Join-Path $env:CMC_DESTINO 'estado\atalhos-por-conta')
    $null = Rodar 'configurar.ps1'
    Conferir 'desligar o atalho por conta apaga os que existiam' (-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Claude Trabalho.lnk')))
    Conferir 'e mantém o atalho TechHub' (Test-Path (Join-Path $env:CMC_DESKTOP 'TechHub.lnk'))
    Set-Content (Join-Path $env:CMC_DESTINO 'estado\atalhos-por-conta') 'sim'
    $null = Rodar 'configurar.ps1'

    Write-Host 'Atualização'
    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    Conferir 'reinstalar preserva contas.json' (((Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw | ConvertFrom-Json).contas | Where-Object { $_.nome -eq 'Trabalho' }) -ne $null)

    Write-Host 'Desinstalação'
    # A tarefa agendada é do Windows, e não da pasta temporária: a da instalação real tem de sobreviver
    $tarefaReal = [bool](Get-ScheduledTask -TaskName 'TechHub' -EA SilentlyContinue)
    & (Join-Path $env:CMC_DESTINO 'scripts\desinstalar.ps1') -Pasta_ $env:CMC_DESTINO | Out-Null
    Conferir 'não apaga a tarefa agendada da instalação real' ([bool](Get-ScheduledTask -TaskName 'TechHub' -EA SilentlyContinue) -eq $tarefaReal)
    Conferir 'remove os atalhos das contas' (-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Claude Trabalho.lnk')))
    Conferir 'remove o atalho TechHub' (-not (Test-Path (Join-Path $env:CMC_PROGRAMS 'TechHub.lnk')))
    Conferir 'remove o atalho de gerenciar contas' (-not (Test-Path (Join-Path $env:CMC_PROGRAMS 'Gerenciar contas do TechHub.lnk')))
    Conferir 'remove a pasta da ferramenta' (-not (Test-Path $env:CMC_DESTINO))
    Conferir 'mantém os perfis' (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Trabalho\config.json'))
    Conferir 'mantém atalho de outro programa' (Test-Path $outro)

    Write-Host 'Instalação sobre a versão de agosto (atalhos para claude-perfil.cmd, sem lista)'
    $env:CMC_DESTINO = Join-Path $raiz 'app-agosto'
    $velha = $env:CMC_PASTA_ANTIGA; New-Item -ItemType Directory -Force $velha | Out-Null
    Set-Content (Join-Path $velha 'claude-perfil.cmd') '@echo off'
    function Set-AtalhosAgosto {
        foreach ($n in 'Cliente', 'Empresa') {
            New-Item -ItemType Directory -Force (Join-Path $env:CMC_APPDATA "Claude-$n") | Out-Null
            Set-Content (Join-Path $env:CMC_APPDATA "Claude-$n\Local State") '{}'
            $l = $shell.CreateShortcut((Join-Path $env:CMC_DESKTOP "Claude $n.lnk")); $l.TargetPath = Join-Path $velha 'claude-perfil.cmd'; $l.Arguments = $n; $l.Save()
        }
    }
    Set-AtalhosAgosto
    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    $lista = @((Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw -EA SilentlyContinue | ConvertFrom-Json).contas | ForEach-Object nome)
    Conferir 'monta a lista pelos atalhos antigos' (($lista -contains 'Cliente') -and ($lista -contains 'Empresa'))
    $novos = @('Cliente', 'Empresa' | Where-Object { $shell.CreateShortcut((Join-Path $env:CMC_DESKTOP "Claude $_.lnk")).Arguments -match 'abrir-conta\.ps1' })
    Conferir 'os atalhos de mesmo nome passam para a versão nova, sem sumir' ($novos.Count -eq 2)
    Conferir 'e não mexe nos perfis' ((Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Cliente\Local State')) -and (Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Empresa\Local State')))
    Conferir 'nem na pasta antiga' (Test-Path (Join-Path $velha 'claude-perfil.cmd'))

    Write-Host 'Instalação sobre a versão de agosto que já tinha contas.txt'
    $env:CMC_DESTINO = Join-Path $raiz 'app-agosto-txt'
    Set-AtalhosAgosto
    "Cliente = cliente@exemplo.com`nEmpresa = empresa@exemplo.com" | Set-Content (Join-Path $velha 'contas.txt') -Encoding UTF8
    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    $json = Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw -EA SilentlyContinue | ConvertFrom-Json
    Conferir 'traz a lista com os e-mails' ((@($json.contas | Where-Object { $_.nome -eq 'Cliente' -and $_.email -eq 'cliente@exemplo.com' })).Count -eq 1)
    Conferir 'e deixa o contas.txt da pasta antiga onde estava' (Test-Path (Join-Path $velha 'contas.txt'))

    Write-Host 'Instalação sobre os atalhos feitos à mão (claude.exe --user-data-dir)'
    $env:CMC_DESTINO = Join-Path $raiz 'app-manual'
    Remove-Item (Join-Path $env:CMC_DESKTOP '*.lnk') -Force; Remove-Item (Join-Path $velha 'contas.txt') -Force
    $exeVelho = Join-Path $raiz 'WindowsApps\Claude_1.0_x64\app\claude.exe'
    New-Item -ItemType Directory -Force (Split-Path $exeVelho) | Out-Null; Set-Content $exeVelho ''
    $outraPasta = Join-Path $raiz 'meus-perfis\Claude-Fora'
    foreach ($a in @(@('Claude Pessoal', (Join-Path $env:CMC_APPDATA 'Claude-Pessoal')), @('Trabalho', (Join-Path $env:CMC_APPDATA 'Claude-Trabalho')), @('Claude Fora', $outraPasta))) {
        New-Item -ItemType Directory -Force $a[1] | Out-Null; Set-Content (Join-Path $a[1] 'config.json') '{}'
        $l = $shell.CreateShortcut((Join-Path $env:CMC_DESKTOP "$($a[0]).lnk")); $l.TargetPath = $exeVelho; $l.Arguments = "--user-data-dir=`"$($a[1])`""; $l.Save()
    }
    $saida = & (Join-Path $pacote 'instalar.ps1') -SemJanela *>&1 | Out-String
    $lista = @((Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw | ConvertFrom-Json).contas | ForEach-Object nome)
    Conferir 'a conta sai do nome da pasta do perfil' (($lista -contains 'Pessoal') -and ($lista -contains 'Trabalho'))
    Conferir 'atalho de mesmo nome vira o atalho novo' ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'Claude Pessoal.lnk')).Arguments -match 'abrir-conta\.ps1')
    Conferir 'atalho de outro nome sai, e o novo ocupa o lugar' ((-not (Test-Path (Join-Path $env:CMC_DESKTOP 'Trabalho.lnk'))) -and ($shell.CreateShortcut((Join-Path $env:CMC_DESKTOP 'Claude Trabalho.lnk')).Arguments -match 'abrir-conta\.ps1'))
    Conferir 'pasta fora do padrão: o atalho fica, sem conta nova na lista' ((Test-Path (Join-Path $env:CMC_DESKTOP 'Claude Fora.lnk')) -and ($lista -notcontains 'Fora') -and ($saida -match 'Atalho mantido como está'))
    Conferir 'login e conversas ficam nas mesmas pastas' ((Test-Path (Join-Path $env:CMC_APPDATA 'Claude-Pessoal\config.json')) -and (Test-Path (Join-Path $outraPasta 'config.json')))
    $null = & (Join-Path $pacote 'instalar.ps1') -SemJanela *>&1
    $lista2 = @((Get-Content (Join-Path $env:CMC_DESTINO 'contas.json') -Raw | ConvertFrom-Json).contas | ForEach-Object nome)
    Conferir 'reinstalar não duplica contas' ($lista2.Count -eq $lista.Count)

    Write-Host 'Reabrir as contas fechadas por uma atualização do Claude'
    $anota = Join-Path $raiz 'reabertas.txt'; $falso = Join-Path $raiz 'claude-falso.cmd'
    Set-Content $falso "@echo %*>> `"$anota`"" -Encoding ASCII
    $env:CMC_EXE_FALSO = $falso
    $logP = Join-Path $env:CMC_APPDATA 'logs-Claude-Pessoal\main.log'; New-Item -ItemType Directory -Force (Split-Path $logP) | Out-Null
    $arqVersao = Join-Path $env:CMC_DESTINO 'estado\versao-claude'
    function Test-Reabriu($linhaLog, $versaoAnterior) {
        Remove-Item $anota -EA SilentlyContinue
        Set-Content $logP ("{0} [info] {1}" -f (Get-Date).AddMinutes(-2).ToString('yyyy-MM-dd HH:mm:ss'), $linhaLog)
        if ($versaoAnterior) { Set-Content $arqVersao $versaoAnterior } else { Remove-Item $arqVersao -EA SilentlyContinue }
        $null = Rodar 'configurar.ps1' @('-Silencioso'); Wait-Falsos
        return ((Test-Path $anota) -and ((Get-Content $anota) -join ' ') -match 'Claude-Pessoal')
    }
    $env:CMC_VERSAO_CLAUDE = '1.0.0 (Microsoft Store)'   # a máquina do teste pode não ter o Claude
    Conferir 'fechada pela Store (close-app) e versão nova: reabre' (Test-Reabriu 'Windows session ending (close-app) - quitting the app' '0.0.1 (Microsoft Store)')
    $atual = Get-Content $arqVersao -EA SilentlyContinue
    Conferir 'close-app sem versão nova (Windows desligando): não reabre' (-not (Test-Reabriu 'Windows session ending (close-app) - quitting the app' $atual))
    $env:CMC_CLAUDE_INDO_PARA = '0.0.9'
    Conferir 'close-app com a Store ainda instalando (versão igual): espera e reabre' (Test-Reabriu 'Windows session ending (close-app) - quitting the app' $atual)
    Conferir 'depois da espera, grava a versão nova' ((Get-Content $arqVersao -EA SilentlyContinue) -eq '0.0.9 (Microsoft Store)')
    Remove-Item Env:CMC_CLAUDE_INDO_PARA
    Conferir 'atualizador do próprio Claude (going down for update): reabre' (Test-Reabriu 'Update downloaded, going down for update' $atual)
    Conferir 'fechamento de mais de 10 minutos atrás: não reabre' (-not $(
        Remove-Item $anota -EA SilentlyContinue
        Set-Content $logP ("{0} [info] Windows session ending (close-app) - quitting the app" -f (Get-Date).AddMinutes(-30).ToString('yyyy-MM-dd HH:mm:ss')); Set-Content $arqVersao '0.0.1 (Microsoft Store)'
        $null = Rodar 'configurar.ps1' @('-Silencioso'); Wait-Falsos; Test-Path $anota))
    Remove-Item Env:CMC_VERSAO_CLAUDE

    Write-Host 'Reabrir as contas do Codex fechadas por uma atualização do Codex'
    $arqJson = Join-Path $env:CMC_DESTINO 'contas.json'; $jsonAntes = Get-Content $arqJson -Raw
    '{"formato":"multiconta-contas","versao":1,"contas":[{"plataforma":"codex","nome":"Extra","email":""}]}' | Set-Content $arqJson
    Set-Content $falso "@echo %* CODEX_HOME=%CODEX_HOME%>> `"$anota`"" -Encoding ASCII
    $homeExtra = & { . (Join-Path $env:CMC_DESTINO 'scripts\comum.ps1'); (Get-AberturaConta ([pscustomobject]@{ Plataforma = 'codex'; Nome = 'Extra'; Principal = $false })).CodexHome }
    $diaLog = Join-Path $env:CMC_APPDATA ('logs-Codex\' + (Get-Date).ToString('yyyy\\MM\\dd')); New-Item -ItemType Directory -Force $diaLog | Out-Null
    $arqVersaoCodex = Join-Path $env:CMC_DESTINO 'estado\versao-codex'
    function Test-ReabriuCodex($versaoAnterior, $minutosAtras, $citaConta) {
        Remove-Item $anota -EA SilentlyContinue; Get-ChildItem $diaLog | Remove-Item
        $sessao = [guid]::NewGuid().ToString()
        # Dois arquivos da mesma sessão: o do começo cita o CODEX_HOME, o outro foi o último a escrever
        $inicio = Join-Path $diaLog "codex-desktop-$sessao-100-t0-i1-080000-0.log"; $fim = Join-Path $diaLog "codex-desktop-$sessao-200-t0-i1-080001-0.log"
        Set-Content $inicio ("info plugin_install_succeeded marketplacePath={0}\.tmp\bundled-marketplaces" -f $(if ($citaConta) { $homeExtra } else { Join-Path $raiz 'outro\codex' }))
        Set-Content $fim 'info [AppServerConnection] response_routed'
        (Get-Item $inicio).LastWriteTime = (Get-Date).AddHours(-3); (Get-Item $fim).LastWriteTime = (Get-Date).AddMinutes(-$minutosAtras)
        Set-Content $arqVersaoCodex $versaoAnterior
        $null = Rodar 'configurar.ps1' @('-Silencioso'); Wait-Falsos
        return ((Test-Path $anota) -and ((Get-Content $anota) -join ' ') -match [regex]::Escape("CODEX_HOME=$homeExtra"))
    }
    $env:CMC_VERSAO_CODEX = '26.2.0.0'
    Conferir 'Codex: versão nova e a conta escreveu no log há 2 min: reabre com o CODEX_HOME dela' (Test-ReabriuCodex '26.1.0.0' 2 $true)
    Conferir 'Codex: mesma versão (Windows desligando): não reabre' (-not (Test-ReabriuCodex '26.2.0.0' 2 $true))
    Conferir 'Codex: a conta parou há 30 min: não reabre' (-not (Test-ReabriuCodex '26.1.0.0' 30 $true))
    Conferir 'Codex: o log recente é de outra conta: não reabre' (-not (Test-ReabriuCodex '26.1.0.0' 2 $false))
    Remove-Item env:CMC_VERSAO_CODEX
    Set-Content $arqJson $jsonAntes -NoNewline
    Remove-Item env:CMC_EXE_FALSO

    Write-Host 'Nada além da pasta da conta nova é apagado'
    $r = & {
        . (Join-Path $env:CMC_DESTINO 'scripts\comum.ps1')
        $prov = Join-Path $RaizMulti 'codex\Prova'; New-Item -ItemType Directory -Force -Path (Join-Path $prov 'codex') | Out-Null
        $conta = [pscustomobject]@{ Plataforma = 'codex'; Nome = 'Prova'; Principal = $false }
        $sem = Get-PastaApagavel $conta
        Set-Content (Join-Path $prov 'codex\auth.json') '{}'
        $com = Get-PastaApagavel $conta
        Remove-Item $prov -Recurse -Force
        @{
            Sem = ($sem -eq $prov); Com = ($null -eq $com)
            Vazio = ($null -eq (Get-PastaApagavel ([pscustomobject]@{ Plataforma = 'codex'; Nome = ''; Principal = $false })))
            SemPlat = ($null -eq (Get-PastaApagavel ([pscustomobject]@{ Plataforma = ''; Nome = 'Prova'; Principal = $false })))
            Ponto = ($null -eq (Get-PastaApagavel ([pscustomobject]@{ Plataforma = 'codex'; Nome = '..'; Principal = $false })))
            Barra = ($null -eq (Get-PastaApagavel ([pscustomobject]@{ Plataforma = 'codex'; Nome = 'a\..\..'; Principal = $false })))
            Princ = ($null -eq (Get-PastaApagavel ([pscustomobject]@{ Plataforma = 'codex'; Nome = 'Prova'; Principal = $true })))
            App = @('C:\Program Files\WindowsApps\Claude_1.2.3.0_x64__pzs8sxrjxfjjc\app\claude.exe', 'C:\Users\x\AppData\Local\AnthropicClaude\app-1.2.3\claude.exe' | Where-Object { $_ -match $PadraoExeClaudeApp }).Count
            Code = @('C:\Users\x\.local\bin\claude.exe', 'C:\Users\x\AppData\Roaming\Claude-Trabalho\claude-code\2.1.3\claude.exe', 'C:\Users\x\AppData\Roaming\npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe' | Where-Object { $_ -match $PadraoExeClaudeApp }).Count
        }
    }
    Conferir 'a pasta da conta nova sem login pode ser apagada' $r.Sem
    Conferir 'com login gravado, nunca' $r.Com
    Conferir 'conta sem nome ou sem app não dá a pasta de todas as contas' ($r.Vazio -and $r.SemPlat)
    Conferir 'nome que sai da pasta do app (.. ou barra) é recusado' ($r.Ponto -and $r.Barra)
    Conferir 'a pasta da conta principal nunca é apagada' $r.Princ
    Conferir 'o Claude do app (Store e site) conta como Claude sem perfil' ($r.App -eq 2)
    Conferir 'o Claude Code (claude.exe de terminal, do perfil ou do npm) fica de fora' ($r.Code -eq 0)

    Write-Host 'Instalar.cmd aberto de dentro do zip'
    $sozinho = Join-Path $raiz 'sozinho'; New-Item -ItemType Directory -Force -Path $sozinho | Out-Null
    Copy-Item (Join-Path $pacote 'Instalar.cmd') $sozinho
    $saida = '' | cmd /c (Join-Path $sozinho 'Instalar.cmd') 2>&1 | Out-String; $codigo = $LASTEXITCODE
    Conferir 'sem os arquivos ao lado, explica que é preciso extrair o zip' (($codigo -eq 1) -and ($saida -match 'Extrair tudo') -and ($saida -match 'Executar como administrador'))

    Write-Host 'Reinstalar com a janela de escolha aberta'
    $png = Join-Path $env:CMC_DESTINO 'recursos\claude-base.png'
    $img = & { . (Join-Path $env:CMC_DESTINO 'scripts\comum.ps1'); Read-Imagem $png }
    $erro = $null; try { & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null } catch { $erro = $_ }
    $img.Dispose()
    Conferir 'a imagem que a janela mostra não trava a reinstalação' ($null -eq $erro)

    Write-Host 'Modo escuro'
    $ui = Join-Path $env:CMC_DESTINO 'scripts\ui.ps1'
    $tema = {
        param($t)
        & powershell -NoProfile -ExecutionPolicy Bypass -Command "`$env:CMC_TEMA = '$t'; . '$ui'; '{0}|{1}|{2}' -f `$TemaEscuro, [System.Drawing.ColorTranslator]::ToHtml(`$Cor.Fundo), [System.Drawing.ColorTranslator]::ToHtml(`$Cor.MarcaTexto)"
    }
    $escuro = "$(& $tema 'escuro')".Trim(); $claro = "$(& $tema 'claro')".Trim()
    Conferir 'modo escuro: fundo escuro e lavanda de texto mais claro' ($escuro -eq 'True|#211E26|#D3BDF8')
    Conferir 'modo claro: fundo branco e o roxo da marca' ($claro -eq 'False|#FFFFFF|#6B46A5')
}
finally {
    Remove-Item $raiz -Recurse -Force -EA SilentlyContinue
    'CMC_DESTINO', 'CMC_APPDATA', 'CMC_DESKTOP', 'CMC_PROGRAMS', 'CMC_SEM_TAREFA', 'CMC_SEM_JANELA', 'CMC_EXE_FALSO', 'CMC_PASTA_PADRAO', 'CMC_CODEX_PRINCIPAL', 'CMC_VERSAO_CODEX' | ForEach-Object { Remove-Item "env:$_" -EA SilentlyContinue }
}

Write-Host ("{0} de {1} verificações passaram" -f ($total - $falhas), $total) -ForegroundColor $(if ($falhas) { 'Red' } else { 'Green' })
exit $falhas
