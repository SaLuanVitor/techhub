# Procura e instala uma versão nova do TechHub.
#
#   atualizar.ps1              com janela: procura agora, pergunta e instala
#   atualizar.ps1 -Silencioso  sem janela: no máximo uma consulta por dia, e instala só se a
#                              pessoa ligou "Instalar sozinho as atualizações do TechHub"

param([switch]$Silencioso)

. (Join-Path $PSScriptRoot 'comum.ps1')
. (Join-Path $PSScriptRoot 'atualizacao.ps1')
New-Item -ItemType Directory -Force -Path $Registros, $Estado | Out-Null

if ($Silencioso) {
    if (-not (Test-Path $ArqAutomatica)) { exit 0 }
    try { $nova = Find-Atualizacao } catch { Write-LogAtualizacao "consulta falhou: $($_.Exception.Message)"; exit 1 }
    if ($nova -and -not (Install-Atualizacao $nova).Ok) { exit 1 }
    exit 0
}

. (Join-Path $PSScriptRoot 'ui.ps1')
function Open-TechHub { $cmd = Get-ComandoOculto 'escolher-conta.ps1'; Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Args -WindowStyle Hidden }

try { $nova = Find-Atualizacao -Agora }
catch {
    Write-LogAtualizacao "consulta falhou: $($_.Exception.Message)"
    [void](Show-Mensagem -Tipo aviso -Titulo 'Não deu para procurar a atualização' -Texto "Confira a internet e tente de novo.`n`n$($_.Exception.Message)" -Botoes @('Fechar'))
    exit 1
}
if (-not $nova) { [void](Show-Mensagem -Tipo sucesso -Titulo 'O TechHub está atualizado' -Texto "A versão instalada, $Versao, é a mais recente." -Botoes @('Fechar')); exit 0 }

while ($true) {
    $r = Show-Mensagem -Tipo pergunta -Titulo "TechHub $nova disponível" -Botoes @('Atualizar agora', 'Ver o que mudou', 'Depois') `
        -Texto "Você tem a versão $Versao.`n`nA lista de contas, os logins e as conversas ficam como estão, e nenhum aplicativo aberto é fechado. Se a instalação falhar, a versão atual volta."
    if ($r -ne 'Ver o que mudou') { break }
    Start-Process (Get-PaginaRelease $nova)
}
if ($r -ne 'Atualizar agora') { exit 0 }

$j = New-JanelaEtapas -Titulo "Atualizando para $nova" -Etapas @('Baixando o pacote', 'Conferindo o pacote', 'Instalando')
$j.Rodape.Visible = $false; $j.Form.StartPosition = 'CenterScreen'
Set-Escala $j.Form
$j.Form.Show()
$res = Install-Atualizacao $nova { param($n) $j.Etapa($n); [System.Windows.Forms.Application]::DoEvents() }
$j.Form.Close()
if (-not $res.Ok) { [void](Show-Mensagem -Tipo erro -Titulo 'O TechHub não foi atualizado' -Texto $res.Motivo -Botoes @('Fechar')); exit 1 }
if ((Show-Mensagem -Tipo sucesso -Titulo "TechHub atualizado para $nova" -Botoes @('Abrir o TechHub', 'Fechar')) -eq 'Abrir o TechHub') { Open-TechHub }
