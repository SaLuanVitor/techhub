# Funções comuns do TechHub. Carregado com ". comum.ps1".
#
# Os testes trocam os destinos pelas variáveis CMC_APPDATA, CMC_DESKTOP e
# CMC_PROGRAMS, para rodar numa pasta temporária sem mexer na máquina.

$Versao      = '1.2.0'
$Scripts     = $PSScriptRoot                          # scripts\
$Pasta       = Split-Path $PSScriptRoot -Parent        # raiz da ferramenta
$Recursos    = Join-Path $Pasta 'recursos'             # imagens fixas
$Registros   = Join-Path $Pasta 'registros'            # o que a ferramenta fez
$Estado      = Join-Path $Pasta 'estado'               # marcas internas, pasta oculta
$ArqContas   = Join-Path $Pasta 'contas.txt'
$PastaIcone  = Join-Path $Pasta 'icones'
$IconeTechHub = Join-Path $Recursos 'icone-techhub.ico'
$MarcaAtalho = 'TechHub'          # vai na descrição de todo atalho criado aqui
$NomeTarefa  = 'TechHub'
$NomeTarefaManter = 'TechHub manter abertas'   # só existe com alguma conta marcada em "Manter aberta"
# Até a 1.0.0 a ferramenta se chamava Claude Multiconta: atalhos e tarefa com esse
# nome são desta ferramenta e saem na atualização e na desinstalação
$NomeAntigo  = 'Claude Multiconta'
function Test-AtalhoNosso([string]$descricao) { ($descricao -like "$MarcaAtalho*") -or ($descricao -like "$NomeAntigo*") }

$RaizPerfis  = if ($env:CMC_APPDATA)  { $env:CMC_APPDATA }  else { $env:APPDATA }
$Desktop     = if ($env:CMC_DESKTOP)  { $env:CMC_DESKTOP }  else { [Environment]::GetFolderPath('Desktop') }
$Programas   = if ($env:CMC_PROGRAMS) { $env:CMC_PROGRAMS } else { [Environment]::GetFolderPath('Programs') }
$MenuIniciar = Join-Path $Programas 'Claude Contas'

$Conhost     = Join-Path $env:SystemRoot 'System32\conhost.exe'
$PowerShell  = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

# Comando que roda um script desta pasta sem abrir janela de console
function Get-ComandoOculto($script, $argumentos = '') {
    return @{
        Exe  = $Conhost
        Args = "--headless `"$PowerShell`" -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Scripts $script)`" $argumentos".Trim()
    }
}

# Instalação da Microsoft Store primeiro; depois o instalador clássico do site.
# O caminho da Store muda a cada versão, por isso é lido a cada chamada.
# Pacote mais novo da Store com esse nome. Consultar a Store leva meio segundo;
# a resposta vale por um minuto (o caminho muda quando o app se atualiza)
$script:PacotesStore = @{}
function Get-PacoteStore($nome) {
    $m = $script:PacotesStore[$nome]
    if ($m -and ((Get-Date) - $m.Em).TotalSeconds -lt 60 -and (-not $m.Pkg -or (Test-Path $m.Pkg.InstallLocation))) { return $m.Pkg }
    $pkg = Get-AppxPackage -Name $nome -EA SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
    $script:PacotesStore[$nome] = @{ Em = (Get-Date); Pkg = $pkg }
    return $pkg
}

# Versão para a qual a Store está levando o Claude agora, pelo evento 855 dos últimos 10 minutos
function Get-VersaoDestinoClaude {
    if ($env:CMC_APPDATA) { return $env:CMC_CLAUDE_INDO_PARA }
    $ev = Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-AppXDeploymentServer/Operational'; Id = 855; StartTime = (Get-Date).AddMinutes(-10) } -EA SilentlyContinue |
        Where-Object { $_.Message -match 'Claude_\S+ is updating to Claude_([0-9.]+)_' } | Select-Object -First 1
    if ($ev -and $ev.Message -match 'Claude_\S+ is updating to Claude_([0-9.]+)_') { return $Matches[1] }
}

function Get-ClaudeExe {
    $pkg = Get-PacoteStore Claude
    if ($pkg) {
        $exe = Join-Path $pkg.InstallLocation 'app\claude.exe'
        if (Test-Path $exe) { return $exe }
    }
    $classico = Join-Path $env:LOCALAPPDATA 'AnthropicClaude'
    $app = Get-ChildItem $classico -Directory -Filter 'app-*' -EA SilentlyContinue |
        Sort-Object { try { [version]($_.Name.Substring(4)) } catch { [version]'0.0' } } -Descending |
        Where-Object { Test-Path (Join-Path $_.FullName 'claude.exe') } | Select-Object -First 1
    if ($app) { return (Join-Path $app.FullName 'claude.exe') }
    return $null
}

function Get-VersaoClaude {
    if ($env:CMC_VERSAO_CLAUDE) { return $env:CMC_VERSAO_CLAUDE }   # só nos testes
    $pkg = Get-PacoteStore Claude
    if ($pkg) { return "$($pkg.Version) (Microsoft Store)" }
    $exe = Get-ClaudeExe
    if ($exe) { return "$((Get-Item $exe).VersionInfo.ProductVersion) (instalador do site)" }
    return $null
}

# Pasta passada ao Claude em --user-data-dir. É também a que aparece ao usuário.
function Get-PastaPerfil($nome) { Join-Path $RaizPerfis "Claude-$nome" }

# Onde os dados da conta estão de fato. O Claude da Microsoft Store roda com
# o sistema de arquivos virtualizado: o que ele grava em %APPDATA%\Claude-<Nome>
# vai para ...\Packages\<pacote>\LocalCache\Roaming\Claude-<Nome>, e a pasta de
# %APPDATA% fica vazia para quem olha de fora, como os atalhos. Medido em 02/12.
function Get-PastaVirtual($caminho) {
    if ($env:CMC_APPDATA) { return $null }
    $pkg = Get-PacoteStore Claude
    if (-not $pkg) { return $null }
    $cache = Join-Path $env:LOCALAPPDATA "Packages\$($pkg.PackageFamilyName)\LocalCache"
    foreach ($par in @(@($env:APPDATA, 'Roaming'), @($env:LOCALAPPDATA, 'Local'))) {
        if ($caminho.StartsWith($par[0] + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return Join-Path (Join-Path $cache $par[1]) $caminho.Substring($par[0].Length + 1)
        }
    }
    return $null
}
function Get-PastaDadosPerfil($nome) {
    $perfil = Get-PastaPerfil $nome
    $virtual = Get-PastaVirtual $perfil
    if ($virtual -and (Test-Path $virtual)) { return $virtual }
    return $perfil
}

# Nome que vira pasta e atalho: letras, números, espaço, ponto, hífen e sublinhado
function Format-NomeConta($nome) { return ("$nome" -replace '[^\p{L}\p{N} _.-]', '').Trim().TrimEnd('.') }

function Test-Email($email) { return $email -match '^[^@\s]+@[^@\s]+\.[^@\s]+$' }

# --- Plataformas ---
# Cada aplicativo separa contas de um jeito. Os derivados do Electron aceitam
# --user-data-dir; o Codex guarda o login em CODEX_HOME, fora da pasta do app,
# então precisa dos dois. Só o Claude tem o login conferido pela ferramenta e o
# truque do login pelo Google; nos outros, a situação do login fica em branco.
# O app do ChatGPT (da Store ou não) fixa a pasta de dados por código e abre uma
# instância só (medido em 03/12, no app.asar), então o ChatGPT entra como app web:
# chatgpt.com numa janela própria do Edge, com uma pasta de dados por conta.
$Plataformas = [ordered]@{
    'claude'          = @{ Rotulo = 'Claude';          Tipo = 'claude' }
    'codex'           = @{ Rotulo = 'Codex';           Tipo = 'codex';    Pacote = 'OpenAI.Codex'; ExeNoPacote = 'app\ChatGPT.exe' }
    'chatgpt'         = @{ Rotulo = 'ChatGPT';         Tipo = 'web';      Url = 'https://chatgpt.com'; IconePacote = 'OpenAI.ChatGPT-Desktop'; IconeExe = 'app\ChatGPT Classic.exe' }
    'antigravity'     = @{ Rotulo = 'Antigravity';     Tipo = 'vscode';   Exes = @('%LOCALAPPDATA%\Programs\Antigravity\Antigravity.exe') }
    'antigravity-ide' = @{ Rotulo = 'Antigravity IDE'; Tipo = 'vscode';   Exes = @('%LOCALAPPDATA%\Programs\Antigravity IDE\Antigravity IDE.exe') }
    'cursor'          = @{ Rotulo = 'Cursor';          Tipo = 'vscode';   Exes = @('%LOCALAPPDATA%\Programs\cursor\Cursor.exe', '%ProgramFiles%\cursor\Cursor.exe'); Comando = 'cursor' }
    'vscode'          = @{ Rotulo = 'VS Code';         Tipo = 'vscode';   Exes = @('%LOCALAPPDATA%\Programs\Microsoft VS Code\Code.exe', '%ProgramFiles%\Microsoft VS Code\Code.exe'); Comando = 'code' }
    'windsurf'        = @{ Rotulo = 'Windsurf';        Tipo = 'vscode';   Exes = @('%LOCALAPPDATA%\Programs\Windsurf\Windsurf.exe'); Comando = 'windsurf' }
}

function Get-Plataforma($id) { if ($id -and $Plataformas.Contains($id)) { return $Plataformas[$id] } return $Plataformas['claude'] }

# Executável de uma plataforma, procurado a cada chamada (o caminho da Store muda a cada versão)
function Get-ExePlataforma($id) {
    if ($env:CMC_EXE_FALSO) { return $env:CMC_EXE_FALSO }
    $p = Get-Plataforma $id
    if ($p.Tipo -eq 'claude') { return Get-ClaudeExe }
    if ($p.Tipo -eq 'web') { return (Get-NavegadorUsuario).Exe }
    if ($p.Pacote) {
        $pkg = Get-PacoteStore $p.Pacote
        if ($pkg) { $exe = Join-Path $pkg.InstallLocation $p.ExeNoPacote; if (Test-Path $exe) { return $exe } }
    }
    foreach ($e in @($p.Exes)) { if ($e) { $x = [Environment]::ExpandEnvironmentVariables($e); if (Test-Path $x) { return $x } } }
    if ($p.Comando) {
        $c = Get-Command $p.Comando -EA SilentlyContinue | Select-Object -First 1
        if ($c -and $c.Source -like '*.exe') { return $c.Source }
        if ($c) {   # code.cmd fica em <instalação>\bin; o executável, uma pasta acima
            $exe = Get-ChildItem (Split-Path (Split-Path $c.Source)) -Filter '*.exe' -EA SilentlyContinue |
                Where-Object { $_.Name -notmatch 'unins|update|crash' } | Select-Object -First 1
            if ($exe) { return $exe.FullName }
        }
    }
    return $null
}

$RaizMulti = if ($env:CMC_APPDATA) { Join-Path $env:CMC_APPDATA 'Multiconta' } else { Join-Path $env:LOCALAPPDATA 'Multiconta' }

# --- Conta "principal": o app do jeito que abre sem a ferramenta, na pasta padrão ---
# É a conta que a pessoa já usa no Claude normal ou no Codex de sempre. A
# ferramenta a descobre sozinha (Sync-Contas) e a abre sem separar nada.
function Get-CodexHomePrincipal {
    if ($env:CMC_CODEX_PRINCIPAL) { return $env:CMC_CODEX_PRINCIPAL }
    if ($env:CODEX_HOME) { return $env:CODEX_HOME }
    return Join-Path $env:USERPROFILE '.codex'
}

# Pasta de dados da conta. O Claude mantém o lugar de sempre (%APPDATA%\Claude-<Nome>).
# Pasta de conta que pode ser apagada: só a de uma conta com nome, fora das principais, dentro
# da pasta da plataforma dela e sem login gravado. Qualquer outra coisa devolve $null.
function Get-PastaApagavel($conta) {
    if (-not $conta -or $conta.Principal -or -not $conta.Plataforma -or -not "$($conta.Nome)".Trim()) { return $null }
    if ($conta.Nome -match '[\\/]|^\.+$') { return $null }
    $pasta = Get-PastaConta $conta
    $mae = $(if ($conta.Plataforma -eq 'claude') { $RaizPerfis } else { Join-Path $RaizMulti $conta.Plataforma })
    if (-not $pasta -or (Split-Path $pasta -Parent) -ne $mae) { return $null }
    if (Get-ChildItem $pasta -Recurse -File -Filter 'auth.json' -EA SilentlyContinue | Select-Object -First 1) { return $null }
    return $pasta
}

function Get-PastaConta($conta) {
    if ($conta.Principal) {
        switch ($conta.Plataforma) { 'claude' { return Get-PastaPadrao } 'codex' { return Get-CodexHomePrincipal } default { return $null } }
    }
    if ($conta.Plataforma -eq 'claude' -or -not $conta.Plataforma) { return Get-PastaPerfil $conta.Nome }
    return Join-Path $RaizMulti "$($conta.Plataforma)\$($conta.Nome)"
}

# Nome do atalho e do bloco: "Claude Trabalho", "Codex Pessoal"
function Get-TituloConta($conta) { return "$((Get-Plataforma $conta.Plataforma).Rotulo) $($conta.Nome)" }

function Get-IconeConta($conta) {
    if ($conta.Plataforma -eq 'claude' -and -not $conta.Principal) { return Join-Path $PastaIcone "$($conta.Nome).ico" }
    return Join-Path $PastaIcone "$($conta.Plataforma)-$($conta.Nome).ico"
}

# Argumentos e variáveis de ambiente que separam a conta. A principal não separa nada.
function Get-AberturaConta($conta) {
    $pasta = Get-PastaConta $conta
    if ($conta.Principal) { return @{ Dados = $null; Ambiente = @{}; CodexHome = $(if ($conta.Plataforma -eq 'codex') { $pasta } else { $null }) } }
    switch ((Get-Plataforma $conta.Plataforma).Tipo) {
        'codex' { return @{ Dados = (Join-Path $pasta 'app'); Ambiente = @{ CODEX_HOME = (Join-Path $pasta 'codex') }; CodexHome = (Join-Path $pasta 'codex') } }
        default { return @{ Dados = $pasta; Ambiente = @{}; CodexHome = $null } }
    }
}

# --- Navegador: o que a pessoa está usando, senão o padrão do Windows ---
$Navegadores = [ordered]@{
    'chrome'  = @{ Exe = 'chrome.exe';  Tipo = 'chromium'; ProgId = 'ChromeHTML' }
    'edge'    = @{ Exe = 'msedge.exe';  Tipo = 'chromium'; ProgId = 'MSEdgeHTM' }
    'brave'   = @{ Exe = 'brave.exe';   Tipo = 'chromium'; ProgId = 'BraveHTML' }
    'vivaldi' = @{ Exe = 'vivaldi.exe'; Tipo = 'chromium'; ProgId = 'VivaldiHTM' }
    'opera'   = @{ Exe = 'opera.exe';   Tipo = 'chromium'; ProgId = 'OperaStable' }
    'firefox' = @{ Exe = 'firefox.exe'; Tipo = 'firefox';  ProgId = 'FirefoxURL' }
}

# Caminho do executável de um navegador: o registro App Paths, que todo instalador preenche
function Resolve-Navegador($id) {
    if (-not $id -or -not $Navegadores.Contains($id)) { return $null }
    $n = $Navegadores[$id]
    foreach ($raiz in 'HKCU:', 'HKLM:', 'HKLM:\SOFTWARE\WOW6432Node') {
        $k = "$raiz\Software\Microsoft\Windows\CurrentVersion\App Paths\$($n.Exe)" -replace '\\SOFTWARE\\WOW6432Node\\Software', '\SOFTWARE\WOW6432Node'
        $v = (Get-ItemProperty $k -EA SilentlyContinue).'(default)'
        if ($v) { $v = $v.Trim('"'); if (Test-Path $v) { return [pscustomobject]@{ Id = $id; Exe = $v; Tipo = $n.Tipo } } }
    }
    $p = Get-Process ($n.Exe -replace '\.exe$') -EA SilentlyContinue | Where-Object { $_.Path } | Select-Object -First 1
    if ($p) { return [pscustomobject]@{ Id = $id; Exe = $p.Path; Tipo = $n.Tipo } }
    if ($id -eq 'edge') { $e = Get-Navegador; if ($e) { return [pscustomobject]@{ Id = 'edge'; Exe = $e; Tipo = 'chromium' } } }
    return $null
}

# 1. o navegador com a janela mais recente na tela; 2. o padrão do Windows; 3. o Edge
function Get-NavegadorUsuario {
    $falso = if ($env:CMC_NAVEGADOR_FALSO) { $env:CMC_NAVEGADOR_FALSO } else { $env:CMC_EXE_FALSO }   # testes
    if ($falso) { return [pscustomobject]@{ Id = 'chrome'; Exe = $falso; Tipo = 'chromium' } }
    if (-not ('OrdemJanelas' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class OrdemJanelas {
  delegate bool Cb(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(Cb cb, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
  public static uint[] Processos() { var r = new List<uint>();
    EnumWindows((h, p) => { if (IsWindowVisible(h) && GetWindowTextLength(h) > 0) { uint pid; GetWindowThreadProcessId(h, out pid); if (!r.Contains(pid)) r.Add(pid); } return true; }, IntPtr.Zero);
    return r.ToArray(); }
}
"@
    }
    $porExe = @{}; foreach ($k in $Navegadores.Keys) { $porExe[$Navegadores[$k].Exe] = $k }
    foreach ($procId in [OrdemJanelas]::Processos()) {   # da janela de cima para a de baixo
        $p = Get-Process -Id $procId -EA SilentlyContinue
        if ($p -and $porExe.ContainsKey("$($p.ProcessName).exe")) { $n = Resolve-Navegador $porExe["$($p.ProcessName).exe"]; if ($n) { return $n } }
    }
    $progId = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -EA SilentlyContinue).ProgId
    foreach ($k in $Navegadores.Keys) { if ($progId -and $progId -like "$($Navegadores[$k].ProgId)*") { $n = Resolve-Navegador $k; if ($n) { return $n } } }
    return Resolve-Navegador 'edge'
}

function Get-NavegadorConta($conta) {
    if ($conta.Navegador) { $n = Resolve-Navegador $conta.Navegador; if ($n) { return $n } }
    return Get-NavegadorUsuario
}

# Abre uma janela do navegador com uma pasta só desta conta: nunca tem a sessão de outra
function Open-NavegadorIsolado($nav, $pasta, $url, [switch]$App) {
    New-Item -ItemType Directory -Force -Path $pasta | Out-Null
    if ($nav.Tipo -eq 'firefox') { $args_ = @('-profile', "`"$pasta`"", '-no-remote', '-new-instance', $url) }
    else {
        $args_ = @("--user-data-dir=`"$pasta`"", '--no-first-run', '--no-default-browser-check')
        $args_ += $(if ($App) { "--app=$url" } else { $url })
    }
    Start-Process -FilePath $nav.Exe -ArgumentList $args_
}

# Processos do Windows com esses nomes de executável. Cada consulta leva meio
# segundo; dentro de Use-FotoProcessos todas leem de uma consulta única
$script:FotoProcessos = $null
function Get-ProcessosWin([string[]]$nomes) {
    if ($null -ne $script:FotoProcessos) { return $script:FotoProcessos | Where-Object { $nomes -contains $_.Name } }
    $filtro = @($nomes | ForEach-Object { "Name='$($_ -replace "'", "''")'" }) -join ' OR '
    Get-CimInstance Win32_Process -Filter $filtro -EA SilentlyContinue
}
function Use-FotoProcessos([scriptblock]$bloco) {
    $script:FotoProcessos = @(Get-CimInstance Win32_Process -EA SilentlyContinue)
    try { & $bloco } finally { $script:FotoProcessos = $null }
}

# Situação de uma conta, como o cadastro mostra
function Get-Situacao($conta) {
    if (-not (Get-ExePlataforma $conta.Plataforma)) { return 'app não instalado' }
    $abertura = Get-EstadoAbertura $conta
    $extra = $(if ($conta.Principal) { ' · app padrão' } else { '' }) + $(if ($abertura) { " · $abertura" } else { '' }) + $(if ($conta.ManterAberta) { ' · manter aberta' } else { '' })
    $login = Test-LogadoConta $conta
    if ($null -eq $login) { return "pronta$extra" }
    if ($login) { return "com login$extra" } else { return "sem login$extra" }
}

# Processos de navegador abertos com esta pasta
function Get-ProcessoNavegador($pasta) {
    $esc = [regex]::Escape($pasta)
    Get-ProcessosWin @($Navegadores.Values | ForEach-Object { $_.Exe }) |
        Where-Object { $_.CommandLine -match "(--user-data-dir=|-profile )`"?$esc`"?(\s|$)" -and $_.CommandLine -notmatch '--type=|-contentproc' }
}

# Edge: vem com o Windows. Os dois lugares em que o instalador dele o põe.
function Get-Navegador {
    foreach ($e in '%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe', '%ProgramFiles%\Microsoft\Edge\Application\msedge.exe') {
        $x = [Environment]::ExpandEnvironmentVariables($e); if (Test-Path $x) { return $x }
    }
    return $null
}

# Traz para a frente a janela visível de um processo (o navegador, aberto de novo
# na mesma pasta, criaria outra janela em vez de mostrar a que já existe)
function Show-JanelaProcesso($processoId) {
    if (-not ('JanelaWin' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices; using System.Text;
public static class JanelaWin {
  delegate bool Cb(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(Cb cb, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static bool Mostrar(uint alvo) {
    IntPtr achada = IntPtr.Zero;
    EnumWindows((h, p) => { uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid == alvo && IsWindowVisible(h) && GetWindowTextLength(h) > 0) { achada = h; return false; } return true; }, IntPtr.Zero);
    if (achada == IntPtr.Zero) return false;
    if (IsIconic(achada)) ShowWindow(achada, 9);
    // O Windows só deixa trazer janela à frente a quem recebeu entrada por último;
    // um toque na tecla Alt libera a troca (técnica conhecida da API Win32)
    keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);
    BringWindowToTop(achada); SetForegroundWindow(achada);
    return true;   // a janela existe: abrir de novo criaria outra, mesmo que a troca de foco falhe
  }
  public static bool TemVisivel(uint alvo) {
    bool achou = false;
    EnumWindows((h, p) => { uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid == alvo && IsWindowVisible(h) && GetWindowTextLength(h) > 0) { achou = true; return false; } return true; }, IntPtr.Zero);
    return achou;
  }
}
"@
    }
    return [JanelaWin]::Mostrar([uint32]$processoId)
}

# O app pode seguir rodando sem janela (fechado para a bandeja): processo vivo
# não quer dizer conta à vista
function Test-JanelaVisivel($processoId) {
    if (-not ('JanelaWin' -as [type])) { [void](Show-JanelaProcesso 0) }
    return [JanelaWin]::TemVisivel([uint32]$processoId)
}

# 'aberta' (janela à vista), 'segundo plano' (processo sem janela) ou $null
function Get-EstadoAbertura($conta) {
    $ps = @(Get-ProcessoDaConta $conta)
    if (-not $ps) { return $null }
    foreach ($p in $ps) { if (Test-JanelaVisivel $p.ProcessId) { return 'aberta' } }
    return 'segundo plano'
}

function Start-Conta($conta, [string[]]$extras = @()) {
    $p = Get-Plataforma $conta.Plataforma
    $aberto = @(Get-ProcessoDaConta $conta) | Select-Object -First 1
    if ($p.Tipo -eq 'web') {
        if ($aberto -and (Show-JanelaProcesso $aberto.ProcessId)) { return $true }
        $nav = Get-NavegadorConta $conta
        if (-not $nav) { return $false }
        if (-not $conta.Navegador -and -not $env:CMC_NAVEGADOR_FALSO -and -not $env:CMC_EXE_FALSO) { Set-CampoConta $conta 'Navegador' $nav.Id }   # o login dela mora neste navegador
        Open-NavegadorIsolado $nav (Get-PastaConta $conta) $p.Url -App
        return $true
    }
    $exe = Get-ExePlataforma $conta.Plataforma
    if (-not $exe) { return $false }
    if ($conta.Principal) {   # como o app abre sem a ferramenta
        # Sem janela à vista (app na bandeja), abrir de novo faz o app mostrar a dele
        if ($aberto -and (Show-JanelaProcesso $aberto.ProcessId)) { return $true }
        Start-Process -FilePath $exe; return $true
    }
    $a = Get-AberturaConta $conta
    New-Item -ItemType Directory -Force -Path $a.Dados | Out-Null
    foreach ($k in $a.Ambiente.Keys) { New-Item -ItemType Directory -Force -Path $a.Ambiente[$k] | Out-Null; Set-Item "env:$k" $a.Ambiente[$k] }
    Start-Process -FilePath $exe -ArgumentList (@("--user-data-dir=`"$($a.Dados)`"") + $extras)
    foreach ($k in $a.Ambiente.Keys) { Remove-Item "env:$k" -EA SilentlyContinue }
    return $true
}

# Processo principal aberto com a pasta desta conta
function Get-ProcessoDaConta($conta) {
    $p = Get-Plataforma $conta.Plataforma
    if ($p.Tipo -eq 'web') { return Get-ProcessoNavegador (Get-PastaConta $conta) }
    $exe = Get-ExePlataforma $conta.Plataforma
    if (-not $exe) { return }
    $nomeExe = Split-Path $exe -Leaf
    $todos = Get-ProcessosWin $nomeExe | Where-Object { $_.CommandLine -notmatch '--type=' }
    if ($conta.Principal) {
        if ($conta.Plataforma -eq 'claude') { return Get-ProcessoSemPerfil }
        return $todos | Where-Object { $_.CommandLine -and $_.CommandLine -notmatch '--user-data-dir' }
    }
    $dados = [regex]::Escape((Get-AberturaConta $conta).Dados)
    $todos | Where-Object { $_.CommandLine -match "--user-data-dir=`"?$dados`"?(\s|$)" }
}

# --- Login do Claude, lido da pasta de dados e do log de uma instância ---
function Test-LogadoClaude($dados, $log) {
    $cfg = Join-Path $dados 'config.json'
    if (-not (Test-Path $cfg)) { return $false }
    try { $j = Get-Content $cfg -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $false }
    if ("$($j.'oauth:tokenCacheV2')".Length -le 100) { return $false }
    return ((Get-SinalLoginLog $log) -ne 'fora')
}

function Get-LogPrincipalClaude {
    $log = Join-Path $env:LOCALAPPDATA 'Claude\Logs\main.log'
    if ($env:CMC_APPDATA) { $log = Join-Path $env:CMC_APPDATA 'logs-Claude-principal\main.log' }
    @($log, (Get-PastaVirtual $log)) | Where-Object { $_ -and (Test-Path $_) } | Sort-Object { (Get-Item $_).LastWriteTime } -Descending | Select-Object -First 1
}

function Get-UuidClaude($dados) {
    $cfg = Join-Path $dados 'config.json'
    if (-not (Test-Path $cfg)) { return $null }
    try { return (Get-Content $cfg -Raw -Encoding UTF8 | ConvertFrom-Json).lastKnownAccountUuid } catch { return $null }
}

# $true, $false ou $null (a ferramenta não sabe ler o login desta plataforma)
function Test-LogadoConta($conta) {
    switch ((Get-Plataforma $conta.Plataforma).Tipo) {
        'claude' {
            if ($conta.Principal) { return [bool](Test-LogadoClaude (Get-PastaPadrao) (Get-LogPrincipalClaude)) }
            return [bool](Test-Logado $conta.Nome)
        }
        'codex' {
            $auth = Join-Path (Get-AberturaConta $conta).CodexHome 'auth.json'
            if (-not (Test-Path $auth)) { return $false }
            try { $j = Get-Content $auth -Raw | ConvertFrom-Json; return [bool]($j.tokens -or $j.OPENAI_API_KEY) } catch { return $false }
        }
        default { return $null }
    }
}

# --- E-mail da conta, lido do próprio login ---
# Codex: o e-mail está no id_token do arquivo de login do CODEX_HOME (só a parte
# pública do token é lida, e nada dele sai daqui além do e-mail).
# Claude: o claude.ai guarda o e-mail da conta no IndexedDB do perfil; o endereço
# que mais se repete ali é o da conta (medido em 02/12 nas três contas daqui).
# Outras plataformas: não há onde ler; o e-mail fica como o usuário escreveu.
function Get-EmailCodex($codexHome) {
    $arq = Join-Path $codexHome 'auth.json'
    if (-not (Test-Path $arq)) { return $null }
    try {
        $j = Get-Content $arq -Raw | ConvertFrom-Json
        $parte = "$($j.tokens.id_token)".Split('.')[1].Replace('-', '+').Replace('_', '/')
        while ($parte.Length % 4) { $parte += '=' }
        $email = ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($parte)) | ConvertFrom-Json).email
        if (Test-Email $email) { return $email }
    } catch { }
    return $null
}

function Get-EmailClaude($dados) {
    $base = Join-Path $dados 'IndexedDB'
    if (-not (Test-Path $base)) { return $null }
    $contagem = @{}
    Get-ChildItem $base -Recurse -File -EA SilentlyContinue | Where-Object { $_.Length -lt 20MB -and $_.FullName -match 'claude\.ai' } | ForEach-Object {
        try { $fs = [IO.File]::Open($_.FullName, 'Open', 'Read', 'ReadWrite,Delete'); $b = New-Object byte[] $fs.Length; [void]$fs.Read($b, 0, $b.Length); $fs.Close() } catch { return }
        foreach ($m in [regex]::Matches([Text.Encoding]::ASCII.GetString($b), '[A-Za-z0-9._%+-]{2,}@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}')) {
            $e = $m.Value.ToLower()
            if ($e -notmatch 'noreply|no-reply|example|anthropic\.com|sentry') { $contagem[$e] = 1 + [int]$contagem[$e] }
        }
    }
    $melhor = $contagem.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 2
    # Só vale quando um endereço domina: um que aparece uma vez pode ser citação numa conversa
    if ($melhor -and $melhor[0].Value -ge 5 -and (-not $melhor[1] -or $melhor[0].Value -ge 3 * $melhor[1].Value)) { return $melhor[0].Key }
    return $null
}

function Get-EmailConta($conta) {
    switch ((Get-Plataforma $conta.Plataforma).Tipo) {
        'codex'  { return Get-EmailCodex (Get-AberturaConta $conta).CodexHome }
        'claude' { return Get-EmailClaude $(if ($conta.Principal) { Get-PastaPadrao } else { Get-PastaDadosPerfil $conta.Nome }) }
        default  { return $null }
    }
}

# Grava um campo de uma conta no contas.json (usado ao lembrar o navegador do app web)
function Set-CampoConta($conta, $campo, $valor) {
    $contas = @(Read-Contas)
    foreach ($c in $contas) { if ($c.Plataforma -eq $conta.Plataforma -and $c.Nome -eq $conta.Nome) { $c.$campo = $valor } }
    Write-Contas $contas
    $conta.$campo = $valor
}

# Nome a partir do e-mail, sem repetir um que já existe na mesma plataforma
function Get-NomeDoEmail($email, $plataforma, $contas) {
    $base = Format-NomeConta (($email -split '@')[0]); if (-not $base) { $base = 'Conta' }
    $nome = $base; $n = 2
    while ($contas | Where-Object { $_.Plataforma -eq $plataforma -and $_.Nome -ieq $nome }) { $nome = "$base $n"; $n++ }
    return $nome
}

# --- A lista acompanha os logins, sem precisar de cadastro ---
# 1. Contas principais: o Claude normal e o Codex de sempre, se logados, entram na
#    lista; não entram se o mesmo login já está numa conta da lista, nem se a
#    pessoa a tirou de lá antes (estado\principais-ignoradas).
# 2. O e-mail do login vale: preenche o que falta e corrige o que mudou.
# 3. Conta criada sem nome ("Nova conta ...") passa a se chamar pelo e-mail.
# Devolve quantas mudanças fez.
function Sync-Contas {
    $contas = @(Read-Contas); $mudou = 0
    $ignoradas = @(Get-Content (Join-Path $Estado 'principais-ignoradas') -EA SilentlyContinue)

    if (-not ($contas | Where-Object { $_.Plataforma -eq 'claude' -and $_.Principal }) -and $ignoradas -notcontains 'claude') {
        $dados = Get-PastaPadrao
        if ((Test-Path $dados) -and (Test-LogadoClaude $dados (Get-LogPrincipalClaude))) {
            $uuid = Get-UuidClaude $dados
            $repetida = $uuid -and ($contas | Where-Object { $_.Plataforma -eq 'claude' -and -not $_.Principal -and (Get-UuidClaude (Get-PastaDadosPerfil $_.Nome)) -eq $uuid })
            if (-not $repetida) {
                $email = Get-EmailClaude $dados
                $nome = if ($email) { Get-NomeDoEmail $email 'claude' $contas } else { 'Principal' }
                $contas += [pscustomobject]@{ Plataforma = 'claude'; Nome = $nome; Email = "$email"; Principal = $true; Navegador = '' }; $mudou++
            }
        }
    }
    if (-not ($contas | Where-Object { $_.Plataforma -eq 'codex' -and $_.Principal }) -and $ignoradas -notcontains 'codex' -and (Get-ExePlataforma 'codex')) {
        $email = Get-EmailCodex (Get-CodexHomePrincipal)
        if ($email -and -not ($contas | Where-Object { $_.Plataforma -eq 'codex' -and $_.Email -eq $email })) {
            $contas += [pscustomobject]@{ Plataforma = 'codex'; Nome = (Get-NomeDoEmail $email 'codex' $contas); Email = $email; Principal = $true; Navegador = '' }; $mudou++
        }
    }

    # Ler o e-mail do Claude varre o IndexedDB (segundos por conta): só se relê
    # quando o arquivo de login da conta mudou desde a última leitura
    $arqVistos = Join-Path $Estado 'logins-lidos.json'
    $vistos = @{}
    try { (Get-Content $arqVistos -Raw -EA Stop | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $vistos[$_.Name] = $_.Value } } catch { }
    foreach ($c in $contas) {
        $chave = "$($c.Plataforma)|$($c.Nome)|$([int][bool]$c.Principal)"
        $marca = Get-MarcaLogin $c
        if (-not $marca -or ($vistos[$chave] -eq $marca -and $c.Nome -notlike 'Nova conta *')) { continue }
        $e = Get-EmailConta $c
        $vistos[$chave] = $marca
        if ($e -and $e -ne $c.Email) { $c.Email = $e; $mudou++ }
        if ($e -and $c.Plataforma -eq 'codex' -and -not $c.Principal -and $c.Nome -like 'Nova conta *' -and -not (Get-ProcessoDaConta $c)) {
            $novo = Get-NomeDoEmail $e 'codex' @($contas | Where-Object { $_ -ne $c })
            $de = Get-PastaConta $c
            if (Test-Path $de) { Rename-Item $de $novo -EA SilentlyContinue }
            if (-not (Test-Path $de)) { $c.Nome = $novo; $mudou++ }
        }
    }
    New-Item -ItemType Directory -Force -Path $Estado | Out-Null
    [IO.File]::WriteAllText($arqVistos, ($vistos | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    if ($mudou) { Write-Contas $contas }
    return $mudou
}

# Data do arquivo de login da conta; $null quando a plataforma não tem onde ler o e-mail
function Get-MarcaLogin($conta) {
    $arq = switch ((Get-Plataforma $conta.Plataforma).Tipo) {
        'claude' { Join-Path $(if ($conta.Principal) { Get-PastaPadrao } else { Get-PastaDadosPerfil $conta.Nome }) 'config.json' }
        'codex'  { Join-Path (Get-AberturaConta $conta).CodexHome ('auth' + '.json') }
        default  { $null }
    }
    if (-not $arq -or -not (Test-Path $arq)) { return $null }
    return (Get-Item $arq).LastWriteTimeUtc.Ticks.ToString()
}

# A conta existe na lista? Se não, entra agora (atalho antigo ou comando direto)
function Add-ContaSeFaltar($plataforma, $nome) {
    $contas = @(Read-Contas)
    if ($contas | Where-Object { $_.Plataforma -eq $plataforma -and $_.Nome -ieq $nome }) { return $false }
    $c = [pscustomobject]@{ Plataforma = $plataforma; Nome = (Format-NomeConta $nome); Email = ''; Principal = $false; Navegador = '' }
    $e = Get-EmailConta $c; if ($e) { $c.Email = $e }
    Write-Contas (@($contas) + $c)
    return $true
}

# --- Lista de contas: contas.json ---
$ArqContasJson = Join-Path $Pasta 'contas.json'

function ConvertTo-Conta($item) {
    $plat = "$($item.plataforma)".Trim().ToLower(); if (-not $plat) { $plat = 'claude' }
    $nav = "$($item.navegador)".Trim().ToLower(); if (-not $Navegadores.Contains($nav)) { $nav = '' }
    return [pscustomobject]@{ Plataforma = $plat; Nome = (Format-NomeConta $item.nome); Email = "$($item.email)".Trim()
        Principal = ($item.principal -eq $true -and $plat -in 'claude', 'codex'); Navegador = $nav
        ManterAberta = ($item.manter_aberta -eq $true -and $plat -eq 'claude') }
}

# Lê a lista e devolve objetos {Plataforma, Nome, Email}. Avisos em $script:ErrosContas.
# A primeira leitura de uma instalação antiga converte o contas.txt (só Claude).
function Read-Contas {
    $script:ErrosContas = @()
    if (-not (Test-Path $ArqContasJson) -and (Test-Path $ArqContas)) { Convert-ContasTxt }
    if (-not (Test-Path $ArqContasJson)) { return @() }
    try { $dados = Get-Content $ArqContasJson -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { $script:ErrosContas += "contas.json não é um JSON válido: $($_.Exception.Message)"; return @() }
    return (Test-ListaContas @($dados.contas))
}

# Valida uma lista vinda do arquivo ou de uma importação
function Test-ListaContas($itens) {
    $contas = @(); $n = 0
    foreach ($item in $itens) {
        $n++
        if (-not $item) { continue }
        $c = ConvertTo-Conta $item
        if (-not $Plataformas.Contains($c.Plataforma)) { $script:ErrosContas += "Conta ${n}: plataforma desconhecida '$($c.Plataforma)'"; continue }
        if (-not $c.Nome) { $script:ErrosContas += "Conta ${n}: nome vazio ou inválido"; continue }
        if ($c.Email -and -not (Test-Email $c.Email)) { $script:ErrosContas += "Conta ${n}: e-mail inválido '$($c.Email)' (conta $($c.Nome) mantida sem e-mail)"; $c.Email = '' }
        if ($contas | Where-Object { $_.Plataforma -eq $c.Plataforma -and $_.Nome -ieq $c.Nome }) { $script:ErrosContas += "Conta ${n}: '$($c.Nome)' repetida em $((Get-Plataforma $c.Plataforma).Rotulo), ignorada"; continue }
        if ($c.Principal -and ($contas | Where-Object { $_.Plataforma -eq $c.Plataforma -and $_.Principal })) { $c.Principal = $false }   # o app padrão é um só
        $contas += $c
    }
    return $contas
}

function ConvertTo-JsonContas($contas, [switch]$Exportacao) {
    $obj = [ordered]@{ formato = 'multiconta-contas'; versao = 1 }
    if ($Exportacao) { $obj.exportado_em = (Get-Date -Format 's') }
    # Na exportação a conta vai sem "principal", "navegador" e "manter_aberta": no outro computador
    # o app padrão e os navegadores são outros, e ela entra como conta separada
    $obj.contas = @($contas | ForEach-Object {
        $i = [ordered]@{ plataforma = $_.Plataforma; nome = $_.Nome; email = $_.Email }
        if (-not $Exportacao) { if ($_.Principal) { $i.principal = $true }; if ($_.Navegador) { $i.navegador = $_.Navegador }; if ($_.ManterAberta) { $i.manter_aberta = $true } }
        $i })
    return ($obj | ConvertTo-Json -Depth 4)
}

function Write-Contas($contas) {
    [IO.File]::WriteAllText($ArqContasJson, (ConvertTo-JsonContas $contas), (New-Object Text.UTF8Encoding $false))
}

# Exporta só nome, plataforma e e-mail: nenhum login, token ou conversa sai no arquivo
function Export-Contas($contas, $arquivo) {
    [IO.File]::WriteAllText($arquivo, (ConvertTo-JsonContas $contas -Exportacao), (New-Object Text.UTF8Encoding $false))
}

# Junta as contas de um arquivo às atuais. Devolve {Contas, Novas, Repetidas, Erros}.
function Import-Contas($arquivo, $atuais) {
    $script:ErrosContas = @()
    $dados = Get-Content $arquivo -Raw -Encoding UTF8 | ConvertFrom-Json
    $lista = if ($dados.contas) { @($dados.contas) } else { @($dados) }
    $novas = 0; $repetidas = 0; $resultado = @($atuais)
    foreach ($c in (Test-ListaContas $lista)) {
        $c.Principal = $false; $c.Navegador = ''; $c.ManterAberta = $false   # ver ConvertTo-JsonContas
        if ($resultado | Where-Object { $_.Plataforma -eq $c.Plataforma -and $_.Nome -ieq $c.Nome }) { $repetidas++; continue }
        $resultado += $c; $novas++
    }
    return [pscustomobject]@{ Contas = $resultado; Novas = $novas; Repetidas = $repetidas; Erros = $script:ErrosContas }
}

# contas.txt da versão anterior: "Nome = email", uma por linha, só Claude
function Convert-ContasTxt {
    $itens = @()
    foreach ($linha in Get-Content -Path $ArqContas -Encoding UTF8) {
        $l = $linha.Trim()
        if ($l -eq '' -or $l.StartsWith('#')) { continue }
        if ($l -match '^(?<nome>[^=]*)=(?<email>.*)$') { $nome = $Matches.nome; $email = $Matches.email.Trim() }
        elseif ($l -match '@') { $email = $l; $nome = ($l -split '@')[0] }
        else { $nome = $l; $email = '' }
        $itens += [pscustomobject]@{ plataforma = 'claude'; nome = $nome; email = $email }
    }
    Write-Contas (Test-ListaContas $itens)
    Move-Item $ArqContas (Join-Path $Pasta 'contas.txt.antigo') -Force
}

function Read-ConfigPerfil($nome) {
    $cfg = Join-Path (Get-PastaDadosPerfil $nome) 'config.json'
    if (-not (Test-Path $cfg)) { return $null }
    # O Claude regrava o arquivo ao abrir; uma leitura no meio da gravação falha,
    # então tenta de novo antes de concluir que não há nada
    for ($i = 0; $i -lt 5; $i++) {
        try {
            $fs = [IO.File]::Open($cfg, 'Open', 'Read', 'ReadWrite,Delete')
            try { $texto = (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Close() }
            if ($texto.Trim()) { return ($texto | ConvertFrom-Json) }
        } catch { }
        Start-Sleep -Milliseconds 300
    }
    return $null
}

# A sessão do app fica cifrada em config.json; vazia, o campo tem 44 caracteres.
# Token gravado não basta: a sessão vence do lado do servidor e o token antigo fica
# (medido em 03/12 numa conta deslogada havia meses, com token de 2144 caracteres).
# Por isso vale também o último sinal de login ou logout no log do próprio Claude.
function Test-Logado($nome) {
    $j = Read-ConfigPerfil $nome
    if (-not ($j -and "$($j.'oauth:tokenCacheV2')".Length -gt 100)) { return $false }
    $ultimo = Get-UltimoSinalLogin $nome
    return ($ultimo -ne 'fora')
}

function Get-LogClaude($nome) {
    $log = Join-Path $env:LOCALAPPDATA "Claude-$nome\logs\main.log"
    if ($env:CMC_APPDATA) { $log = Join-Path $env:CMC_APPDATA "logs-Claude-$nome\main.log" }
    @($log, (Get-PastaVirtual $log)) | Where-Object { $_ -and (Test-Path $_) } |
        Sort-Object { (Get-Item $_).LastWriteTime } -Descending | Select-Object -First 1
}

# 'dentro', 'fora' ou $null (o log não diz). Lê só o fim do arquivo.
function Get-UltimoSinalLogin($nome) { return Get-SinalLoginLog (Get-LogClaude $nome) }

function Get-SinalLoginLog($log) {
    if (-not $log) { return $null }
    try {
        $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite,Delete')
        try {
            $ini = [Math]::Max(0, $fs.Length - 2MB); [void]$fs.Seek($ini, 'Begin')
            $buf = New-Object byte[] ($fs.Length - $ini); [void]$fs.Read($buf, 0, $buf.Length)
        } finally { $fs.Close() }
    } catch { return $null }
    $texto = [Text.Encoding]::UTF8.GetString($buf)
    $sinais = [regex]::Matches($texto, '(?m)(at the login page|User is logged out|loggedOut: false → true|left the sign in pages|loggedOut: true → false|cookie sessionKey set)')
    if ($sinais.Count -eq 0) { return $null }
    $s = $sinais[$sinais.Count - 1].Value
    if ($s -match 'login page|logged out|false → true') { return 'fora' } else { return 'dentro' }
}

# Processo principal do Claude aberto com o perfil desta conta
function Get-ProcessoConta($nome) {
    $perfil = [regex]::Escape((Get-PastaPerfil $nome))
    Get-ProcessosWin 'claude.exe' |
        Where-Object { $_.CommandLine -match "--user-data-dir=`"?$perfil`"?(\s|$)" -and $_.CommandLine -notmatch '--type=' }
}

# Pastas de dados do Claude aberto sem perfil (o do menu Iniciar)
function Get-PastasClaudePadrao {
    if ($env:CMC_PASTA_PADRAO) { return @($env:CMC_PASTA_PADRAO | Where-Object { Test-Path (Join-Path $_ 'claude-code-sessions') }) }
    $candidatas = @(Join-Path $env:APPDATA 'Claude')
    $candidatas += @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data') -Directory -EA SilentlyContinue | ForEach-Object FullName)
    $candidatas | Where-Object { Test-Path (Join-Path $_ 'claude-code-sessions') }
}

# --- Conversas que a conta tem no Claude sem perfil e faltam no perfil dela ---
# A conta é reconhecida pelo login (lastKnownAccountUuid). Só copia o que falta.
function Get-ConversasParaTrazer($nome) {
    $cfg = Read-ConfigPerfil $nome
    $uuid = if ($cfg) { $cfg.lastKnownAccountUuid } else { $null }
    $itens = @()
    if (-not $uuid) { return [pscustomobject]@{ Uuid = $null; Itens = $itens; Conversas = 0 } }
    $destRaiz = Get-PastaDadosPerfil $nome
    foreach ($origem in Get-PastasClaudePadrao) {
        foreach ($tipo in 'claude-code-sessions', 'local-agent-mode-sessions') {
            $src = Join-Path $origem "$tipo\$uuid"
            if (-not (Test-Path $src)) { continue }
            # Caminho curto (C:\Users\NOME~1) tem outro tamanho no FullName, e o Substring cortaria errado
            $src = (Get-Item -LiteralPath $src).FullName
            Get-ChildItem $src -Recurse -File | ForEach-Object {
                $dst = Join-Path $destRaiz "$tipo\$uuid\$($_.FullName.Substring($src.Length + 1))"
                if (-not (Test-Path $dst)) { $itens += [pscustomobject]@{ De = $_.FullName; Para = $dst } }
            }
        }
    }
    # Conversa é local_<id>.json. Os outros arquivos (scheduled-tasks.json, por exemplo)
    # só vão junto quando há conversa de verdade a trazer: medido em 03/12, uma conta tinha
    # "2 conversas" que eram só listas de tarefas agendadas de outras organizações.
    $conversas = @($itens | Where-Object { $_.Para -like '*\claude-code-sessions\*' -and (Split-Path $_.Para -Leaf) -like 'local_*.json' }).Count
    if ($conversas -eq 0) { $itens = @() }
    return [pscustomobject]@{ Uuid = $uuid; Itens = $itens; Conversas = $conversas }
}

# Copia (nunca move nem substitui) e grava a lista do que entrou. A conta precisa estar fechada.
function Copy-ConversasParaConta($nome, $itens) {
    New-Item -ItemType Directory -Force -Path $Registros | Out-Null
    $registro = Join-Path $Registros ("conversas-copiadas-{0}-{1}.txt" -f $nome, (Get-Date -Format 'yyyyMMdd-HHmmss'))
    foreach ($item in $itens) {
        New-Item -ItemType Directory -Force -Path (Split-Path $item.Para) | Out-Null
        Copy-Item $item.De $item.Para
        Add-Content $registro $item.Para -Encoding UTF8
    }
    return $registro
}

# --- Login pelo Google numa conta com atalho ---
# O Google devolve o login por um link claude://, que o Windows sempre abre no
# Claude sem perfil, ou seja, na pasta de dados padrão. Durante o login, a pasta
# padrão vira uma junção para a pasta da conta: o retorno chega à janela que
# pediu o login e a sessão fica gravada na conta. Depois tudo volta ao lugar.
# A pasta padrão só é renomeada, nunca apagada.

function Get-PastaPadrao {
    if ($env:CMC_PASTA_PADRAO) { return $env:CMC_PASTA_PADRAO }
    $pkg = Get-PacoteStore Claude
    if ($pkg) { return (Join-Path $env:LOCALAPPDATA "Claude-Data\$($pkg.PackageFamilyName)") }
    return (Join-Path $env:APPDATA 'Claude')
}

function Get-PastaPausada { return ((Get-PastaPadrao) + '.cmc-pausado') }

function Test-Juncao($caminho) {
    $item = Get-Item $caminho -Force -EA SilentlyContinue
    return ($item -and $item.LinkType -eq 'Junction')
}

# Processos principais do Claude aberto sem --user-data-dir
# Só o executável do app (Store ou instalador do site, de qualquer versão): o Claude Code
# também se chama claude.exe (em .local\bin, no npm ou dentro da pasta do perfil) e não
# pode ser encerrado pelo login pelo Google
$PadraoExeClaudeApp = '\\WindowsApps\\Claude_[^\\]+\\app\\claude\.exe$|\\AnthropicClaude\\app-[^\\]+\\claude\.exe$'
function Get-ProcessoSemPerfil {
    if ($env:CMC_PASTA_PADRAO) { return }   # teste: a pasta padrão é falsa, o Claude real não conta
    Get-ProcessosWin 'claude.exe' |
        Where-Object { $_.CommandLine -notmatch '--user-data-dir' -and $_.CommandLine -notmatch '--type=' -and $_.ExecutablePath -match $PadraoExeClaudeApp }
}

function Stop-Processos($processos) {
    $ids = @($processos | ForEach-Object ProcessId)
    if (-not $ids) { return }
    foreach ($id in $ids) { Stop-Process -Id $id -Force -EA SilentlyContinue }
    for ($i = 0; $i -lt 20 -and (Get-Process -Id $ids -EA SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
}

# Aponta a pasta padrão para a pasta da conta. O Claude sem perfil precisa estar fechado.
function Enable-PadraoNaConta($nome) {
    # A junção aponta para onde os dados da conta estão de fato: com virtualização,
    # apontar para a pasta vazia de %APPDATA% gravaria o login ao lado dos dados antigos
    $padrao = Get-PastaPadrao; $pausada = Get-PastaPausada; $perfil = Get-PastaDadosPerfil $nome
    if (Test-Juncao $padrao) { throw "A pasta padrão já é uma junção ($padrao). Rode a restauração antes." }
    if (Test-Path $pausada) { throw "Já existe $pausada de uma tentativa anterior. Rode a restauração antes." }
    New-Item -ItemType Directory -Force -Path $perfil, (Split-Path $padrao) | Out-Null
    if (Test-Path $padrao) { Rename-Item $padrao (Split-Path $pausada -Leaf) -EA Stop }
    $saida = cmd /c mklink /J "$padrao" "$perfil" 2>&1
    if (-not (Test-Juncao $padrao)) {
        if (Test-Path $pausada) { Rename-Item $pausada (Split-Path $padrao -Leaf) }
        throw "Não consegui criar a junção: $saida"
    }
}

# Desfaz a junção e devolve a pasta padrão. Seguro de chamar a qualquer momento.
function Restore-PastaPadrao {
    $padrao = Get-PastaPadrao; $pausada = Get-PastaPausada
    if (Test-Juncao $padrao) { cmd /c rmdir "$padrao" | Out-Null }
    if ((Test-Path $pausada) -and -not (Test-Path $padrao)) { Rename-Item $pausada (Split-Path $padrao -Leaf) -EA Stop }
    return (-not (Test-Juncao $padrao)) -and -not (Test-Path $pausada)
}

# Junção esquecida por um login interrompido (queda de energia, processo morto)
function Repair-PastaPadrao {
    $marca = Join-Path $Estado 'login-google'
    if (Test-Path $marca) {
        $pid_ = (Get-Content $marca -Raw).Trim()
        if ($pid_ -and (Get-Process -Id $pid_ -EA SilentlyContinue)) { return }   # login em andamento
        Remove-Item $marca -EA SilentlyContinue
    }
    $padrao = Get-PastaPadrao
    if ((Test-Juncao $padrao) -or (Test-Path (Get-PastaPausada))) {
        if (-not (Get-ProcessoSemPerfil)) { [void](Restore-PastaPadrao) }
    }
}

# --- Ícone: o símbolo do Claude com um selo colorido e as iniciais da conta ---
Add-Type -AssemblyName System.Drawing
$Cores = @('#2563EB', '#16A34A', '#9333EA', '#DC2626', '#0891B2', '#CA8A04', '#DB2777', '#4F46E5', '#059669', '#EA580C')

# Imagem base do ícone de uma plataforma: o Claude tem a sua; as outras usam o
# ícone do próprio executável, extraído em 256 px e guardado em recursos\
function Get-BasePlataforma($id) {
    if (-not $id -or $id -eq 'claude') { return Join-Path $Recursos 'claude-base.png' }
    $png = Join-Path $Recursos "base-$id.png"
    if (Test-Path $png) { return $png }
    $exe = Get-ExePlataforma $id
    $p = Get-Plataforma $id
    if ($p.IconePacote -and -not $env:CMC_EXE_FALSO) {   # app web: o ícone do app oficial, se estiver instalado
        $pkg = Get-PacoteStore $p.IconePacote
        if ($pkg -and (Test-Path (Join-Path $pkg.InstallLocation $p.IconeExe))) { $exe = Join-Path $pkg.InstallLocation $p.IconeExe }
    }
    if (-not $exe) { return Join-Path $Recursos 'claude-base.png' }
    if (-not ('IconeExe' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class IconeExe {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)]
  public static extern uint PrivateExtractIcons(string f, int i, int cx, int cy, IntPtr[] h, int[] id, uint n, uint fl);
  [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
}
"@
    }
    $h = New-Object IntPtr[] 1; $ids = New-Object int[] 1
    try {
        if ([IconeExe]::PrivateExtractIcons($exe, 0, 256, 256, $h, $ids, 1, 0) -ge 1 -and $h[0] -ne [IntPtr]::Zero) {
            $bmp = [System.Drawing.Icon]::FromHandle($h[0]).ToBitmap()
            New-Item -ItemType Directory -Force -Path $Recursos | Out-Null
            $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            [void][IconeExe]::DestroyIcon($h[0])
            return $png
        }
    } catch { }
    return Join-Path $Recursos 'claude-base.png'
}

# Image.FromFile deixa o arquivo travado enquanto a imagem existe: com a janela de
# escolha aberta, reinstalar falhava ao copiar o claude-base.png. Em memória não trava.
function Read-Imagem($caminho) {
    return [System.Drawing.Image]::FromStream((New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($caminho))))
}

# Grava um .ico com as imagens em PNG, formato que o Windows lê desde o Vista.
# $pngs: lista de pares (lado, bytes do PNG)
function Save-Ico($pngs, $destino) {
    $fs = [System.IO.File]::Create($destino); $w = New-Object System.IO.BinaryWriter $fs
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$pngs.Count)
    $offset = 6 + 16 * $pngs.Count
    foreach ($p in $pngs) {
        $lado = if ($p[0] -ge 256) { 0 } else { $p[0] }
        $w.Write([byte]$lado); $w.Write([byte]$lado); $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$p[1].Length); $w.Write([uint32]$offset)
        $offset += $p[1].Length
    }
    foreach ($p in $pngs) { $w.Write($p[1]) }
    $w.Close()
}

# Ícone do TechHub: um ponto central ligado a três, em roxo sobre um pôr do sol pastel.
# Desenhado numa grade de 256 e reduzido. Devolve o PNG no lado pedido.
function New-DesenhoTechHub([int]$lado) {
    $k = $lado / 256.0
    $bmp = New-Object System.Drawing.Bitmap $lado, $lado
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
    $fundo = New-Object System.Drawing.Drawing2D.GraphicsPath
    $r = 112 * $k; $m = 8 * $k; $l = $lado - 2 * $m
    $fundo.AddArc($m, $m, $r, $r, 180, 90); $fundo.AddArc($m + $l - $r, $m, $r, $r, 270, 90)
    $fundo.AddArc($m + $l - $r, $m + $l - $r, $r, $r, 0, 90); $fundo.AddArc($m, $m + $l - $r, $r, $r, 90, 90); $fundo.CloseFigure()
    $cor = { param($hex) [System.Drawing.ColorTranslator]::FromHtml($hex) }
    $degrade = New-Object System.Drawing.Drawing2D.LinearGradientBrush ((New-Object System.Drawing.PointF 0, 0), (New-Object System.Drawing.PointF 0, $lado), (& $cor '#B9A2F0'), (& $cor '#FFD0A8'))
    $mistura = New-Object System.Drawing.Drawing2D.ColorBlend 3
    $mistura.Colors = @((& $cor '#B9A2F0'), (& $cor '#F7B3D0'), (& $cor '#FFD0A8')); $mistura.Positions = [single[]](0, 0.55, 1)
    $degrade.InterpolationColors = $mistura
    $g.FillPath($degrade, $fundo)
    # O sol no horizonte, sem sair do quadrado de cantos redondos
    $g.SetClip($fundo)
    foreach ($s in @(@(100, 90), @(70, 150))) {
        $g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb($s[1], 255, 255, 255))), [single]((128 - $s[0]) * $k), [single]((224 - $s[0]) * $k), [single](2 * $s[0] * $k), [single](2 * $s[0] * $k))
    }
    $g.ResetClip()
    $roxo = & $cor '#4A3578'; $tinta = New-Object System.Drawing.SolidBrush $roxo
    $traco = New-Object System.Drawing.Pen $roxo, ([single][Math]::Max(1.2, 16 * $k))
    foreach ($p in @(@(128, 60, 24), @(66, 172, 24), @(190, 172, 24), @(128, 134, 34))) {
        if ($p[2] -eq 24) { $g.DrawLine($traco, [single](128 * $k), [single](134 * $k), [single]($p[0] * $k), [single]($p[1] * $k)) }
        $g.FillEllipse($tinta, [single](($p[0] - $p[2]) * $k), [single](($p[1] - $p[2]) * $k), [single](2 * $p[2] * $k), [single](2 * $p[2] * $k))
    }
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    return , $ms.ToArray()
}
function New-IconeTechHub($destino) {
    $pngs = @(foreach ($t in 256, 48, 32, 16) { , @($t, (New-DesenhoTechHub $t)) })
    Save-Ico $pngs $destino
}

function New-Icone($nome, $destino, $selo = $null, $plataforma = 'claude') {
    $base = Read-Imagem (Get-BasePlataforma $plataforma)
    $soma = 0; foreach ($ch in $nome.ToUpper().ToCharArray()) { $soma += [int]$ch }
    $cor = [System.Drawing.ColorTranslator]::FromHtml($Cores[$soma % $Cores.Count])
    $ini = ($nome -replace '[^\p{L}\p{N}]', '').ToUpper()
    $ini = if ($selo) { $selo } else { $ini.Substring(0, [Math]::Min(2, $ini.Length)) }
    $pngs = @()
    foreach ($t in 256, 48, 32, 16) {
        $bmp = New-Object System.Drawing.Bitmap $t, $t
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'
        $g.DrawImage($base, 0, 0, $t, $t)
        $d = [int]($t * 0.5); $x = $t - $d
        $g.FillEllipse((New-Object System.Drawing.SolidBrush $cor), $x, $x, $d - 1, $d - 1)
        if ($t -ge 32) {
            $fonte = New-Object System.Drawing.Font('Segoe UI', [single]($d * 0.36), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            $fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
            $g.DrawString($ini, $fonte, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF $x, $x, $d, $d), $fmt)
        }
        $g.Dispose()
        $ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
        $pngs += , @($t, $ms.ToArray())
    }
    $base.Dispose()
    Save-Ico $pngs $destino
}
