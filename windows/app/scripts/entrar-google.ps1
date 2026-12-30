# Faz o login pelo Google numa conta com atalho.
#   entrar-google.ps1 -Nome <Nome>
#
# O retorno do Google sempre abre o Claude sem perfil. Por alguns minutos, a
# pasta de dados padrão vira uma junção para a pasta da conta, e o Claude é
# aberto sem perfil: o retorno chega à janela que pediu o login e a sessão
# fica gravada na conta. No fim a pasta padrão volta ao lugar, mesmo se der erro.
# Depois do login, oferece trazer as conversas que a conta tem no Claude sem perfil.

param([Parameter(Mandatory)][string]$Nome)

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')
$Janela = "Claude $Nome"

$exe = Get-ClaudeExe
if (-not $exe) { Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'O Claude Desktop não está instalado' -Texto 'Instale o Claude e tente de novo.' | Out-Null; exit 1 }
if (-not (Read-Contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Nome -ieq $Nome })) {
    Show-Mensagem -Tipo aviso -Janela $Janela -Titulo "A conta $Nome não está na lista" -Texto 'Salve a lista na janela do TechHub e tente de novo.' | Out-Null; exit 1
}

$abertas = @(Get-ProcessoSemPerfil) + @(Get-ProcessoConta $Nome)
$nota = 'O Claude do menu Iniciar (sem nome de conta) fica fechado durante o login e volta intacto no fim.'
if ($abertas) { $nota += " Agora vão ser fechados o Claude sem perfil e a janela da conta $Nome. As outras contas continuam abertas." }
$ok = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo "Entrar com Google na conta $Nome" `
    -Texto 'O botão do Google da tela do Claude, sozinho, não chega a uma conta com atalho. A ferramenta prepara o caminho:' `
    -Passos @("O Claude abre sozinho, já na conta $Nome.", 'Clique em Continuar com Google e conclua o login no navegador.', 'Espere: a ferramenta grava a sessão e abre a conta pelo atalho, já logada.') `
    -Nota $nota -Botoes @('Começar', 'Cancelar')
if ($ok -ne 'Começar') { exit 0 }

New-Item -ItemType Directory -Force -Path $Estado, $Registros | Out-Null
$marca = Join-Path $Estado 'login-google'
Set-Content $marca $PID
$log = Join-Path $Registros 'configurar.log'
function Registrar($m) { Add-Content $log ("[{0}] entrar-google {1}: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Nome, $m) -Encoding UTF8 -EA SilentlyContinue }

$resultado = 'cancelado'; $erro = ''
try {
    Stop-Processos $abertas
    Repair-PastaPadrao
    Enable-PadraoNaConta $Nome
    Registrar 'pasta padrão apontada para a conta'

    $tokenAntes = "$((Read-ConfigPerfil $Nome).'oauth:tokenCacheV2')"
    $cookies = Join-Path (Get-PastaDadosPerfil $Nome) 'Network\Cookies'
    Start-Process -FilePath $exe
    $estado = 'aguardando'; $quandoLogou = $null

    $j = New-JanelaEtapas -Janela $Janela -Titulo "Entrando com Google: $Nome" -Etapas @(
        "Claude aberto na conta $Nome",
        'Login pelo Google no navegador',
        'Gravando a sessão',
        'Abrindo a conta pelo atalho')
    $j.Etapa(1)
    $j.Texto('Clique em Continuar com Google na janela do Claude. Esta janela fecha sozinha.')
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $j.Form.Add_Shown({ $j.Form.Location = New-Object System.Drawing.Point ($area.Right - $j.Form.Width - 16), ($area.Bottom - $j.Form.Height - 16) })
    $j.Botao.Add_Click({
        $r = Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'Cancelar o login pelo Google?' -Texto 'O Claude aberto agora será fechado, e nada muda na conta.' -Botoes @('Continuar o login', 'Cancelar o login')
        if ($r -eq 'Cancelar o login') { $script:resultado = 'cancelado'; Registrar 'cancelado pelo botão'; $j.Form.Close() }
    })

    $timer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 1000 }
    $timer.Add_Tick({
      try {
        $semPerfil = @(Get-ProcessoSemPerfil)
        switch ($script:estado) {
            'aguardando' {
                $token = "$((Read-ConfigPerfil $Nome).'oauth:tokenCacheV2')"
                if ($token.Length -gt 100 -and $token -ne $tokenAntes) {
                    $script:estado = 'gravando'; $script:quandoLogou = Get-Date
                    $j.Etapa(2); $j.Texto('Login recebido. Não feche nada: leva até um minuto.')
                    Registrar 'login recebido'
                } elseif (-not $semPerfil -and ((Get-Date) - $inicio).TotalSeconds -gt 20) {
                    $script:resultado = 'fechado'; Registrar 'o Claude foi fechado antes do login'; $j.Form.Close()
                }
            }
            'gravando' {
                $gravado = (Test-Path $cookies) -and ((Get-Item $cookies).LastWriteTime -gt $script:quandoLogou)
                if ($gravado -or -not $semPerfil) { $script:resultado = 'ok'; $j.Etapa(3); $j.Form.Close() }
                elseif (((Get-Date) - $script:quandoLogou).TotalSeconds -gt 60) {
                    $script:estado = 'sair'
                    $j.Texto('Falta um passo: feche este Claude pela bandeja do Windows (botão direito no ícone do Claude, perto do relógio, e Sair).')
                }
            }
            'sair' { if (-not $semPerfil) { $script:resultado = 'ok'; $j.Form.Close() } }
        }
      } catch { Registrar "falha ao conferir ($($script:estado)): $($_.Exception.Message)" }
    })
    $inicio = Get-Date
    $timer.Start()
    Set-Escala $j.Form
    [void]$j.Form.ShowDialog()
    $timer.Stop()
}
catch {
    $resultado = 'erro'; $erro = $_.Exception.Message
    Registrar "erro: $erro"
}
finally {
    Stop-Processos (Get-ProcessoSemPerfil)
    $restaurado = Restore-PastaPadrao
    Remove-Item $marca -EA SilentlyContinue
    Registrar "fim: $resultado; pasta padrão restaurada: $restaurado"
}

if (-not $restaurado) {
    Show-Mensagem -Tipo erro -Janela $Janela -Titulo 'A pasta padrão do Claude não voltou ao lugar' `
        -Texto "Feche todos os Claude e abra a janela do TechHub: ela termina a restauração.`n`nNada foi apagado. A pasta está guardada em $(Get-PastaPausada)." | Out-Null
    exit 1
}

switch ($resultado) {
    'ok' {
        # A conta está fechada agora: é o momento seguro de copiar as conversas dela
        $trazer = Get-ConversasParaTrazer $Nome
        $copiadas = 0
        if ($trazer.Conversas -gt 0) {
            $r = Show-Mensagem -Tipo pergunta -Janela $Janela -Titulo 'Trazer as conversas desta conta?' `
                -Texto "O Claude sem perfil tem $($trazer.Conversas) conversa(s) desta conta que não estão em $Nome. Trazendo, elas aparecem na barra lateral da conta.`n`nÉ uma cópia: nada sai do Claude sem perfil, e nada que já existe em $Nome é substituído." `
                -Botoes @('Trazer conversas', 'Agora não')
            if ($r -eq 'Trazer conversas') {
                $registro = Copy-ConversasParaConta $Nome $trazer.Itens
                $copiadas = $trazer.Conversas
                Registrar "$copiadas conversa(s) copiada(s); lista em $registro"
            }
        }
        Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$(Get-PastaPerfil $Nome)`""
        $texto = 'A conta abriu pelo atalho, já logada. Nas próximas vezes é só usar o atalho.'
        if ($copiadas) { $texto += "`n`n$copiadas conversa(s) trazida(s) do Claude sem perfil." }
        Show-Mensagem -Tipo sucesso -Janela $Janela -Titulo "Pronto: $Nome entrou com o Google" -Texto $texto | Out-Null
    }
    'erro'    { Show-Mensagem -Tipo aviso -Janela $Janela -Titulo 'O login não foi feito' -Texto "$erro`n`nO Claude sem perfil foi devolvido como estava." | Out-Null }
    'fechado' { Show-Mensagem -Tipo info -Janela $Janela -Titulo 'O Claude foi fechado antes do login' -Texto 'Nada mudou. Tente de novo quando quiser.' | Out-Null }
}
