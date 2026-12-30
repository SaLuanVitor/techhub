# Janela de escolha de conta: o atalho "TechHub" abre esta.
# Cada conta de contas.txt vira um bloco. As que estão com janela à vista ficam
# em cinza, e clicar nelas só traz a janela para a frente; as outras abrem. A
# janela fica aberta depois do clique, para abrir várias contas de uma vez.
# A lista é lida na hora, então conta nova em contas.txt aparece sem atalho novo.

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')
. (Join-Path $PSScriptRoot 'atualizacao.ps1')

# Uma janela de escolha só: clicar no atalho com ela aberta traz a que já existe
$script:Unica = New-Object System.Threading.Mutex($false, "Local\TechHub-escolher-$(($Pasta -replace '[^A-Za-z0-9]', '_'))")
if (-not $script:Unica.WaitOne(0)) {
    $outra = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -EA SilentlyContinue |
        Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*$(Join-Path $Scripts 'escolher-conta.ps1')*" } | Select-Object -First 1
    if ($outra -and (Show-JanelaProcesso $outra.ProcessId)) { return }
}
Repair-PastaPadrao

$LarguraBloco = 300
$form = New-Object System.Windows.Forms.Form -Property @{
    Text = 'TechHub'; StartPosition = 'CenterScreen'; FormBorderStyle = 'FixedDialog'
    MaximizeBox = $false; MinimizeBox = $true; BackColor = $Cor.Fundo; Font = New-Fonte 10
    AutoSize = $true; AutoSizeMode = 'GrowAndShrink'
}
Set-Tema $form
$iconeApp = $IconeTechHub
if (Test-Path $iconeApp) { try { $form.Icon = New-Object System.Drawing.Icon $iconeApp } catch { } }

$grade = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
    # Sem Dock: com Dock Fill num formulário AutoSize, minimizar encolhe a grade, o formulário
    # recalcula o tamanho e volta ao normal, e o clique na barra de tarefas não minimiza
    ColumnCount = 1; AutoSize = $true; Location = New-Object System.Drawing.Point 0, 0; Margin = New-Object System.Windows.Forms.Padding 0
    MinimumSize = New-Object System.Drawing.Size (2 * $LarguraBloco + 60), 0
}
$topo = New-Object System.Windows.Forms.Panel -Property @{ BackColor = $Cor.Marca; Height = 78; Dock = 'Fill'; Margin = New-Object System.Windows.Forms.Padding 0 }
$topo.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = 'Qual conta abrir?'; Font = New-Fonte 15 'Bold'; BackColor = 'Transparent'; ForeColor = $Cor.SobreMarca
    AutoSize = $true; Location = New-Object System.Drawing.Point 22, 12 }))
$topo.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = 'Clique em quantas quiser: esta janela continua aberta. As em cinza já estão na tela.'
    Font = New-Fonte 9.5; BackColor = 'Transparent'; ForeColor = $Cor.SobreMarca; AutoSize = $true; Location = New-Object System.Drawing.Point 24, 46 }))
Add-Faixa $topo
$grade.Controls.Add($topo)

$blocos = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{
    AutoSize = $true; Dock = 'Fill'; Padding = New-Object System.Windows.Forms.Padding 18, 16, 18, 8
    MaximumSize = New-Object System.Drawing.Size (2 * $LarguraBloco + 60), 0; Margin = New-Object System.Windows.Forms.Padding 0
}
$grade.Controls.Add($blocos)

$rodape = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{
    FlowDirection = 'RightToLeft'; AutoSize = $true; Dock = 'Fill'; BackColor = $Cor.Rodape
    Padding = New-Object System.Windows.Forms.Padding 16, 12, 16, 12; Margin = New-Object System.Windows.Forms.Padding 0
}
$btGerenciar = New-Botao 'Gerenciar contas' $false $Cor.Marca
$rodape.Controls.Add($btGerenciar)
# Aparece quando há versão nova; a consulta do dia roda à parte, em Start-ConsultaAtualizacao
$btAtualizar = New-Botao 'Atualizar' $true $Cor.Marca
$btAtualizar.Visible = $false
$rodape.Controls.Add($btAtualizar)
function Set-Novidade($v) { if ($v) { $btAtualizar.Text = "Atualizar para $v"; $btAtualizar.Visible = $true } }
Set-Novidade (Read-Atualizacao)
$btAtualizar.Add_Click({
    $cmd = Get-ComandoOculto 'atualizar.ps1'
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    $form.Close()
})
$rotuloVersao = New-Object System.Windows.Forms.Label -Property @{ AutoSize = $true; ForeColor = $Cor.Suave; Font = New-Fonte 9; Margin = New-Object System.Windows.Forms.Padding 0, 9, 12, 0 }
$rodape.Controls.Add($rotuloVersao)
$grade.Controls.Add($rodape)
$form.Controls.Add($grade)

$btGerenciar.Add_Click({
    $cmd = Get-ComandoOculto 'gerenciador.ps1'
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    $form.Close()
})

function Abrir-Conta($chave) {
    $c = $script:PorConta[$chave].Conta
    if (-not $script:PorConta[$chave].Instalado) { return }
    $b = $script:PorConta[$chave]
    if ($b.AbrindoAte -and (Get-Date) -lt $b.AbrindoAte) { return }   # um clique só por vez
    $cmd = Get-ComandoOculto 'abrir-conta.ps1' "-Nome `"$($c.Nome)`" -Plataforma $($c.Plataforma)"
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    # Até a janela aparecer o bloco diz que está abrindo; o relógio confere a cada segundo
    $b.AbrindoAte = (Get-Date).AddSeconds(20); $b.Situacao = '?'; $script:Sinc.Agora = $true
    $b.Painel.BackColor = $b.Cor; $b.Foto.Image = $b.Imagem
    $b.Estado.Text = $(if ($b.Aberta) { 'Trazendo para a frente' } else { 'Abrindo' }); $b.Estado.ForeColor = $Cor.MarcaTexto
}

# Um bloco por conta; $script:PorConta guarda as partes que mudam com a situação
$script:PorConta = @{}
function New-Bloco($conta) {
    $chave = "$($conta.Plataforma)|$($conta.Nome)"
    $p = New-Object System.Windows.Forms.Panel -Property @{
        Width = $LarguraBloco; Height = 78; Margin = New-Object System.Windows.Forms.Padding 6; Cursor = 'Hand'
        BackColor = $CoresCartao[$script:PorConta.Count % $CoresCartao.Count]
    }
    $corCartao = $p.BackColor
    $imagem = Get-ImagemIcone (Get-IconeConta $conta) (Get-Px 48)
    $foto = New-Object System.Windows.Forms.PictureBox -Property @{ Width = 48; Height = 48; Location = New-Object System.Drawing.Point 12, 14; SizeMode = 'Zoom' }
    $nome = New-Object System.Windows.Forms.Label -Property @{ Text = (Get-TituloConta $conta); Font = New-Fonte 11 'Bold'; AutoSize = $false; Width = $LarguraBloco - 84; Height = 22; AutoEllipsis = $true; Location = New-Object System.Drawing.Point 72, 8 }
    $email = New-Object System.Windows.Forms.Label -Property @{ Text = $(if ($conta.Email) { $conta.Email } else { 'sem e-mail cadastrado' }); Font = New-Fonte 9; AutoSize = $false; Width = $LarguraBloco - 84; Height = 18; AutoEllipsis = $true; Location = New-Object System.Drawing.Point 73, 32 }
    $estado = New-Object System.Windows.Forms.Label -Property @{ Font = New-Fonte 9 'Bold'; AutoSize = $true; Location = New-Object System.Drawing.Point 73, 52 }
    $p.Controls.AddRange(@($foto, $nome, $email, $estado))
    $script:PorConta[$chave] = @{ Conta = $conta; Cor = $corCartao; Instalado = [bool](Get-ExePlataforma $conta.Plataforma); Painel = $p; Foto = $foto; Imagem = $imagem; Cinza = (ConvertTo-Cinza $imagem); Nome = $nome; Email = $email; Estado = $estado; Aberta = $null; Situacao = '?'; AbrindoAte = $null }
    foreach ($c in @($p, $foto, $nome, $email, $estado)) {
        $c.Tag = $chave
        $c.Add_Click({ param($s) Abrir-Conta $s.Tag })
        $c.Add_MouseEnter({ param($s) $b = $script:PorConta[$s.Tag]; if (-not $b.Aberta -and $b.Instalado) { $b.Painel.BackColor = $Cor.MarcaClara } })
        $c.Add_MouseLeave({ param($s) $b = $script:PorConta[$s.Tag]; if (-not $b.Aberta -and $b.Instalado) { $b.Painel.BackColor = $b.Cor } })
    }
    return $p
}

# -Estado: o que o segundo plano já apurou; sem ele, apura aqui (só na abertura da janela)
function Set-Situacao($chave, $Estado) {
    $b = $script:PorConta[$chave]; $conta = $b.Conta
    # CMC_CAPTURA_ABERTAS: só para o print da documentação, que usa contas de exemplo
    $situacao = $(if (-not $b.Instalado) { 'sem app' }
        elseif (@("$env:CMC_CAPTURA_ABERTAS" -split ',') -contains $conta.Nome) { 'aberta' }
        elseif ($PSBoundParameters.ContainsKey('Estado')) { $Estado }
        else { Get-EstadoAbertura $conta })
    if ($b.AbrindoAte) {
        # Enquanto abre, só a janela à vista (ou o prazo vencido) encerra o "Abrindo"
        if ($situacao -ne 'aberta' -and (Get-Date) -lt $b.AbrindoAte) { return }
        $b.AbrindoAte = $null; $b.Situacao = '?'
    }
    if ($situacao -eq $b.Situacao) { return }
    $b.Situacao = $situacao
    $aberta = $situacao -in @('aberta', 'sem app')
    $b.Aberta = $aberta
    $dica = New-Object System.Windows.Forms.ToolTip
    $titulo = Get-TituloConta $conta
    if ($aberta) {
        $b.Painel.BackColor = $Cor.Desativado
        $b.Foto.Image = $b.Cinza
        $b.Nome.ForeColor = $Cor.Suave; $b.Email.ForeColor = $Cor.TextoDesativado
        $b.Estado.ForeColor = $Cor.TextoDesativado
        if ($b.Instalado) { $b.Estado.Text = 'Aberta'; $dica.SetToolTip($b.Painel, 'Já está aberta: clique para trazer a janela para a frente.') }
        else { $b.Estado.Text = "$((Get-Plataforma $conta.Plataforma).Rotulo) não instalado"; $b.Painel.Cursor = 'Default'; $dica.SetToolTip($b.Painel, 'Instale o aplicativo para abrir esta conta.') }
    } else {
        $b.Painel.BackColor = $b.Cor
        $b.Foto.Image = $b.Imagem
        $b.Nome.ForeColor = $Cor.Tinta; $b.Email.ForeColor = $Cor.Suave
        $login = Test-LogadoConta $conta
        if ($situacao -eq 'segundo plano') { $b.Estado.Text = 'Sem janela: clique para mostrar'; $b.Estado.ForeColor = $Cor.MarcaTexto }
        elseif ($login -eq $false) { $b.Estado.Text = $(if ($conta.Plataforma -eq 'claude') { 'Sem login: abre e ajuda a entrar' } else { 'Sem login: entre na janela que abrir' }); $b.Estado.ForeColor = $Cor.TextoAviso }
        else { $b.Estado.Text = 'Clique para abrir'; $b.Estado.ForeColor = $Cor.MarcaTexto }
        $dica.SetToolTip($b.Painel, $(if ($situacao -eq 'segundo plano') { "$titulo está aberta na bandeja do Windows, sem janela. Clique para mostrar." } else { "Abrir $titulo." }))
    }
}

# A lista acompanha os logins (contas principais, e-mail, nome da conta nova);
# com mudança, os ícones das contas que entraram são gerados antes de mostrar
try { if ((Sync-Contas) -gt 0) { & (Join-Path $Scripts 'configurar.ps1') -Silencioso } } catch { }
$contas = @(Read-Contas)
if ($contas.Count -eq 0) {
    $r = Show-Mensagem -Tipo info -Titulo 'Nenhuma conta cadastrada' -Texto 'Cadastre as contas que você usa. Depois é só escolher qual abrir.' -Botoes @('Cadastrar contas', 'Fechar')
    if ($r -eq 'Cadastrar contas') { $cmd = Get-ComandoOculto 'gerenciador.ps1'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden }
    exit 0
}

# Agrupadas por plataforma, na ordem da tabela de plataformas; o título só aparece com mais de uma
$grupos = @($Plataformas.Keys | Where-Object { $id = $_; $contas | Where-Object { $_.Plataforma -eq $id } })
foreach ($id in $grupos) {
    if ($grupos.Count -gt 1) {
        # Altura fixa: um painel com AutoSize dentro do FlowLayoutPanel deixava um vão embaixo
        $cab = New-Object System.Windows.Forms.Panel -Property @{ Width = 2 * $LarguraBloco + 12; Height = 30; Margin = New-Object System.Windows.Forms.Padding 6, 10, 6, 0 }
        $base = Get-BasePlataforma $id
        if (Test-Path $base) { $cab.Controls.Add((New-Object System.Windows.Forms.PictureBox -Property @{ Width = 20; Height = 20; SizeMode = 'Zoom'; Image = (Read-Imagem $base); Location = New-Object System.Drawing.Point 0, 5 })) }
        $cab.Controls.Add((New-Object System.Windows.Forms.Label -Property @{ Text = $Plataformas[$id].Rotulo; Font = New-Fonte 11 'Bold'; ForeColor = $Cor.Suave; AutoSize = $true; Location = New-Object System.Drawing.Point 28, 4 }))
        $blocos.Controls.Add($cab); $blocos.SetFlowBreak($cab, $true)
    }
    $ultimo = $null
    foreach ($c in ($contas | Where-Object { $_.Plataforma -eq $id })) { $ultimo = New-Bloco $c; $blocos.Controls.Add($ultimo) }
    if ($ultimo) { $blocos.SetFlowBreak($ultimo, $true) }
}
Use-FotoProcessos { foreach ($k in @($script:PorConta.Keys)) { Set-Situacao $k } }
$rotuloVersao.Text = "$($contas.Count) conta(s)"

# A situação muda enquanto a janela está aberta (outra conta abriu ou fechou). A consulta de
# processos fica num runspace à parte: feita pelo WMI na thread da janela, ela engolia o pedido
# de minimizar, e o clique na barra de tarefas não minimizava (medido em 04/12)
$script:Sinc = [hashtable]::Synchronized(@{ Contas = @($script:PorConta.Values | Where-Object { $_.Instalado } | ForEach-Object { $_.Conta }); Resultado = @{}; Versao = 0; Agora = $false; Parar = $false; Novidade = $null })
function Start-SegundoPlano {
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sinc', $script:Sinc)
    $rs.SessionStateProxy.SetVariable('Comum', (Join-Path $PSScriptRoot 'comum.ps1'))
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript({
        . $Comum
        while (-not $Sinc.Parar) {
            try {
                $r = @{}
                Use-FotoProcessos { foreach ($c in @($Sinc.Contas)) { $r["$($c.Plataforma)|$($c.Nome)"] = [string](Get-EstadoAbertura $c) } }
                $Sinc.Resultado = $r; $Sinc.Versao++
            } catch { }
            for ($i = 0; $i -lt 10 -and -not $Sinc.Parar -and -not $Sinc.Agora; $i++) { Start-Sleep -Milliseconds 100 }
            $Sinc.Agora = $false
        }
    })
    $script:SegundoPlano = @{ PS = $ps; Async = $ps.BeginInvoke() }
}
$script:versaoVista = 0
$timer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 300 }
$timer.Add_Tick({
    if ($script:Sinc.Novidade) { Set-Novidade $script:Sinc.Novidade; $script:Sinc.Novidade = $null }
    if ($script:Sinc.Versao -eq $script:versaoVista) { return }
    $script:versaoVista = $script:Sinc.Versao; $r = $script:Sinc.Resultado
    foreach ($k in @($r.Keys)) { try { Set-Situacao $k $r[$k] } catch { } }
})
$form.Add_FormClosing({ $script:Sinc.Parar = $true })

Set-Escala $form
if ($env:CMC_CAPTURA) {
    $form.Show(); [System.Windows.Forms.Application]::DoEvents()
    $bmp = New-Object System.Drawing.Bitmap $form.Width, $form.Height
    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle 0, 0, $form.Width, $form.Height))
    $bmp.Save($env:CMC_CAPTURA, [System.Drawing.Imaging.ImageFormat]::Png); $form.Close()
    return
}
# Aberta pelo atalho, a janela pode nascer atrás da que estava em foco: pede a frente ao aparecer
$form.Add_Shown({ [void](Show-JanelaProcesso $PID); $form.Activate() })
Start-SegundoPlano
Start-ConsultaAtualizacao $script:Sinc
$timer.Start()
[void]$form.ShowDialog()
$timer.Stop(); $script:Sinc.Parar = $true