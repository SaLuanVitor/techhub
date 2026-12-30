# Atualização do próprio TechHub pelas releases do GitHub. Carregado com ". atualizacao.ps1"
# depois de comum.ps1.
#
# Cada release traz o pacote deste sistema, versao.txt e SHA256SUMS.txt. A consulta lê só o
# versao.txt da última release, no máximo uma vez por dia, e não envia nada sobre a pessoa.
# O pacote é conferido pelo SHA-256 antes de rodar. O hash vem da mesma release: ele pega
# download corrompido ou trocado no caminho, não uma conta do GitHub invadida.
#
# CMC_ATUALIZACAO aponta uma pasta local no lugar do GitHub, para os testes.

$RepositorioTechHub = 'SaLuanVitor/techhub'
$PacoteTechHub  = 'techhub-windows.zip'
$ArqAtualizacao = Join-Path $Estado 'atualizacao.json'
$ArqAutomatica  = Join-Path $Estado 'atualizar-sozinho'

function Test-VersaoValida([string]$v) { return $v -match '^\d{1,5}\.\d{1,5}\.\d{1,5}$' }
function Test-VersaoMaior([string]$nova, [string]$atual) {
    if (-not (Test-VersaoValida $nova) -or -not (Test-VersaoValida $atual)) { return $false }
    return [version]$nova -gt [version]$atual
}
function Write-LogAtualizacao($msg) {
    Add-Content (Join-Path $Registros 'atualizacao.log') ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8 -EA SilentlyContinue
}
function Get-PaginaRelease($v) { return "https://github.com/$RepositorioTechHub/releases/tag/v$v" }

# Baixa um arquivo da última release ou da release de uma versão
function Save-ArquivoRelease($nome, $destino, $daVersao = $null) {
    if ($env:CMC_ATUALIZACAO) { Copy-Item (Join-Path $env:CMC_ATUALIZACAO $nome) $destino -Force -EA Stop; return }
    $base = "https://github.com/$RepositorioTechHub/releases/" + $(if ($daVersao) { "download/v$daVersao" } else { 'latest/download' })
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'   # a barra de progresso do PowerShell 5.1 deixa o download lento
    Invoke-WebRequest -Uri "$base/$nome" -OutFile $destino -UseBasicParsing -TimeoutSec 60 -EA Stop
}

# Versão nova que a última consulta achou, sem ir à internet; $null se não há
function Read-Atualizacao {
    try { $j = Get-Content $ArqAtualizacao -Raw -EA Stop | ConvertFrom-Json } catch { return $null }
    if (Test-VersaoMaior $j.disponivel $Versao) { return [string]$j.disponivel }
    return $null
}

# Consulta a última release. Sem -Agora, no máximo uma vez por dia. Falha de rede vira exceção.
function Find-Atualizacao([switch]$Agora) {
    if (-not $Agora -and (Test-Path $ArqAtualizacao) -and ((Get-Date) - (Get-Item $ArqAtualizacao).LastWriteTime).TotalHours -lt 24) { return Read-Atualizacao }
    $tmp = Join-Path $env:TEMP ("techhub-versao-" + [guid]::NewGuid().ToString('N') + '.txt')
    try {
        Save-ArquivoRelease 'versao.txt' $tmp
        $v = "$(Get-Content $tmp -TotalCount 1)".Trim()
    } finally { Remove-Item $tmp -EA SilentlyContinue }
    if (-not (Test-VersaoValida $v)) { throw 'A release não informa uma versão válida.' }
    [IO.File]::WriteAllText($ArqAtualizacao, (@{ disponivel = $v } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    return Read-Atualizacao
}

# A consulta do dia, à parte da janela: a rede pode demorar. Põe a versão em $sinc.Novidade
# e, com a instalação sozinha ligada, começa a atualização.
function Start-ConsultaAtualizacao($sinc) {
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sinc', $sinc)
    $rs.SessionStateProxy.SetVariable('Pasta_', $Scripts)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript({
        . (Join-Path $Pasta_ 'comum.ps1'); . (Join-Path $Pasta_ 'atualizacao.ps1')
        try {
            $v = Find-Atualizacao
            if ($v) {
                $Sinc.Novidade = $v
                if (Test-Path $ArqAutomatica) { $cmd = Get-ComandoOculto 'atualizar.ps1' '-Silencioso'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden }
            }
        } catch { Write-LogAtualizacao "consulta falhou: $($_.Exception.Message)" }
    })
    $script:_consulta = @{ PS = $ps; Async = $ps.BeginInvoke() }
}

# Versão escrita num comum.ps1
function Get-VersaoDoArquivo($arquivo) {
    if (-not (Test-Path $arquivo)) { return $null }
    if ([IO.File]::ReadAllText($arquivo) -match "(?m)^\`$Versao\s*=\s*'([^']+)'") { return $Matches[1] }
    return $null
}

function Test-LoginEmAndamento {
    $marca = Join-Path $Estado 'login-google'
    if (-not (Test-Path $marca)) { return $false }
    $id = "$(Get-Content $marca -TotalCount 1 -EA SilentlyContinue)".Trim()
    return [bool]($id -match '^\d+$' -and (Get-Process -Id $id -EA SilentlyContinue))
}

function Invoke-ScriptAtualizacao($arquivo, $argumentos) {
    $antes = $env:CMC_DESTINO; $env:CMC_DESTINO = $Pasta; $env:TECHHUB_ATUALIZANDO = '1'
    try {
        $p = Start-Process -FilePath $PowerShell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$arquivo`" $argumentos" -WindowStyle Hidden -PassThru
        [void]$p.Handle   # sem guardar o identificador, ExitCode volta vazio
        $limite = (Get-Date).AddMinutes(10)
        while (-not $p.HasExited -and (Get-Date) -lt $limite) {
            if ('System.Windows.Forms.Application' -as [type]) { [System.Windows.Forms.Application]::DoEvents() }
            Start-Sleep -Milliseconds 100
        }
        if (-not $p.HasExited) { $p.Kill(); throw 'O instalador passou de 10 minutos.' }
        return $p.ExitCode
    } finally {
        if ($antes) { $env:CMC_DESTINO = $antes } else { Remove-Item env:CMC_DESTINO -EA SilentlyContinue }
        Remove-Item env:TECHHUB_ATUALIZANDO -EA SilentlyContinue
    }
}

# Devolve os scripts e recursos da versão guardada antes da troca
function Restore-VersaoAnterior($guardada) {
    foreach ($d in 'scripts', 'recursos') {
        $nomes = @(Get-ChildItem (Join-Path $guardada $d) -File | ForEach-Object Name)
        Get-ChildItem (Join-Path $Pasta $d) -File | Where-Object { $d -eq 'scripts' -and $nomes -notcontains $_.Name } | Remove-Item -Force -EA SilentlyContinue
        Copy-Item (Join-Path $guardada "$d\*") (Join-Path $Pasta $d) -Force
    }
    Copy-Item (Join-Path $guardada 'LEIA-ME.md') $Pasta -Force -EA SilentlyContinue
    [void](Invoke-ScriptAtualizacao (Join-Path $Scripts 'configurar.ps1') '-Silencioso')
}

# Baixa, confere e instala. $etapa recebe 0 (baixando), 1 (conferindo) e 2 (instalando).
# Devolve {Ok, Motivo}. Contas, logins e conversas não são tocados, e nenhum app é fechado.
function Install-Atualizacao([string]$nova, [scriptblock]$etapa = { }) {
    $falha = { param($m) Write-LogAtualizacao "$Versao para ${nova}: $m"; [pscustomobject]@{ Ok = $false; Motivo = $m } }
    if (-not (Test-VersaoMaior $nova $Versao)) { return (& $falha 'Não há versão mais nova.') }
    if (Test-LoginEmAndamento) { return (& $falha 'Há um login pelo Google em andamento. Termine o login e tente de novo.') }
    $trava = New-Object System.Threading.Mutex($false, "Local\TechHub-atualizar-$(($Pasta -replace '[^A-Za-z0-9]', '_'))")
    $minha = $false
    try { $minha = $trava.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $minha = $true }
    if (-not $minha) { return (& $falha 'Outra atualização já está em andamento.') }
    $trabalho = Join-Path $Estado 'atualizacao'; $guardada = Join-Path $Estado 'versao-anterior'
    try {
        Remove-Item $trabalho -Recurse -Force -EA SilentlyContinue
        New-Item -ItemType Directory -Force -Path $trabalho | Out-Null
        & $etapa 0
        $zip = Join-Path $trabalho $PacoteTechHub; $somas = Join-Path $trabalho 'SHA256SUMS.txt'
        try { Save-ArquivoRelease 'SHA256SUMS.txt' $somas $nova; Save-ArquivoRelease $PacoteTechHub $zip $nova }
        catch { return (& $falha "O download falhou: $($_.Exception.Message)") }

        & $etapa 1
        $esperado = $null
        foreach ($l in Get-Content $somas) { if ($l -match '^([0-9a-fA-F]{64})\s+\*?(\S+)$' -and $Matches[2] -eq $PacoteTechHub) { $esperado = $Matches[1] } }
        if (-not $esperado) { return (& $falha 'A release não traz o SHA-256 do pacote. Nada foi instalado.') }
        if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $esperado) { return (& $falha 'O pacote baixado não confere com o SHA-256 da release. Nada foi instalado.') }
        $aberto = Join-Path $trabalho 'pacote'
        try { Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($zip, $aberto) }
        catch { return (& $falha "O pacote não abriu: $($_.Exception.Message)") }
        if ((Get-VersaoDoArquivo (Join-Path $aberto 'app\scripts\comum.ps1')) -ne $nova -or -not (Test-Path (Join-Path $aberto 'instalar.ps1'))) { return (& $falha 'O pacote não é o da versão anunciada. Nada foi instalado.') }
        foreach ($f in Get-ChildItem $aberto -Recurse -Filter '*.ps1') {
            $erros = $null; [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$erros)
            if ($erros) { return (& $falha "O pacote tem um script com defeito ($($f.Name)). Nada foi instalado.") }
        }

        & $etapa 2
        Remove-Item $guardada -Recurse -Force -EA SilentlyContinue
        New-Item -ItemType Directory -Force -Path $guardada | Out-Null
        foreach ($i in 'scripts', 'recursos', 'LEIA-ME.md') { Copy-Item (Join-Path $Pasta $i) $guardada -Recurse -Force }
        $codigo = $null; $erro = ''
        try { $codigo = Invoke-ScriptAtualizacao (Join-Path $aberto 'instalar.ps1') '-SemJanela' } catch { $erro = $_.Exception.Message }
        if ($codigo -ne 0 -or (Get-VersaoDoArquivo (Join-Path $Scripts 'comum.ps1')) -ne $nova) {
            Restore-VersaoAnterior $guardada
            return (& $falha "A instalação não terminou$(if ($erro) { " ($erro)" } elseif ($codigo) { " (código $codigo)" }). A versão $Versao foi restaurada.")
        }
        Write-LogAtualizacao "atualizado de $Versao para $nova"
        return [pscustomobject]@{ Ok = $true; Motivo = '' }
    } finally {
        Remove-Item $trabalho -Recurse -Force -EA SilentlyContinue
        $trava.ReleaseMutex(); $trava.Dispose()
    }
}
