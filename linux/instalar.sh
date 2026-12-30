#!/usr/bin/env bash
# Instala ou atualiza o TechHub para o usuário atual, sem sudo.
#   ./instalar.sh            instala e abre a janela de contas
#   ./instalar.sh --sem-janela
#
# Linux: ~/.local/share/claude-multiconta     macOS: ~/Library/Application Support/ClaudeMulticonta
# A pasta extraída pode ser apagada depois. Atualizar é rodar de novo:
# a lista de contas, os ícones, os registros e o estado são preservados.

set -e
ORIGEM="$(cd "$(dirname "$0")" && pwd)/app"
if [ "$(uname -s)" = Darwin ]; then
    DESTINO="${CMC_DESTINO:-$HOME/Library/Application Support/ClaudeMulticonta}"
else
    DESTINO="${CMC_DESTINO:-${XDG_DATA_HOME:-$HOME/.local/share}/claude-multiconta}"
fi

mkdir -p "$DESTINO/scripts" "$DESTINO/recursos" "$DESTINO/icones" "$DESTINO/registros" "$DESTINO/.estado"
# Cada script entra com outro nome e só então toma o lugar do antigo: o bash lê o arquivo aos
# poucos, e gravar por cima quebraria um script do TechHub que estivesse rodando
for f in "$ORIGEM"/scripts/*.sh "$ORIGEM"/scripts/dados.py "$ORIGEM"/scripts/dados.js; do
    nome="$(basename "$f")"; cp "$f" "$DESTINO/scripts/.novo-$nome"
    case "$nome" in *.sh) chmod +x "$DESTINO/scripts/.novo-$nome" ;; esac
    mv -f "$DESTINO/scripts/.novo-$nome" "$DESTINO/scripts/$nome"
done
cp "$ORIGEM"/recursos/* "$DESTINO/recursos/"
cp "$ORIGEM/LEIA-ME.md" "$DESTINO/LEIA-ME.md"
# macOS: as janelas próprias (escolher e gerenciar contas); sem elas, os scripts usam o osascript.
# "Claude Multiconta" é o binário de antes do nome TechHub, que mostraria o nome antigo.
if [ "$(uname -s)" = Darwin ]; then
    rm -f "$DESTINO/mac/Claude Multiconta"
    if [ -x "$ORIGEM/mac/TechHub" ]; then mkdir -p "$DESTINO/mac"; cp "$ORIGEM/mac/TechHub" "$DESTINO/mac/"; fi
fi
[ "$(uname -s)" = Darwin ] && xattr -dr com.apple.quarantine "$DESTINO" 2>/dev/null || true

. "$DESTINO/scripts/comum.sh"

[ "$SO" = linux ] && ! command -v zenity >/dev/null && echo 'Aviso: as janelas precisam do zenity. Instale com: sudo apt install zenity'
[ "$SO" = linux ] && ! command -v python3 >/dev/null && echo 'Aviso: a lista de contas precisa do python3. Instale com: sudo apt install python3'
"$SCRIPTS/configurar.sh" --silencioso
echo "TechHub $VERSAO instalado em $DESTINO"
[ "$1" = --sem-janela ] || ( "$SCRIPTS/gerenciador.sh" >/dev/null 2>&1 & )
