#!/usr/bin/env bash
# Remove o TechHub: atalhos das contas, atalho da janela de contas,
# o tratador do link claude:// (Linux) e a pasta da ferramenta.
# Ficam os apps e a pasta de dados de cada conta, com o login e as conversas.

. "$(dirname "$0")/comum.sh"
. "$(dirname "$0")/ui.sh"
removidos=0

if [ "$SO" = mac ]; then
    for app in "$APLICATIVOS"/*.app "${CMC_RAIZ_APPS:-$HOME/Applications}"/*.app; do
        [ -f "$app/Contents/Info.plist" ] && grep -q ClaudeMulticonta "$app/Contents/Info.plist" || continue
        nome="$(basename "$app" .app)"
        rm -rf "$app"; [ -L "$AREA_DE_TRABALHO/$nome" ] && rm -f "$AREA_DE_TRABALHO/$nome"; removidos=$((removidos + 1))
    done
    rmdir "$APLICATIVOS" 2>/dev/null
    reparar_pasta_padrao
else
    for arq in "$APLICATIVOS"/claude-multiconta*.desktop "$AREA_DE_TRABALHO"/claude-multiconta*.desktop; do
        [ -f "$arq" ] && grep -q "^$MARCA" "$arq" || continue
        rm -f "$arq"; removidos=$((removidos + 1))
    done
    if command -v xdg-mime >/dev/null; then
        anterior="$(cat "$ESTADO/link-anterior" 2>/dev/null)"
        [ -n "$anterior" ] && xdg-mime default "$anterior" x-scheme-handler/claude
    fi
    command -v update-desktop-database >/dev/null && update-desktop-database "$APLICATIVOS" 2>/dev/null
fi

PASTA_APAGAR="$PASTA"
# Só a pasta da ferramenta: não vazia, não a raiz, com os scripts dela dentro
case "$PASTA_APAGAR" in ''|/|.) PASTA_APAGAR='' ;; esac
if [ -n "$PASTA_APAGAR" ] && [ -f "$PASTA_APAGAR/scripts/comum.sh" ] && [ -f "$PASTA_APAGAR/scripts/desinstalar.sh" ]; then
    cd / && rm -rf "$PASTA_APAGAR"
fi
msg="$removidos atalho(s) removido(s), junto com a pasta da ferramenta.\n\nO login e os dados de cada conta continuam no computador: os do Claude em $RAIZ_PERFIS/Claude-<Nome>, os dos outros apps em $RAIZ_MULTI."
if [ -n "$CMC_SEM_JANELA" ]; then echo "$msg"; else ui_mensagem info 'TechHub desinstalado' "$msg"; fi
