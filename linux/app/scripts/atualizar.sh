#!/usr/bin/env bash
# Procura e instala uma versão nova do TechHub, pelas releases do GitHub.
#
#   atualizar.sh                 com janela: procura agora, pergunta e instala
#   atualizar.sh --consultar     sem janela, no máximo uma consulta por dia; instala só se a
#                                opção de atualizar sozinho estiver ligada
#   atualizar.sh --novidade      código 0 se a última consulta achou versão nova que ainda não
#                                foi oferecida hoje (não usa a internet)
#   atualizar.sh --sozinho ligar|desligar
#
# A consulta lê só o versao.txt da última release e não envia nada sobre a pessoa. O pacote é
# conferido pelo SHA-256 antes de rodar. O hash vem da mesma release: ele pega download
# corrompido ou trocado no caminho, não uma conta do GitHub invadida.
# CMC_ATUALIZACAO aponta uma pasta local no lugar do GitHub, para os testes.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"

REPOSITORIO='SaLuanVitor/techhub'
if [ "$SO" = mac ]; then PACOTE='techhub-macos.zip'; else PACOTE='techhub-linux.tar.gz'; fi
ACHADA="$ESTADO/atualizacao"; OFERECIDA="$ESTADO/atualizacao-oferecida"; SOZINHO="$ESTADO/atualizar-sozinho"
GUARDADA="$ESTADO/versao-anterior"; TRAVA="$ESTADO/atualizando"

anotar() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$REGISTROS/atualizacao.log"; }
versao_valida() { printf '%s' "$1" | grep -Eq '^[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}$'; }
versao_maior() {   # $1 é maior que $2?
    versao_valida "$1" && versao_valida "$2" || return 1
    local a b i; IFS=. read -r -a a <<< "$1"; IFS=. read -r -a b <<< "$2"
    for i in 0 1 2; do
        [ "$((10#${a[$i]}))" -gt "$((10#${b[$i]}))" ] && return 0
        [ "$((10#${a[$i]}))" -lt "$((10#${b[$i]}))" ] && return 1
    done
    return 1
}
versao_do_arquivo() { sed -n "s/^VERSAO='\([^']*\)'.*/\1/p" "$1" 2>/dev/null | head -n 1; }
soma() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

# Baixa um arquivo da última release ou da release de uma versão ($3)
baixar() {
    if [ -n "$CMC_ATUALIZACAO" ]; then cp "$CMC_ATUALIZACAO/$1" "$2" 2>/dev/null; return; fi
    local url="https://github.com/$REPOSITORIO/releases/latest/download/$1"
    [ -n "$3" ] && url="https://github.com/$REPOSITORIO/releases/download/v$3/$1"
    if command -v curl >/dev/null 2>&1; then curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 -o "$2" "$url"
    elif command -v wget >/dev/null 2>&1; then wget -q --https-only --timeout=30 -O "$2" "$url"
    else return 1; fi
}

nova() { local v; v="$(cat "$ACHADA" 2>/dev/null)"; versao_maior "$v" "$VERSAO" && printf '%s' "$v"; }
recente() { [ -f "$1" ] && [ "$(( $(date +%s) - $(mtime "$1") ))" -lt 86400 ]; }

procurar() {   # código 1 se não deu para consultar
    local tmp v; tmp="$(mktemp)" || return 1
    if ! baixar versao.txt "$tmp"; then rm -f "$tmp"; anotar 'consulta falhou: a release não respondeu'; return 1; fi
    v="$(head -n 1 "$tmp" | tr -d '[:space:]')"; rm -f "$tmp"
    versao_valida "$v" || { anotar 'consulta falhou: a release não informa uma versão válida'; return 1; }
    printf '%s\n' "$v" > "$ACHADA"
}

# Devolve a versão guardada. Troca o arquivo inteiro de uma vez: um script que esteja rodando
# continua lendo o antigo
repor() {
    local d f nome
    for f in "$SCRIPTS"/*; do [ -e "$GUARDADA/scripts/$(basename "$f")" ] || rm -f "$f"; done
    for d in scripts recursos; do
        for f in "$GUARDADA/$d"/*; do nome="$(basename "$f")"; cp -p "$f" "$PASTA/$d/.novo-$nome" && mv -f "$PASTA/$d/.novo-$nome" "$PASTA/$d/$nome"; done
    done
    [ -f "$GUARDADA/LEIA-ME.md" ] && cp "$GUARDADA/LEIA-ME.md" "$PASTA/LEIA-ME.md"
    [ -f "$GUARDADA/mac/TechHub" ] && { cp -p "$GUARDADA/mac/TechHub" "$PASTA/mac/.novo" && mv -f "$PASTA/mac/.novo" "$PASTA/mac/TechHub"; }
    "$SCRIPTS/configurar.sh" --silencioso >/dev/null 2>&1
}

MOTIVO=''
falha() { MOTIVO="$1"; anotar "$VERSAO para $ALVO: $1"; return 1; }

# Baixa, confere e instala. Contas, logins e conversas não são tocados, e nenhum app é fechado.
instalar() {
    ALVO="$1"
    versao_maior "$ALVO" "$VERSAO" || { falha 'Não há versão mais nova.'; return 1; }
    local dono tmp rc; dono="$(sed -n 1p "$ESTADO/login-google" 2>/dev/null)"
    if [ -n "$dono" ] && kill -0 "$dono" 2>/dev/null; then falha 'Há um login pelo Google em andamento. Termine o login e tente de novo.'; return 1; fi
    # mkdir é a trava: só um processo consegue criar. Trava de quem já morreu não vale
    if ! mkdir "$TRAVA" 2>/dev/null; then
        dono="$(cat "$TRAVA/pid" 2>/dev/null)"
        if [ -n "$dono" ] && kill -0 "$dono" 2>/dev/null; then falha 'Outra atualização já está em andamento.'; return 1; fi
        rm -rf "${ESTADO:?}/atualizando"; mkdir "$TRAVA" 2>/dev/null || { falha 'Outra atualização já está em andamento.'; return 1; }
    fi
    echo $$ > "$TRAVA/pid"
    if tmp="$(mktemp -d)"; then _instalar_em "$tmp"; rc=$?; rm -rf "${tmp:?}"
    else falha 'Sem espaço ou permissão na pasta temporária.'; rc=1; fi
    rm -rf "${ESTADO:?}/atualizando"
    return $rc
}
_instalar_em() {
    local tmp="$1" esperado raiz f arquivo="$1/$PACOTE"
    ui_progresso_texto 'Baixando o pacote'
    { baixar SHA256SUMS.txt "$tmp/somas" "$ALVO" && baixar "$PACOTE" "$arquivo" "$ALVO"; } || { falha 'O download falhou. Confira a internet e tente de novo.'; return 1; }
    ui_progresso_texto 'Conferindo o pacote'
    esperado="$(awk -v p="$PACOTE" '$2 == p || $2 == "*" p { print tolower($1) }' "$tmp/somas" | grep -E '^[0-9a-f]{64}$' | head -n 1)"
    [ -n "$esperado" ] || { falha 'A release não traz o SHA-256 do pacote. Nada foi instalado.'; return 1; }
    [ "$(soma "$arquivo")" = "$esperado" ] || { falha 'O pacote baixado não confere com o SHA-256 da release. Nada foi instalado.'; return 1; }
    mkdir "$tmp/pacote"
    case "$PACOTE" in
        *.zip) ditto -x -k "$arquivo" "$tmp/pacote" 2>/dev/null ;;
        *)     tar -xzf "$arquivo" -C "$tmp/pacote" 2>/dev/null ;;
    esac || { falha 'O pacote não abriu. Nada foi instalado.'; return 1; }
    raiz="$tmp/pacote"
    [ "$SO" = mac ] && raiz="$tmp/pacote/Instalar TechHub.app/Contents/Resources/pacote"
    [ -f "$raiz/instalar.sh" ] && [ "$(versao_do_arquivo "$raiz/app/scripts/comum.sh")" = "$ALVO" ] || { falha 'O pacote não é o da versão anunciada. Nada foi instalado.'; return 1; }
    for f in "$raiz/instalar.sh" "$raiz"/app/scripts/*.sh; do
        bash -n "$f" 2>/dev/null || { falha "O pacote tem um script com defeito ($(basename "$f")). Nada foi instalado."; return 1; }
    done
    ui_progresso_texto 'Instalando'
    rm -rf "${ESTADO:?}/versao-anterior"; mkdir -p "$GUARDADA"
    cp -Rp "$PASTA/scripts" "$PASTA/recursos" "$GUARDADA/" || { falha 'Não deu para guardar a versão atual. Nada foi instalado.'; return 1; }
    cp "$PASTA/LEIA-ME.md" "$GUARDADA/" 2>/dev/null
    [ -d "$PASTA/mac" ] && cp -Rp "$PASTA/mac" "$GUARDADA/"
    if ! CMC_DESTINO="$PASTA" bash "$raiz/instalar.sh" --sem-janela >> "$REGISTROS/atualizacao.log" 2>&1 || [ "$(versao_do_arquivo "$SCRIPTS/comum.sh")" != "$ALVO" ]; then
        repor; falha "A instalação não terminou. A versão $VERSAO foi restaurada."; return 1
    fi
    anotar "atualizado de $VERSAO para $ALVO"
}

com_janela() {
    local v
    if ! procurar; then ui_mensagem aviso 'Não deu para procurar a atualização' 'Confira a internet e tente de novo.'; return 1; fi
    v="$(nova)"
    [ -n "$v" ] || { ui_mensagem info 'O TechHub está atualizado' "A versão instalada, $VERSAO, é a mais recente."; return 0; }
    date > "$OFERECIDA"
    ui_pergunta "TechHub $v disponível" "Você tem a versão $VERSAO.\n\nA lista de contas, os logins e as conversas ficam como estão, e nenhum aplicativo aberto é fechado. Se a instalação falhar, a versão atual volta." 'Atualizar agora' 'Depois' || return 0
    ui_progresso_abrir "Atualizando para $v"
    if ! instalar "$v"; then ui_progresso_fechar; ui_mensagem erro 'O TechHub não foi atualizado' "$MOTIVO"; return 1; fi
    ui_progresso_fechar
    # Perguntado uma vez só; dá para mudar depois com --sozinho
    if [ ! -f "$ESTADO/sozinho-perguntado" ] && [ ! -f "$SOZINHO" ]; then
        date > "$ESTADO/sozinho-perguntado"
        ui_pergunta "TechHub atualizado para $v" 'Instalar as próximas atualizações do TechHub sem perguntar?' 'Instalar sozinho' 'Só avisar' && date > "$SOZINHO"
    else
        ui_mensagem info "TechHub atualizado para $v" 'As contas continuam na lista.'
    fi
    return 0
}

# Numa função para o bash ler o arquivo inteiro antes: a instalação troca este script
principal() {
    mkdir -p "$ESTADO" "$REGISTROS"
    case "$1" in
        --novidade)  [ -n "$(nova)" ] && ! recente "$OFERECIDA" ;;
        --consultar)
            recente "$ACHADA" || procurar || return 1
            local v; v="$(nova)"
            if [ -n "$v" ] && [ -f "$SOZINHO" ]; then CMC_SEM_JANELA=1; instalar "$v"; fi ;;
        --sozinho)   if [ "$2" = desligar ]; then rm -f "$SOZINHO"; else date > "$SOZINHO"; fi ;;
        --abrir)     com_janela; exec "$SCRIPTS/escolher-conta.sh" ;;
        *)           com_janela ;;
    esac
}
principal "$@"; exit $?
