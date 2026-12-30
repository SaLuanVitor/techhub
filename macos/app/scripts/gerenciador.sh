#!/usr/bin/env bash
# Janela de contas do TechHub: incluir, editar, remover e abrir contas
# de cada app, fazer login, trazer conversas do Claude, importar e exportar a
# lista. No macOS, a janela própria (app/mac); sem ela, diálogos do osascript.
# zenity no Linux. As ações em si ficam em acoes.sh.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
. "$(dirname "$0")/acoes.sh"

if ! ui_disponivel; then
    echo 'A janela de contas precisa do zenity: sudo apt install zenity' >&2
    command -v notify-send >/dev/null && notify-send 'TechHub' 'Instale o zenity: sudo apt install zenity'
    exit 1
fi
reparar_pasta_padrao

# Mostra a resposta da última ação; na pergunta, código 0 se escolheu a principal
mostrar() {
    [ -n "$R_TIPO" ] || return 0
    if [ "$R_TIPO" = pergunta ]; then ui_pergunta "$R_TITULO" "$R_TEXTO" "$R_SIM" "$R_NAO"
    else ui_mensagem "$R_TIPO" "$R_TITULO" "$R_TEXTO"; fi
}

# Primeira abertura: propõe os perfis do Claude que já existem neste computador, uma vez
if ! sincronizar_contas && [ "$LISTA_INVALIDA" = 1 ]; then
    ui_mensagem erro 'Lista de contas com defeito' "$MSG_LISTA_INVALIDA"; exit 1
fi
if perfis_encontrados && mostrar; then incluir_perfis "${PERFIS_ACHADOS[@]}"; fi

# No Mac, a janela própria; sem ela (binário ausente ou que não abriu), a lista abaixo
[ "$SO" = mac ] && janela_nativa gerenciar && exit 0

# Escolha de uma conta da lista; escreve o índice
escolher_conta() {
    ler_contas
    [ "${#C_NOME[@]}" -eq 0 ] && { ui_mensagem aviso 'Nenhuma conta' 'Inclua uma conta primeiro.'; return 1; }
    local itens=() i escolha
    for i in "${!C_NOME[@]}"; do itens+=("$(titulo_conta "$i")"); done
    escolha="$(ui_escolher "$1" 'Escolha a conta:' "${itens[@]}")" || return 1
    for i in "${!itens[@]}"; do [ "${itens[$i]}" = "$escolha" ] && { echo "$i"; return 0; }; done
    return 1
}
# Plataforma e nome da conta escolhida em CONTA_PLAT e CONTA_NOME
com_conta() {
    local i; i="$(escolher_conta "$1")" || return 1
    CONTA_PLAT="${C_PLAT[$i]}"; CONTA_NOME="${C_NOME[$i]}"; CONTA_EMAIL="${C_EMAIL[$i]}"
}

incluir() {
    local rotulos=() p plat nome='' email=''
    for p in "${PLATAFORMAS[@]}"; do rotulos+=("$(rotulo_plataforma "$p")"); done
    p="$(ui_escolher 'Incluir conta' 'De qual app é a conta?' "${rotulos[@]}")" || return
    plat="$(id_plataforma "$p")" || return
    if [ "$plat" != codex ]; then
        nome="$(ui_entrada 'Incluir conta' "Nome da conta (vira \"$p <Nome>\"):")" || return
        [ -z "$(formatar_nome "$nome")" ] && return
        validar_inclusao "$plat" "$nome" '' || { mostrar; return; }
        email="$(ui_entrada 'Incluir conta' "E-mail da conta $(formatar_nome "$nome") (opcional):")"
    fi
    incluir_conta "$plat" "$nome" "$email" || { mostrar; return; }
    [ -n "$INCLUIR_AVISO" ] && ui_mensagem aviso 'E-mail inválido' "$INCLUIR_AVISO"
    if [ -n "$R_TIPO" ] && mostrar; then ( "$SCRIPTS/abrir-conta.sh" "$INCLUIR_NOME" "$plat" & ); fi
}

fazer_login() { com_conta 'Fazer login' || return; fazer_login_conta "$CONTA_PLAT" "$CONTA_NOME"; mostrar; }

editar_email() {
    local email; com_conta 'Editar e-mail' || return
    email="$(ui_entrada "E-mail de $(rotulo_plataforma "$CONTA_PLAT") $CONTA_NOME" 'E-mail da conta:' "$CONTA_EMAIL")" || return
    editar_email_conta "$CONTA_PLAT" "$CONTA_NOME" "$email" || mostrar
}

remover() {
    com_conta 'Remover conta' || return
    pergunta_remover "$CONTA_PLAT" "$CONTA_NOME" || { mostrar; return; }
    mostrar || return
    remover_da_lista "$CONTA_PLAT" "$CONTA_NOME"
}

trazer() {
    com_conta 'Trazer conversas' || return
    pergunta_trazer "$CONTA_PLAT" "$CONTA_NOME" || { mostrar; return; }
    mostrar || return
    trazer_conversas "$CONTA_PLAT" "$CONTA_NOME"; mostrar
}

exportar() {
    ler_contas
    [ "${#C_NOME[@]}" -eq 0 ] && { ui_mensagem aviso 'Nada a exportar' 'A lista está vazia.'; return; }
    local arq; arq="$(ui_arquivo_salvar 'Exportar lista de contas' "contas-techhub-$(date +%Y%m%d).json")" || return
    [ -z "$arq" ] && return
    exportar_lista "$arq"; mostrar
}

importar() {
    local arq; arq="$(ui_arquivo_abrir 'Importar lista de contas')" || return
    [ -z "$arq" ] && return
    importar_lista "$arq"; mostrar
}

atalhos_por_conta() {
    pergunta_atalhos; mostrar || return
    if atalhos_ligados; then alternar_atalhos desligar; else alternar_atalhos ligar; fi
}

desinstalar() {
    pergunta_desinstalar; mostrar || return 1
    "$SCRIPTS/desinstalar.sh"
    exit 0
}

ACOES=('Abrir conta' 'Incluir conta' 'Fazer login' 'Editar e-mail' 'Remover conta' 'Trazer conversas' 'Importar lista' 'Exportar lista' 'Atalhos por conta' 'Desinstalar')
executar() {
    case "$1" in
        'Abrir conta')       local i; i="$(escolher_conta 'Abrir conta')" && ( "$SCRIPTS/abrir-conta.sh" "${C_NOME[$i]}" "${C_PLAT[$i]}" & ) ;;
        'Incluir conta')     incluir ;;
        'Fazer login')       fazer_login ;;
        'Editar e-mail')     editar_email ;;
        'Remover conta'|'Remover') remover ;;
        'Trazer conversas')  trazer ;;
        'Importar lista')    importar ;;
        'Exportar lista')    exportar ;;
        'Atalhos por conta') atalhos_por_conta ;;
        'Desinstalar')       desinstalar ;;
    esac
}

while true; do
    ler_contas; foto_processos
    if [ "$SO" = mac ]; then
        resumo=''
        for i in "${!C_NOME[@]}"; do resumo="$resumo\n$(titulo_conta "$i"): ${C_EMAIL[$i]:-sem e-mail}, $(situacao_conta "$i")"; done
        acao="$(ui_escolher 'TechHub' "Suas contas:$resumo\n\nO que fazer?" "${ACOES[@]}")" || exit 0
        executar "$acao"
    else
        linhas=()
        for i in "${!C_NOME[@]}"; do linhas+=("$i" "$(rotulo_plataforma "${C_PLAT[$i]}")" "${C_NOME[$i]}" "${C_EMAIL[$i]:-}" "$(situacao_conta "$i")"); done
        saida="$(zenity --list --title='TechHub' --width=900 --height=480 \
            --text="<big><b>Suas contas</b></big>\nClaude, Codex, Antigravity, VS Code, Cursor, Windsurf e ChatGPT, várias contas de cada. O atalho TechHub mostra estas contas para você escolher qual abrir." \
            --column='' --column='App' --column='Nome' --column='E-mail' --column='Situação' --hide-column=1 --print-column=1 "${linhas[@]}" \
            --ok-label='Abrir conta' --cancel-label='Fechar' \
            --extra-button='Incluir conta' --extra-button='Fazer login' --extra-button='Editar e-mail' --extra-button='Remover' \
            --extra-button='Trazer conversas' --extra-button='Importar lista' --extra-button='Exportar lista' \
            --extra-button='Atalhos por conta' --extra-button='Desinstalar' 2>/dev/null)"
        rc=$?
        if [ $rc -eq 0 ]; then
            [ -n "$saida" ] && ( "$SCRIPTS/abrir-conta.sh" "${C_NOME[${saida%%|*}]}" "${C_PLAT[${saida%%|*}]}" & )
        elif [ -n "$saida" ]; then
            executar "$saida"
        else
            exit 0
        fi
    fi
done
