#!/usr/bin/env bash
# Funções comuns do TechHub para Linux e macOS. Carregado com ". comum.sh".
#
# O que muda entre os dois sistemas fica nas funções com "case $SO": onde
# moram os dados, como abrir cada app, como criar o atalho e as janelas.
# Os testes trocam os destinos pelas variáveis CMC_*, para rodar numa pasta
# temporária sem mexer na máquina.

VERSAO='1.2.0'
SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASTA="$(dirname "$SCRIPTS")"
RECURSOS="$PASTA/recursos"
REGISTROS="$PASTA/registros"
ESTADO="$PASTA/.estado"
ICONES="$PASTA/icones"
ARQ_CONTAS="$PASTA/contas.json"
ARQ_CONTAS_TXT="$PASTA/contas.txt"   # formato da versão anterior, só Claude; convertido na primeira leitura
MARCA='X-Claude-Multiconta=true'

case "$(uname -s)" in
    Darwin) SO=mac ;;
    *)      SO=linux ;;
esac

# Aberto pelo Finder (atalho .app), o script não herda o ambiente do Terminal: o PATH é o mínimo e
# não há idioma definido. Sem UTF-8, o sed e o tr tratam "é" como dois bytes estranhos, e os nomes
# com acento perdem letras. LC_CTYPE=UTF-8 é o valor que o próprio Terminal do macOS usa.
if [ "$SO" = mac ]; then
    export PATH="/usr/bin:/bin:/usr/sbin:/sbin${PATH:+:$PATH}"
    [ -n "$LC_ALL$LC_CTYPE$LANG" ] || export LC_CTYPE=UTF-8
fi

if [ "$SO" = mac ]; then
    RAIZ_PERFIS="${CMC_PERFIS:-$HOME/Library/Application Support}"
    APLICATIVOS="${CMC_APLICATIVOS:-$HOME/Applications/Claude Contas}"
    RAIZ_MULTI="${CMC_MULTI:-$HOME/Library/Application Support/Multiconta}"
else
    RAIZ_PERFIS="${CMC_PERFIS:-${XDG_CONFIG_HOME:-$HOME/.config}}"
    APLICATIVOS="${CMC_APLICATIVOS:-${XDG_DATA_HOME:-$HOME/.local/share}/applications}"
    RAIZ_MULTI="${CMC_MULTI:-${XDG_DATA_HOME:-$HOME/.local/share}/multiconta}"
fi
AREA_DE_TRABALHO="${CMC_DESKTOP:-$( { command -v xdg-user-dir >/dev/null && xdg-user-dir DESKTOP; } 2>/dev/null || echo "$HOME/Desktop")}"
PASTA_PADRAO="${CMC_PASTA_PADRAO:-$RAIZ_PERFIS/Claude}"

mkdir -p "$REGISTROS" "$ESTADO" "$ICONES" 2>/dev/null

mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
minusculo() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

copiar_texto() {
    if [ "$SO" = mac ]; then printf '%s' "$1" | pbcopy
    elif command -v wl-copy >/dev/null 2>&1 && [ -n "$WAYLAND_DISPLAY" ]; then printf '%s' "$1" | wl-copy
    elif command -v xclip >/dev/null 2>&1; then printf '%s' "$1" | xclip -selection clipboard
    elif command -v xsel >/dev/null 2>&1; then printf '%s' "$1" | xsel --clipboard --input
    else return 1; fi
}

abrir_url() { if [ "$SO" = mac ]; then open "$1"; else xdg-open "$1" >/dev/null 2>&1 & fi; }

registrar() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$REGISTROS/configurar.log"; }

# Nome que vira pasta e atalho: letras, números, espaço, ponto, hífen e sublinhado
formatar_nome() { printf '%s' "$1" | sed -E 's/[^[:alnum:] ._-]//g; s/^[[:space:]]+//; s/[[:space:].]+$//'; }

# Identificador sem espaço nem acento, para nome de arquivo .desktop e de bundle
# O iconv do macOS translitera "é" como "'e", e o da glibc como "e": as marcas saem antes de virar hífen.
# Sem transliteração (iconv da musl), as letras acentuadas caem e o resto do nome fica.
slug() {
    local s; s="$(printf '%s' "$1" | iconv -f utf-8 -t ascii//TRANSLIT 2>/dev/null)" || s="$1"
    printf '%s' "$s" | tr -d "'\"^\`~" | tr '[:upper:]' '[:lower:]' | LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g'
}

email_valido() { [[ "$1" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; }

# --- JSON: python3 no Linux, o JavaScript do osascript no Mac (CMC_JSON=node nos testes) ---
_json() {
    if [ "$CMC_JSON" = node ]; then node "$SCRIPTS/dados.js" "$@" 2>/dev/null
    elif [ "$SO" = mac ]; then osascript -l JavaScript "$SCRIPTS/dados.js" "$@" 2>/dev/null
    else python3 "$SCRIPTS/dados.py" "$@" 2>/dev/null; fi
}

# Valor de uma chave do config.json. O Claude regrava o arquivo ao abrir; tenta de novo.
ler_json() {
    local arquivo="$1" chave="$2" tentativa valor
    [ -f "$arquivo" ] || return 1
    for tentativa in 1 2 3 4 5; do
        valor="$(_json campo "$arquivo" "$chave")" && { printf '%s' "$valor"; return 0; }
        sleep 0.3
    done
    return 1
}

# --- Plataformas ---
# Cada aplicativo separa contas de um jeito. Os derivados do Electron aceitam
# --user-data-dir; o Codex guarda o login em CODEX_HOME, fora da pasta do app,
# então precisa dos dois. O ChatGPT entra como app web: chatgpt.com numa janela
# própria do navegador, com uma pasta de dados por conta.
# Os nomes de app do Mac e os comandos do Linux seguem o que cada instalador
# costuma criar; nesta versão só o Claude foi aberto de fato nesses sistemas.
PLATAFORMAS=(claude codex chatgpt antigravity antigravity-ide cursor vscode windsurf)

rotulo_plataforma() {
    case "$1" in
        claude) echo 'Claude' ;; codex) echo 'Codex' ;; chatgpt) echo 'ChatGPT' ;;
        antigravity) echo 'Antigravity' ;; antigravity-ide) echo 'Antigravity IDE' ;;
        cursor) echo 'Cursor' ;; vscode) echo 'VS Code' ;; windsurf) echo 'Windsurf' ;;
        *) return 1 ;;
    esac
}
plataforma_valida() { rotulo_plataforma "$1" >/dev/null; }
id_plataforma() { local p; for p in "${PLATAFORMAS[@]}"; do [ "$(rotulo_plataforma "$p")" = "$1" ] && { echo "$p"; return 0; }; done; return 1; }
tipo_plataforma() { case "$1" in claude) echo claude ;; codex) echo codex ;; chatgpt) echo web ;; *) echo vscode ;; esac; }
URL_CHATGPT='https://chatgpt.com'

_app_mac() {
    case "$1" in
        codex) echo 'Codex' ;; antigravity) echo 'Antigravity' ;; antigravity-ide) echo 'Antigravity IDE' ;;
        cursor) echo 'Cursor' ;; vscode) echo 'Visual Studio Code' ;; windsurf) echo 'Windsurf' ;;
    esac
}
# Não há app do Codex para Linux conhecido por esta ferramenta: no Linux ele fica "não instalado"
_comandos_linux() {
    case "$1" in
        antigravity) echo 'antigravity' ;; antigravity-ide) echo 'antigravity-ide' ;;
        cursor) echo 'cursor' ;; vscode) echo 'code' ;; windsurf) echo 'windsurf' ;;
    esac
}

# Pasta de um .app no Mac
app_mac() { local d; for d in /Applications "$HOME/Applications"; do [ -d "$d/$1.app" ] && { printf '%s' "$d/$1.app"; return 0; }; done; return 1; }

# Executável de dentro de um .app (abrir por ele, e não pelo "open", deixa passar variáveis de ambiente)
binario_app() {
    local app="$1" exe
    [ -d "$app" ] || { printf '%s' "$app"; return 0; }   # já é um executável (testes)
    exe="$(defaults read "$app/Contents/Info" CFBundleExecutable 2>/dev/null)"
    [ -n "$exe" ] && [ -x "$app/Contents/MacOS/$exe" ] && { printf '%s' "$app/Contents/MacOS/$exe"; return 0; }
    return 1
}

# Onde está o app de uma plataforma: no Linux o comando; no Mac a pasta .app
exe_plataforma() {
    [ -n "$CMC_EXE_FALSO" ] && { printf '%s' "$CMC_EXE_FALSO"; return 0; }
    case "$(tipo_plataforma "$1")" in
        claude) claude_bin; return ;;
        web)    navegador_usuario && { printf '%s' "$NAV_EXE"; return 0; }; return 1 ;;
    esac
    if [ "$SO" = mac ]; then
        local nome; nome="$(_app_mac "$1")"; [ -n "$nome" ] && app_mac "$nome"; return
    fi
    local c; for c in $(_comandos_linux "$1"); do command -v "$c" >/dev/null 2>&1 && { command -v "$c"; return 0; }; done
    return 1
}

# --- Lista de contas: contas.json ---
# Cada conta é um índice nos vetores C_PLAT, C_NOME, C_EMAIL, C_PRINC (1 no app
# padrão, a conta que a pessoa já usa sem a ferramenta) e C_NAV (navegador do app web).
NAVEGADORES=(chrome chromium edge brave vivaldi opera firefox)
navegador_valido() { local n; case "$1" in desktop:?*.desktop) return 0 ;; esac; for n in "${NAVEGADORES[@]}"; do [ "$n" = "$1" ] && return 0; done; return 1; }

_limpar_contas() { C_PLAT=(); C_NOME=(); C_EMAIL=(); C_PRINC=(); C_NAV=(); }

# Índice da conta (plataforma, nome), sem diferenciar maiúscula; código 1 se não está
indice_conta() {
    local i alvo; alvo="$(minusculo "$2")"
    for i in "${!C_NOME[@]}"; do
        [ "${C_PLAT[$i]}" = "$1" ] && [ "$(minusculo "${C_NOME[$i]}")" = "$alvo" ] && { echo "$i"; return 0; }
    done
    return 1
}

# Acrescenta uma conta já validada. Avisos vão para AVISOS_CONTAS.
_acrescentar_conta() {
    local plat nome email princ nav n="$6"
    plat="$(minusculo "$1")"; [ -z "$plat" ] && plat=claude
    nome="$(formatar_nome "$2")"; email="$3"; princ="$4"; nav="$5"; case "$nav" in desktop:*) ;; *) nav="$(minusculo "$nav")" ;; esac   # o nome do .desktop diferencia maiúscula
    if ! plataforma_valida "$plat"; then AVISOS_CONTAS+=("Conta $n: plataforma desconhecida '$plat'"); return 1; fi
    if [ -z "$nome" ]; then AVISOS_CONTAS+=("Conta $n: nome vazio ou inválido"); return 1; fi
    if [ -n "$email" ] && ! email_valido "$email"; then AVISOS_CONTAS+=("Conta $n: e-mail inválido '$email' (conta $nome mantida sem e-mail)"); email=''; fi
    if indice_conta "$plat" "$nome" >/dev/null; then AVISOS_CONTAS+=("Conta $n: '$nome' repetida em $(rotulo_plataforma "$plat"), ignorada"); return 1; fi
    [ "$princ" = 1 ] && { [ "$plat" = claude ] || [ "$plat" = codex ]; } || princ=0
    if [ "$princ" = 1 ]; then local i; for i in "${!C_PLAT[@]}"; do [ "${C_PLAT[$i]}" = "$plat" ] && [ "${C_PRINC[$i]}" = 1 ] && princ=0; done; fi   # o app padrão é um só
    navegador_valido "$nav" || nav=''
    C_PLAT+=("$plat"); C_NOME+=("$nome"); C_EMAIL+=("$email"); C_PRINC+=("$princ"); C_NAV+=("$nav")
}

# Lê as linhas de ler-contas (plataforma, nome, e-mail, principal, navegador) para os vetores
_contas_do_tsv() {
    local n=0 plat nome email princ nav
    # Tabulação é espaço para o IFS: duas seguidas (e-mail vazio) virariam uma
    # só e os campos escorregariam. Por isso o separador lido é o 0x1F.
    while IFS=$'\037' read -r plat nome email princ nav || [ -n "$plat$nome" ]; do
        n=$((n + 1)); [ -z "$plat$nome" ] && continue
        _acrescentar_conta "$plat" "$nome" "$email" "$princ" "$nav" "$n"
    done < <(tr '\t' '\037')
}

# contas.txt da versão anterior: "Nome = email", uma por linha, só Claude
_converter_contas_txt() {
    local linha nome email tsv; tsv="$(mktemp)"
    while IFS= read -r linha || [ -n "$linha" ]; do
        linha="$(printf '%s' "$linha" | tr -d '\r' | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')"
        [ -z "$linha" ] || [[ "$linha" == \#* ]] && continue
        if [[ "$linha" == *=* ]]; then nome="${linha%%=*}"; email="$(printf '%s' "${linha#*=}" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')"
        elif [[ "$linha" == *@* ]]; then email="$linha"; nome="${linha%%@*}"
        else nome="$linha"; email=''; fi
        printf 'claude\t%s\t%s\t0\t\n' "$(printf '%s' "$nome" | sed -E 's/[[:space:]]+$//')" "$email" >> "$tsv"
    done < "$ARQ_CONTAS_TXT"
    _limpar_contas; AVISOS_CONTAS=()
    _contas_do_tsv < "$tsv"; rm -f "$tsv"
    gravar_contas && mv -f "$ARQ_CONTAS_TXT" "$ARQ_CONTAS_TXT.antigo"
}

# LISTA_INVALIDA=1 quando o contas.json existe e não se lê: a lista fica vazia, e
# gravar_contas se recusa a regravar o arquivo, para não apagar as contas dele.
ler_contas() {
    _limpar_contas; AVISOS_CONTAS=(); LISTA_INVALIDA=0
    if [ ! -f "$ARQ_CONTAS" ] && [ -f "$ARQ_CONTAS_TXT" ]; then _converter_contas_txt; _limpar_contas; fi   # os avisos da conversão ficam
    [ -f "$ARQ_CONTAS" ] || return 0
    local tsv; tsv="$(_json ler-contas "$ARQ_CONTAS")" || { AVISOS_CONTAS+=('contas.json não é um JSON válido'); LISTA_INVALIDA=1; return 1; }
    _contas_do_tsv <<< "$tsv"
}
MSG_LISTA_INVALIDA="O arquivo da lista de contas não pôde ser lido e não foi alterado:\n$ARQ_CONTAS\n\nCorrija o arquivo, ou apague-o e importe uma lista exportada."

_tsv_contas() { local i; for i in "${!C_NOME[@]}"; do printf '%s\t%s\t%s\t%s\t%s\n' "${C_PLAT[$i]}" "${C_NOME[$i]}" "${C_EMAIL[$i]}" "${C_PRINC[$i]}" "${C_NAV[$i]}"; done; }

# gravar_contas [arquivo exportacao]: sem argumentos grava o contas.json
gravar_contas() {
    local destino="${1:-$ARQ_CONTAS}" tsv
    if [ "$destino" = "$ARQ_CONTAS" ] && [ "${LISTA_INVALIDA:-0}" = 1 ]; then
        registrar 'contas.json não é um JSON válido; a lista não foi regravada'; return 1
    fi
    tsv="$(mktemp)"
    _tsv_contas > "$tsv"
    _json gravar-contas "$destino" "$tsv" $2 >/dev/null; local r=$?
    rm -f "$tsv"; return $r
}

# Junta as contas de um arquivo exportado às atuais. Preenche IMPORT_NOVAS e IMPORT_REPETIDAS.
importar_contas() {
    local tsv i plat nome email _p _n
    tsv="$(_json ler-contas "$1")" || return 1
    IMPORT_NOVAS=0; IMPORT_REPETIDAS=0
    while IFS=$'\037' read -r plat nome email _p _n || [ -n "$plat$nome" ]; do
        [ -z "$plat$nome" ] && continue
        plat="$(minusculo "${plat:-claude}")"
        if indice_conta "$plat" "$(formatar_nome "$nome")" >/dev/null; then IMPORT_REPETIDAS=$((IMPORT_REPETIDAS + 1)); continue; fi
        _acrescentar_conta "$plat" "$nome" "$email" 0 '' "$((IMPORT_NOVAS + IMPORT_REPETIDAS + 1))" && IMPORT_NOVAS=$((IMPORT_NOVAS + 1))
    done < <(printf '%s\n' "$tsv" | tr '\t' '\037')
}

remover_conta() {
    local alvo="$1" i
    local p=() n=() e=() pr=() nv=()
    for i in "${!C_NOME[@]}"; do
        [ "$i" = "$alvo" ] && continue
        p+=("${C_PLAT[$i]}"); n+=("${C_NOME[$i]}"); e+=("${C_EMAIL[$i]}"); pr+=("${C_PRINC[$i]}"); nv+=("${C_NAV[$i]}")
    done
    C_PLAT=("${p[@]}"); C_NOME=("${n[@]}"); C_EMAIL=("${e[@]}"); C_PRINC=("${pr[@]}"); C_NAV=("${nv[@]}")
}

# Nome a partir do e-mail, sem repetir um que já existe na mesma plataforma
nome_do_email() {
    local base nome n=2; base="$(formatar_nome "${1%%@*}")"; [ -z "$base" ] && base='Conta'
    nome="$base"
    while indice_conta "$2" "$nome" >/dev/null; do nome="$base $n"; n=$((n + 1)); done
    printf '%s' "$nome"
}

# A conta existe na lista? Se não, entra agora (atalho antigo ou comando direto)
acrescentar_se_faltar() {
    ler_contas
    indice_conta "$1" "$2" >/dev/null && return 1
    _acrescentar_conta "$1" "$2" '' 0 '' 0 || return 1
    local i=$((${#C_NOME[@]} - 1)) e
    e="$(email_conta "$i")"; [ -n "$e" ] && C_EMAIL[$i]="$e"
    gravar_contas
}

titulo_conta() { printf '%s %s' "$(rotulo_plataforma "${C_PLAT[$1]}")" "${C_NOME[$1]}"; }

# --- Pastas de cada conta ---
pasta_perfil() { printf '%s/Claude-%s' "$RAIZ_PERFIS" "$1"; }

codex_home_principal() {
    [ -n "$CMC_CODEX_PRINCIPAL" ] && { printf '%s' "$CMC_CODEX_PRINCIPAL"; return; }
    [ -n "$CODEX_HOME" ] && { printf '%s' "$CODEX_HOME"; return; }
    printf '%s' "$HOME/.codex"
}

# Pasta de dados da conta. O Claude mantém o lugar de sempre (Claude-<Nome>).
pasta_conta() {
    local i="$1"
    if [ "${C_PRINC[$i]}" = 1 ]; then
        case "${C_PLAT[$i]}" in claude) printf '%s' "$PASTA_PADRAO" ;; codex) codex_home_principal ;; esac
        return
    fi
    [ "${C_PLAT[$i]}" = claude ] && { pasta_perfil "${C_NOME[$i]}"; return; }
    printf '%s/%s/%s' "$RAIZ_MULTI" "${C_PLAT[$i]}" "${C_NOME[$i]}"
}

# --user-data-dir da conta (vazio na principal) e o CODEX_HOME do Codex
dados_conta() {
    [ "${C_PRINC[$1]}" = 1 ] && return
    case "$(tipo_plataforma "${C_PLAT[$1]}")" in codex) printf '%s/app' "$(pasta_conta "$1")" ;; *) pasta_conta "$1" ;; esac
}
codex_home_conta() {
    [ "${C_PLAT[$1]}" = codex ] || return
    if [ "${C_PRINC[$1]}" = 1 ]; then codex_home_principal; else printf '%s/codex' "$(pasta_conta "$1")"; fi
}

# --- Claude Desktop ---
claude_bin() {
    [ -n "$CMC_CLAUDE_BIN" ] && { printf '%s' "$CMC_CLAUDE_BIN"; return 0; }
    if [ "$SO" = mac ]; then app_mac Claude; return; fi
    local c
    for c in claude-desktop /usr/bin/claude-desktop /opt/Claude/claude-desktop; do
        command -v "$c" >/dev/null 2>&1 && { command -v "$c"; return 0; }
    done
    return 1
}

versao_claude() {
    if [ "$SO" = mac ]; then
        local app; app="$(claude_bin)" || return 1
        defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null
    else
        dpkg-query -W -f='${Version} (pacote claude-desktop)' claude-desktop 2>/dev/null || { claude_bin >/dev/null && echo 'instalado'; }
    fi
}

# Abre uma instância do Claude. Sem pasta, abre o Claude sem perfil.
iniciar_claude() {
    local perfil="$1"; shift
    local bin; bin="$(claude_bin)" || return 1
    if [ "$SO" = mac ] && [ -d "$bin" ]; then
        if [ -n "$perfil" ]; then open -n -a "$bin" --args --user-data-dir="$perfil" "$@"; else open -n -a "$bin" --args "$@"; fi
    else
        if [ -n "$perfil" ]; then nohup "$bin" --user-data-dir="$perfil" "$@" >/dev/null 2>&1 &
        else nohup "$bin" "$@" >/dev/null 2>&1 &
        fi
    fi
}

# --- Processos ---
# Lista "pid args" uma vez por rodada: cada ps custa, e a janela de escolha consulta todas as contas
FOTO_PS=''
foto_processos() { FOTO_PS="$(ps -axo pid=,args= 2>/dev/null)"; }
_processos() { if [ -n "$FOTO_PS" ]; then printf '%s\n' "$FOTO_PS"; else ps -axo pid=,args= 2>/dev/null; fi; }

# Uma janela de escolha só. No Wayland nenhum programa pode trazer outra janela para a frente,
# então a janela anterior é fechada (com o zenity ou o osascript dela) e esta abre no lugar,
# já com o foco que o clique no atalho dá. $1: nome da marca em .estado
janela_unica() {
    local marca="$ESTADO/$1.pid" velho args
    mkdir -p "$ESTADO"
    velho="$(cat "$marca" 2>/dev/null)"
    if [ -n "$velho" ] && [ "$velho" != "$$" ] && kill -0 "$velho" 2>/dev/null; then
        args="$(ps -p "$velho" -o args= 2>/dev/null)"
        case "$args" in
            *"$1"*) pkill -P "$velho" 2>/dev/null; kill "$velho" 2>/dev/null ;;
        esac
    fi
    echo "$$" > "$marca"
    trap '[ "$(cat "'"$marca"'" 2>/dev/null)" = "$$" ] && rm -f "'"$marca"'"' EXIT
}

# PIDs do processo principal aberto com esta pasta de dados (os auxiliares levam --type=)
# O ps junta os argumentos com espaço: "Claude-Foo" casaria o processo de "Claude-Foo Bar".
# Havendo pasta com o nome desta mais um espaço, o processo que a usa fica de fora.
pids_dados() {
    local d="$1" outra
    _processos | while read -r pid args; do
        case "$args" in *--type=*|*-contentproc*|*claude-multiconta*) continue ;; esac
        case "$args" in *"--user-data-dir=$d"|*"--user-data-dir=$d "*|*"--user-data-dir=\"$d\""*|*"-profile $d"|*"-profile $d "*) ;; *) continue ;; esac
        for outra in "$d "*; do
            [ -d "$outra" ] || continue
            case "$args" in *"--user-data-dir=$outra"|*"--user-data-dir=$outra "*|*"-profile $outra"|*"-profile $outra "*) continue 2 ;; esac
        done
        echo "$pid"
    done
}

# PIDs do Claude sem perfil. Só o app (Claude.app, claude-desktop ou o binário que
# claude_bin acha): o Claude Code também se chama claude (~/.local/bin/claude, npm,
# .claude/) e não pode ser encerrado pelo login pelo Google
pids_claude_padrao() {
    local app; app="$(claude_bin 2>/dev/null)"
    _processos | while read -r pid args; do
        case "$args" in *--type=*|*claude-multiconta*|*--user-data-dir*|*claude-code*|*/.claude/*|*@anthropic-ai*) continue ;; esac
        case "$args" in *[Cc]laude*) ;; *) continue ;; esac
        local exe="${args%% *}"
        case "$exe" in */bin/claude|claude) continue ;; esac
        if [ "$SO" = mac ]; then
            case "$exe" in /*/Claude.app/Contents/MacOS/Claude) echo "$pid"; continue ;; esac
        else
            case "$exe" in *claude-desktop*|/opt/Claude/*) echo "$pid"; continue ;; esac
        fi
        [ -n "$app" ] && [ "$exe" = "$app" ] && echo "$pid"
    done
}

# Compatível com a versão anterior: pids_conta <pasta>, ou "" para o Claude sem perfil
pids_conta() { if [ -n "$1" ]; then pids_dados "$1"; else pids_claude_padrao; fi; }

# PIDs da conta i. O app padrão do Codex é o processo dele sem --user-data-dir.
pids_da_conta() {
    local i="$1" plat="${C_PLAT[$1]}"
    if [ "$(tipo_plataforma "$plat")" = web ]; then pids_dados "$(pasta_conta "$i")"; return; fi
    if [ "${C_PRINC[$i]}" = 1 ]; then
        [ "$plat" = claude ] && { pids_claude_padrao; return; }
        local bin; bin="$(binario_app "$(exe_plataforma "$plat")")" || return
        _processos | while read -r pid args; do
            case "$args" in *--type=*|*--user-data-dir*) continue ;; "$bin"|"$bin "*) echo "$pid" ;; esac
        done
        return
    fi
    pids_dados "$(dados_conta "$i")"
}

parar_pids() {
    local pids="$1" i
    [ -z "${pids//[[:space:]]/}" ] && return 0
    kill $pids 2>/dev/null
    for i in $(seq 1 20); do
        local vivo=0 p
        for p in $pids; do kill -0 "$p" 2>/dev/null && vivo=1; done
        [ "$vivo" = 0 ] && return 0
        sleep 0.5
    done
    kill -9 $pids 2>/dev/null
}

# O app pode seguir aberto sem janela (fechado para a bandeja, ou só no Dock do
# Mac). Código 0: tem janela; 1: não tem; 2: não há como saber neste computador
# (Linux sem wmctrl, Wayland, ou Mac sem a permissão de acessibilidade).
janela_visivel() {
    if [ "$SO" = mac ]; then
        local n; n="$(osascript -e "tell application \"System Events\" to count windows of (first process whose unix id is $1)" 2>/dev/null)" || return 2
        [ "${n:-0}" -gt 0 ]; return
    fi
    command -v wmctrl >/dev/null 2>&1 || return 2
    local lista; lista="$(wmctrl -lp 2>/dev/null)" || return 2
    printf '%s\n' "$lista" | awk -v p="$1" '$3 == p { achou = 1 } END { exit !achou }'
}

# 'aberta' (janela à vista), 'segundo plano' (processo sem janela) ou vazio
estado_abertura() {
    local pids p r sem=0; pids="$(pids_da_conta "$1")"
    [ -z "$pids" ] && return
    for p in $pids; do janela_visivel "$p"; r=$?; [ $r = 0 ] || [ $r = 2 ] && { echo 'aberta'; return; }; done
    echo 'segundo plano'
}

# Traz para a frente a janela de um processo já aberto; código 1 se não conseguiu
ativar_pid() {
    if [ "$SO" = mac ]; then
        osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $1) to true" >/dev/null 2>&1
    elif command -v wmctrl >/dev/null 2>&1; then
        local janela; janela="$(wmctrl -lp | awk -v p="$1" '$3 == p { print $1; exit }')"
        [ -n "$janela" ] && wmctrl -ia "$janela"
    else
        return 1
    fi
}

# --- Navegador ---
# Ordem: o que já está aberto (o padrão, se ele estiver entre os abertos), senão o
# padrão do sistema, senão o primeiro instalado. No Linux qualquer navegador com
# arquivo .desktop entra, inclusive Flatpak, Snap e derivados (Zen, LibreWolf,
# Floorp, Thorium); no Mac, os sete conhecidos pelo nome do app.
# Preenche NAV_ID (o que vai no contas.json), NAV_NOME (para mostrar), NAV_CHAVE
# (para nome de pasta), NAV_ARGV (comando), NAV_EXE, NAV_APP (o .app no Mac),
# NAV_TIPO (firefox ou chromium) e NAV_SANDBOX (flatpak:<id> ou snap:<nome>).
_comandos_navegador() {
    case "$1" in
        chrome) echo 'google-chrome google-chrome-stable' ;; chromium) echo 'chromium chromium-browser' ;;
        edge) echo 'microsoft-edge microsoft-edge-stable' ;; brave) echo 'brave-browser brave' ;;
        vivaldi) echo 'vivaldi vivaldi-stable' ;; opera) echo 'opera' ;; firefox) echo 'firefox' ;;
    esac
}
_app_navegador() {
    case "$1" in
        chrome) echo 'Google Chrome' ;; chromium) echo 'Chromium' ;; edge) echo 'Microsoft Edge' ;; brave) echo 'Brave Browser' ;;
        vivaldi) echo 'Vivaldi' ;; opera) echo 'Opera' ;; firefox) echo 'Firefox' ;;
    esac
}
# Os derivados do Firefox abrem perfil com -profile; os do Chromium, com --user-data-dir.
# Os da segunda linha não aceitam pasta de perfil pela linha de comando e não servem.
_motor_navegador() {
    case "$(minusculo "$1")" in
        *epiphany*|*falkon*|*qutebrowser*|*konqueror*|*midori*|*nyxt*|*links*|*lynx*|*w3m*|*dillo*) echo '' ;;
        *firefox*|*zen*|*librewolf*|*floorp*|*waterfox*|*mullvad*|*icecat*|*iceweasel*|*tor*browser*) echo firefox ;;
        *) echo chromium ;;
    esac
}

# Pastas de .desktop, na ordem de prioridade do padrão XDG, mais as do Flatpak e do Snap
_pastas_desktop() {
    if [ -n "$CMC_PASTAS_DESKTOP" ]; then printf '%s\n' "$CMC_PASTAS_DESKTOP"; return; fi
    local d IFS=:
    printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/applications" "$HOME/.local/share/flatpak/exports/share/applications" \
        /var/lib/flatpak/exports/share/applications /var/lib/snapd/desktop/applications
    for d in ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do printf '%s\n' "$d/applications"; done
}
_arquivo_desktop() {
    local d
    while IFS= read -r d; do [ -f "$d/$1" ] && { printf '%s' "$d/$1"; return 0; }; done < <(_pastas_desktop)
    return 1
}
_campo_desktop() { awk -v c="$2=" '/^\[/ { s = $0 } s == "[Desktop Entry]" && index($0, c) == 1 { print substr($0, length(c) + 1); exit }' "$1"; }
# .desktop de navegadores instalados: categoria WebBrowser ou tratador de https
_navegadores_desktop() {
    local d f vistos=' '
    while IFS= read -r d; do
        for f in "$d"/*.desktop; do
            [ -f "$f" ] || continue
            case "$vistos" in *" $(basename "$f") "*) continue ;; esac
            grep -qE '^Categories=.*WebBrowser|^MimeType=.*x-scheme-handler/https' "$f" || continue
            grep -qE '^NoDisplay=true' "$f" && continue
            vistos="$vistos$(basename "$f") "
            basename "$f"
        done
    done < <(_pastas_desktop)
}

# Preenche NAV_* a partir de um .desktop (Linux)
_resolver_desktop() {
    local arq exec nome tok
    arq="$(_arquivo_desktop "$1")" || return 1
    exec="$(_campo_desktop "$arq" Exec)"; [ -n "$exec" ] || return 1
    nome="$(_campo_desktop "$arq" Name)"
    NAV_TIPO="$(_motor_navegador "$1 $exec $nome")"; [ -n "$NAV_TIPO" ] || return 1
    NAV_ARGV=()
    # Códigos de campo (%u, %U...) e os marcadores @@ do Flatpak saem; aspas em volta de um item também
    set -f
    for tok in $exec; do
        case "$tok" in %?|@@|@@u|@@f) continue ;; esac
        tok="${tok#\"}"; tok="${tok%\"}"; NAV_ARGV+=("$tok")
    done
    set +f
    [ "${#NAV_ARGV[@]}" -gt 0 ] || return 1
    command -v "${NAV_ARGV[0]}" >/dev/null 2>&1 || return 1
    NAV_SANDBOX=''
    if [ "$(basename "${NAV_ARGV[0]}")" = flatpak ]; then NAV_SANDBOX="flatpak:${NAV_ARGV[${#NAV_ARGV[@]}-1]}"
    else for tok in "${NAV_ARGV[@]}"; do case "$tok" in /snap/bin/*) NAV_SANDBOX="snap:$(basename "$tok")" ;; esac; done; fi
    NAV_ID="desktop:$1"; NAV_NOME="${nome:-${1%.desktop}}"; NAV_CHAVE="$(slug "${1%.desktop}")"
    NAV_EXE="${NAV_ARGV[0]}"; NAV_APP=''
    return 0
}

resolver_navegador() {
    local id="$1" c
    case "$id" in desktop:*) [ "$SO" = linux ] && _resolver_desktop "${id#desktop:}"; return ;; esac
    navegador_valido "$id" || return 1
    NAV_ID="$id"; NAV_CHAVE="$id"; NAV_NOME="$(_app_navegador "$id")"; NAV_APP=''; NAV_SANDBOX=''
    NAV_TIPO=chromium; [ "$id" = firefox ] && NAV_TIPO=firefox
    if [ "$SO" = mac ]; then
        NAV_APP="$(app_mac "$(_app_navegador "$id")")" || return 1
        NAV_EXE="$(binario_app "$NAV_APP")" || return 1
        NAV_ARGV=("$NAV_EXE"); return 0
    fi
    for c in $(_comandos_navegador "$id"); do command -v "$c" >/dev/null 2>&1 && { NAV_EXE="$(command -v "$c")"; NAV_ARGV=("$NAV_EXE"); return 0; }; done
    return 1
}

# Navegador padrão do sistema: no Mac um dos conhecidos; no Linux "desktop:<arquivo>"
_navegador_padrao() {
    if [ "$SO" = mac ]; then
        local id; id="$(defaults read com.apple.LaunchServices/com.apple.launchservices.secure LSHandlers 2>/dev/null | awk '
            /LSHandlerRoleAll = / { v = $3; gsub(/[";]/, "", v); if (v != "-") papel = v }
            /LSHandlerURLScheme = https;/ { print papel; exit }
            /^    }/ { papel = "" }')"
        case "$(minusculo "$id")" in
            com.google.chrome) echo chrome ;; org.chromium.chromium) echo chromium ;; com.microsoft.edgemac) echo edge ;;
            com.brave.browser) echo brave ;; com.vivaldi.vivaldi) echo vivaldi ;; com.operasoftware.opera) echo opera ;;
            org.mozilla.firefox) echo firefox ;;
        esac
        return
    fi
    local d; d="${CMC_NAVEGADOR_PADRAO-$(xdg-settings get default-web-browser 2>/dev/null)}"
    [ -n "$d" ] && echo "desktop:$d"
}

# O navegador de NAV_* está aberto agora? Pelo nome do processo, pelo Flatpak ou pelo
# caminho do Snap. CMC_ABERTOS (nomes de processo separados por espaço) substitui nos testes.
_navegador_aberto() {
    local nomes n base
    if [ "$SO" = mac ]; then
        nomes="$(_app_navegador "$NAV_ID")"
        if [ -n "${CMC_ABERTOS+x}" ]; then case " $CMC_ABERTOS " in *" $nomes "*) return 0 ;; esac; return 1; fi
        pgrep -xq "$nomes" 2>/dev/null; return
    fi
    if [ -z "${CMC_ABERTOS+x}" ]; then
        case "$NAV_SANDBOX" in
            flatpak:*) flatpak ps --columns=application 2>/dev/null | grep -qxF "${NAV_SANDBOX#flatpak:}"; return ;;
            snap:*) pgrep -f "/snap/${NAV_SANDBOX#snap:}/" >/dev/null 2>&1; return ;;
        esac
    fi
    base="$(basename "$NAV_EXE")"
    case "$NAV_ID" in
        chrome) nomes='chrome' ;; chromium) nomes='chromium chromium-browser' ;; edge) nomes='msedge' ;;
        brave) nomes='brave' ;; vivaldi) nomes='vivaldi-bin' ;; opera) nomes='opera' ;; firefox) nomes='firefox firefox-bin' ;;
        *) nomes="$base ${base%-browser} ${base%-browser}-bin $base-bin ${NAV_SANDBOX#*:}" ;;
    esac
    if [ -n "${CMC_ABERTOS+x}" ]; then
        for n in $nomes; do case " $CMC_ABERTOS " in *" $n "*) return 0 ;; esac; done; return 1
    fi
    for n in $nomes; do pgrep -x "$n" >/dev/null 2>&1 && return 0; done
    return 1
}

# Candidatos na ordem: o padrão primeiro, depois os conhecidos, depois os .desktop
_candidatos_navegador() {
    local p n; p="$(_navegador_padrao)"; [ -n "$p" ] && echo "$p"
    printf '%s\n' "${NAVEGADORES[@]}"
    [ "$SO" = mac ] && return
    _navegadores_desktop | while IFS= read -r n; do echo "desktop:$n"; done
} 2>/dev/null   # quem lê para no primeiro que serve, e o echo seguinte reclamaria do pipe fechado

navegador_usuario() {
    local falso="${CMC_NAVEGADOR_FALSO:-$CMC_EXE_FALSO}"
    if [ -n "$falso" ] && [ -z "$CMC_PASTAS_DESKTOP" ]; then
        NAV_ID=chrome; NAV_CHAVE=chrome; NAV_NOME='Google Chrome'; NAV_EXE="$falso"; NAV_ARGV=("$falso"); NAV_APP=''; NAV_TIPO=chromium; NAV_SANDBOX=''
        return 0
    fi
    local c primeiro='' vistos=' ' exe
    while IFS= read -r c; do
        resolver_navegador "$c" || continue
        exe="$NAV_EXE|$NAV_SANDBOX"   # o mesmo navegador aparece pelo nome e pelo .desktop
        case "$vistos" in *" $exe "*) continue ;; esac
        vistos="$vistos$exe "
        [ -z "$primeiro" ] && primeiro="$c"
        _navegador_aberto && return 0
    done < <(_candidatos_navegador)
    [ -n "$primeiro" ] && resolver_navegador "$primeiro"
}

navegador_conta() { [ -n "${C_NAV[$1]}" ] && resolver_navegador "${C_NAV[$1]}" && return 0; navegador_usuario; }

# Navegador em Flatpak ou Snap só enxerga a própria área: a pasta de perfil vai para lá
pasta_no_navegador() {
    local rel="${1#$RAIZ_MULTI/}"; rel="$(printf '%s' "$rel" | tr '/' '_')"
    case "$NAV_SANDBOX" in
        flatpak:*) printf '%s' "$HOME/.var/app/${NAV_SANDBOX#flatpak:}/data/techhub/$rel" ;;
        snap:*)    printf '%s' "$HOME/snap/${NAV_SANDBOX#snap:}/common/techhub/$rel" ;;
        *)         printf '%s' "$1" ;;
    esac
}

# Abre o navegador com uma pasta só desta conta: nunca tem a sessão de outra
abrir_navegador_isolado() {
    local pasta url="$2" app="$3"
    pasta="$(pasta_no_navegador "$1")"; mkdir -p "$pasta"
    if [ "$NAV_TIPO" = firefox ]; then nohup "${NAV_ARGV[@]}" -profile "$pasta" -no-remote -new-instance "$url" >/dev/null 2>&1 &
    elif [ "$app" = app ]; then nohup "${NAV_ARGV[@]}" --user-data-dir="$pasta" --no-first-run --no-default-browser-check --app="$url" >/dev/null 2>&1 &
    else nohup "${NAV_ARGV[@]}" --user-data-dir="$pasta" --no-first-run --no-default-browser-check "$url" >/dev/null 2>&1 &
    fi
}

# Abre uma página no perfil de sempre do navegador, com os logins dele
abrir_no_navegador() {
    if [ -n "$NAV_APP" ]; then open -a "$NAV_APP" "$1"
    else nohup "${NAV_ARGV[@]}" "$1" >/dev/null 2>&1 & fi
}

# Grava um campo de uma conta (o navegador do app web) no contas.json
gravar_campo_conta() {
    local plat="${C_PLAT[$1]}" nome="${C_NOME[$1]}" campo="$2" valor="$3" j
    ler_contas; j="$(indice_conta "$plat" "$nome")" || return
    case "$campo" in navegador) C_NAV[$j]="$valor" ;; email) C_EMAIL[$j]="$valor" ;; esac
    gravar_contas
}

# --- Abrir uma conta ---
iniciar_conta() {
    local i="$1"; shift
    local plat="${C_PLAT[$i]}" tipo p exe
    tipo="$(tipo_plataforma "$plat")"
    p="$(pids_da_conta "$i" | head -1)"
    if [ "$tipo" = web ]; then
        [ -n "$p" ] && ativar_pid "$p" && return 0
        navegador_conta "$i" || return 1
        [ -z "${C_NAV[$i]}" ] && [ -z "$CMC_NAVEGADOR_FALSO$CMC_EXE_FALSO" ] && gravar_campo_conta "$i" navegador "$NAV_ID"   # o login dela mora neste navegador
        abrir_navegador_isolado "$(pasta_conta "$i")" "$URL_CHATGPT" app
        return 0
    fi
    exe="$(exe_plataforma "$plat")" || return 1
    if [ "$tipo" = claude ]; then
        if [ "${C_PRINC[$i]}" = 1 ]; then
            [ -n "$p" ] && ativar_pid "$p" && return 0
            iniciar_claude ''   # sem janela à vista, abrir de novo faz o app mostrar a dele
        else
            mkdir -p "$(pasta_conta "$i")"
            iniciar_claude "$(pasta_conta "$i")" "$@"   # já aberta: o próprio Claude traz a janela
        fi
        return 0
    fi
    if [ "${C_PRINC[$i]}" = 1 ]; then
        [ -n "$p" ] && ativar_pid "$p" && return 0
        if [ "$SO" = mac ] && [ -d "$exe" ]; then open -a "$exe"; else nohup "$exe" >/dev/null 2>&1 & fi
        return 0
    fi
    local dados home bin; dados="$(dados_conta "$i")"; home="$(codex_home_conta "$i")"
    bin="$(binario_app "$exe")" || return 1
    mkdir -p "$dados"; [ -n "$home" ] && mkdir -p "$home"
    if [ -n "$home" ]; then CODEX_HOME="$home" nohup "$bin" --user-data-dir="$dados" "$@" >/dev/null 2>&1 &
    else nohup "$bin" --user-data-dir="$dados" "$@" >/dev/null 2>&1 &
    fi
    return 0
}

# --- Login, lido da pasta de dados de cada conta ---
# A sessão do Claude fica cifrada no config.json; vazia, o campo tem 44 caracteres.
# No macOS, o Claude 18.57950.2 guarda o token no Keychain e deixa no config.json só
# uma referência de 28 caracteres (medido por quem testa no Mac em 10/12/2026). Ali o
# tamanho não decide: com referência e conta conhecida, há login.
claude_logado_em() {
    local token; token="$(ler_json "$1/config.json" 'oauth:tokenCacheV2')" || return 1
    [ "${#token}" -gt 100 ] && return 0
    [ "$SO" = mac ] && [ -n "$token" ] && [ "${#token}" -ne 44 ] || return 1
    local uuid; uuid="$(ler_json "$1/config.json" 'lastKnownAccountUuid')"
    [ "${#uuid}" -ge 32 ]
}
conta_logada() { claude_logado_em "$(pasta_perfil "$1")"; }   # Claude com perfil, pelo nome
uuid_em() { ler_json "$1/config.json" 'lastKnownAccountUuid'; }
uuid_da_conta() { uuid_em "$(pasta_perfil "$1")"; }

# Login da conta i: "1", "0" ou vazio (a ferramenta não sabe ler o login desta plataforma)
logado_conta() {
    case "$(tipo_plataforma "${C_PLAT[$1]}")" in
        claude) if claude_logado_em "$(pasta_conta "$1")"; then echo 1; else echo 0; fi ;;
        codex)  local r; r="$(_json login-codex "$(codex_home_conta "$1")/auth.json")"; echo "${r:-0}" ;;
    esac
}

# --- E-mail da conta, lido do próprio login ---
# Codex: o e-mail está no id_token do login do CODEX_HOME (só a parte pública do token).
# Claude: o claude.ai guarda o e-mail da conta no IndexedDB do perfil; vale o
# endereço que domina, porque um que aparece uma vez pode ser citação numa conversa.
email_claude_em() {
    local base="$1/IndexedDB"
    [ -d "$base" ] || return
    local contagem; contagem="$(find "$base" -path '*claude.ai*' -type f -size -20M -print0 2>/dev/null |
        xargs -0 grep -aohE '[A-Za-z0-9._%+-]{2,}@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' 2>/dev/null |
        tr '[:upper:]' '[:lower:]' | grep -vE 'noreply|no-reply|example|anthropic\.com|sentry' | sort | uniq -c | sort -rn | head -2)"
    [ -z "$contagem" ] && return
    local n1 e1 n2
    read -r n1 e1 <<< "$(printf '%s\n' "$contagem" | sed -n 1p)"
    n2="$(printf '%s\n' "$contagem" | sed -n 2p | awk '{ print $1 }')"
    [ "${n1:-0}" -ge 5 ] && { [ -z "$n2" ] || [ "$n1" -ge $((3 * n2)) ]; } && printf '%s' "$e1"
}

email_conta() {
    case "$(tipo_plataforma "${C_PLAT[$1]}")" in
        codex)  local e; e="$(_json email-jwt "$(codex_home_conta "$1")/auth.json")"; email_valido "$e" && printf '%s' "$e" ;;
        claude) email_claude_em "$(pasta_conta "$1")" ;;
    esac
}

# Data do arquivo de login da conta; vazio quando a plataforma não tem onde ler o e-mail
marca_login() {
    local arq
    case "$(tipo_plataforma "${C_PLAT[$1]}")" in
        claude) arq="$(pasta_conta "$1")/config.json" ;;
        codex)  arq="$(codex_home_conta "$1")/auth.json" ;;
        *) return ;;
    esac
    [ -f "$arq" ] && mtime "$arq"
}

# E-mail registrado de uma conta do Claude com perfil (usado pelo login do Google)
email_da_conta() { local i; i="$(indice_conta claude "$1")" && printf '%s' "${C_EMAIL[$i]}"; }

# Situação de uma conta, como o cadastro mostra
situacao_conta() {
    local i="$1" s extra='' ab login
    exe_plataforma "${C_PLAT[$i]}" >/dev/null || { echo 'app não instalado'; return; }
    [ "${C_PRINC[$i]}" = 1 ] && extra=' · app padrão'
    ab="$(estado_abertura "$i")"; [ -n "$ab" ] && extra="$extra · $ab"
    login="$(logado_conta "$i")"
    case "$login" in 1) s='com login' ;; 0) s='sem login' ;; *) s='pronta' ;; esac
    echo "$s$extra"
}

# Situação para a janela de escolha: nao-instalado, aberta, segundo-plano, sem-login ou pronta.
# Quem já leu a abertura e o login passa os dois em $2 e $3, para não ler de novo.
estado_conta() {
    local i="$1" ab login
    exe_plataforma "${C_PLAT[$i]}" >/dev/null || { echo nao-instalado; return; }
    if [ $# -ge 3 ]; then ab="$2"; else ab="$(estado_abertura "$i")"; fi
    [ "$ab" = aberta ] && { echo aberta; return; }
    [ "$ab" = 'segundo plano' ] && { echo segundo-plano; return; }
    if [ $# -ge 3 ]; then login="$3"; else login="$(logado_conta "$i")"; fi
    if [ "$login" = 0 ]; then echo sem-login; else echo pronta; fi
}

# --- A lista acompanha os logins, sem precisar de cadastro ---
# 1. Contas principais: o Claude sem perfil e o Codex de sempre, se logados, entram
#    na lista; não entram se o mesmo login já está numa conta da lista, nem se a
#    pessoa a tirou de lá antes (.estado/principais-ignoradas).
# 2. O e-mail do login vale: preenche o que falta e corrige o que mudou.
# 3. Conta do Codex criada sem nome ("Nova conta ...") passa a se chamar pelo e-mail.
# Deixa em SYNC_MUDOU quantas mudanças fez.
sincronizar_contas() {
    SYNC_MUDOU=0; ler_contas || return 1
    local ignoradas="$ESTADO/principais-ignoradas" i tem uuid e nome
    tem=0; for i in "${!C_PLAT[@]}"; do [ "${C_PLAT[$i]}" = claude ] && [ "${C_PRINC[$i]}" = 1 ] && tem=1; done
    if [ "$tem" = 0 ] && ! grep -qx claude "$ignoradas" 2>/dev/null && [ -d "$PASTA_PADRAO" ] && claude_logado_em "$PASTA_PADRAO"; then
        uuid="$(uuid_em "$PASTA_PADRAO")"; local repetida=0
        if [ -n "$uuid" ]; then for i in "${!C_PLAT[@]}"; do
            [ "${C_PLAT[$i]}" = claude ] && [ "${C_PRINC[$i]}" = 0 ] && [ "$(uuid_em "$(pasta_conta "$i")")" = "$uuid" ] && repetida=1
        done; fi
        if [ "$repetida" = 0 ]; then
            e="$(email_claude_em "$PASTA_PADRAO")"
            if [ -n "$e" ]; then nome="$(nome_do_email "$e" claude)"; else nome='Principal'; fi
            _acrescentar_conta claude "$nome" "$e" 1 '' 0 && SYNC_MUDOU=$((SYNC_MUDOU + 1))
        fi
    fi
    tem=0; for i in "${!C_PLAT[@]}"; do [ "${C_PLAT[$i]}" = codex ] && [ "${C_PRINC[$i]}" = 1 ] && tem=1; done
    if [ "$tem" = 0 ] && ! grep -qx codex "$ignoradas" 2>/dev/null && exe_plataforma codex >/dev/null; then
        e="$(_json email-jwt "$(codex_home_principal)/auth.json")"
        if email_valido "$e"; then
            local ja=0; for i in "${!C_PLAT[@]}"; do [ "${C_PLAT[$i]}" = codex ] && [ "${C_EMAIL[$i]}" = "$e" ] && ja=1; done
            [ "$ja" = 0 ] && _acrescentar_conta codex "$(nome_do_email "$e" codex)" "$e" 1 '' 0 && SYNC_MUDOU=$((SYNC_MUDOU + 1))
        fi
    fi

    # Ler o e-mail do Claude varre o IndexedDB: só se relê quando o arquivo de login mudou
    local vistos="$ESTADO/logins-lidos.tsv" novos chave marca antiga de
    novos="$(mktemp)"; [ -f "$vistos" ] && cp "$vistos" "$novos"
    for i in "${!C_NOME[@]}"; do
        chave="${C_PLAT[$i]}|${C_NOME[$i]}|${C_PRINC[$i]}"
        marca="$(marca_login "$i")"; [ -z "$marca" ] && continue
        antiga="$(awk -F'\t' -v k="$chave" '$1 == k { print $2 }' "$novos")"
        [ "$antiga" = "$marca" ] && [[ "${C_NOME[$i]}" != 'Nova conta '* ]] && continue
        e="$(email_conta "$i")"
        awk -F'\t' -v k="$chave" '$1 != k' "$novos" > "$novos.t"; printf '%s\t%s\n' "$chave" "$marca" >> "$novos.t"; mv "$novos.t" "$novos"
        [ -n "$e" ] && [ "$e" != "${C_EMAIL[$i]}" ] && { C_EMAIL[$i]="$e"; SYNC_MUDOU=$((SYNC_MUDOU + 1)); }
        if [ -n "$e" ] && [ "${C_PLAT[$i]}" = codex ] && [ "${C_PRINC[$i]}" = 0 ] && [[ "${C_NOME[$i]}" == 'Nova conta '* ]] && [ -z "$(pids_da_conta "$i")" ]; then
            de="$(pasta_conta "$i")"
            local antigo="${C_NOME[$i]}"; C_NOME[$i]='__renomeando__'
            nome="$(nome_do_email "$e" codex)"; C_NOME[$i]="$antigo"
            if [ ! -e "$de" ] || mv "$de" "$(dirname "$de")/$nome" 2>/dev/null; then C_NOME[$i]="$nome"; SYNC_MUDOU=$((SYNC_MUDOU + 1)); fi
        fi
    done
    mv -f "$novos" "$vistos"
    [ "$SYNC_MUDOU" -gt 0 ] && gravar_contas
    return 0
}

# --- Conversas que a conta tem no Claude sem perfil e faltam no perfil dela ---
# Preenche TRAZER_DE / TRAZER_PARA e TRAZER_CONVERSAS. Só o que falta, nunca substitui.
listar_conversas_para_trazer() {
    TRAZER_DE=(); TRAZER_PARA=(); TRAZER_CONVERSAS=0
    local uuid; uuid="$(uuid_da_conta "$1")"
    [ -z "$uuid" ] && return 1
    local destino; destino="$(pasta_perfil "$1")"
    local tipo arq rel
    for tipo in claude-code-sessions local-agent-mode-sessions; do
        local src="$PASTA_PADRAO/$tipo/$uuid"
        [ -d "$src" ] || continue
        while IFS= read -r -d '' arq; do
            rel="${arq#"$src"/}"
            if [ ! -e "$destino/$tipo/$uuid/$rel" ]; then
                TRAZER_DE+=("$arq"); TRAZER_PARA+=("$destino/$tipo/$uuid/$rel")
                [ "$tipo" = claude-code-sessions ] && [[ "$arq" == *.json ]] && TRAZER_CONVERSAS=$((TRAZER_CONVERSAS + 1))
            fi
        done < <(find "$src" -type f -print0)
    done
    return 0
}

copiar_conversas() {
    local registro; registro="$REGISTROS/conversas-copiadas-$1-$(date +%Y%m%d-%H%M%S).txt"
    local i
    for i in "${!TRAZER_DE[@]}"; do
        mkdir -p "$(dirname "${TRAZER_PARA[$i]}")"
        cp -n "${TRAZER_DE[$i]}" "${TRAZER_PARA[$i]}" && echo "${TRAZER_PARA[$i]}" >> "$registro"
    done
    printf '%s' "$registro"
}

# macOS: troca da pasta padrão feita pelo login pelo Google (entrar-google.sh).
# A marca $ESTADO/login-google tem o PID do login e a pasta da conta para onde o link aponta.
PAUSADA_PADRAO="$PASTA_PADRAO.cmc-pausado"
AVISO_PASTA_PADRAO=''

# O link no lugar da pasta padrão é da ferramenta: aponta para a pasta gravada na marca,
# ou, sem marca, para um perfil Claude-<Nome> com a pasta pausada ao lado
link_padrao_da_ferramenta() {
    [ -L "$PASTA_PADRAO" ] || return 1
    local alvo marcado; alvo="$(readlink "$PASTA_PADRAO")"
    marcado="$(sed -n 2p "$ESTADO/login-google" 2>/dev/null)"
    [ -n "$alvo" ] || return 1
    [ -n "$marcado" ] && [ "$alvo" = "$marcado" ] && return 0
    [ -d "$PAUSADA_PADRAO" ] && case "$alvo" in "$RAIZ_PERFIS/Claude-"*) return 0 ;; esac
    return 1
}

# Desfaz a troca sem apagar pasta: tira só o link da ferramenta e devolve a pausada.
# Código 1 quando a pasta padrão e a pausada existem juntas: aí nada é mexido.
desfazer_troca_padrao() {
    link_padrao_da_ferramenta && rm -f "$PASTA_PADRAO"
    if [ -e "$PAUSADA_PADRAO" ] && { [ -e "$PASTA_PADRAO" ] || [ -L "$PASTA_PADRAO" ]; }; then
        AVISO_PASTA_PADRAO="Existem ao mesmo tempo a pasta padrão do Claude e a cópia guardada por um login pelo Google:\n\n$PASTA_PADRAO\n$PAUSADA_PADRAO\n\nNada foi apagado nem trocado, e a ferramenta não resolve isto sozinha. Com todos os Claude fechados, veja no Finder qual das duas tem as suas conversas. Se for a .cmc-pausado: renomeie a outra (por exemplo, acrescentando -antiga ao nome) e depois tire .cmc-pausado do nome da guardada. Se for a padrão: renomeie a .cmc-pausado para outro nome e guarde-a até ter certeza."
        registrar "pasta padrão e pausada existem juntas; nada mexido"
        return 1
    fi
    [ -d "$PAUSADA_PADRAO" ] && [ ! -e "$PASTA_PADRAO" ] && mv "$PAUSADA_PADRAO" "$PASTA_PADRAO"
    [ -L "$PASTA_PADRAO" ] || [ -e "$PAUSADA_PADRAO" ] || rm -f "$ESTADO/login-google"
    return 0
}

# Troca deixada por um login interrompido: desfeita na abertura de qualquer script da ferramenta
reparar_pasta_padrao() {
    [ "$SO" = mac ] || return 0
    local dono
    [ -L "$PASTA_PADRAO" ] || [ -e "$PAUSADA_PADRAO" ] || return 0
    dono="$(sed -n 1p "$ESTADO/login-google" 2>/dev/null)"
    # login em andamento; PID reaproveitado por outro programa não conta
    [ -n "$dono" ] && ps -p "$dono" -o args= 2>/dev/null | grep -q entrar-google && return 0
    if [ -e "$PAUSADA_PADRAO" ] && [ -e "$PASTA_PADRAO" ] && ! link_padrao_da_ferramenta; then
        desfazer_troca_padrao
    else
        [ -n "$(pids_conta '')" ] && return 0
        desfazer_troca_padrao
    fi
    local r=$?
    [ $r = 1 ] && declare -F ui_mensagem >/dev/null && ui_mensagem aviso 'Pasta do Claude: duas versões' "$AVISO_PASTA_PADRAO"
    return $r
}

# Apaga a pasta de uma conta só se for a subpasta dela em RAIZ_MULTI/<plataforma>: nunca a raiz,
# caminho vazio, outro lugar ou link
apagar_pasta_conta() {
    local plat="$1" nome="$2" pasta="$3"
    case "$nome" in ''|.|..|*/*) return 1 ;; esac
    [ -n "$plat" ] && [ -n "$RAIZ_MULTI" ] || return 1
    [ "$pasta" = "$RAIZ_MULTI/$plat/$nome" ] || return 1
    [ -L "$pasta" ] && return 1
    rm -rf "$pasta"
}

# --- Ícone: o símbolo do app com um selo colorido e as iniciais da conta ---
# Só o Claude tem a imagem do app no pacote; as outras plataformas levam a sigla
# delas num quadrado com a cor de cada uma.
CORES=('#2563EB' '#16A34A' '#9333EA' '#DC2626' '#0891B2' '#CA8A04' '#DB2777' '#4F46E5' '#059669' '#EA580C')
_base_plataforma() {
    case "$1" in
        codex) echo '#111111 CX' ;; chatgpt) echo '#10A37F GPT' ;; antigravity) echo '#4285F4 AG' ;; antigravity-ide) echo '#34A853 AG' ;;
        cursor) echo '#222222 CU' ;; vscode) echo '#007ACC VS' ;; windsurf) echo '#0B7A75 WS' ;;
    esac
}
# Cor e iniciais do selo de uma conta: escreve "cor iniciais"
selo_icone() {
    local nome="$1" selo="${2:-}" soma=0 c
    local maiusc; maiusc="$(printf '%s' "$nome" | tr '[:lower:]' '[:upper:]')"
    for ((c = 0; c < ${#maiusc}; c++)); do soma=$((soma + $(printf '%d' "'${maiusc:$c:1}"))); done
    local ini="$selo"
    [ -z "$ini" ] && ini="$(printf '%s' "$maiusc" | sed -E 's/[^[:alnum:]]//g' | cut -c1-2)"
    printf '%s %s' "${CORES[$((soma % ${#CORES[@]}))]}" "$ini"
}
gerar_icone_svg() {
    local nome="$1" destino="$2" selo="${3:-}" plat="${4:-claude}"
    local cor ini; read -r cor ini <<< "$(selo_icone "$nome" "$selo")"
    local fundo
    if [ "$plat" = claude ]; then
        fundo="<image width=\"256\" height=\"256\" xlink:href=\"data:image/png;base64,$(base64 < "$RECURSOS/claude-base.png" | tr -d '\n')\"/>"
    else
        local corp sigla; read -r corp sigla <<< "$(_base_plataforma "$plat")"
        fundo="<rect x=\"8\" y=\"8\" width=\"200\" height=\"200\" rx=\"44\" fill=\"$corp\"/><text x=\"108\" y=\"108\" dy=\"0.35em\" text-anchor=\"middle\" font-family=\"DejaVu Sans, Helvetica, Arial, sans-serif\" font-weight=\"bold\" font-size=\"72\" fill=\"#ffffff\">$sigla</text>"
    fi
    cat > "$destino" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="256" height="256" viewBox="0 0 256 256">
  $fundo
  <circle cx="192" cy="192" r="63" fill="$cor"/>
  <text x="192" y="192" dy="0.35em" text-anchor="middle" font-family="DejaVu Sans, Helvetica, Arial, sans-serif" font-weight="bold" font-size="46" fill="#ffffff">$ini</text>
</svg>
SVG
}

# Arquivo de ícone da conta i (sem extensão); o Claude com perfil mantém o nome de antes
icone_conta() {
    if [ "${C_PLAT[$1]}" = claude ] && [ "${C_PRINC[$1]}" = 0 ]; then printf '%s/%s' "$ICONES" "$(slug "${C_NOME[$1]}")"
    else printf '%s/%s-%s' "$ICONES" "${C_PLAT[$1]}" "$(slug "${C_NOME[$1]}")"; fi
}

# No Mac o atalho é um .app e o ícone precisa ser .icns, feito a partir do SVG
gerar_icns() {
    local svg="$1" destino="$2" tmp; tmp="$(mktemp -d)"
    qlmanage -t -s 1024 -o "$tmp" "$svg" >/dev/null 2>&1
    local png="$tmp/$(basename "$svg").png"
    [ -f "$png" ] || cp "$RECURSOS/claude-base.png" "$png"   # sem QuickLook: ícone sem selo
    local set="$tmp/icone.iconset"; mkdir -p "$set"
    local t
    for t in 16 32 128 256 512; do
        sips -z $t $t "$png" --out "$set/icon_${t}x${t}.png" >/dev/null 2>&1
        sips -z $((t * 2)) $((t * 2)) "$png" --out "$set/icon_${t}x${t}@2x.png" >/dev/null 2>&1
    done
    iconutil -c icns "$set" -o "$destino" 2>/dev/null
    rm -rf "$tmp"
}

# Antes de qualquer script seguir, desfaz a troca da pasta padrão deixada por um login interrompido
reparar_pasta_padrao || :
