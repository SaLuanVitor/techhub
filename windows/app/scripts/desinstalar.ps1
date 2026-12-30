# Remove o TechHub: atalhos das contas, atalhos do gerenciador,
# tarefas agendadas e a pasta da ferramenta.
#
# Ficam o Claude Desktop e as pastas Claude-<Nome> em %APPDATA%, com o login
# e as conversas de cada conta. Reinstalar e salvar a mesma lista as reaproveita.

param([string]$Pasta_ = '')

# Um script não apaga a pasta de onde roda: copia-se para o TEMP e continua de lá
if (-not $Pasta_) {
    $tmp = Join-Path $env:TEMP 'claude-multiconta-desinstalar'
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Copy-Item (Join-Path $PSScriptRoot '*.ps1') $tmp -Force
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\conhost.exe') -ArgumentList @(
        '--headless', "`"$ps`"", '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', "`"$(Join-Path $tmp 'desinstalar.ps1')`"", '-Pasta_', "`"$(Split-Path $PSScriptRoot -Parent)`"")
    exit 0
}

. (Join-Path $PSScriptRoot 'comum.ps1')
if (-not $env:CMC_SEM_JANELA) { Start-Sleep -Seconds 2 }   # deixa a janela do gerenciador fechar

$shell = New-Object -ComObject WScript.Shell
$removidos = 0
foreach ($dir in $Desktop, $MenuIniciar, $Programas) {
    Get-ChildItem $dir -Filter '*.lnk' -EA SilentlyContinue | ForEach-Object {
        $lnk = $shell.CreateShortcut($_.FullName)
        if (Test-AtalhoNosso $lnk.Description) { Remove-Item $_.FullName; $removidos++ }
    }
}
if ((Test-Path $MenuIniciar) -and -not (Get-ChildItem $MenuIniciar)) { Remove-Item $MenuIniciar }
# A tarefa é do Windows, não da pasta: nos testes (CMC_SEM_TAREFA) ela é a da instalação real
if (-not $env:CMC_SEM_TAREFA) {
    foreach ($t in $NomeTarefa, $NomeTarefaManter, $NomeAntigo) { Unregister-ScheduledTask -TaskName $t -Confirm:$false -EA SilentlyContinue }
}
Remove-Item $Pasta_ -Recurse -Force -EA SilentlyContinue

$msg = "$removidos atalho(s) removido(s), junto com as tarefas agendadas e a pasta da ferramenta."
if (Test-Path $Pasta_) { $msg += "`n`nNão consegui apagar a pasta $Pasta_. Feche o que estiver usando e apague à mão." }
$msg += "`n`nO login e as conversas de cada conta continuam em $RaizPerfis\Claude-<Nome>."
if ($env:CMC_SEM_JANELA) { Write-Output $msg } else {
    . (Join-Path $PSScriptRoot 'ui.ps1')
    Show-Mensagem -Tipo $(if (Test-Path $Pasta_) { 'aviso' } else { 'sucesso' }) -Titulo 'TechHub desinstalado' -Texto $msg | Out-Null
}
