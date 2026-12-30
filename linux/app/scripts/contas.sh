#!/usr/bin/env bash
# Ponto de entrada da janela do macOS: um subcomando por ação, saída em JSON.
#   contas.sh listar                       contas, situação de cada uma e ícones
#   contas.sh perfis                       perfis do Claude a oferecer (uma vez)
#   contas.sh incluir-perfis <nome>...
#   contas.sh validar <app> <nome> [e-mail]
#   contas.sh incluir <app> <nome> [e-mail]
#   contas.sh login <app> <nome>
#   contas.sh editar-email <app> <nome> <e-mail>
#   contas.sh confirmar remover|trazer|atalhos|desinstalar [<app> <nome>]
#   contas.sh remover <app> <nome>
#   contas.sh trazer <app> <nome>
#   contas.sh atalhos ligar|desligar
#   contas.sh importar <arquivo>
#   contas.sh exportar <arquivo>
#   contas.sh desinstalar
# Os outros subcomandos escrevem {"tipo","titulo","texto","sim","nao"}, a resposta
# a mostrar (tipo vazio: nada). Código 1: a ação não foi feita; 2: uso errado.
# Abrir uma conta é com abrir-conta.sh, como nos atalhos.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/acoes.sh"

# Texto JSON: barra, aspas e caracteres de controle escapados. O "\n" dos textos
# das ações (quebra de linha no osascript) vira quebra de linha de verdade.
json_texto() {
    local s="${1//\\n/$'\n'}"
    s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"; s="${s//$'\t'/\\t}"
    s="$(printf '%s' "$s" | tr -d '\000-\010\013\014\016-\037')"
    printf '"%s"' "$s"
}
json_logico() { if [ "$1" = 1 ]; then printf true; else printf false; fi; }

escrever_resposta() {
    printf '{"tipo":%s,"titulo":%s,"texto":%s,"sim":%s,"nao":%s' \
        "$(json_texto "$R_TIPO")" "$(json_texto "$R_TITULO")" "$(json_texto "$R_TEXTO")" "$(json_texto "$R_SIM")" "$(json_texto "$R_NAO")"
    [ -n "$INCLUIR_AVISO" ] && printf ',"aviso":%s' "$(json_texto "$INCLUIR_AVISO")"
    [ -n "$INCLUIR_NOME" ] && printf ',"nome":%s' "$(json_texto "$INCLUIR_NOME")"
    printf '}\n'
}

# Frase do estado no cartão da janela de escolha
texto_estado() {   # estado, plataforma
    case "$1" in
        nao-instalado) echo "$(rotulo_plataforma "$2") não instalado" ;;
        aberta)        echo 'Aberta' ;;
        segundo-plano) echo 'Sem janela: clique para mostrar' ;;
        sem-login)     if [ "$2" = claude ]; then echo 'Sem login: abre e ajuda a entrar'; else echo 'Sem login: entre na janela que abrir'; fi ;;
        *)             echo 'Clique para abrir' ;;
    esac
}

listar() {
    ler_contas; local invalida="$LISTA_INVALIDA"
    foto_processos
    local i plat estado login ab instalado icone cor ini corp sigla imagem p primeiro=1
    printf '{"versao":%s,"lista_invalida":%s,"aviso_lista":%s,"atalhos_por_conta":%s,"icone_janela":%s,"plataformas":[' \
        "$(json_texto "$VERSAO")" "$(json_logico "$invalida")" "$(json_texto "$([ "$invalida" = 1 ] && printf '%s' "$MSG_LISTA_INVALIDA")")" \
        "$(json_logico "$(atalhos_ligados && echo 1)")" "$(json_texto "$RECURSOS/icone-techhub.icns")"
    for p in "${PLATAFORMAS[@]}"; do
        [ "$primeiro" = 1 ] || printf ','; primeiro=0
        read -r corp sigla <<< "$(_base_plataforma "$p")"
        imagem=''; [ "$p" = claude ] && imagem="$RECURSOS/claude-base.png"
        printf '{"id":%s,"rotulo":%s,"cor":%s,"sigla":%s,"imagem":%s}' "$(json_texto "$p")" "$(json_texto "$(rotulo_plataforma "$p")")" \
            "$(json_texto "$corp")" "$(json_texto "$sigla")" "$(json_texto "$imagem")"
    done
    printf '],"contas":['
    for i in "${!C_NOME[@]}"; do
        plat="${C_PLAT[$i]}"
        ab="$(estado_abertura "$i")"
        login="$(logado_conta "$i")"
        estado="$(estado_conta "$i" "$ab" "$login")"
        instalado=1; [ "$estado" = nao-instalado ] && instalado=0
        icone="$(icone_conta "$i")"
        if [ -f "$icone.icns" ]; then icone="$icone.icns"; elif [ -f "$icone.svg" ]; then icone="$icone.svg"; else icone=''; fi
        read -r cor ini <<< "$(selo_icone "${C_NOME[$i]}")"
        [ "$i" = 0 ] || printf ','
        printf '{"plataforma":%s,"rotulo":%s,"nome":%s,"email":%s,"principal":%s,"estado":%s,"texto_estado":%s,"login":%s,"abertura":%s,"instalado":%s,"pode_trazer":%s,"icone":%s,"selo_cor":%s,"iniciais":%s}' \
            "$(json_texto "$plat")" "$(json_texto "$(rotulo_plataforma "$plat")")" "$(json_texto "${C_NOME[$i]}")" "$(json_texto "${C_EMAIL[$i]}")" \
            "$(json_logico "${C_PRINC[$i]}")" "$(json_texto "$estado")" "$(json_texto "$(texto_estado "$estado" "$plat")")" \
            "$(json_texto "$login")" "$(json_texto "$ab")" "$(json_logico "$instalado")" \
            "$(json_logico "$([ "$plat" = claude ] && [ "${C_PRINC[$i]}" = 0 ] && echo 1)")" \
            "$(json_texto "$icone")" "$(json_texto "$cor")" "$(json_texto "$ini")"
    done
    printf ']}\n'
    [ "$invalida" = 1 ] && return 1
    return 0
}

uso() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
sub="$1"; [ $# -gt 0 ] && shift
INCLUIR_AVISO=''; INCLUIR_NOME=''; sem_resposta
case "$sub" in
    listar) listar; exit ;;
    perfis)
        ler_contas
        if perfis_encontrados; then
            printf '{"tipo":"pergunta","titulo":%s,"texto":%s,"sim":%s,"nao":%s,"perfis":[' \
                "$(json_texto "$R_TITULO")" "$(json_texto "$R_TEXTO")" "$(json_texto "$R_SIM")" "$(json_texto "$R_NAO")"
            for i in "${!PERFIS_ACHADOS[@]}"; do [ "$i" = 0 ] || printf ','; json_texto "${PERFIS_ACHADOS[$i]}"; done
            printf ']}\n'
        else escrever_resposta; fi
        exit 0 ;;
    incluir-perfis) incluir_perfis "$@" ;;
    validar)        [ $# -ge 2 ] || uso; validar_inclusao "$(minusculo "$1")" "$2" "${3:-}" ;;
    incluir)        [ $# -ge 1 ] || uso; incluir_conta "$(minusculo "$1")" "${2:-}" "${3:-}" ;;
    login)          [ $# -eq 2 ] || uso; fazer_login_conta "$1" "$2" ;;
    editar-email)   [ $# -eq 3 ] || uso; editar_email_conta "$1" "$2" "$3" ;;
    remover)        [ $# -eq 2 ] || uso; remover_da_lista "$1" "$2" ;;
    trazer)         [ $# -eq 2 ] || uso; trazer_conversas "$1" "$2" ;;
    atalhos)        [ $# -eq 1 ] || uso; alternar_atalhos "$1" ;;
    importar)       [ $# -eq 1 ] || uso; importar_lista "$1" ;;
    exportar)       [ $# -eq 1 ] || uso; exportar_lista "$1" ;;
    confirmar)
        case "$1" in
            remover)     [ $# -eq 3 ] || uso; pergunta_remover "$2" "$3" ;;
            trazer)      [ $# -eq 3 ] || uso; pergunta_trazer "$2" "$3" ;;
            atalhos)     pergunta_atalhos ;;
            desinstalar) pergunta_desinstalar ;;
            *) uso ;;
        esac ;;
    desinstalar)
        R_TEXTO="$(CMC_SEM_JANELA=1 "$SCRIPTS/desinstalar.sh" 2>/dev/null)"; r=$?
        R_TIPO=info; R_TITULO='TechHub desinstalado'
        escrever_resposta; exit $r ;;
    *) uso ;;
esac
r=$?
escrever_resposta
exit $r
