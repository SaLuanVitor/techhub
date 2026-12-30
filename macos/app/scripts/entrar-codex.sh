#!/usr/bin/env bash
# Login do Codex numa conta, feito pela ferramenta.
#   entrar-codex.sh <Nome> [--novo] [--limpo]
#
# O app do Codex faz o login no navegador padrão, que reaproveita a conta da
# OpenAI que já estiver logada ali: a conta nova acaba na conta de sempre
# (medido no Windows em 03/12). Aqui o login é por código de dispositivo
# (codex login --device-auth, com o CODEX_HOME da conta), e a página de login
# abre numa aba do navegador padrão: o login do Google que já está nele vale.
# Se a OpenAI entrar sozinha numa conta que já está na lista, o login é desfeito
# e a ferramenta oferece repetir com --limpo, numa janela com pasta própria da
# conta, que nunca tem a sessão de outra. Com --novo, a conta ainda sem nome
# passa a se chamar pelo e-mail do login.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
NOME="$1"; shift
NOVO=0; LIMPO=0
for a in "$@"; do case "$a" in --novo) NOVO=1 ;; --limpo) LIMPO=1 ;; esac; done
[ -z "$NOME" ] && { echo 'Uso: entrar-codex.sh <Nome> [--novo] [--limpo]' >&2; exit 2; }
reg() { registrar "entrar-codex $NOME: $*"; }

ler_contas
if ! I="$(indice_conta codex "$NOME")"; then
    _acrescentar_conta codex "$NOME" '' 0 '' 0; I="$(indice_conta codex "$NOME")"
fi
if [ "$NOVO" = 1 ]; then JANELA='Nova conta do Codex'; else JANELA="$(titulo_conta "$I")"; fi

# Conta nova que não chegou a logar sai da lista e do disco. A lista pode ter mudado
# durante o login (a janela de contas segue aberta): a conta é procurada de novo pelo nome,
# nunca pelo índice do início, e só se apaga a subpasta "Nova conta ..." dentro de RAIZ_MULTI/codex.
descartar_provisoria() {
    [ "$NOVO" = 1 ] || return 0
    case "$NOME" in 'Nova conta '?*) ;; *) reg "pasta de $NOME mantida: não é conta provisória"; return 0 ;; esac
    ler_contas; local j pasta
    j="$(indice_conta codex "$NOME")" || { reg "pasta de $NOME mantida: a conta já saiu da lista"; return 0; }
    [ "${C_PLAT[$j]}" = codex ] && [ "${C_NOME[$j]}" = "$NOME" ] && [ "${C_PRINC[$j]}" != 1 ] || return 0
    pasta="$(pasta_conta "$j")"
    remover_conta "$j"; gravar_contas
    apagar_pasta_conta codex "$NOME" "$pasta" || reg "pasta não apagada, fora do lugar esperado: $pasta"
    reg 'conta nova descartada (sem login)'
}

cli_codex() {
    [ -n "$CMC_CODEX_CLI" ] && { printf '%s' "$CMC_CODEX_CLI"; return 0; }
    command -v codex >/dev/null 2>&1 && { command -v codex; return 0; }
    if [ "$SO" = mac ]; then
        local app; app="$(app_mac Codex)" && [ -x "$app/Contents/Resources/codex" ] && { printf '%s' "$app/Contents/Resources/codex"; return 0; }
    fi
    return 1
}

CLI="$(cli_codex)"
if [ -z "$CLI" ] || ! navegador_usuario; then
    if [ -z "$CLI" ]; then msg='O Codex não foi encontrado. Instale o Codex e tente de novo.'; else msg='Nenhum navegador foi encontrado.'; fi
    ui_mensagem aviso 'Não dá para fazer o login por aqui' "$msg"
    descartar_provisoria; exit 1
fi

HOME_CODEX="$(codex_home_conta "$I")"
ARQ_LOGIN="$HOME_CODEX/auth.json"
if [ "${C_PRINC[$I]}" = 1 ]; then NAV_PASTA="$RAIZ_MULTI/codex/principal/navegador-$NAV_ID"; else NAV_PASTA="$(pasta_conta "$I")/navegador-$NAV_ID"; fi
mkdir -p "$HOME_CODEX"

if [ "$(logado_conta "$I")" = 1 ]; then
    ATUAL="$(email_conta "$I")"
    ui_pergunta 'Trocar a conta deste Codex?' "Esta conta já está logada${ATUAL:+ como $ATUAL}. Entrando de novo, o login atual sai e entra o que você fizer agora." 'Entrar com outra conta' 'Cancelar' || exit 0
fi

TMP="$(mktemp -d)"; SAIDA="$TMP/saida"; FIM="$TMP/fim"
ui_progresso_abrir "Entrando no Codex: $JANELA"
ui_progresso_texto 'Pedindo ao Codex um código de login.'

# O app aberto nesta conta lê o login só ao subir: fecha antes e reabre no fim
parar_pids "$(pids_da_conta "$I")"
[ -f "$ARQ_LOGIN" ] && mv -f "$ARQ_LOGIN" "$ARQ_LOGIN.anterior"
# O subshell espera o login e marca o fim com o código de saída dele
(
    CODEX_HOME="$HOME_CODEX" "$CLI" login --device-auth > "$SAIDA" 2>&1 &
    echo $! > "$TMP/pid"; wait $!; echo $? > "$TMP/codigo-saida"; touch "$FIM"
) &
for t in 1 2 3 4 5 6 7 8 9 10; do [ -s "$TMP/pid" ] && break; sleep 0.1; done
PID_CLI="$(cat "$TMP/pid" 2>/dev/null)"

URL=''; CODIGO=''
for t in $(seq 1 60); do   # até 30 segundos pelo código
    limpo="$(sed 's/\x1b\[[0-9;]*m//g' "$SAIDA" 2>/dev/null)"
    URL="$(printf '%s' "$limpo" | grep -oE 'https://auth\.openai\.com/[^[:space:]]+' | head -1)"
    CODIGO="$(printf '%s' "$limpo" | grep -oE '\b[A-Z0-9]{4}-[A-Z0-9]{4,6}\b' | head -1)"
    [ -n "$URL" ] && [ -n "$CODIGO" ] && break
    [ -e "$FIM" ] && break
    [ "$t" = 12 ] && ui_progresso_texto 'O Codex está demorando a responder. Continua tentando.'
    sleep 0.5
done

terminar() {   # $1: resultado
    kill "$PID_CLI" 2>/dev/null
    ui_progresso_fechar
    [ "$LIMPO" = 1 ] && parar_pids "$(pids_dados "$NAV_PASTA")"
    [ "$1" = ok ] || { [ -f "$ARQ_LOGIN.anterior" ] && mv -f "$ARQ_LOGIN.anterior" "$ARQ_LOGIN"; }
    rm -rf "$TMP"
    reg "fim do login: $1"
}

if [ -z "$URL" ] || [ -z "$CODIGO" ]; then
    terminar sem-codigo
    ui_mensagem aviso 'O login não foi concluído' 'O Codex não entregou o código de login. Tente de novo em instantes; se repetir, abra a conta e use o login do próprio app.'
    descartar_provisoria; exit 1
fi

abrir_pagina() { if [ "$LIMPO" = 1 ]; then abrir_navegador_isolado "$NAV_PASTA" "$URL"; else abrir_no_navegador "$URL"; fi; }
copiar_texto "$CODIGO"
reg "login por código iniciado; página aberta no navegador $NAV_ID$([ "$LIMPO" = 1 ] && echo ', janela limpa')"
ui_progresso_fechar
abrir_pagina
if [ "$LIMPO" = 1 ]; then onde='Uma janela limpa do navegador abriu. Entre com a conta que quiser'; else onde="A página de login abriu no $NAV_ID. Entre com a conta"; fi
if [ "$(ui_codigo "$onde, cole o código e confirme." "$CODIGO" "$FIM" abrir_pagina)" = cancelado ]; then
    terminar cancelado; descartar_provisoria; exit 1
fi

if [ "$(cat "$TMP/codigo-saida" 2>/dev/null)" != 0 ] || [ ! -f "$ARQ_LOGIN" ]; then
    terminar falhou
    ui_mensagem aviso 'O login não foi concluído' 'O Codex não confirmou o login. O código vale 15 minutos; tente de novo.'
    descartar_provisoria; exit 1
fi

# Conferir qual conta entrou
EMAIL="$(email_conta "$I")"
ler_contas
DONA=''
if [ -n "$EMAIL" ]; then for j in "${!C_NOME[@]}"; do
    [ "${C_PLAT[$j]}" = codex ] && [ "${C_NOME[$j]}" != "$NOME" ] && [ "${C_EMAIL[$j]}" = "$EMAIL" ] && DONA="${C_NOME[$j]}"
done; fi
if [ -n "$DONA" ]; then
    rm -f "$ARQ_LOGIN"   # o navegador entrou sozinho numa conta que já está na lista: desfaz
    terminar repetida; reg "login caiu em $EMAIL, que já é Codex $DONA; desfeito"
    if ui_pergunta "Entrou em $EMAIL, que já é a conta $DONA" \
        "O navegador já estava logado nessa conta da OpenAI e a usou. O login foi desfeito, e nada mudou.\n\nNa janela limpa, que não tem a sessão de nenhuma conta, você escolhe com qual entrar." \
        'Tentar na janela limpa' 'Cancelar'; then
        if [ "$NOVO" = 1 ]; then exec "$SCRIPTS/entrar-codex.sh" "$NOME" --limpo --novo; else exec "$SCRIPTS/entrar-codex.sh" "$NOME" --limpo; fi
    fi
    descartar_provisoria; exit 0
fi
rm -f "$ARQ_LOGIN.anterior"

# Registro na lista a partir do login; a conta nova passa a se chamar pelo e-mail
J="$(indice_conta codex "$NOME")" || { _acrescentar_conta codex "$NOME" '' 0 '' 0; J="$(indice_conta codex "$NOME")"; }
FINAL="$NOME"
if [ "$NOVO" = 1 ] && [ -n "$EMAIL" ]; then
    C_NOME[$J]='__renomeando__'; FINAL="$(nome_do_email "$EMAIL" codex)"; C_NOME[$J]="$NOME"
    if [ "$FINAL" != "$NOME" ]; then
        de="$(pasta_conta "$J")"
        mv "$de" "$(dirname "$de")/$FINAL" 2>/dev/null || FINAL="$NOME"
    fi
fi
C_NOME[$J]="$FINAL"; [ -n "$EMAIL" ] && C_EMAIL[$J]="$EMAIL"
gravar_contas
terminar ok
reg "login de ${EMAIL:-e-mail não lido} gravado como Codex $FINAL"
iniciar_conta "$J"
"$SCRIPTS/configurar.sh" --silencioso
ui_mensagem info "Pronto: Codex $FINAL" "${EMAIL:+Entrou como $EMAIL. }A conta já está na lista e o Codex abriu nela.\n\nNas próximas vezes é só escolher a conta na janela do TechHub."
exit 0
