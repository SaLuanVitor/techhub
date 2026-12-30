# Login do Codex numa conta, feito pela ferramenta e num navegador só da conta.
#   entrar-codex.ps1 -Nome <Nome> [-Novo]
#
# O app do Codex faz o login no navegador padrão, que reaproveita a conta da
# OpenAI que já estiver logada ali: a conta nova acaba na conta de sempre
# (medido em 03/12). Aqui o login é por código de dispositivo
# (codex login --device-auth, com o CODEX_HOME da conta), e a página de login
# abre no navegador que a pessoa está usando (senão no padrão do Windows), numa
# aba normal: o login do Google que já está nele vale, sem digitar e-mail e senha.
# Se a OpenAI entrar sozinha numa conta que já está na lista, o login é desfeito
# e a ferramenta oferece repetir com -Limpo, numa janela com pasta própria da
# conta, que nunca tem a sessão de outra. No fim o e-mail do login vai para o
# contas.json; com -Novo, a conta ainda sem nome passa a se chamar pelo e-mail.

param([Parameter(Mandatory)][string]$Nome, [switch]$Novo, [switch]$Limpo)

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')
$conta = Read-Contas | Where-Object { $_.Plataforma -eq 'codex' -and $_.Nome -eq $Nome } | Select-Object -First 1
if (-not $conta) { $conta = [pscustomobject]@{ Plataforma = 'codex'; Nome = $Nome; Email = ''; Principal = $false; Navegador = '' } }
$Janela = if ($Novo) { 'Nova conta do Codex' } else { Get-TituloConta $conta }
$log = Join-Path $Registros 'configurar.log'
function Registrar($m) { Add-Content $log ("[{0}] entrar-codex {1}: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Nome, $m) -Encoding UTF8 -EA SilentlyContinue }

function Get-CliCodex {
    $c = Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin\codex.exe'
    if (Test-Path $c) { return $c }
    $pkg = Get-AppxPackage -Name OpenAI.Codex -EA SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
    if ($pkg) { $c = Join-Path $pkg.InstallLocation 'app\resources\codex.exe'; if (Test-Path $c) { return $c } }
    return $null
}

# Conta nova que não chegou a logar sai da lista e do disco
function Remove-Provisoria {
    if (-not $Novo) { return }
    Write-Contas @(Read-Contas | Where-Object { -not ($_.Plataforma -eq 'codex' -and $_.Nome -eq $Nome) })
    $pasta = Get-PastaApagavel $conta
    if ($pasta) { Remove-Item $pasta -Recurse -Force -EA SilentlyContinue; Registrar 'conta nova descartada (sem login)' }
    else { Registrar 'pasta da conta nova mantida' }
}

$cli = Get-CliCodex
$nav = Get-NavegadorUsuario   # antes das janelas da ferramenta, com o navegador ainda na frente
if (-not $cli -or -not $nav) {
    Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'Não dá para fazer o login por aqui' -Texto $(if (-not $cli) { 'O Codex não foi encontrado. Instale o app do Codex e tente de novo.' } else { 'Nenhum navegador foi encontrado.' }) | Out-Null
    Remove-Provisoria; exit 1
}

$a = Get-AberturaConta $conta
$home_ = $a.CodexHome
$arqLogin = Join-Path $home_ 'auth.json'
$navegador = Join-Path $(if ($conta.Principal) { Join-Path $RaizMulti 'codex\principal' } else { Get-PastaConta $conta }) "navegador-$($nav.Id)"
New-Item -ItemType Directory -Force -Path $home_, $navegador | Out-Null

if (Test-LogadoConta $conta) {
    $atual = Get-EmailConta $conta
    $r = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo 'Trocar a conta deste Codex?' `
        -Texto "Esta conta já está logada$(if ($atual) { " como $atual" }). Entrando de novo, o login atual sai e entra o que você fizer agora." -Botoes @('Entrar com outra conta', 'Cancelar')
    if ($r -ne 'Entrar com outra conta') { exit 0 }
}

# --- A janela de acompanhamento aparece já, e cada passo se mostra nela ---
$j = New-JanelaEtapas -Janela $Janela -Titulo 'Entrando no Codex' -Etapas @(
    'Preparando o login',
    $(if ($Limpo) { 'Entre na janela limpa e cole o código' } else { 'Entre no seu navegador e cole o código' }),
    'Conferindo a conta',
    'Abrindo o Codex')
$j.Etapa(0)
$j.Texto('Pedindo ao Codex um código de login.')

# Código grande, selecionável, com botão de copiar: a área de transferência
# sozinha se perde se a pessoa copiar outra coisa no meio
$painelCodigo = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{ FlowDirection = 'LeftToRight'; WrapContents = $false; AutoSize = $true; Visible = $false; Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 10 }
$tbCodigo = New-Object System.Windows.Forms.TextBox -Property @{ ReadOnly = $true; BorderStyle = 'FixedSingle'; Font = (New-Fonte 16 'Bold' 'Consolas'); Width = 160; TextAlign = 'Center'; BackColor = $Cor.Campo; ForeColor = $Cor.Tinta; Margin = New-Object System.Windows.Forms.Padding 0, 2, 10, 0 }
$btCopiar = New-Botao 'Copiar código' $true $Cor.Marca
$btCopiar.Margin = New-Object System.Windows.Forms.Padding 0, 0, 8, 0
$btPagina = New-Botao 'Abrir a página de novo' $false $Cor.Marca
$btPagina.Margin = New-Object System.Windows.Forms.Padding 0
$painelCodigo.Controls.AddRange(@($tbCodigo, $btCopiar, $btPagina))
$j.Corpo.Controls.Add($painelCodigo); $j.Corpo.Controls.SetChildIndex($painelCodigo, 1)

$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
function Set-Canto { $j.Form.Location = New-Object System.Drawing.Point ($area.Right - $j.Form.Width - 16), ($area.Bottom - $j.Form.Height - 16) }
$j.Form.Add_Shown({ Set-Canto })
$j.Form.Add_SizeChanged({ Set-Canto })

$script:codigo = $null; $script:url = $null; $script:copiadoEm = $null
function Copy-Codigo { if ($script:codigo) { Set-Clipboard -Value $script:codigo; $btCopiar.Text = 'Copiado'; $script:copiadoEm = Get-Date } }
$btCopiar.Add_Click({ Copy-Codigo })
$btPagina.Add_Click({ Open-PaginaLogin })
function Open-PaginaLogin {
    if ($Limpo) { Open-NavegadorIsolado $nav $navegador $script:url }
    else { Start-Process -FilePath $nav.Exe -ArgumentList $script:url }   # aba no perfil de sempre, com os logins dele
}

$script:resultado = 'cancelado'; $script:estado = 'iniciando'; $script:email = $null; $script:final = $Nome; $script:dona = $null
$j.Botao.Add_Click({
    $r = Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'Cancelar o login?' -Texto 'Nada muda nesta conta.' -Botoes @('Continuar o login', 'Cancelar o login')
    if ($r -eq 'Cancelar o login') { $script:resultado = 'cancelado'; $j.Form.Close() }
})

# Cada passo demorado fica num tique próprio: o texto do passo aparece antes do trabalho
$timer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 400 }
$timer.Add_Tick({
  try {
    if ($script:copiadoEm -and ((Get-Date) - $script:copiadoEm).TotalSeconds -gt 2) { $btCopiar.Text = 'Copiar código'; $script:copiadoEm = $null }
    switch ($script:estado) {
        'iniciando' {
            # O app aberto nesta conta lê o login só ao subir: fecha antes e reabre no fim
            Stop-Processos @(Get-ProcessoDaConta $conta)
            if (Test-Path $arqLogin) { Move-Item $arqLogin "$arqLogin.anterior" -Force }
            $psi = New-Object Diagnostics.ProcessStartInfo $cli, 'login --device-auth'
            $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
            $psi.EnvironmentVariables['CODEX_HOME'] = $home_
            $script:proc = [Diagnostics.Process]::Start($psi)
            $script:saida = New-Object Text.StringBuilder
            $leitor = { if ($EventArgs.Data) { [void]$Event.MessageData.AppendLine($EventArgs.Data) } }
            Register-ObjectEvent $script:proc OutputDataReceived -MessageData $script:saida -Action $leitor | Out-Null
            Register-ObjectEvent $script:proc ErrorDataReceived -MessageData $script:saida -Action $leitor | Out-Null
            $script:proc.BeginOutputReadLine(); $script:proc.BeginErrorReadLine()
            $script:desde = Get-Date; $script:estado = 'codigo'
        }
        'codigo' {
            $txt = $script:saida.ToString() -replace '\x1b\[[0-9;]*m', ''
            if ($txt -match '(https://auth\.openai\.com/\S+)') { $script:url = $Matches[1] }
            if ($txt -match '\b([A-Z0-9]{4}-[A-Z0-9]{4,6})\b') { $script:codigo = $Matches[1] }
            if ($script:codigo -and $script:url) {
                $tbCodigo.Text = $script:codigo; $painelCodigo.Visible = $true
                [void]$btCopiar.Focus(); $tbCodigo.SelectionLength = 0
                Copy-Codigo
                Registrar "login por código iniciado; página aberta no navegador $($nav.Id)$(if ($Limpo) { ', janela limpa' })"
                $j.Etapa(1)
                $j.Texto($(if ($Limpo) { 'Uma janela limpa do navegador abriu. Entre com a conta que quiser, cole o código e confirme.' }
                           else { "A página de login abriu numa aba do $((Get-Culture).TextInfo.ToTitleCase($nav.Id)). Entre com a conta, cole o código e confirme." }))
                Open-PaginaLogin
                $script:desde = Get-Date; $script:estado = 'aguardando'
            } elseif ($script:proc.HasExited -or ((Get-Date) - $script:desde).TotalSeconds -gt 30) {
                $script:resultado = 'sem-codigo'; $j.Form.Close()
            } elseif (((Get-Date) - $script:desde).TotalSeconds -gt 6) {
                $j.Texto('O Codex está demorando a responder. Continua tentando.')
            }
        }
        'aguardando' {
            if ($script:proc.HasExited) {
                if ($script:proc.ExitCode -eq 0 -and (Test-Path $arqLogin)) {
                    $j.Botao.Enabled = $false; $painelCodigo.Visible = $false
                    $j.Etapa(2); $j.Texto('Login recebido. Conferindo qual conta entrou.')
                    $script:estado = 'conferir'
                } else { $script:resultado = 'falhou'; $j.Form.Close() }
            } elseif (((Get-Date) - $script:desde).TotalMinutes -gt 15) { $script:resultado = 'expirou'; $j.Form.Close() }
        }
        'conferir' {
            $script:email = Get-EmailConta $conta
            $contas = @(Read-Contas)
            $script:dona = $contas | Where-Object { $_.Plataforma -eq 'codex' -and $_.Nome -ne $Nome -and $script:email -and $_.Email -eq $script:email } | Select-Object -First 1
            if ($script:dona) { $script:resultado = 'repetida'; $j.Form.Close(); return }
            Remove-Item "$arqLogin.anterior" -Force -EA SilentlyContinue
            # Registro no contas.json a partir do login; a conta nova passa a se chamar pelo e-mail
            if ($Novo -and $script:email) {
                $outras = @($contas | Where-Object { -not ($_.Plataforma -eq 'codex' -and $_.Nome -eq $Nome) })
                $script:final = Get-NomeDoEmail $script:email 'codex' $outras
                if ($script:final -ne $Nome) {
                    $para = Get-PastaConta ([pscustomobject]@{ Plataforma = 'codex'; Nome = $script:final })
                    Rename-Item (Get-PastaConta $conta) (Split-Path $para -Leaf)
                }
            }
            $contas = @($contas | ForEach-Object { if ($_.Plataforma -eq 'codex' -and $_.Nome -eq $Nome) { $_.Nome = $script:final; if ($script:email) { $_.Email = $script:email } }; $_ })
            Write-Contas $contas
            Registrar "login de $(if ($script:email) { $script:email } else { 'e-mail não lido' }) gravado como Codex $($script:final)"
            $j.Etapa(3); $j.Texto("$(if ($script:email) { "Entrou como $($script:email). " })Abrindo o Codex nesta conta.")
            $script:estado = 'abrir'
        }
        'abrir' {
            $script:contaFinal = [pscustomobject]@{ Plataforma = 'codex'; Nome = $script:final; Email = $script:email; Principal = $conta.Principal; Navegador = '' }
            [void](Start-Conta $script:contaFinal)
            $script:estado = 'icone'
            $j.Texto('O Codex está abrindo. Falta só o ícone da conta na janela do TechHub.')
        }
        'icone' {
            & (Join-Path $Scripts 'configurar.ps1') -Silencioso
            $script:resultado = 'ok'; $j.Form.Close()
        }
    }
  } catch { Registrar "falha no passo $($script:estado): $($_.Exception.Message)"; $script:erro = $_.Exception.Message; $script:resultado = 'erro'; $j.Form.Close() }
})
Set-Escala $j.Form
$timer.Start(); [void]$j.Form.ShowDialog(); $timer.Stop()

if ($script:proc -and -not $script:proc.HasExited) { $script:proc.Kill() }
if ($script:proc) { Get-EventSubscriber | Where-Object { $_.SourceObject -eq $script:proc } | Unregister-Event -EA SilentlyContinue }
if ($Limpo) { Stop-Processos @(Get-ProcessoNavegador $navegador) }
Registrar "fim do login: $($script:resultado)"

switch ($script:resultado) {
    'ok' {
        Show-Mensagem -Tipo sucesso -Janela (Get-TituloConta $script:contaFinal) -Titulo "Pronto: Codex $($script:final)" `
            -Texto "$(if ($script:email) { "Entrou como $($script:email). " })A conta já está na lista e o Codex abriu nela.`n`nNas próximas vezes é só escolher a conta na janela do TechHub." | Out-Null
        exit 0
    }
    'repetida' {
        # O navegador entrou sozinho numa conta que já está na lista: desfaz
        Remove-Item $arqLogin -Force -EA SilentlyContinue
        if (Test-Path "$arqLogin.anterior") { Move-Item "$arqLogin.anterior" $arqLogin -Force }
        Registrar "login caiu em $($script:email), que já é Codex $($script:dona.Nome); desfeito"
        $r = Show-Mensagem -Tipo aviso -Janela $Janela -Titulo "Entrou em $($script:email), que já é a conta $($script:dona.Nome)" `
            -Texto "O navegador já estava logado nessa conta da OpenAI e a usou. O login foi desfeito, e nada mudou.`n`nNa janela limpa, que não tem a sessão de nenhuma conta, você escolhe com qual entrar." `
            -Botoes @('Tentar na janela limpa', 'Cancelar')
        if ($r -eq 'Tentar na janela limpa') {
            $cmd = Get-ComandoOculto 'entrar-codex.ps1' ("-Nome `"$Nome`" -Limpo" + $(if ($Novo) { ' -Novo' } else { '' }))
            Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
        } else { Remove-Provisoria }
        exit 0
    }
}

# Não concluiu: o login anterior da conta volta ao lugar
if (Test-Path "$arqLogin.anterior") { Move-Item "$arqLogin.anterior" $arqLogin -Force }
$motivo = switch ($script:resultado) {
    'sem-codigo' { 'O Codex não entregou o código de login. Tente de novo em instantes; se repetir, abra a conta e use o login do próprio app.' }
    'expirou'    { 'O código vale 15 minutos e expirou. Tente de novo.' }
    'falhou'     { 'O Codex não confirmou o login. Tente de novo.' }
    'erro'       { "Algo falhou no meio do caminho: $($script:erro)" }
    default      { $null }
}
if ($motivo) { Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'O login não foi concluído' -Texto $motivo | Out-Null }
Remove-Provisoria; exit 1
