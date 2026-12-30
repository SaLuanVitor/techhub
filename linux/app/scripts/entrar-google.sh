#!/usr/bin/env bash
# Faz o login pelo Google numa conta com atalho.
#   entrar-google.sh <Nome> [--ja-aberta]
#
# O Google devolve o login por um link claude://, que o sistema entrega ao
# Claude sem perfil. Cada sistema contorna de um jeito:
#   Linux: o link passa pelo abrir-link.sh, registrado no xdg-mime pelo
#          configurar.sh; aqui só se marca qual conta está esperando o retorno.
#   macOS: não há como trocar o dono do link. Por alguns minutos a pasta de
#          dados padrão vira um link simbólico para a pasta da conta, e o
#          Claude é aberto sem perfil: o retorno chega à janela que pediu.
#          No fim a pasta padrão volta ao lugar, mesmo se der erro; se o script
#          for interrompido, volta na próxima abertura da ferramenta. NÃO TESTADO.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
NOME="$1"; JA_ABERTA=0; [ "$2" = --ja-aberta ] && JA_ABERTA=1
[ -z "$NOME" ] && { echo 'Uso: entrar-google.sh <Nome>' >&2; exit 2; }
PERFIL="$(pasta_perfil "$NOME")"
mkdir -p "$PERFIL"
token_atual() { ler_json "$PERFIL/config.json" 'oauth:tokenCacheV2'; }
TOKEN_ANTES="$(token_atual)"
registrar "entrar-google $NOME: início ($SO)"

esperar_login() {   # até 10 minutos
    local i t
    for i in $(seq 1 600); do
        t="$(token_atual)"
        if [ "${#t}" -gt 100 ] && [ "$t" != "$TOKEN_ANTES" ]; then return 0; fi
        [ -n "$1" ] && [ -z "$(pids_conta "$1")" ] && return 1   # o Claude foi fechado
        sleep 1
    done
    return 1
}

oferecer_conversas() {
    listar_conversas_para_trazer "$NOME" || return 0
    [ "$TRAZER_CONVERSAS" -gt 0 ] || return 0
    if ui_pergunta 'Trazer as conversas desta conta?' \
        "O Claude sem perfil tem $TRAZER_CONVERSAS conversa(s) desta conta que não estão em $NOME. Trazendo, elas aparecem na barra lateral da conta.\n\nÉ uma cópia: nada sai do Claude sem perfil, e nada que já existe em $NOME é substituído." \
        'Trazer conversas' 'Agora não'; then
        parar_pids "$(pids_conta "$PERFIL")"
        copiar_conversas "$NOME" >/dev/null
        TROUXE=$TRAZER_CONVERSAS
    fi
}

# ================= Linux =================
if [ "$SO" = linux ]; then
    printf '%s\n%s\n' "$NOME" "$(date +%s)" > "$ESTADO/login-pendente"
    xdg-mime default claude-multiconta-link.desktop x-scheme-handler/claude 2>/dev/null
    [ "$JA_ABERTA" = 0 ] && [ -z "$(pids_conta "$PERFIL")" ] && iniciar_claude "$PERFIL"
    sleep 3
    ui_progresso_abrir "Entrando com Google: $NOME"
    ui_progresso_texto "Na janela do Claude $NOME, clique em Continuar com Google e conclua o login no navegador. Esta janela fecha sozinha."
    if esperar_login "$PERFIL"; then
        ui_progresso_fechar; rm -f "$ESTADO/login-pendente"
        registrar "entrar-google $NOME: login recebido"
        TROUXE=0; oferecer_conversas
        [ -z "$(pids_conta "$PERFIL")" ] && iniciar_claude "$PERFIL"
        msg='A conta já está logada nesta janela e nas próximas aberturas.'
        [ "$TROUXE" -gt 0 ] && msg="$msg\n\n$TROUXE conversa(s) trazida(s) do Claude sem perfil."
        ui_mensagem info "Pronto: $NOME entrou com o Google" "$msg"
    else
        ui_progresso_fechar; rm -f "$ESTADO/login-pendente"
        registrar "entrar-google $NOME: sem login (fechado ou tempo esgotado)"
        ui_mensagem aviso 'O login não foi concluído' 'A janela da conta foi fechada ou o tempo acabou. Tente de novo quando quiser.'
    fi
    exit 0
fi

# ================= macOS =================
ui_pergunta "Entrar com Google na conta $NOME" \
    "O Claude do Launchpad (sem nome de conta) fica fechado durante o login e volta intacto no fim.\n\n1. O Claude abre sozinho, já na conta $NOME.\n2. Clique em Continuar com Google e conclua no navegador.\n3. Espere: a ferramenta grava a sessão e abre a conta pelo atalho, já logada." \
    'Começar' 'Cancelar' || exit 0

PAUSADA="$PAUSADA_PADRAO"
restaurar() {
    parar_pids "$(pids_conta '')"
    desfazer_troca_padrao || ui_mensagem aviso 'Pasta do Claude: duas versões' "$AVISO_PASTA_PADRAO"
    registrar "entrar-google $NOME: pasta padrão restaurada: $([ ! -L "$PASTA_PADRAO" ] && [ ! -e "$PAUSADA" ] && echo sim || echo NÃO)"
}
reparar_pasta_padrao || exit 1   # duas versões da pasta: o aviso já disse o que fazer
if [ -L "$PASTA_PADRAO" ] || [ -e "$PAUSADA" ]; then
    ui_mensagem erro 'Há um login anterior sem terminar' "Outro login pelo Google está em andamento, ou algum Claude ainda está aberto. Feche todos os Claude e tente de novo. Nada foi apagado: a pasta padrão está em $PAUSADA."
    exit 1
fi
printf '%s\n%s\n' $$ "$PERFIL" > "$ESTADO/login-google"
trap restaurar EXIT
trap 'exit 1' INT TERM HUP   # sinal também passa pelo EXIT, que devolve a pasta
parar_pids "$(pids_conta '') $(pids_conta "$PERFIL")"
if [ -e "$PASTA_PADRAO" ] || [ -L "$PASTA_PADRAO" ]; then
    mv "$PASTA_PADRAO" "$PAUSADA" || { ui_mensagem erro 'O login não começou' "Não foi possível guardar $PASTA_PADRAO. Nada mudou."; exit 1; }
fi
ln -s "$PERFIL" "$PASTA_PADRAO" || { ui_mensagem erro 'O login não começou' 'Não foi possível preparar a pasta da conta. A pasta padrão volta ao lugar.'; exit 1; }
iniciar_claude ''
sleep 3
ui_progresso_abrir "Entrando com Google: $NOME"
ui_progresso_texto 'Clique em Continuar com Google na janela do Claude e conclua no navegador.'
if esperar_login ''; then
    QUANDO=$(date +%s)
    ui_progresso_texto 'Login recebido. Gravando a sessão, não feche nada.'
    for i in $(seq 1 60); do   # o cookie da sessão vai ao disco uns 30 s depois do login
        for c in "$PERFIL/Cookies" "$PERFIL/Network/Cookies"; do
            [ -f "$c" ] && [ "$(mtime "$c")" -gt "$QUANDO" ] && break 2
        done
        sleep 1
    done
    restaurar; trap - EXIT
    TROUXE=0; oferecer_conversas
    iniciar_claude "$PERFIL"
    msg='A conta abriu pelo atalho, já logada. Nas próximas vezes é só usar o atalho.'
    [ "$TROUXE" -gt 0 ] && msg="$msg\n\n$TROUXE conversa(s) trazida(s) do Claude sem perfil."
    ui_mensagem info "Pronto: $NOME entrou com o Google" "$msg"
else
    restaurar; trap - EXIT
    ui_mensagem aviso 'O login não foi concluído' 'O Claude foi fechado ou o tempo acabou. Nada mudou; tente de novo quando quiser.'
fi
