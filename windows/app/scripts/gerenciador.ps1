# Cadastro de contas do TechHub: incluir, editar e remover contas de
# qualquer plataforma, importar e exportar a lista em JSON, entrar com Google e
# trazer conversas (Claude). Toda mudança é gravada e aplicada na hora.

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')
. (Join-Path $PSScriptRoot 'atualizacao.ps1')
. (Join-Path $PSScriptRoot 'conversas.ps1')

# Pastas Claude-* em %APPDATA% que não são perfis de conta
$NaoSaoPerfis = @('NativeHost', 'Data', '3p')
function Get-PerfisExistentes {
    Get-ChildItem $RaizPerfis -Directory -Filter 'Claude-*' -EA SilentlyContinue |
        Where-Object { $NaoSaoPerfis -notcontains $_.Name.Substring(7) -and (Test-Path (Join-Path $_.FullName 'Local State')) } |
        ForEach-Object { $_.Name.Substring(7) }
}

function Perguntar($titulo, $texto, $sim = 'Sim', $nao = 'Cancelar', $tipo = 'pergunta') {
    return (Show-Mensagem -Tipo $tipo -Titulo $titulo -Texto $texto -Botoes @($sim, $nao)) -eq $sim
}
function Avisar($titulo, $texto = '', $tipo = 'info') { Show-Mensagem -Tipo $tipo -Titulo $titulo -Texto $texto | Out-Null }

# --- Formulário de uma conta (incluir ou editar) ---
function Show-FormConta($conta, $todas) {
    $editar = [bool]$conta
    $b = New-Base 'pergunta' $(if ($editar) { "Editar $(Get-TituloConta $conta)" } else { 'Incluir conta' }) 'TechHub'
    $b.Form.TopMost = $false
    $campos = New-Object System.Windows.Forms.TableLayoutPanel -Property @{ ColumnCount = 2; AutoSize = $true; Margin = New-Object System.Windows.Forms.Padding 0 }
    [void]$campos.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Absolute', 110))
    [void]$campos.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Absolute', 330))
    function Rotulo($t) { New-Object System.Windows.Forms.Label -Property @{ Text = $t; AutoSize = $true; Margin = New-Object System.Windows.Forms.Padding 0, 9, 8, 0; ForeColor = $Cor.Tinta } }
    $cbPlat = New-Object System.Windows.Forms.ComboBox -Property @{ DropDownStyle = 'DropDownList'; Width = 320; Margin = New-Object System.Windows.Forms.Padding 0, 4, 0, 4 }
    $ids = @($Plataformas.Keys)
    foreach ($id in $ids) { [void]$cbPlat.Items.Add($(if (Get-ExePlataforma $id) { $Plataformas[$id].Rotulo } else { "$($Plataformas[$id].Rotulo) (não instalado)" })) }
    $cbPlat.SelectedIndex = [Math]::Max(0, [array]::IndexOf($ids, $(if ($editar) { $conta.Plataforma } else { 'claude' })))
    $tbNome = New-Object System.Windows.Forms.TextBox -Property @{ Width = 320; Text = $(if ($editar) { $conta.Nome } else { '' }); Margin = New-Object System.Windows.Forms.Padding 0, 4, 0, 4 }
    $tbEmail = New-Object System.Windows.Forms.TextBox -Property @{ Width = 320; Text = $(if ($editar) { $conta.Email } else { '' }); Margin = New-Object System.Windows.Forms.Padding 0, 4, 0, 4 }
    $campos.Controls.Add((Rotulo 'Plataforma'), 0, 0); $campos.Controls.Add($cbPlat, 1, 0)
    $campos.Controls.Add((Rotulo 'Nome'), 0, 1);       $campos.Controls.Add($tbNome, 1, 1)
    $campos.Controls.Add((Rotulo 'E-mail'), 0, 2);     $campos.Controls.Add($tbEmail, 1, 2)
    $b.Corpo.Controls.Add($campos)
    $chkManter = New-Object System.Windows.Forms.CheckBox -Property @{
        Text = 'Manter aberta: reabrir quando uma atualização ou o reinício do Windows a fechar'; ForeColor = $Cor.Tinta
        AutoSize = $true; MaximumSize = New-Object System.Drawing.Size 440, 0; Margin = New-Object System.Windows.Forms.Padding 2, 6, 0, 10
        Checked = [bool]($editar -and $conta.ManterAberta); Visible = ($ids[$cbPlat.SelectedIndex] -eq 'claude')
    }
    $cbPlat.Add_SelectedIndexChanged({ $chkManter.Visible = ($ids[$cbPlat.SelectedIndex] -eq 'claude') })
    $b.Corpo.Controls.Add($chkManter)
    $nota = New-Texto 'O nome identifica a conta na janela de escolha, por exemplo Trabalho ou Pessoal. No Codex, nome e e-mail podem ficar em branco: a ferramenta faz o login numa janela só da conta e preenche os dois com o e-mail que entrar. No Claude, o e-mail é preenchido sozinho depois do login.' (New-Fonte 9) $Cor.Suave
    $b.Corpo.Controls.Add($nota)
    $erro = New-Texto '' (New-Fonte 9.5 'Bold') $Cor.TextoErro
    $b.Corpo.Controls.Add($erro)
    if ($editar) { $cbPlat.Enabled = $false; $tbNome.Enabled = $false }   # trocar o nome mudaria a pasta e o login

    $script:_resultado = $null
    $ok = New-Botao $(if ($editar) { 'Salvar' } else { 'Incluir' }) $true $Cor.Marca
    $cancelar = New-Botao 'Cancelar' $false $Cor.Marca
    $b.Rodape.Controls.Add($ok); $b.Rodape.Controls.Add($cancelar)
    $b.Form.AcceptButton = $ok; $b.Form.CancelButton = $cancelar
    $cancelar.Add_Click({ $b.Form.Close() })
    $ok.Add_Click({
        $plat = $ids[$cbPlat.SelectedIndex]
        $nome = Format-NomeConta $tbNome.Text; $email = $tbEmail.Text.Trim()
        $novo = $false
        if (-not $nome -and $plat -eq 'codex' -and -not $editar) { $nome = "Nova conta $(Get-Date -Format 'HHmmss')"; $novo = $true }   # o nome vem do e-mail do login
        if (-not $nome) { $erro.Text = 'Escreva um nome: letras, números, espaço, ponto, hífen ou sublinhado.'; return }
        if ($email -and -not (Test-Email $email)) { $erro.Text = "$email não parece um e-mail."; return }
        if (-not $editar -and ($todas | Where-Object { $_.Plataforma -eq $plat -and $_.Nome -ieq $nome })) { $erro.Text = "Já existe a conta $nome em $($Plataformas[$plat].Rotulo)."; return }
        $script:_resultado = [pscustomobject]@{ Plataforma = $plat; Nome = $nome; Email = $email; Novo = $novo; ManterAberta = ($plat -eq 'claude' -and $chkManter.Checked) }
        $b.Form.Close()
    })
    $b.Form.StartPosition = 'CenterParent'
    Set-Escala $b.Form
    [void]$b.Form.ShowDialog($form)
    return $script:_resultado
}

# --- Copiar conversas de uma conta do Claude para outra ---
# Devolve {Destino, Conversas} ou $null
function Show-CopiarConversas($origem, $destinos, $conversas) {
    $b = New-Base 'pergunta' "Copiar conversas de $($origem.Nome)" 'TechHub'
    $b.Form.TopMost = $false
    $b.Corpo.Controls.Add((New-Texto 'Escolha as conversas do Claude Code e a conta que vai recebê-las. É uma cópia: elas continuam também na conta de origem.'))
    $linha = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{ AutoSize = $true; WrapContents = $false; Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 8 }
    $linha.Controls.Add((New-Object System.Windows.Forms.Label -Property @{ Text = 'Copiar para'; AutoSize = $true; ForeColor = $Cor.Tinta; Margin = New-Object System.Windows.Forms.Padding 0, 6, 10, 0 }))
    $cb = New-Object System.Windows.Forms.ComboBox -Property @{ DropDownStyle = 'DropDownList'; Width = 320; AccessibleName = 'Conta que recebe as conversas' }
    foreach ($d in $destinos) { [void]$cb.Items.Add($(if ($d.Email) { "$($d.Nome) ($($d.Email))" } else { $d.Nome })) }
    $cb.SelectedIndex = 0
    $linha.Controls.Add($cb); $b.Corpo.Controls.Add($linha)
    $lista = New-Object System.Windows.Forms.CheckedListBox -Property @{
        Width = $Largura - 52; Height = 260; CheckOnClick = $true; IntegralHeight = $false; BorderStyle = 'FixedSingle'; HorizontalScrollbar = $true
        BackColor = $Cor.Campo; ForeColor = $Cor.Tinta; AccessibleName = 'Conversas'; Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 6
    }
    foreach ($c in $conversas) { [void]$lista.Items.Add(("{0:dd/MM/yyyy}  {1}{2}{3}" -f $c.Quando, $c.Titulo, $(if ($c.Projeto) { "  [$($c.Projeto)]" }), $(if ($c.Arquivada) { '  (arquivada)' }))) }
    $b.Corpo.Controls.Add($lista)
    $todas = New-Object System.Windows.Forms.CheckBox -Property @{ Text = "Marcar todas ($($conversas.Count))"; AutoSize = $true; ForeColor = $Cor.Tinta; Margin = New-Object System.Windows.Forms.Padding 2, 0, 0, 10 }
    $todas.Add_Click({ for ($i = 0; $i -lt $lista.Items.Count; $i++) { $lista.SetItemChecked($i, $todas.Checked) } })
    $b.Corpo.Controls.Add($todas)
    $script:_copia = $null
    $ok = New-Botao 'Copiar' $true $Cor.Marca; $cancelar = New-Botao 'Cancelar' $false $Cor.Marca
    $b.Rodape.Controls.Add($ok); $b.Rodape.Controls.Add($cancelar); $b.Form.CancelButton = $cancelar
    $ok.Enabled = $false
    $lista.Add_ItemCheck({ param($s, $e) $ok.Enabled = ($lista.CheckedItems.Count + $(if ($e.NewValue -eq 'Checked') { 1 } else { -1 })) -gt 0 })
    $cancelar.Add_Click({ $b.Form.Close() })
    $ok.Add_Click({
        $script:_copia = [pscustomobject]@{ Destino = $destinos[$cb.SelectedIndex]; Conversas = @($lista.CheckedIndices | ForEach-Object { $conversas[$_] }) }
        $b.Form.Close()
    })
    $b.Form.StartPosition = 'CenterParent'
    Set-Escala $b.Form
    if ($env:CMC_CAPTURA_COPIA) {
        $lista.SetItemChecked(0, $true); $b.Form.Show(); [System.Windows.Forms.Application]::DoEvents()
        $bmp = New-Object System.Drawing.Bitmap $b.Form.Width, $b.Form.Height
        $b.Form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle 0, 0, $b.Form.Width, $b.Form.Height))
        $bmp.Save($env:CMC_CAPTURA_COPIA, [System.Drawing.Imaging.ImageFormat]::Png); $b.Form.Close()
        return $null
    }
    [void]$b.Form.ShowDialog($form)
    return $script:_copia
}

# --- Janela ---
$form = New-Object System.Windows.Forms.Form -Property @{
    Text = "TechHub $Versao"; Size = New-Object System.Drawing.Size 980, 600
    StartPosition = 'CenterScreen'; MinimumSize = New-Object System.Drawing.Size 860, 480
    Font = New-Fonte 10; BackColor = $Cor.Fundo
}
Set-Tema $form
$iconeApp = $IconeTechHub
if (Test-Path $iconeApp) { try { $form.Icon = New-Object System.Drawing.Icon $iconeApp } catch { } }

# Topo: título e resumo à esquerda, Incluir conta à direita. O resumo quebra a
# linha conforme a largura da janela, em vez de ser cortado.
$topo = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
    Dock = 'Top'; AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; BackColor = $Cor.Marca; ColumnCount = 2; RowCount = 3
    Padding = New-Object System.Windows.Forms.Padding 22, 14, 22, 14
}
[void]$topo.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Percent', 100))
[void]$topo.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'AutoSize'))
$btVoltar = New-Object System.Windows.Forms.Button -Property @{
    Text = "$([char]0x2190) Voltar para a escolha de contas"; AccessibleName = 'Voltar para a escolha de contas'; AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; FlatStyle = 'Flat'; Cursor = 'Hand'
    Font = New-Fonte 9.5; BackColor = 'Transparent'; ForeColor = $Cor.SobreMarca; Margin = New-Object System.Windows.Forms.Padding 0, 0, 0, 6
}
$btVoltar.FlatAppearance.BorderSize = 0; $btVoltar.FlatAppearance.MouseOverBackColor = $Cor.Marca
Add-Faixa $topo
$titulo = New-Object System.Windows.Forms.Label -Property @{ Text = 'Suas contas'; Font = New-Fonte 15 'Bold'; BackColor = 'Transparent'; ForeColor = $Cor.SobreMarca; AutoSize = $true; Margin = New-Object System.Windows.Forms.Padding 0 }
$resumo = New-Object System.Windows.Forms.Label -Property @{
    Text = 'Claude, Codex, Antigravity, VS Code, Cursor, Windsurf e ChatGPT, várias contas de cada. O atalho TechHub mostra estas contas para você escolher qual abrir.'
    Font = New-Fonte 9.5; BackColor = 'Transparent'; ForeColor = $Cor.SobreMarca; AutoSize = $true; Margin = New-Object System.Windows.Forms.Padding 1, 6, 0, 0
}
$btIncluir = New-Botao 'Incluir conta' $true $Cor.Marca
$btIncluir.BackColor = [System.Drawing.Color]::White; $btIncluir.ForeColor = $Cor.SobreMarca
$btIncluir.Anchor = 'Right'; $btIncluir.Margin = New-Object System.Windows.Forms.Padding 16, 0, 0, 0
$topo.Controls.Add($btVoltar, 0, 0); $topo.Controls.Add($titulo, 0, 1); $topo.Controls.Add($resumo, 0, 2); $topo.Controls.Add($btIncluir, 1, 0); $topo.SetRowSpan($btIncluir, 3)
function Set-LarguraResumo { $resumo.MaximumSize = New-Object System.Drawing.Size ([Math]::Max(200, $form.ClientSize.Width - $btIncluir.Width - (Get-Px 90))), 0 }
$form.Add_Resize({ Set-LarguraResumo })

$grade = New-Object System.Windows.Forms.DataGridView -Property @{
    Dock = 'Fill'; AllowUserToAddRows = $false; AllowUserToDeleteRows = $false; ReadOnly = $true; AllowUserToResizeRows = $false
    RowHeadersVisible = $false; AutoSizeColumnsMode = 'Fill'; SelectionMode = 'FullRowSelect'; MultiSelect = $false
    BackgroundColor = $Cor.Fundo; BorderStyle = 'None'; CellBorderStyle = 'SingleHorizontal'; GridColor = $Cor.Borda
    EnableHeadersVisualStyles = $false; ColumnHeadersBorderStyle = 'None'; ColumnHeadersHeight = 36; ColumnHeadersHeightSizeMode = 'DisableResizing'
}
$grade.RowTemplate.Height = 34
$grade.ColumnHeadersDefaultCellStyle.BackColor = $Cor.Rodape
$grade.ColumnHeadersDefaultCellStyle.ForeColor = $Cor.Suave
$grade.ColumnHeadersDefaultCellStyle.Font = New-Fonte 9.5 'Bold'
$grade.ColumnHeadersDefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding 10, 0, 0, 0
$grade.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding 10, 0, 0, 0
$grade.DefaultCellStyle.SelectionBackColor = $Cor.MarcaClara
$grade.DefaultCellStyle.SelectionForeColor = $Cor.Tinta
$grade.DefaultCellStyle.ForeColor = $Cor.Tinta
foreach ($col in @(@('Plataforma', 'Plataforma', 14, 90), @('Nome', 'Nome', 20, 110), @('Email', 'E-mail', 36, 170), @('Situacao', 'Situação', 30, 170))) {
    [void]$grade.Columns.Add($col[0], $col[1]); $grade.Columns[$col[0]].FillWeight = $col[2]; $grade.Columns[$col[0]].MinimumWidth = $col[3]
}
$grade.Add_CellFormatting({
    param($s, $e)
    if ($e.ColumnIndex -eq 3 -and $e.Value) {
        $v = "$($e.Value)"
        $e.CellStyle.ForeColor = if ($v -like 'com login*') { $Cor.TextoSucesso } elseif ($v -like 'sem login*' -or $v -like 'app não*') { $Cor.TextoAviso } else { $Cor.Suave }
        $e.CellStyle.SelectionForeColor = $e.CellStyle.ForeColor
    }
})

# Rodapé: em cima, os botões do que se faz com a conta selecionada (quebram a
# linha quando falta largura); embaixo, a opção de atalhos e uma linha com o
# resumo da lista à esquerda e os links do que se faz com a lista à direita.
$rodape = New-Object System.Windows.Forms.TableLayoutPanel -Property @{
    Dock = 'Bottom'; AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; BackColor = $Cor.Rodape; ColumnCount = 2; RowCount = 4
    Padding = New-Object System.Windows.Forms.Padding 14, 12, 14, 10
}
[void]$rodape.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'Percent', 100))
[void]$rodape.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle 'AutoSize'))
$daConta = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{ AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; WrapContents = $true; Dock = 'Fill'; Margin = New-Object System.Windows.Forms.Padding 0 }
function Novo-Botao($texto, $principal = $false) { $b = New-Botao $texto $principal $Cor.Marca; $b.Margin = New-Object System.Windows.Forms.Padding 0, 0, 8, 8; $daConta.Controls.Add($b); return $b }
$btAbrir   = Novo-Botao 'Abrir conta' $true
$btGoogle  = Novo-Botao 'Fazer login'
$btTrazer  = Novo-Botao 'Trazer conversas'
$btCopiar  = Novo-Botao 'Copiar conversas'
$btEditar  = Novo-Botao 'Editar'
$btRemover = Novo-Botao 'Remover'
$daLista = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{ AutoSize = $true; AutoSizeMode = 'GrowAndShrink'; WrapContents = $false; Anchor = 'Right'; Margin = New-Object System.Windows.Forms.Padding 12, 2, 0, 0 }
function Novo-Link($texto, $corLink = $Cor.MarcaTexto) {
    $l = New-Object System.Windows.Forms.LinkLabel -Property @{
        Text = $texto; AutoSize = $true; LinkColor = $corLink; ActiveLinkColor = $corLink; VisitedLinkColor = $corLink
        LinkBehavior = 'HoverUnderline'; Font = New-Fonte 9.5; Margin = New-Object System.Windows.Forms.Padding 14, 0, 0, 0
    }
    $daLista.Controls.Add($l); return $l
}
$btImportar = Novo-Link 'Importar lista'
$btExportar = Novo-Link 'Exportar lista'
$btPasta    = Novo-Link 'Abrir pasta'
$btDiag     = Novo-Link 'Diagnóstico'
$btAtualizar = Novo-Link 'Procurar atualização'
$btSair     = Novo-Link 'Desinstalar' $Cor.Suave
$opcaoPorConta = Join-Path $Estado 'atalhos-por-conta'
$chkPorConta = New-Object System.Windows.Forms.CheckBox -Property @{
    Text = 'Criar também um atalho para cada conta (além do atalho TechHub)'; AutoSize = $true
    Checked = (Test-Path $opcaoPorConta); ForeColor = $Cor.Tinta; Margin = New-Object System.Windows.Forms.Padding 2, 2, 0, 2
}
$chkSozinho = New-Object System.Windows.Forms.CheckBox -Property @{
    Text = 'Instalar sozinho as atualizações do TechHub'; AutoSize = $true
    Checked = (Test-Path $ArqAutomatica); ForeColor = $Cor.Tinta; Margin = New-Object System.Windows.Forms.Padding 2, 0, 0, 6
}
function Set-Novidade($v) { if ($v) { $btAtualizar.Text = "Atualizar para $v"; $btAtualizar.Font = New-Fonte 9.5 'Bold' } }
Set-Novidade (Read-Atualizacao)
$status = New-Object System.Windows.Forms.Label -Property @{ AutoSize = $true; ForeColor = $Cor.Suave; Font = New-Fonte 9; Anchor = 'Left'; Margin = New-Object System.Windows.Forms.Padding 2, 2, 0, 0 }
$rodape.Controls.Add($daConta, 0, 0); $rodape.SetColumnSpan($daConta, 2)
$rodape.Controls.Add($chkPorConta, 0, 1); $rodape.SetColumnSpan($chkPorConta, 2)
$rodape.Controls.Add($chkSozinho, 0, 2); $rodape.SetColumnSpan($chkSozinho, 2)
$rodape.Controls.Add($status, 0, 3); $rodape.Controls.Add($daLista, 1, 3)
$form.Controls.AddRange(@($grade, $rodape, $topo))

$dica = New-Object System.Windows.Forms.ToolTip
$dica.SetToolTip($btGoogle, 'Claude: login pelo Google que chega à conta certa. Codex: login numa janela de navegador só desta conta, que nunca reaproveita outra conta.')
$dica.SetToolTip($btTrazer, 'Copia para a conta do Claude selecionada as conversas que ela tem no Claude aberto sem atalho.')
$dica.SetToolTip($btCopiar, 'Copia conversas do Claude Code da conta selecionada para outra conta do Claude, à sua escolha.')
$dica.SetToolTip($btDiag, 'Abre um texto com o que ajuda a entender um defeito, sem nome de usuário, e-mail nem nome das contas.')
$dica.SetToolTip($chkSozinho, 'Ligada, a versão nova é baixada, conferida e instalada sem perguntar. Desligada, o TechHub só avisa.')
$dica.SetToolTip($btExportar, 'Grava a lista (plataforma, nome e e-mail) num arquivo JSON. Nenhum login vai junto.')
$dica.SetToolTip($status, "A lista fica em $ArqContasJson")
$dica.SetToolTip($btImportar, 'Junta à lista as contas de um arquivo JSON exportado por esta ferramenta.')

# --- Lista e situação ---
# A lista aparece na hora, com nome e e-mail. A situação (aberta, login) é medida
# em segundo plano a cada 3 s, com uma consulta única de processos, e entra na
# grade sem travar a janela nem apagar as linhas.
$script:Contas = @(); $script:Situacoes = @{}; $script:marcaLista = $null; $script:versaoVista = -1
$script:Sinc = [hashtable]::Synchronized(@{ Contas = @(); Resultado = @{}; Versao = 0; Agora = $false; Parar = $false; Sincronizar = $true; Erro = ''; Novidade = $null })
function Get-Chave($c) { "$($c.Plataforma)|$($c.Nome)" }
function Get-MarcaLista { if (Test-Path $ArqContasJson) { (Get-Item $ArqContasJson).LastWriteTimeUtc.Ticks } else { 0 } }

function Carregar($selecionar = $null) {
    $atual = Conta-Atual -Silencioso
    $selChave = if ($selecionar) { $selecionar } elseif ($atual) { Get-Chave $atual } else { $null }
    $script:marcaLista = Get-MarcaLista
    $script:Contas = @(Read-Contas)
    $grade.Rows.Clear()
    $linhaSel = 0
    for ($i = 0; $i -lt $script:Contas.Count; $i++) {
        $c = $script:Contas[$i]
        $sit = $script:Situacoes[(Get-Chave $c)]; if (-not $sit) { $sit = 'conferindo' }
        [void]$grade.Rows.Add((Get-Plataforma $c.Plataforma).Rotulo, $c.Nome, $c.Email, $sit)
        if ((Get-Chave $c) -eq $selChave) { $linhaSel = $i }
    }
    if ($grade.Rows.Count) { $grade.CurrentCell = $grade.Rows[$linhaSel].Cells[0] }
    $status.Text = "$($script:Contas.Count) conta(s) na lista"
    if ($script:ErrosContas.Count) { $status.Text += "  ·  aviso: $($script:ErrosContas[0])" }
    $script:Sinc.Contas = $script:Contas; $script:Sinc.Agora = $true
    Update-Botoes
}

# Põe na grade o que o segundo plano mediu, só nas células que mudaram
function Update-Situacoes {
    $r = $script:Sinc.Resultado
    for ($i = 0; $i -lt $script:Contas.Count -and $i -lt $grade.Rows.Count; $i++) {
        $k = Get-Chave $script:Contas[$i]
        if (-not $r.ContainsKey($k)) { continue }
        $script:Situacoes[$k] = $r[$k]
        if ("$($grade.Rows[$i].Cells['Situacao'].Value)" -ne $r[$k]) { $grade.Rows[$i].Cells['Situacao'].Value = $r[$k] }
    }
}

function Start-SegundoPlano {
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sinc', $script:Sinc)
    $rs.SessionStateProxy.SetVariable('Comum', (Join-Path $PSScriptRoot 'comum.ps1'))
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript({
        . $Comum
        while (-not $Sinc.Parar) {
            try {
                # Contas principais, e-mail do login e nome da conta nova: grava o contas.json, e a janela relê
                if ($Sinc.Sincronizar) { $Sinc.Sincronizar = $false; [void](Sync-Contas) }
                $contas = @($Sinc.Contas); $r = @{}
                Use-FotoProcessos { foreach ($c in $contas) { $r["$($c.Plataforma)|$($c.Nome)"] = Get-Situacao $c } }
                $Sinc.Resultado = $r; $Sinc.Versao++
            } catch { $Sinc.Erro = "$($_.Exception.Message)" }
            for ($i = 0; $i -lt 30 -and -not $Sinc.Parar -and -not $Sinc.Agora; $i++) { Start-Sleep -Milliseconds 100 }
            $Sinc.Agora = $false
        }
    })
    $script:SegundoPlano = @{ PS = $ps; Async = $ps.BeginInvoke() }
}

# configurar.ps1 (ícones, atalhos) leva alguns segundos: roda à parte, sem segurar a janela
function Start-Configurar {
    $cmd = Get-ComandoOculto 'configurar.ps1' '-Silencioso'
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
}

function Update-Botoes {
    $c = Conta-Atual -Silencioso
    $temConta = [bool]$c
    $btEditar.Enabled = $temConta; $btRemover.Enabled = $temConta; $btAbrir.Enabled = $temConta
    $ehClaude = $temConta -and $c.Plataforma -eq 'claude'
    # A conta principal do Claude é a do app sem perfil: login e conversas já são dela
    $btGoogle.Enabled = ($ehClaude -and -not $c.Principal) -or ($temConta -and $c.Plataforma -eq 'codex'); $btTrazer.Enabled = $ehClaude -and -not $c.Principal
    $btCopiar.Enabled = $ehClaude -and @($script:Contas | Where-Object { $_.Plataforma -eq 'claude' }).Count -gt 1
}

function Conta-Atual([switch]$Silencioso) {
    $r = $grade.CurrentRow
    if (-not $r -or $r.Index -ge $script:Contas.Count) { if (-not $Silencioso) { Avisar 'Selecione uma conta da lista' }; return $null }
    return $script:Contas[$r.Index]
}

function Save-Contas($contas, $mensagem = '', $selecionar = $null) {
    Write-Contas $contas
    Start-Configurar
    Carregar $selecionar
    if ($mensagem) { Avisar $mensagem '' 'sucesso' }
}

$grade.Add_SelectionChanged({ Update-Botoes })
$grade.Add_CellDoubleClick({ param($s, $e) if ($e.RowIndex -ge 0) { $btEditar.PerformClick() } })

# A janela de escolha fecha ao abrir esta; se outra já estiver aberta, ela só vem para a frente
$btVoltar.Add_Click({
    $cmd = Get-ComandoOculto 'escolher-conta.ps1'
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    $form.Close()
})

$btIncluir.Add_Click({
    $nova = Show-FormConta $null $script:Contas
    if (-not $nova) { return }
    $registro = [pscustomobject]@{ Plataforma = $nova.Plataforma; Nome = $nova.Nome; Email = $nova.Email; Principal = $false; Navegador = ''; ManterAberta = $nova.ManterAberta }
    if ($nova.Plataforma -eq 'codex') {
        # Codex: o login começa na hora; atalho e ícone vêm no fim dele (entrar-codex)
        Write-Contas (@($script:Contas) + $registro)
        $cmd = Get-ComandoOculto 'entrar-codex.ps1' ("-Nome `"$($nova.Nome)`"" + $(if ($nova.Novo) { ' -Novo' } else { '' }))
        Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
        Carregar (Get-Chave $registro)
        return
    }
    Save-Contas (@($script:Contas) + $registro) "Pronto: $(Get-TituloConta $nova) incluída" (Get-Chave $registro)
})

$btEditar.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $nova = Show-FormConta $c $script:Contas
    if ($nova) {
        $mesma = $nova.Plataforma -eq $c.Plataforma   # trocar a plataforma faz dela outra conta
        $nova = [pscustomobject]@{ Plataforma = $nova.Plataforma; Nome = $nova.Nome; Email = $nova.Email; Principal = ($mesma -and $c.Principal); Navegador = $(if ($mesma) { $c.Navegador } else { '' }); ManterAberta = $nova.ManterAberta }
        $lista = @($script:Contas | ForEach-Object { if ($_.Plataforma -eq $c.Plataforma -and $_.Nome -eq $c.Nome) { $nova } else { $_ } })
        Save-Contas $lista '' (Get-Chave $nova)
    }
})

$btRemover.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $texto = if ($c.Principal) { "É a conta do app aberto sem a ferramenta. O app continua como está; ela só deixa de aparecer aqui e não volta sozinha." }
        else { "O login e as conversas continuam no computador, em $(Get-PastaConta $c). Incluir de novo com o mesmo nome os reaproveita." }
    if (Perguntar "Tirar $(Get-TituloConta $c) da lista?" $texto 'Tirar da lista') {
        if ($c.Principal) { New-Item -ItemType Directory -Force -Path $Estado | Out-Null; Add-Content (Join-Path $Estado 'principais-ignoradas') $c.Plataforma }
        Save-Contas @($script:Contas | Where-Object { -not ($_.Plataforma -eq $c.Plataforma -and $_.Nome -eq $c.Nome) })
    }
})

$btAbrir.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $cmd = Get-ComandoOculto 'abrir-conta.ps1' "-Nome `"$($c.Nome)`" -Plataforma $($c.Plataforma)"
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
})

$btGoogle.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $script = if ($c.Plataforma -eq 'codex') { 'entrar-codex.ps1' } else { 'entrar-google.ps1' }
    $cmd = Get-ComandoOculto $script "-Nome `"$($c.Nome)`""
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
})

$btTrazer.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $nome = $c.Nome
    $trazer = Get-ConversasParaTrazer $nome
    if (-not $trazer.Uuid) { Avisar "Faça o login em $nome primeiro" 'É o login que diz quais conversas são desta conta. Depois do primeiro login, tente de novo.'; return }
    if ($trazer.Itens.Count -eq 0) { Avisar 'Nada a trazer' "O Claude sem perfil não tem conversas desta conta que faltem em $nome." 'sucesso'; return }
    $aberta = Get-ProcessoConta $nome
    $texto = "O Claude sem perfil tem $($trazer.Conversas) conversa(s) desta conta que não estão em $nome.`n`nÉ uma cópia: nada sai do Claude sem perfil, e nada que já existe em $nome é substituído."
    if ($aberta) { $texto += "`n`nA conta $nome está aberta e será fechada antes da cópia, para não regravar a lista por cima." }
    if (-not (Perguntar 'Trazer as conversas desta conta?' $texto 'Trazer conversas')) { return }
    Stop-Processos $aberta
    $registro = Copy-ConversasParaConta $nome $trazer.Itens
    Carregar
    Avisar "$($trazer.Conversas) conversa(s) trazida(s) para $nome" "Abra a conta para vê-las.`n`nA lista do que foi copiado está em $registro" 'sucesso'
})

$btCopiar.Add_Click({
    $c = Conta-Atual; if (-not $c) { return }
    $form.Cursor = 'WaitCursor'; try { $conversas = @(Get-ConversasClaude $c) } finally { $form.Cursor = 'Default' }
    if (-not $conversas.Count) { Avisar "Nenhuma conversa em $($c.Nome)" 'A conta não tem conversas do Claude Code neste computador, ou ainda não tem login.'; return }
    $destinos = @($script:Contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Nome -ne $c.Nome })
    $escolha = Show-CopiarConversas $c $destinos $conversas
    if (-not $escolha) { return }
    $para = Get-DestinoConversas $escolha.Destino
    if (-not $para.Pasta) { Avisar "$($escolha.Destino.Nome) ainda não pode receber conversas" $para.Motivo 'aviso'; return }
    $aberta = Get-ProcessoDaConta $escolha.Destino
    if ($aberta) {
        if (-not (Perguntar "Fechar $($escolha.Destino.Nome) para copiar?" 'A conta está aberta. Aberta, ela regrava a lista de conversas por cima da cópia. O que estiver rodando nela é interrompido.' 'Fechar e copiar' 'Cancelar' 'aviso')) { return }
        Stop-Processos $aberta
    }
    $novas = 0; foreach ($v in $escolha.Conversas) { if (Copy-ConversaPara $v $para) { $novas++ } }
    $jaTinha = $escolha.Conversas.Count - $novas
    Avisar "$novas conversa(s) copiada(s) para $($escolha.Destino.Nome)" ("Abra a conta para vê-las." + $(if ($jaTinha) { "`n`nJá estavam lá e não foram alteradas: $jaTinha." })) 'sucesso'
})

$btDiag.Add_Click({ $cmd = Get-ComandoOculto 'diagnostico.ps1'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden })
$btAtualizar.Add_Click({ $cmd = Get-ComandoOculto 'atualizar.ps1'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden })
$chkSozinho.Add_Click({
    if ($chkSozinho.Checked) { Set-Content $ArqAutomatica (Get-Date -Format 'o') } else { Remove-Item $ArqAutomatica -EA SilentlyContinue }
})

$btExportar.Add_Click({
    if (-not $script:Contas.Count) { Avisar 'Nada a exportar' 'A lista está vazia.'; return }
    $d = New-Object System.Windows.Forms.SaveFileDialog -Property @{ Filter = 'Lista de contas (*.json)|*.json'; FileName = 'contas-multiconta.json'; InitialDirectory = [Environment]::GetFolderPath('MyDocuments') }
    if ($d.ShowDialog($form) -ne 'OK') { return }
    Export-Contas $script:Contas $d.FileName
    Avisar "$($script:Contas.Count) conta(s) exportada(s)" "Arquivo: $($d.FileName)`n`nVão só plataforma, nome e e-mail. Nenhum login, token ou conversa sai no arquivo." 'sucesso'
})

$btImportar.Add_Click({
    $d = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Filter = 'Lista de contas (*.json)|*.json|Todos os arquivos (*.*)|*.*'; InitialDirectory = [Environment]::GetFolderPath('MyDocuments') }
    if ($d.ShowDialog($form) -ne 'OK') { return }
    try { $r = Import-Contas $d.FileName $script:Contas }
    catch { Avisar 'Não deu para ler o arquivo' "Ele precisa ser um JSON com a lista de contas, como o que o botão Exportar lista grava.`n`n$($_.Exception.Message)" 'aviso'; return }
    if ($r.Novas -eq 0) { Avisar 'Nenhuma conta nova' ("$($r.Repetidas) conta(s) do arquivo já estavam na lista." + $(if ($r.Erros) { "`n`n" + ($r.Erros -join "`n") } else { '' })) 'info'; return }
    $texto = "$($r.Novas) conta(s) nova(s) incluída(s)." + $(if ($r.Repetidas) { " $($r.Repetidas) já estavam na lista." } else { '' }) + $(if ($r.Erros) { "`n`nIgnorado:`n" + ($r.Erros -join "`n") } else { '' })
    Write-Contas $r.Contas
    Start-Configurar
    Carregar
    Avisar 'Lista importada' $texto 'sucesso'
})

$chkPorConta.Add_Click({
    if ($chkPorConta.Checked) { Set-Content $opcaoPorConta (Get-Date -Format 'o') } else { Remove-Item $opcaoPorConta -EA SilentlyContinue }
    Start-Configurar
})

$btPasta.Add_Click({ Start-Process explorer.exe $Pasta })

$btSair.Add_Click({
    if (-not (Perguntar 'Desinstalar o TechHub?' ("Saem os atalhos, a tarefa agendada e esta ferramenta.`n`n" +
            "Ficam os aplicativos, o login e as conversas de cada conta.") 'Desinstalar' 'Cancelar' 'aviso')) { return }
    $cmd = Get-ComandoOculto 'desinstalar.ps1'
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden
    $form.Close()
})

Repair-PastaPadrao

# Primeira abertura sem lista: propõe os perfis do Claude que já existem neste computador
if (-not (Test-Path $ArqContasJson) -and -not (Test-Path $ArqContas)) {
    $achados = @(Get-PerfisExistentes)
    if ($achados.Count -and (Perguntar 'Perfis do Claude encontrados' "Este computador já tem $($achados.Count) perfil(is) do Claude: $($achados -join ', ').`n`nIncluí-los na lista? O login e as conversas deles são reaproveitados." 'Incluir')) {
        Write-Contas @($achados | ForEach-Object { [pscustomobject]@{ Plataforma = 'claude'; Nome = $_; Email = '' } })
        & (Join-Path $Scripts 'configurar.ps1') -Silencioso
    }
}

Set-Escala $form
Carregar
Set-LarguraResumo
Start-SegundoPlano
if (-not $env:CMC_CAPTURA) { Start-ConsultaAtualizacao $script:Sinc }

# A cada meio segundo: a lista mudou por fora (um login terminou em outra janela)?
# O segundo plano trouxe situação nova?
$relogio = New-Object System.Windows.Forms.Timer -Property @{ Interval = 500 }
$relogio.Add_Tick({
    if ($script:Sinc.Novidade) { Set-Novidade $script:Sinc.Novidade; $script:Sinc.Novidade = $null }
    if ((Get-MarcaLista) -ne $script:marcaLista) { Carregar }
    if ($script:Sinc.Versao -ne $script:versaoVista) { $script:versaoVista = $script:Sinc.Versao; Update-Situacoes }
})
$relogio.Start()
$form.Add_FormClosing({ $script:Sinc.Parar = $true; $relogio.Stop() })

if ($env:CMC_CAPTURA) {
    if ($env:CMC_CAPTURA_LARGURA) { $form.Width = Get-Px ([int]$env:CMC_CAPTURA_LARGURA) }
    $form.Show()
    for ($i = 0; $i -lt 100 -and $script:Sinc.Versao -lt 1; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
    if ((Get-MarcaLista) -ne $script:marcaLista) { Carregar }
    Update-Situacoes; [System.Windows.Forms.Application]::DoEvents()
    $bmp = New-Object System.Drawing.Bitmap $form.Width, $form.Height
    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle 0, 0, $form.Width, $form.Height))
    $bmp.Save($env:CMC_CAPTURA, [System.Drawing.Imaging.ImageFormat]::Png); $form.Close()
    return
}
[void]$form.ShowDialog()
$script:Sinc.Parar = $true
