#!/usr/bin/env bash
# Ações do cadastro de contas, sem janela. Carregado com ". acoes.sh" depois de
# comum.sh. O gerenciador.sh (listas do osascript e do zenity) e o contas.sh
# (chamado pela janela do macOS) usam as mesmas funções.
#
# Cada ação deixa a resposta para mostrar em R_TIPO (info, aviso, erro ou
# pergunta; vazio: nada a dizer), R_TITULO, R_TEXTO e, na pergunta, R_SIM e R_NAO.
# Código 1: a ação não foi feita. A conta é dada por plataforma e nome.

resposta() { R_TIPO="$1"; R_TITULO="$2"; R_TEXTO="$3"; R_SIM="${4:-}"; R_NAO="${5:-}"; }
sem_resposta() { resposta '' '' ''; }

aplicar() { gravar_contas; "$SCRIPTS/configurar.sh" --silencioso; }

# Índice da conta em CONTA_I, relendo a lista
achar_conta() {
    ler_contas
    CONTA_I="$(indice_conta "$(minusculo "$1")" "$2")" && return 0
    resposta aviso 'Conta não encontrada' "A conta $2 não está mais na lista."
    return 1
}

# --- Perfis do Claude que já existem neste computador, oferecidos uma vez ---
perfis_encontrados() {
    PERFIS_ACHADOS=()
    [ -e "$ESTADO/perfis-oferecidos" ] && return 1
    local d n
    for d in "$RAIZ_PERFIS"/TechHub-*; do
        [ -f "$d/Local State" ] || continue
        n="${d##*/TechHub-}"; case "$n" in NativeHost|Data|3p) continue ;; esac
        indice_conta claude "$n" >/dev/null || PERFIS_ACHADOS+=("$n")
    done
    date > "$ESTADO/perfis-oferecidos"
    [ "${#PERFIS_ACHADOS[@]}" -gt 0 ] || return 1
    resposta pergunta 'Perfis encontrados' \
        "Este computador já tem ${#PERFIS_ACHADOS[@]} perfil(is) do Claude: ${PERFIS_ACHADOS[*]}.\n\nIncluí-los na lista? O login e as conversas deles são reaproveitados." 'Incluir' 'Agora não'
}
incluir_perfis() {   # nomes dos perfis
    ler_contas
    local n; for n in "$@"; do _acrescentar_conta claude "$n" '' 0 '' 0; done
    aplicar
}

# --- Incluir ---
# Confere nome e e-mail antes de incluir. Código 1 com a resposta do problema.
validar_inclusao() {
    local plat="$1" nome email="$3" i
    plataforma_valida "$plat" || { resposta aviso 'App desconhecido' "Não há app chamado $plat."; return 1; }
    [ "$plat" = codex ] && return 0   # o nome sai do e-mail do login
    nome="$(formatar_nome "$2")"
    [ -z "$nome" ] && { resposta aviso 'Nome vazio' 'O nome usa letras, números, espaço, ponto, hífen e sublinhado.'; return 1; }
    ler_contas
    if i="$(indice_conta "$plat" "$nome")"; then resposta aviso 'Nome repetido' "Já existe a conta $(titulo_conta "$i")."; return 1; fi
    if [ -n "$email" ] && ! email_valido "$email"; then resposta aviso 'E-mail inválido' "$email não parece um e-mail."; return 1; fi
    return 0
}

# Inclui a conta. E-mail inválido não impede: a conta entra sem e-mail e o aviso vai em INCLUIR_AVISO.
# Codex: entra como conta provisória e o login começa; o nome vem do e-mail.
incluir_conta() {
    local plat="$1" nome email="$3" p
    INCLUIR_AVISO=''; sem_resposta
    plataforma_valida "$plat" || { validar_inclusao "$plat"; return 1; }
    p="$(rotulo_plataforma "$plat")"
    ler_contas
    if [ "$plat" = codex ]; then
        local n=1; while indice_conta codex "Nova conta $n" >/dev/null; do n=$((n + 1)); done
        _acrescentar_conta codex "Nova conta $n" '' 0 '' 0; gravar_contas
        ( "$SCRIPTS/entrar-codex.sh" "Nova conta $n" --novo >/dev/null 2>&1 & )
        return 0
    fi
    if [ -n "$email" ] && ! email_valido "$email"; then INCLUIR_AVISO="$email não parece um e-mail. A conta foi incluída sem e-mail."; email=''; fi
    validar_inclusao "$plat" "$2" '' || return 1
    nome="$(formatar_nome "$2")"
    _acrescentar_conta "$plat" "$nome" "$email" 0 '' 0
    aplicar
    INCLUIR_NOME="$nome"
    resposta pergunta "Pronto: $p $nome incluída" 'Ela já aparece no atalho TechHub. Abrir agora para fazer o login?' 'Abrir agora' 'Depois'
}

# --- Fazer login, como cada app pede ---
fazer_login_conta() {
    achar_conta "$1" "$2" || return 1
    local i="$CONTA_I"; sem_resposta
    case "${C_PLAT[$i]}" in
        claude)
            if [ "${C_PRINC[$i]}" = 1 ]; then
                resposta info 'Login no Claude' 'Esta é a conta do Claude sem perfil: o login é feito na própria janela do Claude.'
                ( "$SCRIPTS/abrir-conta.sh" "${C_NOME[$i]}" claude >/dev/null 2>&1 & ); return 0
            fi
            ( "$SCRIPTS/entrar-google.sh" "${C_NOME[$i]}" >/dev/null 2>&1 & ) ;;
        codex) ( "$SCRIPTS/entrar-codex.sh" "${C_NOME[$i]}" >/dev/null 2>&1 & ) ;;
        *)
            resposta info "Login em $(titulo_conta "$i")" 'O login deste app é feito na própria janela dele. A conta abre agora, já separada das outras.'
            ( "$SCRIPTS/abrir-conta.sh" "${C_NOME[$i]}" "${C_PLAT[$i]}" >/dev/null 2>&1 & ) ;;
    esac
}

# --- Editar e-mail (vazio apaga) ---
editar_email_conta() {
    local email="$3"
    achar_conta "$1" "$2" || return 1
    if [ -n "$email" ] && ! email_valido "$email"; then resposta aviso 'E-mail inválido' "$email não parece um e-mail."; return 1; fi
    C_EMAIL[$CONTA_I]="$email"
    aplicar; sem_resposta
}

# --- Remover da lista ---
pergunta_remover() {
    achar_conta "$1" "$2" || return 1
    local titulo pasta; titulo="$(titulo_conta "$CONTA_I")"; pasta="$(pasta_conta "$CONTA_I")"
    resposta pergunta "Tirar $titulo da lista?" "O atalho é apagado. O login e os dados da conta continuam no computador${pasta:+, em $pasta}." 'Tirar da lista' 'Cancelar'
}
remover_da_lista() {
    achar_conta "$1" "$2" || return 1
    # A conta do app padrão voltaria sozinha na próxima leitura dos logins: fica anotada
    [ "${C_PRINC[$CONTA_I]}" = 1 ] && echo "${C_PLAT[$CONTA_I]}" >> "$ESTADO/principais-ignoradas"
    remover_conta "$CONTA_I"
    aplicar; sem_resposta
}

# --- Trazer conversas do Claude sem perfil ---
# Código 0 com a pergunta quando há o que trazer; 1 com a explicação quando não há.
pergunta_trazer() {
    achar_conta "$1" "$2" || return 1
    local i="$CONTA_I" nome
    if [ "${C_PLAT[$i]}" != claude ] || [ "${C_PRINC[$i]}" = 1 ]; then
        resposta info 'Só para contas do Claude com perfil' 'Trazer conversas copia as conversas que o Claude sem perfil tem desta conta para o perfil dela.'; return 1
    fi
    nome="${C_NOME[$i]}"
    if ! listar_conversas_para_trazer "$nome"; then
        resposta info "Faça o login em $nome primeiro" 'É o login que diz quais conversas são desta conta. Depois do primeiro login, tente de novo.'; return 1
    fi
    [ "${#TRAZER_DE[@]}" -eq 0 ] && { resposta info 'Nada a trazer' "O Claude sem perfil não tem conversas desta conta que faltem em $nome."; return 1; }
    local texto="O Claude sem perfil tem $TRAZER_CONVERSAS conversa(s) desta conta que não estão em $nome.\n\nÉ uma cópia: nada sai do Claude sem perfil, e nada que já existe em $nome é substituído."
    [ -n "$(pids_dados "$(pasta_perfil "$nome")")" ] && texto="$texto\n\nA conta $nome está aberta e será fechada antes da cópia."
    resposta pergunta 'Trazer as conversas desta conta?' "$texto" 'Trazer conversas' 'Cancelar'
}
trazer_conversas() {
    pergunta_trazer "$1" "$2" || return 1
    local nome="${C_NOME[$CONTA_I]}" registro
    parar_pids "$(pids_dados "$(pasta_perfil "$nome")")"
    registro="$(copiar_conversas "$nome")"
    resposta info "$TRAZER_CONVERSAS conversa(s) trazida(s) para $nome" "Abra a conta pelo atalho para vê-las.\n\nA lista do que foi copiado está em $registro"
}

# --- Exportar e importar a lista ---
# Exporta só app, nome e e-mail: nenhum login, token ou conversa sai no arquivo
exportar_lista() {
    local arq="$1"
    ler_contas
    [ "${#C_NOME[@]}" -eq 0 ] && { resposta aviso 'Nada a exportar' 'A lista está vazia.'; return 1; }
    if gravar_contas "$arq" exportacao; then
        resposta info 'Lista exportada' "${#C_NOME[@]} conta(s) em $arq.\n\nO arquivo leva só o app, o nome e o e-mail de cada conta: nenhum login nem conversa."
    else resposta erro 'Não foi possível exportar' "Não deu para gravar em $arq."; return 1; fi
}
importar_lista() {
    local arq="$1"
    ler_contas
    if ! importar_contas "$arq"; then resposta erro 'Arquivo inválido' "$arq não é uma lista de contas do TechHub."; return 1; fi
    aplicar
    local msg="$IMPORT_NOVAS conta(s) nova(s) na lista."
    [ "$IMPORT_REPETIDAS" -gt 0 ] && msg="$msg $IMPORT_REPETIDAS já estavam e ficaram como estão."
    resposta info 'Lista importada' "$msg\n\nCada conta entra sem login: faça o login dela na primeira abertura."
}

# --- Atalho para cada conta, liga e desliga ---
atalhos_ligados() { [ -f "$ESTADO/atalhos-por-conta" ]; }
pergunta_atalhos() {
    if atalhos_ligados; then
        resposta pergunta 'Desligar os atalhos por conta?' 'Os atalhos de cada conta saem. As contas continuam no atalho TechHub, que mostra todas para escolher.' 'Desligar' 'Cancelar'
    else
        resposta pergunta 'Criar um atalho para cada conta?' 'Além do atalho TechHub, cada conta ganha o próprio atalho, como "Claude Trabalho" ou "Codex Pessoal".' 'Criar' 'Cancelar'
    fi
}
alternar_atalhos() {   # ligar | desligar
    case "$1" in
        ligar)    date > "$ESTADO/atalhos-por-conta" ;;
        desligar) rm -f "$ESTADO/atalhos-por-conta" ;;
        *) return 2 ;;
    esac
    "$SCRIPTS/configurar.sh" --silencioso; sem_resposta
}

# --- Desinstalar ---
pergunta_desinstalar() {
    resposta pergunta 'Desinstalar o TechHub?' "Saem os atalhos das contas e esta ferramenta.\n\nFicam os apps, o login e os dados de cada conta." 'Desinstalar' 'Cancelar'
}
