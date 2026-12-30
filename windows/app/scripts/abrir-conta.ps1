# Abre uma conta, com perfil isolado. A janela de escolha e os atalhos chamam:
#   abrir-conta.ps1 -Nome <Nome> [-Plataforma claude|codex|antigravity|vscode|...]
#
# O executável é procurado a cada abertura, então atualizar o Claude não
# quebra o atalho. Sem login, oferece entrar com o Google pelo caminho que
# funciona (entrar-google.ps1) ou com e-mail e código, e copia o e-mail.
# Logada e ainda sem conversas, oferece uma vez trazer as que ela tem no
# Claude sem perfil. Conta que não está na lista (atalho antigo, comando direto)
# entra nela na hora.

param([Parameter(Mandatory)][string]$Nome, [string]$Plataforma = 'claude')

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')
if (-not $Plataformas.Contains($Plataforma)) { $Plataforma = 'claude' }
$Nome = Format-NomeConta $Nome
if ($Nome) { try { [void](Add-ContaSeFaltar $Plataforma $Nome) } catch { } }
$conta = Read-Contas | Where-Object { $_.Plataforma -eq $Plataforma -and $_.Nome -ieq $Nome } | Select-Object -First 1
if (-not $conta) { $conta = [pscustomobject]@{ Plataforma = $Plataforma; Nome = $Nome; Email = ''; Principal = $false; Navegador = '' } }
$Nome = $conta.Nome
$Janela = Get-TituloConta $conta
$rotulo = (Get-Plataforma $Plataforma).Rotulo
if ((Get-Plataforma $Plataforma).Tipo -eq 'web') { $rotulo = 'navegador' }   # o app web abre no navegador da pessoa

# contas.json mudou desde a última configuração: aplica em segundo plano
function Sync-Configuracao {
    $marca = Join-Path $Estado 'contas-aplicadas'
    $aplicado = if (Test-Path $marca) { (Get-Content $marca -Raw).Trim() } else { '' }
    if ((Test-Path $ArqContasJson) -and ((Get-Item $ArqContasJson).LastWriteTime.ToString('o') -ne $aplicado)) {
        $cmd = Get-ComandoOculto 'configurar.ps1' '-Silencioso'
        Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    }
}

$Downloads = @{ codex = 'https://openai.com/codex'; chatgpt = 'https://www.google.com/chrome'; antigravity = 'https://antigravity.google'
                'antigravity-ide' = 'https://antigravity.google'; cursor = 'https://cursor.com'; vscode = 'https://code.visualstudio.com'; windsurf = 'https://windsurf.com'; claude = 'https://claude.ai/download' }
$exe = Get-ExePlataforma $Plataforma
if (-not $exe) {
    $r = Show-Mensagem -Tipo aviso -Janela $Janela -Titulo "O $rotulo não está instalado" `
        -Texto "Instale o $rotulo e abra a conta de novo." -Botoes @("Baixar o $rotulo", 'Fechar')
    if ($r -ne 'Fechar' -and $r) { Start-Process $Downloads[$Plataforma] }
    exit 1
}

# Outras plataformas: abrir na pasta da conta basta. Abrir de novo uma conta já
# aberta só traz a janela dela para a frente, porque a pasta é a mesma.
# A conta principal abre o app como ele abre sem a ferramenta.
if ($Plataforma -ne 'claude' -or $conta.Principal) {
    # Codex sem login: o login do próprio app reaproveitaria a conta já logada no navegador
    if ($Plataforma -eq 'codex' -and -not $conta.Principal -and -not (Get-ProcessoDaConta $conta) -and (Test-LogadoConta $conta) -eq $false) {
        $r = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo "A conta $Nome do Codex ainda não tem login" `
            -Texto "A ferramenta faz o login numa janela de navegador só desta conta, e o Codex abre já logado.`n`nO login de dentro do app usa o navegador de sempre, que entra sozinho na conta que já estiver logada nele." `
            -Botoes @('Fazer login', 'Abrir assim mesmo')
        if ($r -eq 'Fazer login') {
            $cmd = Get-ComandoOculto 'entrar-codex.ps1' "-Nome `"$Nome`""
            Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
            exit 0
        }
    }
    [void](Start-Conta $conta)
    Sync-Configuracao
    exit 0
}
Repair-PastaPadrao
$perfil = Get-PastaPerfil $Nome
$jaAberto = [bool](Get-ProcessoConta $Nome)
# Lê o login antes de abrir, enquanto ninguém mexe no config.json
$logado = Test-Logado $Nome
$cfg = Read-ConfigPerfil $Nome
Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$perfil`""
Sync-Configuracao
if ($jaAberto) { exit 0 }

if (-not $logado) {
    $conta = Read-Contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Nome -ieq $Nome } | Select-Object -First 1
    $nota = ''
    if ($conta -and $conta.Email) { Set-Clipboard -Value $conta.Email; $nota = "O e-mail $($conta.Email) já está copiado." }
    $r = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo "A conta $Nome ainda não tem login" `
        -Texto 'Escolha como entrar. Nas duas formas a conta fica logada nas próximas aberturas.' `
        -Passos @('Entrar com Google: a ferramenta prepara o Claude para o retorno do Google chegar a esta conta.',
                  'Usar e-mail: na tela do Claude, digite o e-mail, escolha continuar com e-mail e digite o código que chegar.') `
        -Nota ("O botão do Google da tela do Claude, usado direto, abre outra janela e o login se perde. $nota").Trim() `
        -Botoes @('Entrar com Google', 'Usar e-mail')
    if ($r -eq 'Entrar com Google') {
        $cmd = Get-ComandoOculto 'entrar-google.ps1' "-Nome `"$Nome`""
        Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    }
    exit 0
}

# Primeira abertura logada, sem nenhuma conversa: oferece as do Claude sem perfil, uma vez
$cfg = Read-ConfigPerfil $Nome
$recusou = Join-Path $Estado "nao-trazer-$Nome"
if ($cfg.lastKnownAccountUuid -and -not (Test-Path $recusou) -and
    -not (Test-Path (Join-Path (Get-PastaDadosPerfil $Nome) "claude-code-sessions\$($cfg.lastKnownAccountUuid)"))) {
    $trazer = Get-ConversasParaTrazer $Nome
    if ($trazer.Conversas -gt 0) {
        $r = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo 'Trazer as conversas desta conta?' `
            -Texto "O Claude sem perfil tem $($trazer.Conversas) conversa(s) desta conta. Trazendo, elas aparecem na barra lateral de $Nome.`n`nÉ uma cópia: nada sai do Claude sem perfil. A janela da conta fecha e abre de novo." `
            -Botoes @('Trazer conversas', 'Agora não')
        if ($r -eq 'Trazer conversas') {
            Stop-Processos (Get-ProcessoConta $Nome)
            [void](Copy-ConversasParaConta $Nome $trazer.Itens)
            Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$perfil`""
        } else {
            Set-Content $recusou (Get-Date -Format 'o')
        }
    }
}
