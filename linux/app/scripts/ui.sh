#!/usr/bin/env bash
# Janelas do TechHub: zenity no Linux, diálogos nativos no macOS.
# Carregado com ". ui.sh" depois de comum.sh. Os testes definem CMC_SEM_JANELA
# para responder sem abrir nada (a primeira opção é a escolhida).

_titulo_padrao='TechHub'

# Só as aspas são escapadas: o \n do texto vira quebra de linha no AppleScript
_osa_texto() { printf '%s' "$1" | sed 's/"/\\"/g'; }

ui_disponivel() {
    [ -n "$CMC_SEM_JANELA" ] && return 0
    [ "$SO" = mac ] && return 0
    command -v zenity >/dev/null 2>&1
}

# Janela própria do macOS (app/mac), para escolher ou gerenciar as contas. Código
# diferente de 0 quando falta o binário ou ele não abriu: quem chama usa a lista.
# Com CMC_SEM_JANELA ela só roda se CMC_JANELA_NATIVA apontar outro programa (testes).
janela_nativa() {
    local bin="${CMC_JANELA_NATIVA:-$PASTA/mac/TechHub}"
    [ "$SO" = mac ] && [ -x "$bin" ] || return 1
    [ -n "$CMC_SEM_JANELA" ] && [ -z "$CMC_JANELA_NATIVA" ] && return 1
    "$bin" "$1" "$SCRIPTS" 2>>"$REGISTROS/janela.log"
}

# O zenity lê o texto como marcação Pango: & < > de um nome de conta quebrariam a janela
_marcacao() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

# Visual do Linux, o mais perto possível das janelas do Windows dentro do zenity: título no
# roxo da marca, ícone do TechHub na janela e ícone de cada conta nas listas. Fundo, botões e
# fonte seguem o tema da área de trabalho, porque o zenity não deixa mudar.
# Tema escuro: o zenity já pinta fundo e botões pelo tema do sistema, só o roxo do título
# é nosso, e o de fundo claro some no escuro. CMC_TEMA=claro|escuro força, para os testes.
tema_escuro() {
    case "$CMC_TEMA" in escuro) return 0 ;; claro) return 1 ;; esac
    case "$GTK_THEME" in *:dark|*-dark|*-Dark|*_dark) return 0 ;; esac
    command -v gsettings >/dev/null 2>&1 || return 1
    case "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)" in *prefer-dark*) return 0 ;; esac
    case "$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null)" in *[Dd]ark*) return 0 ;; esac
    return 1
}
COR_MARCA='#6B46A5'
[ "$SO" != mac ] && tema_escuro && COR_MARCA='#D3BDF8'
# $1: título (texto puro); $2: o resto, já em marcação
_cabecalho() { printf '<span size="x-large" weight="bold" foreground="%s">%s</span>\n%s' "$COR_MARCA" "$(_marcacao "$1")" "$2"; }
_titulo() { printf '<span size="large" weight="bold" foreground="%s">%s</span>' "$COR_MARCA" "$(_marcacao "$1")"; }
# Ícone do TechHub na barra de título: só no zenity 3. O 4 avisa que --window-icon "será
# removido numa versão futura" e o trata como --icon; quando sair, passá-lo quebraria a janela
ZEN_ICONE=()
case "$(zenity --version 2>/dev/null)" in
    [12].*|3.*) [ -f "$RECURSOS/icone-techhub.svg" ] && ZEN_ICONE=(--window-icon="$RECURSOS/icone-techhub.svg") ;;
esac
# --imagelist (ícone na primeira coluna) existe no zenity 3 e no 4; sem ele, a lista vai sem ícone
zen_imagens() {
    [ -n "$ZEN_IMAGENS" ] || { if zenity --help-list 2>/dev/null | grep -q -- '--imagelist'; then ZEN_IMAGENS=1; else ZEN_IMAGENS=0; fi; }
    [ "$ZEN_IMAGENS" = 1 ]
}
# Ícone da conta i em 36 px: o zenity mostra a imagem no tamanho do arquivo, e o SVG do
# atalho tem 256. É uma cópia com outro tamanho declarado, feita quando falta ou ficou velha.
icone_lista() {
    local svg; svg="$(icone_conta "$1").svg"; local pequeno="${svg%.svg}-lista.svg"
    [ -f "$svg" ] || gerar_icone_svg "${C_NOME[$1]}" "$svg" '' "${C_PLAT[$1]}"
    if [ ! -f "$pequeno" ] || [ "$svg" -nt "$pequeno" ]; then
        sed -e '0,/width="256" height="256"/s//width="36" height="36"/' "$svg" > "$pequeno"
    fi
    printf '%s' "$pequeno"
}

# Mensagem com um botão. Tipo: info | aviso | erro
ui_mensagem() {
    local tipo="$1" titulo="$2" texto="$3"
    [ -n "$CMC_SEM_JANELA" ] && { echo "[$tipo] $titulo: $texto" >&2; return 0; }
    if [ "$SO" = mac ]; then
        local icone='note'; [ "$tipo" = aviso ] && icone='caution'; [ "$tipo" = erro ] && icone='stop'
        osascript -e "display dialog \"$(_osa_texto "$texto")\" with title \"$(_osa_texto "$titulo")\" buttons {\"OK\"} default button \"OK\" with icon $icone" >/dev/null 2>&1
    else
        local z='--info'; [ "$tipo" = aviso ] && z='--warning'; [ "$tipo" = erro ] && z='--error'
        zenity $z "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=460 --text="$(_titulo "$titulo")\n\n$(_marcacao "$texto")" 2>/dev/null
    fi
}

# Duas opções. Devolve 0 se escolheu a primeira (a principal).
ui_pergunta() {
    local titulo="$1" texto="$2" sim="${3:-Sim}" nao="${4:-Cancelar}"
    [ -n "$CMC_SEM_JANELA" ] && { [ "${CMC_RESPOSTA:-sim}" = sim ]; return; }
    if [ "$SO" = mac ]; then
        local r; r="$(osascript -e "button returned of (display dialog \"$(_osa_texto "$texto")\" with title \"$(_osa_texto "$titulo")\" buttons {\"$(_osa_texto "$nao")\", \"$(_osa_texto "$sim")\"} default button \"$(_osa_texto "$sim")\")" 2>/dev/null)"
        [ "$r" = "$sim" ]
    else
        zenity --question "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=480 --ok-label="$sim" --cancel-label="$nao" --text="$(_titulo "$titulo")\n\n$(_marcacao "$texto")" 2>/dev/null
    fi
}

# Campo de texto. Escreve o valor digitado; código 1 se cancelou.
ui_entrada() {
    local titulo="$1" rotulo="$2" valor="${3:-}"
    [ -n "$CMC_SEM_JANELA" ] && { printf '%s' "${CMC_ENTRADA:-$valor}"; return 0; }
    if [ "$SO" = mac ]; then
        osascript -e "text returned of (display dialog \"$(_osa_texto "$rotulo")\" with title \"$(_osa_texto "$titulo")\" default answer \"$(_osa_texto "$valor")\" buttons {\"Cancelar\", \"OK\"} default button \"OK\")" 2>/dev/null
    else
        # O campo de texto do zenity não lê marcação: o título vai sem negrito
        zenity --entry "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=460 --text="$titulo\n\n$rotulo" --entry-text="$valor" 2>/dev/null
    fi
}

# Escolha numa lista simples. Escreve o item escolhido; código 1 se cancelou.
ui_escolher() {
    local titulo="$1" texto="$2"; shift 2
    [ $# -eq 0 ] && return 1
    [ -n "$CMC_SEM_JANELA" ] && { printf '%s' "$1"; return 0; }
    if [ "$SO" = mac ]; then
        local itens='' i
        for i in "$@"; do itens="$itens, \"$(_osa_texto "$i")\""; done
        local r; r="$(osascript -e "choose from list {${itens#, }} with title \"$(_osa_texto "$titulo")\" with prompt \"$(_osa_texto "$texto")\"" 2>/dev/null)"
        [ -z "$r" ] || [ "$r" = false ] && return 1
        printf '%s' "$r"
    else
        zenity --list "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=460 --height=360 --text="$(_titulo "$titulo")\n$(_marcacao "$texto")" --column="${UI_COLUNA:-Conta}" --ok-label='Escolher' --cancel-label='Voltar' "$@" 2>/dev/null
    fi
}

# Janela de acompanhamento que fica aberta até o processo dono mandar fechar.
# Linux: zenity --progress lendo de um fifo. Mac: notificação a cada etapa.
ui_progresso_abrir() {
    local titulo="$1"
    [ -n "$CMC_SEM_JANELA" ] && return 0
    if [ "$SO" = mac ]; then
        PROGRESSO_TITULO="$titulo"
    else
        PROGRESSO_FIFO="$(mktemp -u)"; mkfifo "$PROGRESSO_FIFO"
        zenity --progress "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=480 --text="$titulo" --pulsate --no-cancel --auto-close < "$PROGRESSO_FIFO" 2>/dev/null &
        PROGRESSO_PID=$!
        exec 7> "$PROGRESSO_FIFO"
    fi
}
ui_progresso_texto() {
    [ -n "$CMC_SEM_JANELA" ] && { echo "[progresso] $1" >&2; return 0; }
    if [ "$SO" = mac ]; then
        osascript -e "display notification \"$(_osa_texto "$1")\" with title \"$(_osa_texto "$PROGRESSO_TITULO")\"" 2>/dev/null
    else
        printf '# %s\n' "$1" >&7
    fi
}
ui_progresso_fechar() {
    [ -n "$CMC_SEM_JANELA" ] && return 0
    [ "$SO" = mac ] && return 0
    [ -n "$PROGRESSO_FIFO" ] || return 0   # já fechada
    { printf '100\n' >&7; exec 7>&-; } 2>/dev/null
    rm -f "$PROGRESSO_FIFO"; PROGRESSO_FIFO=''
}

# Arquivo para abrir (importar). Escreve o caminho; código 1 se cancelou.
ui_arquivo_abrir() {
    local titulo="$1"
    [ -n "$CMC_SEM_JANELA" ] && { [ -n "$CMC_ARQUIVO" ] && printf '%s' "$CMC_ARQUIVO"; [ -n "$CMC_ARQUIVO" ]; return; }
    if [ "$SO" = mac ]; then
        osascript -e "POSIX path of (choose file with prompt \"$(_osa_texto "$titulo")\")" 2>/dev/null
    else
        zenity --file-selection --title="$titulo" --file-filter='Lista de contas (*.json) | *.json' 2>/dev/null
    fi
}

# Arquivo para gravar (exportar), com um nome sugerido. Código 1 se cancelou.
ui_arquivo_salvar() {
    local titulo="$1" sugestao="$2"
    [ -n "$CMC_SEM_JANELA" ] && { [ -n "$CMC_ARQUIVO" ] && printf '%s' "$CMC_ARQUIVO"; [ -n "$CMC_ARQUIVO" ]; return; }
    if [ "$SO" = mac ]; then
        osascript -e "POSIX path of (choose file name with prompt \"$(_osa_texto "$titulo")\" default name \"$(_osa_texto "$sugestao")\")" 2>/dev/null
    else
        zenity --file-selection --save --confirm-overwrite --title="$titulo" --filename="$HOME/$sugestao" 2>/dev/null
    fi
}

# Painel do código de login: mostra o código grande, com botões para copiar de
# novo e reabrir a página, até o arquivo $3 existir (o login terminou) ou a
# pessoa cancelar. Escreve "cancelado" se cancelou.
#   ui_codigo <título> <código> <arquivo-fim> <comando que reabre a página>
ui_codigo() {
    local titulo="$1" codigo="$2" fim="$3" reabrir="$4" texto r pid
    [ -n "$CMC_SEM_JANELA" ] && { echo "[código] $codigo" >&2; while [ ! -e "$fim" ]; do sleep 0.5; done; return 0; }
    local orientacao='Já está copiado. Na página que abriu, entre com a conta, cole o código e confirme. Esta janela fecha sozinha quando o login chegar.'
    texto="Código do login: $codigo\n\n$orientacao"
    while [ ! -e "$fim" ]; do
        if [ "$SO" = mac ]; then
            osascript -e "button returned of (display dialog \"$(_osa_texto "$texto")\" with title \"$(_osa_texto "$titulo")\" default answer \"$codigo\" buttons {\"Cancelar\", \"Abrir a página de novo\", \"Copiar código\"} default button \"Copiar código\")" > "$fim.botao" 2>/dev/null &
        else
            zenity --info "${ZEN_ICONE[@]}" --title="$_titulo_padrao" --width=500 --text="$(_titulo "$titulo")\n\n<big><big><tt>$(_marcacao "$codigo")</tt></big></big>\n\n$orientacao" \
                --ok-label='Copiar código' --extra-button='Abrir a página de novo' --extra-button='Cancelar' > "$fim.botao" 2>/dev/null &
        fi
        pid=$!
        while kill -0 "$pid" 2>/dev/null; do [ -e "$fim" ] && { kill "$pid" 2>/dev/null; break; }; sleep 0.5; done
        wait "$pid" 2>/dev/null; r=$?
        [ -e "$fim" ] && break
        case "$(cat "$fim.botao" 2>/dev/null)" in
            *'Abrir a página de novo'*) eval "$reabrir" ;;
            *Cancelar*) rm -f "$fim.botao"; echo cancelado; return 1 ;;
            *) if [ $r -ne 0 ]; then rm -f "$fim.botao"; echo cancelado; return 1; fi   # fechou a janela
               copiar_texto "$codigo" ;;
        esac
    done
    rm -f "$fim.botao"
    return 0
}
