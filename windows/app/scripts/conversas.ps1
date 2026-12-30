# Cópia de conversas do Claude Code entre duas contas do Claude. Carregado com
# ". conversas.ps1" depois de comum.ps1.
#
# Cada conversa é um local_<id>.json em claude-code-sessions\<conta>\<organização>, dentro da
# pasta de dados do perfil. O histórico da sessão fica em %USERPROFILE%\.claude, comum a todos
# os perfis, e por isso copiar o arquivo basta para a conversa aparecer na outra conta.

function Get-PastaDadosClaude($conta) { if ($conta.Principal) { return Get-PastaPadrao } else { return Get-PastaDadosPerfil $conta.Nome } }

# Conversas da conta logada no perfil, da mais recente para a mais antiga
function Get-ConversasClaude($conta) {
    $dados = Get-PastaDadosClaude $conta
    $uuid = Get-UuidClaude $dados
    if (-not $uuid) { return @() }
    $raiz = Join-Path $dados "claude-code-sessions\$uuid"
    if (-not (Test-Path $raiz)) { return @() }
    $lista = foreach ($f in Get-ChildItem $raiz -Recurse -File -Filter 'local_*.json') {
        try { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json } catch { continue }
        $quando = $f.LastWriteTime
        if ($j.lastActivityAt) { try { $quando = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$j.lastActivityAt).LocalDateTime } catch { } }
        [pscustomobject]@{
            Arquivo = $f.FullName; Uuid = $uuid; Org = $f.Directory.Name; Quando = $quando; Arquivada = [bool]$j.isArchived
            Titulo = $(if ("$($j.title)".Trim()) { "$($j.title)".Trim() } else { 'Conversa sem título' })
            Projeto = $(if ($j.cwd) { Split-Path $j.cwd -Leaf } else { '' })
        }
    }
    return @($lista | Sort-Object Quando -Descending)
}

# Pasta onde a conta de destino grava as conversas dela: a da organização usada por último
function Get-DestinoConversas($conta) {
    $dados = Get-PastaDadosClaude $conta
    $uuid = Get-UuidClaude $dados
    if (-not $uuid) { return [pscustomobject]@{ Pasta = $null; Motivo = "Faça o login em $($conta.Nome) primeiro." } }
    $org = Get-ChildItem (Join-Path $dados "claude-code-sessions\$uuid") -Directory -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $org) { return [pscustomobject]@{ Pasta = $null; Motivo = "Abra uma conversa do Claude Code em $($conta.Nome) uma vez: é ela que cria o lugar das conversas da conta." } }
    return [pscustomobject]@{ Pasta = $org.FullName; Uuid = $uuid; Org = $org.Name; Motivo = '' }
}

# Copia; nunca move nem substitui. Devolve $true se copiou, $false se já estava lá
function Copy-ConversaPara($conversa, $destino) {
    $para = Join-Path $destino.Pasta (Split-Path $conversa.Arquivo -Leaf)
    if (Test-Path $para) { return $false }
    # Versões do Claude que escrevem a conta e a organização no arquivo: passam a ser as do destino
    $texto = [IO.File]::ReadAllText($conversa.Arquivo).Replace("`"$($conversa.Uuid)`"", "`"$($destino.Uuid)`"").Replace("`"$($conversa.Org)`"", "`"$($destino.Org)`"")
    [IO.File]::WriteAllText($para, $texto, (New-Object Text.UTF8Encoding $false))
    return $true
}
