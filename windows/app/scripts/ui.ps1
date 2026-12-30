# Visual das janelas do TechHub. Carregado com ". ui.ps1".
#
#   Show-Mensagem -Tipo sucesso -Titulo '...' -Texto '...' [-Passos @()] [-Botoes @('OK')]
#       devolve o rótulo do botão clicado ($null se a janela foi fechada)
#   New-JanelaEtapas -Titulo '...' -Etapas @('...')
#       janela de acompanhamento; .Etapa(n), .Texto('...'), .Botao, .Form

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# As janelas rodam dentro do powershell.exe; sem identidade própria, a barra de
# tarefas as agrupa com qualquer PowerShell aberto e mostra o ícone dele
if (-not ('IdentidadeApp' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class IdentidadeApp {
  [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
// Barra de título escura (Set-Tema). Fica no mesmo Add-Type: cada Add-Type compila
// C# à parte e custa cerca de um segundo em toda janela aberta.
public static class BarraEscura {
  [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int atributo, ref int valor, int tamanho);
  // 20 no Windows 10 20H1 em diante e no 11; 19 nas versões de 2019 do 10. Erro é ignorado.
  public static void Aplicar(IntPtr h) {
    int sim = 1;
    if (DwmSetWindowAttribute(h, 20, ref sim, 4) != 0) DwmSetWindowAttribute(h, 19, ref sim, 4);
  }
}
"@
}
[void][IdentidadeApp]::SetCurrentProcessExplicitAppUserModelID('TechHub.Janela')

# --- Nitidez acima de 100% de zoom ---
# O powershell.exe não se declara ciente da escala do Windows: a 125% ou 150% o sistema
# estica a janela pronta, e o texto fica borrado. Declarando a escala, as fontes, medidas em
# pontos, crescem sozinhas, e o que está em pixels é ampliado por Set-Escala. As medidas deste
# código são as de 100%. CMC_ESCALA simula outra escala nos testes e nas capturas.
$Escala = 1.0; $EscalaFonte = 1.0
if ($env:CMC_ESCALA) { $Escala = $EscalaFonte = [double]::Parse($env:CMC_ESCALA, [Globalization.CultureInfo]::InvariantCulture) }
else {
    [void][IdentidadeApp]::SetProcessDPIAware()
    $_tela = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $Escala = $_tela.DpiX / 96.0; $_tela.Dispose()
}
function Get-Px([double]$medida) { return [int][Math]::Round($medida * $Escala) }

# Amplia uma janela pronta. Chamar uma vez, com todos os controles dentro e antes de mostrar
$script:_escaladas = @{}
function Set-Escala($form) {
    $id = $form.GetHashCode()
    if ($Escala -eq 1 -or $script:_escaladas[$id]) { return }
    $script:_escaladas[$id] = $true
    $form.Scale((New-Object System.Drawing.SizeF ([single]$Escala), ([single]$Escala)))
    # Linhas e colunas de grade não entram na ampliação do WinForms
    $fila = New-Object System.Collections.Queue; $fila.Enqueue($form)
    while ($fila.Count) {
        $c = $fila.Dequeue()
        if ($c -is [System.Windows.Forms.DataGridView]) {
            $c.ColumnHeadersHeight = Get-Px $c.ColumnHeadersHeight; $c.RowTemplate.Height = Get-Px $c.RowTemplate.Height
            foreach ($col in $c.Columns) { $col.MinimumWidth = Get-Px $col.MinimumWidth }
        }
        foreach ($f in $c.Controls) { $fila.Enqueue($f) }
    }
}

# Modo do Windows em Configurações > Personalização > Cores ("modo de aplicativo").
# CMC_TEMA=claro|escuro força um dos dois, para os testes e as capturas.
function Test-TemaEscuro {
    if ($env:CMC_TEMA -eq 'escuro') { return $true }
    if ($env:CMC_TEMA -eq 'claro') { return $false }
    try {
        $v = Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme' -ErrorAction Stop
        return ([int]$v -eq 0)
    } catch { return $false }   # Windows sem a opção (anterior ao 10 1809): claro
}
$TemaEscuro = Test-TemaEscuro

# Tudo pastel. Cabeçalho e botão principal são os mesmos nos dois modos e levam texto escuro
# (SobreMarca). Cor usada como TEXTO tem chave própria (MarcaTexto, TextoAviso...), porque
# pastel não se lê sobre branco.
$_paleta = if ($TemaEscuro) {
    @{ Tinta = '#F1ECF4'; Suave = '#B3AABB'; Fundo = '#211E26'; Rodape = '#2A2630'; Borda = '#453F4E'
       MarcaClara = '#3A3149'; MarcaTexto = '#D3BDF8'; Campo = '#302B37'; Desativado = '#29262E'; TextoDesativado = '#7D7685'
       TextoSucesso = '#A8DDB5'; TextoAviso = '#F7CE8F'; TextoErro = '#FFB3B3' }
} else {
    @{ Tinta = '#2C2733'; Suave = '#6A6372'; Fundo = '#FFFFFF'; Rodape = '#FAF7FB'; Borda = '#E3DCE8'
       MarcaClara = '#F0E8FB'; MarcaTexto = '#6B46A5'; Campo = '#FFFFFF'; Desativado = '#F1EFF2'; TextoDesativado = '#9A94A0'
       TextoSucesso = '#2F7A4B'; TextoAviso = '#96590B'; TextoErro = '#B0342F' }
}
$_paleta.Marca = '#E3CDF3'; $_paleta.SobreMarca = '#3D2C5C'
$_paleta.info = $_paleta.Marca; $_paleta.pergunta = $_paleta.Marca; $_paleta.progresso = $_paleta.Marca
$_paleta.sucesso = '#C9EBD1'; $_paleta.aviso = '#FFE2AE'; $_paleta.erro = '#FBC9C9'
# Pôr do sol: lavanda, rosa e pêssego na faixa do topo, e um tom por cartão de conta
$CoresFaixa = @('#D8CBF7', '#F9CEE0', '#FFDFC4' | ForEach-Object { [System.Drawing.ColorTranslator]::FromHtml($_) })
$CoresCartao = @($(if ($TemaEscuro) { '#2F2940', '#3A2833', '#3A2F27', '#27303D' } else { '#F1EBFD', '#FDEAF2', '#FFF1E4', '#EAF1FD' }) | ForEach-Object { [System.Drawing.ColorTranslator]::FromHtml($_) })

$Cor = @{}
foreach ($k in $_paleta.Keys) { $Cor[$k] = [System.Drawing.ColorTranslator]::FromHtml($_paleta[$k]) }

# Ajusta ao tema uma janela inteira: no modo escuro, barra de título escura e os
# controles que nascem com as cores claras do sistema (caixa de texto, lista
# suspensa, caixa de marcar, grade). Vale também para o que for incluído na janela
# depois desta chamada, porque o ajuste roda quando ela é mostrada.
function Set-Tema($form) {
    if (-not $TemaEscuro) { return }
    $form.Add_HandleCreated({ param($s) try { [BarraEscura]::Aplicar($s.Handle) } catch { } })
    $form.Add_Load({
        param($s)
        $fila = New-Object System.Collections.Queue; $fila.Enqueue($s)
        while ($fila.Count) {
            $c = $fila.Dequeue()
            if ($c -is [System.Windows.Forms.TextBoxBase]) { $c.BackColor = $script:Cor.Campo; $c.ForeColor = $script:Cor.Tinta }
            elseif ($c -is [System.Windows.Forms.ComboBox]) { $c.FlatStyle = 'Flat'; $c.BackColor = $script:Cor.Campo; $c.ForeColor = $script:Cor.Tinta }
            elseif ($c -is [System.Windows.Forms.CheckBox] -or $c -is [System.Windows.Forms.RadioButton]) { $c.ForeColor = $script:Cor.Tinta }
            elseif ($c -is [System.Windows.Forms.DataGridView]) {
                $c.DefaultCellStyle.BackColor = $script:Cor.Fundo
                $c.ColumnHeadersDefaultCellStyle.SelectionBackColor = $c.ColumnHeadersDefaultCellStyle.BackColor
            }
            foreach ($f in $c.Controls) { $fila.Enqueue($f) }
        }
    })
}
$Simbolo = @{ info = 'i'; pergunta = '?'; progresso = [string][char]0x2192; sucesso = [string][char]0x2713; aviso = '!'; erro = [string][char]0x2715 }
$Largura = 500

# Imagem de um .ico no tamanho pedido. Os ícones gerados aqui guardam PNG dentro
# do .ico, que System.Drawing.Icon não lê; os antigos podem ser bitmap.
function Get-ImagemIcone($caminho, $tamanho = 48) {
    if (-not $caminho -or -not (Test-Path $caminho)) { return $null }
    try {
        $b = [IO.File]::ReadAllBytes($caminho)
        $n = [BitConverter]::ToUInt16($b, 4); $melhor = $null; $dif = [int]::MaxValue
        for ($i = 0; $i -lt $n; $i++) {
            $o = 6 + 16 * $i; $lado = if ($b[$o] -eq 0) { 256 } else { $b[$o] }
            $len = [BitConverter]::ToUInt32($b, $o + 8); $off = [BitConverter]::ToUInt32($b, $o + 12)
            $d = [Math]::Abs($lado - $tamanho); if ($lado -lt $tamanho) { $d += 1000 }
            if ($d -lt $dif -and $b[$off] -eq 0x89 -and $b[$off + 1] -eq 0x50) { $dif = $d; $melhor = @($off, $len) }
        }
        if ($melhor) {
            $ms = New-Object IO.MemoryStream(, $b[$melhor[0]..($melhor[0] + $melhor[1] - 1)])
            return [System.Drawing.Image]::FromStream($ms)
        }
        return (New-Object System.Drawing.Icon($caminho, $tamanho, $tamanho)).ToBitmap()
    } catch { return $null }
}

# Cópia em tons de cinza e clara, para a conta que já está aberta
function ConvertTo-Cinza($imagem) {
    if (-not $imagem) { return $null }
    $saida = New-Object System.Drawing.Bitmap $imagem.Width, $imagem.Height
    $g = [System.Drawing.Graphics]::FromImage($saida)
    $m = New-Object System.Drawing.Imaging.ColorMatrix(, [single[][]]@(
        [single[]]@(0.3, 0.3, 0.3, 0, 0), [single[]]@(0.59, 0.59, 0.59, 0, 0), [single[]]@(0.11, 0.11, 0.11, 0, 0),
        [single[]]@(0, 0, 0, 0.45, 0), [single[]]@(0, 0, 0, 0, 1)))
    $at = New-Object System.Drawing.Imaging.ImageAttributes; $at.SetColorMatrix($m)
    $g.DrawImage($imagem, (New-Object System.Drawing.Rectangle 0, 0, $imagem.Width, $imagem.Height), 0, 0, $imagem.Width, $imagem.Height, 'Pixel', $at)
    $g.Dispose(); return $saida
}

function New-Fonte($tamanho, $estilo = 'Regular', $familia = 'Segoe UI') {
    New-Object System.Drawing.Font($familia, [single]($tamanho * $EscalaFonte), [System.Drawing.FontStyle]$estilo)
}

# Círculo com um caractere no meio (ícone do cabeçalho e número das etapas)
function New-Circulo($texto, $fundo, $frente, $lado = 36, $tamanhoFonte = 15) {
    $p = New-Object System.Windows.Forms.Panel -Property @{ Width = $lado; Height = $lado; Margin = New-Object System.Windows.Forms.Padding 0 }
    $p.Tag = @{ Texto = $texto; Fundo = $fundo; Frente = $frente; Fonte = (New-Fonte $tamanhoFonte 'Bold') }
    $p.Add_Paint({
        param($s, $e)
        $t = $s.Tag; $g = $e.Graphics
        $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
        $g.FillEllipse((New-Object System.Drawing.SolidBrush $t.Fundo), 0, 0, $s.Width - 1, $s.Height - 1)
        $fmt = New-Object System.Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }
        $g.DrawString($t.Texto, $t.Fonte, (New-Object System.Drawing.SolidBrush $t.Frente), (New-Object System.Drawing.RectangleF 0, 1, $s.Width, $s.Height), $fmt)
    })
    return $p
}

# Faixa do topo: o degradê do pôr do sol, com o sol à direita
function Add-Faixa($painel) {
    $painel.BackColor = $CoresFaixa[1]
    $painel.Add_Resize({ param($s) $s.Invalidate() })
    $painel.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $w = $s.Width; $h = $s.Height
        if ($w -lt 2 -or $h -lt 2) { return }
        $r = New-Object System.Drawing.Rectangle 0, 0, $w, $h
        $p = New-Object System.Drawing.Drawing2D.LinearGradientBrush $r, $CoresFaixa[0], $CoresFaixa[2], 0.0
        $m = New-Object System.Drawing.Drawing2D.ColorBlend 3; $m.Colors = $CoresFaixa; $m.Positions = [single[]](0, 0.55, 1); $p.InterpolationColors = $m
        $g.FillRectangle($p, $r); $p.Dispose()
        # O sol: três círculos, do halo ao centro, com a metade de baixo cortada pela borda
        foreach ($c in @(@(1.38, 60), @(1.02, 80), @(0.66, 150))) {
            $d = $h * $c[0]; $tinta = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb($c[1], 255, 255, 255))
            $g.FillEllipse($tinta, [single]($w - 1.5 * $h - $d / 2), [single]($h - $d / 2), [single]$d, [single]$d); $tinta.Dispose()
        }
    })
}

function New-Texto($texto, $fonte = (New-Fonte 10), $corTexto = $Cor.Tinta, $largura = ($Largura - 48)) {
    New-Object System.Windows.Forms.Label -Property @{
        Text = $texto; Font = $fonte; ForeColor = $corTexto; AutoSize = $true
        MaximumSize = New-Object System.Drawing.Size $largura, 0; Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 10
    }
}

function New-Botao($texto, [bool]$principal, $corBotao) {
    $b = New-Object System.Windows.Forms.Button -Property @{
        Text = $texto; AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; MinimumSize = New-Object System.Drawing.Size 96, 34; FlatStyle = 'Flat'
        Font = New-Fonte 10 $(if ($principal) { 'Bold' } else { 'Regular' }); Cursor = 'Hand'
        Padding = New-Object System.Windows.Forms.Padding 10, 0, 10, 0; Margin = New-Object System.Windows.Forms.Padding 8, 0, 0, 0
    }
    if ($principal) { $b.BackColor = $corBotao; $b.ForeColor = $Cor.SobreMarca; $b.FlatAppearance.BorderSize = 0 }
    else { $b.BackColor = $Cor.Fundo; $b.ForeColor = $Cor.Tinta; $b.FlatAppearance.BorderColor = $Cor.Borda }
    return $b
}

# Cabeçalho colorido com ícone e título
function New-Cabecalho($tipo, $titulo) {
    $corCab = $Cor[$tipo]
    $cab = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
        BackColor = $corCab; ColumnCount = 2; RowCount = 1; AutoSize = $true; Dock = 'Fill'; Margin = New-Object System.Windows.Forms.Padding 0
        Padding = New-Object System.Windows.Forms.Padding 20, 16, 20, 16
    }
    [void]$cab.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Absolute', 50))
    [void]$cab.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Percent', 100))
    $cab.Controls.Add((New-Circulo $Simbolo[$tipo] ([System.Drawing.Color]::White) $Cor.SobreMarca), 0, 0)
    $t = New-Object System.Windows.Forms.Label -Property @{
        Text = $titulo; Font = New-Fonte 13 'Bold'; ForeColor = $Cor.SobreMarca; BackColor = 'Transparent'; AutoSize = $true
        MaximumSize = New-Object System.Drawing.Size ($Largura - 100), 0; Anchor = 'Left'; Margin = New-Object System.Windows.Forms.Padding 0, 7, 0, 0
    }
    $cab.Controls.Add($t, 1, 0)
    $cab.Controls[0].BackColor = 'Transparent'
    if ($tipo -notin 'sucesso', 'aviso', 'erro') { Add-Faixa $cab }
    return $cab
}

# Lista numerada; devolve o painel e os círculos, para a janela de etapas recolorir
function New-Passos($passos, $corPasso) {
    $lista = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
        ColumnCount = 2; AutoSize = $true; Margin = New-Object System.Windows.Forms.Padding 0, 2, 0, 8
    }
    [void]$lista.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Absolute', 36))
    [void]$lista.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'AutoSize'))
    $circulos = @(); $rotulos = @()
    for ($i = 0; $i -lt $passos.Count; $i++) {
        $n = New-Circulo ([string]($i + 1)) $corPasso $(if ($corPasso -eq $Cor.Borda) { $Cor.Tinta } else { $Cor.SobreMarca }) 24 9.5
        $n.Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 8
        $r = New-Texto $passos[$i] (New-Fonte 10) $Cor.Tinta ($Largura - 90)
        $r.Margin = New-Object System.Windows.Forms.Padding 2, 3, 0, 8
        $lista.Controls.Add($n, 0, $i); $lista.Controls.Add($r, 1, $i)
        $circulos += $n; $rotulos += $r
    }
    return @{ Painel = $lista; Circulos = $circulos; Rotulos = $rotulos }
}

function New-Base($tipo, $titulo, $janela) {
    $form = New-Object System.Windows.Forms.Form -Property @{
        Text = $janela; FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false
        StartPosition = 'CenterScreen'; TopMost = $true; BackColor = $Cor.Fundo; Font = New-Fonte 10
        AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; ShowIcon = $false
    }
    Set-Tema $form
    $grade = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
        ColumnCount = 1; AutoSize = $true; Dock = 'Fill'; Margin = New-Object System.Windows.Forms.Padding 0; Padding = New-Object System.Windows.Forms.Padding 0
        MinimumSize = New-Object System.Drawing.Size $Largura, 0; MaximumSize = New-Object System.Drawing.Size $Largura, 0
    }
    $grade.Controls.Add((New-Cabecalho $tipo $titulo))
    $corpo = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{
        FlowDirection = 'TopDown'; WrapContents = $false; AutoSize = $true; Dock = 'Fill'; Margin = New-Object System.Windows.Forms.Padding 0
        Padding = New-Object System.Windows.Forms.Padding 24, 18, 24, 6
    }
    $grade.Controls.Add($corpo)
    $rodape = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{
        FlowDirection = 'RightToLeft'; AutoSize = $true; Dock = 'Fill'; BackColor = $Cor.Rodape; Margin = New-Object System.Windows.Forms.Padding 0
        Padding = New-Object System.Windows.Forms.Padding 16, 12, 16, 12
    }
    $grade.Controls.Add($rodape)
    $form.Controls.Add($grade)
    return @{ Form = $form; Corpo = $corpo; Rodape = $rodape }
}

function Show-Mensagem {
    param(
        [string]$Titulo, [string]$Texto = '', [ValidateSet('info', 'pergunta', 'sucesso', 'aviso', 'erro')][string]$Tipo = 'info',
        [string[]]$Passos = @(), [string[]]$Botoes = @('OK'), [string]$Nota = '', [string]$Janela = 'TechHub'
    )
    $b = New-Base $Tipo $Titulo $Janela
    foreach ($paragrafo in ($Texto -split "`n`n")) { if ($paragrafo.Trim()) { $b.Corpo.Controls.Add((New-Texto $paragrafo.Trim())) } }
    if ($Passos.Count) { $b.Corpo.Controls.Add((New-Passos $Passos $Cor[$Tipo]).Painel) }
    if ($Nota) { $b.Corpo.Controls.Add((New-Texto $Nota (New-Fonte 9) $Cor.Suave)) }

    $script:_escolha = $null
    # RightToLeft: o primeiro adicionado fica na direita, que é o lugar do botão principal
    for ($i = 0; $i -lt $Botoes.Count; $i++) {
        $bt = New-Botao $Botoes[$i] ($i -eq 0) $Cor[$Tipo]
        $bt.Tag = $Botoes[$i]
        $bt.Add_Click({ param($s) $script:_escolha = $s.Tag; $s.FindForm().Close() })
        $b.Rodape.Controls.Add($bt)
        if ($i -eq 0) { $b.Form.AcceptButton = $bt }
    }
    Set-Escala $b.Form
    if ($env:CMC_CAPTURA) {
        $b.Form.Show(); [System.Windows.Forms.Application]::DoEvents()
        $bmp = New-Object System.Drawing.Bitmap $b.Form.Width, $b.Form.Height
        $b.Form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle 0, 0, $b.Form.Width, $b.Form.Height))
        $bmp.Save($env:CMC_CAPTURA, [System.Drawing.Imaging.ImageFormat]::Png); $b.Form.Close()
        return $Botoes[0]
    }
    [void]$b.Form.ShowDialog()
    return $script:_escolha
}

# Janela de acompanhamento sem botão de fechar; a etapa atual fica destacada
function New-JanelaEtapas {
    param([string]$Titulo, [string[]]$Etapas, [string]$Janela = 'TechHub', [string]$Botao = 'Cancelar')
    $b = New-Base 'progresso' $Titulo $Janela
    $b.Form.ControlBox = $false; $b.Form.ShowInTaskbar = $true; $b.Form.StartPosition = 'Manual'
    $passos = New-Passos $Etapas $Cor.Borda
    $b.Corpo.Controls.Add($passos.Painel)
    $status = New-Texto '' (New-Fonte 10 'Bold') $Cor.MarcaTexto
    $b.Corpo.Controls.Add($status)
    $bt = New-Botao $Botao $false $Cor.Marca
    $b.Rodape.Controls.Add($bt)
    $obj = [pscustomobject]@{ Form = $b.Form; Botao = $bt; Status = $status; Passos = $passos; Corpo = $b.Corpo; Rodape = $b.Rodape }
    $obj | Add-Member ScriptMethod Etapa {
        param($atual)
        for ($i = 0; $i -lt $this.Passos.Circulos.Count; $i++) {
            $c = $this.Passos.Circulos[$i]
            if ($i -lt $atual) { $c.Tag.Frente = $script:Cor.SobreMarca; $c.Tag.Fundo = $script:Cor.sucesso; $c.Tag.Texto = [string][char]0x2713 }
            elseif ($i -eq $atual) { $c.Tag.Frente = $script:Cor.SobreMarca; $c.Tag.Fundo = $script:Cor.Marca; $c.Tag.Texto = [string]($i + 1) }
            else { $c.Tag.Frente = $script:Cor.Tinta; $c.Tag.Fundo = $script:Cor.Borda; $c.Tag.Texto = [string]($i + 1) }
            $c.Invalidate()
            $this.Passos.Rotulos[$i].Font = New-Fonte 10 $(if ($i -eq $atual) { 'Bold' } else { 'Regular' })
            $this.Passos.Rotulos[$i].ForeColor = if ($i -gt $atual) { $script:Cor.Suave } else { $script:Cor.Tinta }
        }
    }
    $obj | Add-Member ScriptMethod Texto { param($t) $this.Status.Text = $t }
    return $obj
}
