# Junta num texto o que ajuda a entender um defeito, sem dados pessoais: nome de usuário, nome
# do computador, e-mails, identificadores e nomes das contas saem antes de gravar.
#
#   diagnostico.ps1             grava registros\diagnostico.txt e abre no Bloco de Notas
#   diagnostico.ps1 -SemJanela  só grava e escreve o texto na saída

param([switch]$SemJanela)

. (Join-Path $PSScriptRoot 'comum.ps1')

# Troca cada dado pessoal por um rótulo. Os nomes maiores primeiro, para um não cortar o outro
function Hide-Dados([string]$texto, $contas) {
    foreach ($par in @(@($env:USERPROFILE, '%USERPROFILE%'), @($env:LOCALAPPDATA, '%LOCALAPPDATA%'))) {
        if ($par[0]) { $texto = [regex]::Replace($texto, [regex]::Escape($par[0]), $par[1].Replace('$', '$$'), 'IgnoreCase') }
    }
    $texto = [regex]::Replace($texto, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '<e-mail>')
    $texto = [regex]::Replace($texto, '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', '<id>')
    $n = 0
    $nomes = @(foreach ($c in $contas) { $n++; [pscustomobject]@{ De = $c.Nome; Para = "<conta $n>" } })
    $nomes += [pscustomobject]@{ De = $env:USERNAME; Para = '<usuário>' }, [pscustomobject]@{ De = $env:COMPUTERNAME; Para = '<computador>' }
    foreach ($p in $nomes | Where-Object De | Sort-Object { $_.De.Length } -Descending) {
        $texto = [regex]::Replace($texto, "(?<![\p{L}\p{N}])$([regex]::Escape($p.De))(?![\p{L}\p{N}])", $p.Para, 'IgnoreCase')
    }
    return $texto
}

$contas = @(Read-Contas)
$t = New-Object Collections.Generic.List[string]
$t.Add("TechHub $Versao, diagnóstico de $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
$t.Add('Sem nome de usuário, e-mail, nome de conta, login ou conversa. Leia antes de enviar.')
$t.Add('')
$t.Add("Windows: $([Environment]::OSVersion.Version)   PowerShell: $($PSVersionTable.PSVersion)")
$t.Add("Claude: $(Get-VersaoClaude)")
$t.Add("Instalado em: $Pasta")
foreach ($id in $Plataformas.Keys) { $t.Add(("  {0,-16} {1}" -f $Plataformas[$id].Rotulo, $(if (Get-ExePlataforma $id) { 'instalado' } else { 'não instalado' }))) }
$t.Add(''); $t.Add("Contas na lista: $($contas.Count)")
Use-FotoProcessos { foreach ($c in $contas) { $t.Add("  $(Get-TituloConta $c): $(Get-Situacao $c)") } }
foreach ($e in $script:ErrosContas) { $t.Add("  aviso: $e") }
$t.Add(''); $t.Add('Opções ligadas: ' + (@('atalhos-por-conta', 'atualizar-sozinho' | Where-Object { Test-Path (Join-Path $Estado $_) }) -join ', '))
if (-not $env:CMC_SEM_TAREFA) {
    foreach ($nome in $NomeTarefa, $NomeTarefaManter) {
        $i = Get-ScheduledTask -TaskName $nome -EA SilentlyContinue | Get-ScheduledTaskInfo -EA SilentlyContinue
        $t.Add("Tarefa '$nome': " + $(if ($i) { "última vez $($i.LastRunTime), resultado $($i.LastTaskResult)" } else { 'não existe' }))
    }
}
foreach ($a in 'configurar.log', 'atualizacao.log') {
    $arq = Join-Path $Registros $a
    if (Test-Path $arq) { $t.Add(''); $t.Add("Fim de ${a}:"); foreach ($l in Get-Content $arq -Tail 60 -Encoding UTF8) { $t.Add("  $l") } }
}
$texto = Hide-Dados ($t -join "`r`n") $contas
New-Item -ItemType Directory -Force -Path $Registros | Out-Null
$saida = Join-Path $Registros 'diagnostico.txt'
[IO.File]::WriteAllText($saida, $texto, (New-Object Text.UTF8Encoding $true))
if ($SemJanela) { $texto } else { Start-Process notepad.exe -ArgumentList "`"$saida`"" }
