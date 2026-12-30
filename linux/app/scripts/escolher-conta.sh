#!/usr/bin/env bash
# Janela de escolha de conta: o atalho "TechHub" abre esta.
# Mostra as contas da lista, de todos os apps, e a situação de cada uma.
# Escolher uma já aberta só traz a janela dela para a frente. A janela volta
# depois de cada escolha, para abrir várias contas seguidas; Fechar encerra.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
janela_unica escolher-conta
reparar_pasta_padrao
# Versão nova achada na consulta do dia: oferece antes da lista. A consulta roda à parte
"$SCRIPTS/atualizar.sh" --novidade && exec "$SCRIPTS/atualizar.sh" --abrir
( "$SCRIPTS/atualizar.sh" --consultar >/dev/null 2>&1 & )

# A lista acompanha os logins (contas principais, e-mail, nome da conta nova)
if ! sincronizar_contas && [ "$LISTA_INVALIDA" = 1 ]; then
    ui_mensagem erro 'Lista de contas com defeito' "$MSG_LISTA_INVALIDA"; exit 1
fi
[ "$SYNC_MUDOU" -gt 0 ] && ( "$SCRIPTS/configurar.sh" --silencioso & )
ler_contas
if [ "${#C_NOME[@]}" -eq 0 ]; then
    if ui_pergunta 'Nenhuma conta cadastrada' 'Cadastre as contas que você usa. Depois é só escolher qual abrir.' 'Cadastrar contas' 'Fechar'; then
        exec "$SCRIPTS/gerenciador.sh"
    fi
    exit 0
fi

situacao_curta() {
    case "$(estado_conta "$1")" in
        nao-instalado) echo "$(rotulo_plataforma "${C_PLAT[$1]}") não instalado" ;;
        aberta)        echo 'Aberta: escolher traz para a frente' ;;
        segundo-plano) echo 'Sem janela: escolha para mostrar' ;;
        sem-login)     if [ "${C_PLAT[$1]}" = claude ]; then echo 'Sem login: abre e ajuda a entrar'; else echo 'Sem login: entre na janela que abrir'; fi ;;
        *)             echo 'Pronta para abrir' ;;
    esac
}

# Linhas da lista do zenity, agrupadas por app na ordem do Windows; com --imagelist,
# a primeira coluna é o ícone da conta
linhas_zenity() {
    local p i
    LINHAS=()
    for p in "${PLATAFORMAS[@]}"; do
        for i in "${!C_NOME[@]}"; do
            [ "${C_PLAT[$i]}" = "$p" ] || continue
            zen_imagens && LINHAS+=("$(icone_lista "$i")")
            LINHAS+=("$i" "$(titulo_conta "$i")" "${C_EMAIL[$i]:-sem e-mail cadastrado}" "$(situacao_curta "$i")")
        done
    done
}

abrir() {   # $1: índice
    ( "$SCRIPTS/abrir-conta.sh" "${C_NOME[$1]}" "${C_PLAT[$1]}" >/dev/null 2>&1 & )
    AVISO="Abrindo $(titulo_conta "$1"). Escolha outra conta ou feche esta janela."
}

# No Mac, a janela própria; sem ela (binário ausente ou que não abriu), a lista abaixo
[ "$SO" = mac ] && janela_nativa escolher && exit 0

AVISO='Escolha uma conta e clique em Abrir, ou dê dois cliques nela. Esta janela volta depois, para abrir outras.'
while true; do
    ler_contas; foto_processos
    if [ "$SO" = mac ]; then
        itens=()
        for i in "${!C_NOME[@]}"; do itens+=("$(titulo_conta "$i")  ·  $(situacao_curta "$i")"); done
        itens+=('Gerenciar contas')
        escolha="$(ui_escolher 'Qual conta abrir?' "$AVISO" "${itens[@]}")" || exit 0
        [ "$escolha" = 'Gerenciar contas' ] && exec "$SCRIPTS/gerenciador.sh"
        for i in "${!itens[@]}"; do [ "${itens[$i]}" = "$escolha" ] && abrir "$i"; done
    else
        if ! ui_disponivel; then echo 'A janela de escolha precisa do zenity: sudo apt install zenity' >&2; exit 1; fi
        linhas_zenity
        if zen_imagens; then colunas=(--imagelist --column='' --column='' --hide-column=2 --print-column=2)
        else colunas=(--column='' --hide-column=1 --print-column=1); fi
        n="${#C_NOME[@]}"; alto=$((190 + n * 40)); [ "$alto" -gt 620 ] && alto=620
        saida="$(zenity --list "${ZEN_ICONE[@]}" --title='TechHub' --width=780 --height="$alto" \
            --text="$(_cabecalho 'Qual conta abrir?' "$(_marcacao "$AVISO")\n<small>$n conta(s)</small>")" \
            "${colunas[@]}" --column='Conta' --column='E-mail' --column='Situação' \
            "${LINHAS[@]}" --ok-label='Abrir' --cancel-label='Fechar' --extra-button='Gerenciar contas' 2>/dev/null)"
        rc=$?
        [ "$saida" = 'Gerenciar contas' ] && exec "$SCRIPTS/gerenciador.sh"
        [ $rc -ne 0 ] && exit 0
        [ -n "$saida" ] && abrir "${saida%%|*}"
    fi
    sleep 1   # dá tempo do app começar a abrir antes de ler a situação de novo
done
