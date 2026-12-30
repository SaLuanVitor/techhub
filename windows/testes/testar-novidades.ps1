# Testa a atualização pelas releases, Manter aberta, a cópia de conversas entre contas, o
# diagnóstico e a escala das janelas, numa pasta temporária. Não usa a internet (a "release" é
# uma pasta local), não abre o Claude de verdade e não toca na instalação nem nas tarefas reais.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File testes\testar-novidades.ps1
#   ... -Parte atualizacao | contas   roda só uma metade; as duas podem rodar ao mesmo tempo

param([ValidateSet('tudo', 'atualizacao', 'contas')][string]$Parte = 'tudo')

$ErrorActionPreference = 'Stop'
$pacote = Split-Path $PSScriptRoot -Parent
$raiz = Join-Path $env:TEMP ("cmc-novo-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$env:CMC_DESTINO  = Join-Path $raiz 'app'
$env:CMC_APPDATA  = Join-Path $raiz 'appdata'
$env:CMC_DESKTOP  = Join-Path $raiz 'desktop'
$env:CMC_PROGRAMS = Join-Path $raiz 'programs'
$env:CMC_PASTA_ANTIGA = Join-Path $raiz 'ClaudeMultiConta'
$env:CMC_PASTA_PADRAO = Join-Path $raiz 'padrao'
$env:CMC_CODEX_PRINCIPAL = Join-Path $raiz 'codex-principal'
$env:CMC_ATUALIZACAO = Join-Path $raiz 'release'
$env:CMC_SEM_TAREFA = '1'
$env:CMC_SEM_JANELA = '1'
New-Item -ItemType Directory -Force -Path $env:CMC_APPDATA, $env:CMC_DESKTOP, $env:CMC_PROGRAMS, $env:CMC_ATUALIZACAO, $env:CMC_PASTA_PADRAO | Out-Null
$app = $env:CMC_DESTINO; $release = $env:CMC_ATUALIZACAO
$semBom = New-Object Text.UTF8Encoding $false

$falhas = 0; $total = 0
function Conferir($descricao, $condicao) {
    $script:total++
    if ($condicao) { Write-Host "  ok    $descricao" -ForegroundColor Green }
    else { Write-Host "  FALHA $descricao" -ForegroundColor Red; $script:falhas++ }
}
function Rodar($script, $argumentos = @()) { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app "scripts\$script") @argumentos | Out-String }
function Versao-Instalada { if ([IO.File]::ReadAllText((Join-Path $app 'scripts\comum.ps1')) -match "(?m)^\`$Versao\s*=\s*'([^']+)'") { $Matches[1] } }

# Publica na pasta local uma "release" com este mesmo código e outro número. $mexer recebe a
# pasta do pacote antes de compactar; $soma troca o hash publicado.
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Publicar($versao, [scriptblock]$mexer = $null, $soma = $null) {
    Remove-Item "$release\*" -Force
    $p = Join-Path $raiz ('pacote-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -ItemType Directory $p | Out-Null
    foreach ($i in 'app', 'instalar.ps1', 'Instalar.cmd', 'LEIA-ME.md') { Copy-Item (Join-Path $pacote $i) $p -Recurse }
    $c = Join-Path $p 'app\scripts\comum.ps1'
    [IO.File]::WriteAllText($c, ([IO.File]::ReadAllText($c) -replace "(?m)^(\`$Versao\s*=\s*)'[^']+'", "`$1'$versao'"), (New-Object Text.UTF8Encoding $true))
    if ($mexer) { & $mexer $p }
    $zip = Join-Path $release 'techhub-windows.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($p, $zip)
    if (-not $soma) { $soma = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower() }
    [IO.File]::WriteAllText((Join-Path $release 'SHA256SUMS.txt'), "$soma  techhub-windows.zip`n", $semBom)
    [IO.File]::WriteAllText((Join-Path $release 'versao.txt'), "$versao`n", $semBom)
}
# Roda num processo à parte, como a janela faz, e devolve {Ok, Motivo}
function Atualizar($versao) {
    $saidaJson = Join-Path $raiz 'resultado.json'; Remove-Item $saidaJson -EA SilentlyContinue
    & powershell -NoProfile -ExecutionPolicy Bypass -Command ". '$app\scripts\comum.ps1'; . '$app\scripts\atualizacao.ps1'; Install-Atualizacao '$versao' | ConvertTo-Json | Set-Content '$saidaJson' -Encoding UTF8" | Out-Null
    return (Get-Content $saidaJson -Raw -Encoding UTF8 | ConvertFrom-Json)
}
function Set-ContasJson($contas) { [IO.File]::WriteAllText((Join-Path $app 'contas.json'), (@{ formato = 'multiconta-contas'; versao = 1; contas = @($contas) } | ConvertTo-Json -Depth 4), $semBom) }

try {
    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    $original = Versao-Instalada
    Set-ContasJson @(@{ plataforma = 'claude'; nome = 'Trabalho'; email = 'eu@empresa.com.br' })
    . (Join-Path $app 'scripts\comum.ps1'); . (Join-Path $app 'scripts\atualizacao.ps1'); . (Join-Path $app 'scripts\conversas.ps1')

    if ($Parte -ne 'contas') {
    Write-Host 'Comparação de versões'
    Conferir '1.10.0 é maior que 1.9.0' (Test-VersaoMaior '1.10.0' '1.9.0')
    Conferir 'a mesma versão não é maior' (-not (Test-VersaoMaior '1.2.0' '1.2.0'))
    Conferir 'texto que não é versão é recusado' (-not (Test-VersaoMaior '9.9.9"; calc' '1.0.0') -and -not (Test-VersaoMaior '../9' '1.0.0'))

    Write-Host 'Consulta da release'
    $semRede = $false; try { [void](Find-Atualizacao) } catch { $semRede = $true }
    Conferir 'sem release, a consulta falha sem gravar nada' ($semRede -and -not (Test-Path $ArqAtualizacao))
    Publicar '9.0.0'
    Conferir 'acha a versão nova' ((Find-Atualizacao) -eq '9.0.0')
    Publicar '9.1.0'
    Conferir 'não consulta de novo no mesmo dia' ((Find-Atualizacao) -eq '9.0.0')
    Conferir 'com o pedido da pessoa, consulta na hora' ((Find-Atualizacao -Agora) -eq '9.1.0')
    (Get-Item $ArqAtualizacao).LastWriteTime = (Get-Date).AddHours(-25)
    Publicar $original
    Conferir 'passado um dia consulta; versão igual não é novidade' ($null -eq (Find-Atualizacao))

    Write-Host 'Pacote recusado: nada é instalado'
    Publicar '9.0.0' $null ('0' * 64)
    $r = Atualizar '9.0.0'
    Conferir 'SHA-256 diferente' (-not $r.Ok -and $r.Motivo -match 'SHA-256' -and (Versao-Instalada) -eq $original)
    Publicar '9.0.0'; [IO.File]::WriteAllText((Join-Path $release 'SHA256SUMS.txt'), '', $semBom)
    $r = Atualizar '9.0.0'
    Conferir 'release sem o SHA-256 do pacote' (-not $r.Ok -and (Versao-Instalada) -eq $original)
    Publicar '8.0.0'
    $r = Atualizar '9.0.0'
    Conferir 'pacote de outra versão' (-not $r.Ok -and $r.Motivo -match 'versão anunciada' -and (Versao-Instalada) -eq $original)
    Publicar '9.0.0' { param($p) Add-Content (Join-Path $p 'app\scripts\ui.ps1') 'function {{{' }
    $r = Atualizar '9.0.0'
    Conferir 'script com defeito' (-not $r.Ok -and $r.Motivo -match 'defeito' -and (Versao-Instalada) -eq $original)
    Publicar '9.0.0'
    Set-Content (Join-Path $Estado 'login-google') $PID
    $r = Atualizar '9.0.0'
    Conferir 'login pelo Google em andamento' (-not $r.Ok -and $r.Motivo -match 'login' -and (Versao-Instalada) -eq $original)
    Remove-Item (Join-Path $Estado 'login-google')
    $r = Atualizar '1.0.0'
    Conferir 'versão mais antiga' (-not $r.Ok -and (Versao-Instalada) -eq $original)

    Write-Host 'Instalação que falha no meio: a versão anterior volta'
    $listaAntes = Get-Content (Join-Path $app 'contas.json') -Raw
    Publicar '9.0.0' { param($p)
        Set-Content (Join-Path $p 'app\scripts\so-na-nova.ps1') '# novo'
        $i = Join-Path $p 'instalar.ps1'
        [IO.File]::WriteAllText($i, [IO.File]::ReadAllText($i).Replace(". (Join-Path `$destino 'scripts\comum.ps1')", "throw 'falha de teste'"), (New-Object Text.UTF8Encoding $true)) }
    $r = Atualizar '9.0.0'
    Conferir 'avisa que a versão anterior foi restaurada' (-not $r.Ok -and $r.Motivo -match 'restaurada')
    Conferir 'os scripts voltam à versão anterior' ((Versao-Instalada) -eq $original)
    Conferir 'arquivo que só existia na versão nova sai' (-not (Test-Path (Join-Path $app 'scripts\so-na-nova.ps1')))
    Conferir 'a lista de contas não muda' ((Get-Content (Join-Path $app 'contas.json') -Raw) -eq $listaAntes)

    Write-Host 'Atualização'
    Publicar '9.0.0'
    $null = Rodar 'atualizar.ps1' @('-Silencioso')
    Conferir 'sem a opção ligada, a execução silenciosa não instala' ((Versao-Instalada) -eq $original)
    $r = Atualizar '9.0.0'
    Conferir 'instala a versão nova' ($r.Ok -and (Versao-Instalada) -eq '9.0.0')
    Conferir 'a lista de contas fica' ((Get-Content (Join-Path $app 'contas.json') -Raw) -eq $listaAntes)
    Conferir 'guarda a versão anterior' (Test-Path (Join-Path $app 'estado\versao-anterior\scripts\comum.ps1'))
    Conferir 'não deixa o pacote baixado para trás' (-not (Test-Path (Join-Path $app 'estado\atualizacao')))
    Publicar '9.2.0'
    Set-Content (Join-Path $app 'estado\atualizar-sozinho') 'sim'
    Remove-Item $ArqAtualizacao -EA SilentlyContinue
    $null = Rodar 'atualizar.ps1' @('-Silencioso')
    Conferir 'com a opção ligada, instala sozinho' ((Versao-Instalada) -eq '9.2.0')
    Remove-Item (Join-Path $app 'estado\atualizar-sozinho')

    & (Join-Path $pacote 'instalar.ps1') -SemJanela | Out-Null
    }

    if ($Parte -ne 'atualizacao') {
    Write-Host 'Manter aberta'
    $anota = Join-Path $raiz 'reabertas.txt'; $falso = Join-Path $raiz 'claude-falso.cmd'
    Set-Content $falso "@echo %*>> `"$anota`"" -Encoding ASCII
    $env:CMC_EXE_FALSO = $falso
    Set-ContasJson @(@{ plataforma = 'claude'; nome = 'Fica'; manter_aberta = $true }, @{ plataforma = 'claude'; nome = 'Comum' }, @{ plataforma = 'codex'; nome = 'X'; manter_aberta = $true })
    $l = @(Read-Contas)
    function De-Nome($lista, $nome) { $lista | Where-Object { $_.Nome -eq $nome } }
    Conferir 'a marca é lida, e só vale para o Claude' ((De-Nome $l 'Fica').ManterAberta -and -not (De-Nome $l 'Comum').ManterAberta -and -not (De-Nome $l 'X').ManterAberta)
    Write-Contas $l
    Conferir 'e continua lá depois de gravar a lista' ((De-Nome (Read-Contas) 'Fica').ManterAberta)
    Conferir 'a exportação não leva a marca' (-not ((ConvertTo-JsonContas $l -Exportacao) -match 'manter_aberta'))
    # Os sinais do log, do mais antigo ao mais novo: @(minutos atrás, texto)
    function Test-Reabre($linhas, $nome = 'Fica', [switch]$Repetir) {
        Remove-Item $anota -EA SilentlyContinue
        if (-not $Repetir) { Remove-Item (Join-Path $app 'estado\reabertas.json') -EA SilentlyContinue }
        $log = Join-Path $env:CMC_APPDATA "logs-Claude-$nome\main.log"; New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
        Set-Content $log @($linhas | ForEach-Object { "{0} [info] {1}" -f (Get-Date).AddMinutes(-$_[0]).ToString('yyyy-MM-dd HH:mm:ss'), $_[1] }) -Encoding UTF8
        $null = Rodar 'manter-abertas.ps1'
        # Espera o app falso terminar de anotar: um tempo fixo falhava com a máquina ocupada
        while (Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -like "*$raiz*" }) { Start-Sleep -Milliseconds 100 }
        return ((Test-Path $anota) -and ((Get-Content $anota) -join ' ') -match "Claude-$nome")
    }
    $desligou = 'Windows session ending (shutdown) - quitting the app'; $saiu = 'beforeQuit: handler fired, going down'
    Conferir 'Windows reiniciado na sexta, ligado na segunda: reabre' (Test-Reabre @(, @(4000, $desligou)))
    Conferir 'fechada de novo em seguida: não entra em repetição' (-not (Test-Reabre @(, @(1, $desligou)) -Repetir))
    Conferir 'atualização do Claude: reabre' (Test-Reabre @(@(6, 'uso normal'), @(5, 'beforeQuitForUpdate handler fired, going down for update')))
    Conferir 'a pessoa saiu pela bandeja: não reabre' (-not (Test-Reabre @(@(5, $saiu), @(5, 'willQuit: handler fired, going down'))))
    Conferir 'reinício ontem, aberta e fechada pela pessoa hoje: não reabre' (-not (Test-Reabre @(@(1500, $desligou), @(30, 'Starting app'), @(5, $saiu))))
    Conferir 'reinício ontem, encerrada à força hoje: não reabre' (-not (Test-Reabre @(@(1500, $desligou), @(30, 'Starting app'), @(5, 'uso normal'))))
    Conferir 'conta sem a marca: não reabre' (-not (Test-Reabre @(, @(5, $desligou)) 'Comum'))
    Remove-Item (Join-Path $env:CMC_APPDATA 'logs-Claude-Comum') -Recurse
    Set-Content (Join-Path $app 'estado\login-google') $PID
    Conferir 'durante um login pelo Google: não reabre' (-not (Test-Reabre @(, @(5, $desligou))))
    Remove-Item (Join-Path $app 'estado\login-google')
    $env:CMC_CLAUDE_INDO_PARA = '0.0.9'
    Conferir 'Store ainda instalando o Claude: espera a próxima passada' (-not (Test-Reabre @(, @(1, $desligou))))
    Remove-Item env:CMC_CLAUDE_INDO_PARA, env:CMC_EXE_FALSO

    Write-Host 'Copiar conversas entre contas'
    function Set-Perfil($nome, $uuid) {
        $p = Join-Path $env:CMC_APPDATA "Claude-$nome"; New-Item -ItemType Directory -Force $p | Out-Null
        [IO.File]::WriteAllText((Join-Path $p 'config.json'), (@{ lastKnownAccountUuid = $uuid } | ConvertTo-Json), $semBom); return $p
    }
    function Set-Conversa($perfil, $uuid, $org, $id, $dados) {
        $d = Join-Path $perfil "claude-code-sessions\$uuid\$org"; New-Item -ItemType Directory -Force $d | Out-Null
        [IO.File]::WriteAllText((Join-Path $d "local_$id.json"), ($dados | ConvertTo-Json), $semBom)
    }
    $uA = 'aaaaaaaa-0000-0000-0000-000000000001'; $uB = 'bbbbbbbb-0000-0000-0000-000000000002'
    $pA = Set-Perfil 'A' $uA; $pB = Set-Perfil 'B' $uB
    $contaA = [pscustomobject]@{ Plataforma = 'claude'; Nome = 'A'; Principal = $false }; $contaB = [pscustomobject]@{ Plataforma = 'claude'; Nome = 'B'; Principal = $false }
    Set-Conversa $pA $uA 'org-a' '1' @{ title = 'Relatório de março'; cwd = "C:\proj\$uA\site"; lastActivityAt = 1700000000000; dono = $uA; orgId = 'org-a' }
    Set-Conversa $pA $uA 'org-a' '2' @{ title = 'Mais nova'; cwd = 'C:\proj\api'; lastActivityAt = 1800000000000 }
    Set-Conversa $pA 'cccccccc-0000-0000-0000-000000000003' 'org-x' '9' @{ title = 'De outro login' }
    [IO.File]::WriteAllText((Join-Path $pA "claude-code-sessions\$uA\org-a\local_ruim.json"), '{quebrado', $semBom)
    $conv = @(Get-ConversasClaude $contaA)
    Conferir 'lista as conversas do login atual, da mais nova para a mais antiga, e pula arquivo quebrado' (($conv.Titulo -join '|') -eq 'Mais nova|Relatório de março')
    Conferir 'mostra a pasta do projeto' ($conv[0].Projeto -eq 'api')
    Conferir 'conta que nunca abriu conversa explica o que falta' (-not (Get-DestinoConversas $contaB).Pasta -and (Get-DestinoConversas $contaB).Motivo -match 'Abra uma conversa')
    Set-Conversa $pB $uB 'org-b' '5' @{ title = 'Da B' }
    $dest = Get-DestinoConversas $contaB
    $antes = Get-FileHash $conv[1].Arquivo
    Conferir 'copia para a organização da outra conta' ((Copy-ConversaPara $conv[1] $dest) -and (Test-Path (Join-Path $pB "claude-code-sessions\$uB\org-b\local_1.json")))
    $j = Get-Content (Join-Path $dest.Pasta 'local_1.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Conferir 'a cópia passa a ser da conta de destino, com acento e sem mexer no caminho do projeto' ($j.dono -eq $uB -and $j.orgId -eq 'org-b' -and $j.title -eq 'Relatório de março' -and $j.cwd -eq "C:\proj\$uA\site")
    Conferir 'a original fica intacta' ((Get-FileHash $conv[1].Arquivo).Hash -eq $antes.Hash)
    Set-Content (Join-Path $dest.Pasta 'local_1.json') 'da-conta-b'
    Conferir 'não substitui conversa que já está lá' (-not (Copy-ConversaPara $conv[1] $dest) -and (Get-Content (Join-Path $dest.Pasta 'local_1.json')) -eq 'da-conta-b')

    Write-Host 'Diagnóstico'
    Set-ContasJson @(@{ plataforma = 'claude'; nome = 'Cliente Secreto'; email = 'pessoa@cliente.com.br' }, @{ plataforma = 'claude'; nome = 'Cliente'; email = '' })
    Add-Content (Join-Path $app 'registros\configurar.log') "aberta Cliente Secreto pessoa@cliente.com.br em $env:USERPROFILE por $env:USERNAME em $env:COMPUTERNAME id $uA" -Encoding UTF8
    $null = Rodar 'diagnostico.ps1' @('-SemJanela')
    $arqDiag = Join-Path $app 'registros\diagnostico.txt'
    Conferir 'grava em registros\diagnostico.txt' (Test-Path $arqDiag)
    $d = Get-Content $arqDiag -Raw -Encoding UTF8
    Conferir 'traz a versão e a situação das contas' ($d -match [regex]::Escape("TechHub $original") -and $d -match 'Contas na lista: 2')
    $vazou = @('Cliente Secreto', 'Cliente', 'pessoa@cliente', $uA, $env:USERPROFILE, $env:USERNAME, $env:COMPUTERNAME | Where-Object { $d -match "(?<![\p{L}\p{N}])$([regex]::Escape($_))(?![\p{L}\p{N}])" })
    Conferir 'não leva nome de conta, e-mail, identificador, usuário nem computador' ($vazou.Count -eq 0)

    Write-Host 'Janelas acima de 100% de zoom'
    $medir = { param($e) & powershell -NoProfile -ExecutionPolicy Bypass -Command "`$env:CMC_ESCALA='$e'; `$env:CMC_CAPTURA='$raiz\j$e.png'; . '$app\scripts\ui.ps1'; [void](Show-Mensagem -Titulo 'Teste de escala' -Texto 'Um texto de teste para medir a janela.' -Botoes @('OK','Fechar')); `$i=[Drawing.Image]::FromFile('$raiz\j$e.png'); `$i.Width; `$i.Dispose()" }
    $l100 = [int](& $medir '1'); $l150 = [int](& $medir '1.5')
    Conferir "a 150% a janela cresce na mesma proporção ($l100 para $l150)" ([Math]::Abs($l150 / $l100 - 1.5) -lt 0.05)
    }
}
finally {
    Remove-Item $raiz -Recurse -Force -EA SilentlyContinue
    'CMC_DESTINO', 'CMC_APPDATA', 'CMC_DESKTOP', 'CMC_PROGRAMS', 'CMC_PASTA_ANTIGA', 'CMC_PASTA_PADRAO', 'CMC_CODEX_PRINCIPAL', 'CMC_ATUALIZACAO', 'CMC_SEM_TAREFA', 'CMC_SEM_JANELA', 'CMC_EXE_FALSO', 'CMC_CLAUDE_INDO_PARA' |
        ForEach-Object { Remove-Item "env:$_" -EA SilentlyContinue }
}

Write-Host ("{0} de {1} verificações passaram" -f ($total - $falhas), $total) -ForegroundColor $(if ($falhas) { 'Red' } else { 'Green' })
exit $falhas
