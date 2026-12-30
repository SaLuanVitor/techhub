#!/usr/bin/env bash
# Abre uma conta com a pasta de dados dela. A janela de escolha e os atalhos chamam:
#   abrir-conta.sh <Nome> [plataforma]      (sem plataforma: Claude)
#
# O app é procurado a cada abertura, então atualizar o app não quebra o atalho.
# Conta que não está na lista entra nela. Claude sem login: oferece entrar com
# Google pelo caminho que funciona ou com e-mail e código. Claude logado e ainda
# sem conversas: oferece uma vez trazer as que ele tem no Claude sem perfil.
# Codex sem login: oferece o login pela ferramenta, que separa a conta.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
NOME="$1"; PLAT="$(minusculo "${2:-claude}")"
[ -z "$NOME" ] && { echo 'Uso: abrir-conta.sh <Nome> [plataforma]' >&2; exit 2; }
plataforma_valida "$PLAT" || { echo "Plataforma desconhecida: $PLAT" >&2; exit 2; }
ROTULO="$(rotulo_plataforma "$PLAT")"

if ! exe_plataforma "$PLAT" >/dev/null; then
    case "$PLAT" in
        claude)  url='https://claude.ai/download' ;;
        chatgpt) url='https://www.google.com/chrome/' ;;
        codex)   url='https://chatgpt.com/codex' ;;
        cursor)  url='https://cursor.com/download' ;;
        vscode)  url='https://code.visualstudio.com/download' ;;
        windsurf) url='https://windsurf.com/download' ;;
        *)       url='https://antigravity.google/download' ;;
    esac
    if [ "$PLAT" = chatgpt ]; then
        titulo='Nenhum navegador compatível foi encontrado'
        texto="O ChatGPT abre numa janela do navegador, com uma pasta só desta conta. Servem os navegadores baseados no Chrome (Chrome, Chromium, Edge, Brave, Vivaldi, Opera e outros) e no Firefox (Firefox, Zen, LibreWolf, Floorp e outros).\n\nInstale um deles e abra a conta de novo."
    else
        titulo="$ROTULO não está instalado"; texto="Instale o $ROTULO e abra a conta de novo."
    fi
    if ui_pergunta "$titulo" "$texto" 'Baixar' 'Fechar'; then abrir_url "$url"; fi
    exit 1
fi

reparar_pasta_padrao
acrescentar_se_faltar "$PLAT" "$NOME"
ler_contas
I="$(indice_conta "$PLAT" "$NOME")" || exit 1

# contas.json mudou desde a última configuração: aplica em segundo plano
if [ -f "$ARQ_CONTAS" ] && [ "$(mtime "$ARQ_CONTAS")" != "$(cat "$ESTADO/contas-aplicadas" 2>/dev/null)" ]; then
    ( "$SCRIPTS/configurar.sh" --silencioso & )
fi

# --- Outras plataformas que não o Claude com perfil: abrir é tudo ---
if [ "$PLAT" != claude ] || [ "${C_PRINC[$I]}" = 1 ]; then
    if [ "$PLAT" = codex ] && [ "${C_PRINC[$I]}" = 0 ] && [ -z "$(pids_da_conta "$I")" ] && [ "$(logado_conta "$I")" = 0 ]; then
        if ui_pergunta "A conta ${C_NOME[$I]} do Codex ainda não tem login" \
            "Fazendo o login pela ferramenta, a conta fica separada das outras: a página de login abre no seu navegador e você escolhe a conta.\n\nAbrindo direto, o próprio Codex faz o login no navegador, e pode reaproveitar a conta que já estiver logada lá." \
            'Fazer o login' 'Abrir direto'; then
            exec "$SCRIPTS/entrar-codex.sh" "${C_NOME[$I]}"
        fi
    fi
    iniciar_conta "$I" || { ui_mensagem erro "Não foi possível abrir $(titulo_conta "$I")" "O $ROTULO não abriu. Veja $REGISTROS/configurar.log."; exit 1; }
    exit 0
fi

# --- Claude com perfil ---
PERFIL="$(pasta_perfil "$NOME")"
mkdir -p "$PERFIL"
ABERTO="$(pids_dados "$PERFIL" | head -1)"
# Lê o login antes de abrir: ao subir, o Claude regrava o config.json
LOGADO=0; conta_logada "$NOME" && LOGADO=1

if [ -n "$ABERTO" ]; then
    if [ "$SO" = mac ]; then ativar_pid "$ABERTO" || iniciar_claude "$PERFIL"; else iniciar_claude "$PERFIL"; fi   # no Linux o próprio Claude traz a janela
    exit 0
fi
iniciar_claude "$PERFIL"
# Linux: o Claude pode tomar o link claude:// para si ao abrir; devolve ao roteador
[ "$SO" = linux ] && [ -z "$CMC_SEM_LINK" ] && ( sleep 15; xdg-mime default claude-multiconta-link.desktop x-scheme-handler/claude 2>/dev/null & )

if [ "$LOGADO" = 0 ]; then
    EMAIL="${C_EMAIL[$I]}"
    NOTA=''
    [ -n "$EMAIL" ] && copiar_texto "$EMAIL" && NOTA="\n\nO e-mail $EMAIL já está copiado."
    TEXTO="Escolha como entrar. Nas duas formas a conta fica logada nas próximas aberturas.\n\n1. Entrar com Google: a ferramenta prepara o caminho para o retorno do Google chegar a esta conta.\n\n2. Usar e-mail: na tela do Claude, digite o e-mail, escolha continuar com e-mail e digite o código que chegar.$NOTA"
    # No Mac o Google troca a pasta padrão do Claude por alguns minutos: o botão padrão é o e-mail
    if [ "$SO" = mac ]; then
        ui_pergunta "A conta $NOME ainda não tem login" "$TEXTO" 'Usar e-mail' 'Entrar com Google' && exit 0
        exec "$SCRIPTS/entrar-google.sh" "$NOME" --ja-aberta
    elif ui_pergunta "A conta $NOME ainda não tem login" "$TEXTO" 'Entrar com Google' 'Usar e-mail'; then
        exec "$SCRIPTS/entrar-google.sh" "$NOME" --ja-aberta
    fi
    exit 0
fi

# Primeira abertura logada, sem nenhuma conversa: oferece as do Claude sem perfil, uma vez
UUID="$(uuid_da_conta "$NOME")"
RECUSOU="$ESTADO/nao-trazer-$(slug "$NOME")"
if [ -n "$UUID" ] && [ ! -e "$RECUSOU" ] && [ ! -d "$PERFIL/claude-code-sessions/$UUID" ]; then
    listar_conversas_para_trazer "$NOME"
    if [ "$TRAZER_CONVERSAS" -gt 0 ]; then
        if ui_pergunta 'Trazer as conversas desta conta?' \
            "O Claude sem perfil tem $TRAZER_CONVERSAS conversa(s) desta conta. Trazendo, elas aparecem na barra lateral de $NOME.\n\nÉ uma cópia: nada sai do Claude sem perfil. A janela da conta fecha e abre de novo." \
            'Trazer conversas' 'Agora não'; then
            sleep 2; parar_pids "$(pids_dados "$PERFIL")"
            copiar_conversas "$NOME" >/dev/null
            iniciar_claude "$PERFIL"
        else
            date > "$RECUSOU"
        fi
    fi
fi
