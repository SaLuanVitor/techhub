#!/usr/bin/env bash
# Aplica contas.json: perfil, ícone e atalho de cada conta, de todos os apps.
#   configurar.sh               mostra o resultado
#   configurar.sh --silencioso  só grava registros/configurar.log
#
# No Linux também registra o tratador do link claude://, que entrega o
# retorno do login pelo Google à conta que o pediu (abrir-link.sh).
# Não apaga conversas: tirar uma conta da lista remove só o atalho.

. "$(dirname "$0")/comum.sh"
reparar_pasta_padrao
SILENCIOSO=0; [ "$1" = --silencioso ] && SILENCIOSO=1
dizer() { registrar "$*"; [ "$SILENCIOSO" = 1 ] || echo "$*"; }

dizer "=== TechHub $VERSAO ($SO) ==="
if v="$(versao_claude)"; then dizer "Claude Desktop encontrado: $v"
else dizer 'Claude Desktop não encontrado. Os atalhos são criados mesmo assim; instale o Claude antes de abrir.'; fi

ler_contas
for a in "${AVISOS_CONTAS[@]}"; do dizer "  aviso: $a"; done
[ "${#C_NOME[@]}" -eq 0 ] && dizer 'Nenhuma conta cadastrada ainda.'
mkdir -p "$APLICATIVOS" "$ICONES"

# Atalho por conta é opcional: o padrão é um atalho só, que abre a janela de escolha
POR_CONTA=0; [ -f "$ESTADO/atalhos-por-conta" ] && POR_CONTA=1

# Linux: um .desktop no menu de aplicativos e, se pedido, uma cópia na área de trabalho
criar_desktop() {
    local base="$1" titulo="$2" comentario="$3" exec_="$4" icone="$5" na_area="$6" arq
    arq="$APLICATIVOS/$base.desktop"
    printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec=%s\nIcon=%s\nTerminal=false\nCategories=Office;Network;\n%s\n' \
        "$titulo" "$comentario" "$exec_" "$icone" "$MARCA" > "$arq"
    chmod +x "$arq"
    if [ "$na_area" = 1 ] && [ -d "$AREA_DE_TRABALHO" ]; then
        cp "$arq" "$AREA_DE_TRABALHO/$base.desktop"; chmod +x "$AREA_DE_TRABALHO/$base.desktop"
        command -v gio >/dev/null && gio set "$AREA_DE_TRABALHO/$base.desktop" metadata::trusted true 2>/dev/null
    fi
}

# macOS: um mini .app que só chama um script desta pasta
criar_app() {
    local app="$1" titulo="$2" id="$3" comando="$4" icns="$5" na_mesa="$6"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$titulo</string>
  <key>CFBundleIdentifier</key><string>local.claude-multiconta.$id</string>
  <key>CFBundleExecutable</key><string>abrir</string>
  <key>CFBundleIconFile</key><string>icone</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
  <key>ClaudeMulticonta</key><true/>
</dict></plist>
PLIST
    printf '#!/bin/bash\nexec %s\n' "$comando" > "$app/Contents/MacOS/abrir"
    chmod +x "$app/Contents/MacOS/abrir"
    [ -f "$icns" ] && cp "$icns" "$app/Contents/Resources/icone.icns"
    touch "$app"   # o Finder relê o ícone
    [ "$na_mesa" = 1 ] && [ -d "$AREA_DE_TRABALHO" ] && ln -sfn "$app" "$AREA_DE_TRABALHO/$titulo"
}

# --- Atalho principal e o de gerenciar contas ---
# Nome de arquivo novo a cada desenho: a área de trabalho guarda a imagem do ícone pelo caminho,
# e o mesmo arquivo com outro desenho podia continuar mostrando o antigo. Os anteriores saem.
ICONE_JANELA="$RECURSOS/icone-techhub.svg"
rm -f "$RECURSOS/techhub.svg" "$RECURSOS/icone-techhub.icns" "$RECURSOS/claude-multiconta.svg" "$RECURSOS/claude-multiconta.icns" "$ESTADO/icone-techhub"
if [ "$SO" = mac ]; then
    RAIZ_APPS="${CMC_RAIZ_APPS:-$HOME/Applications}"; mkdir -p "$RAIZ_APPS"
    [ -f "$RECURSOS/icone-techhub.icns" ] || gerar_icns "$ICONE_JANELA" "$RECURSOS/icone-techhub.icns"
    criar_app "$RAIZ_APPS/TechHub.app" 'TechHub' 'escolher' "\"$SCRIPTS/escolher-conta.sh\"" "$RECURSOS/icone-techhub.icns" 1
    criar_app "$RAIZ_APPS/Gerenciar contas do TechHub.app" 'Gerenciar contas do TechHub' 'gerenciar' "\"$SCRIPTS/gerenciador.sh\"" "$RECURSOS/icone-techhub.icns" 0
    # Até a 1.0.0 a ferramenta se chamava Claude Multiconta: os dois apps com o nome antigo saem
    for velho in 'Claude Multiconta' 'Gerenciar contas do Claude'; do
        [ -f "$RAIZ_APPS/$velho.app/Contents/Info.plist" ] && grep -q ClaudeMulticonta "$RAIZ_APPS/$velho.app/Contents/Info.plist" || continue
        rm -rf "$RAIZ_APPS/$velho.app"; [ -L "$AREA_DE_TRABALHO/$velho" ] && rm -f "$AREA_DE_TRABALHO/$velho"
        dizer "  [removido] atalho $velho (nome antigo da ferramenta)"
    done
else
    criar_desktop claude-multiconta 'TechHub' 'Escolher qual conta abrir: Claude, Codex, VS Code e outros' "\"$SCRIPTS/escolher-conta.sh\"" "$ICONE_JANELA" 1
    criar_desktop claude-multiconta-gerenciar 'Gerenciar contas do TechHub' 'Incluir, editar, remover, importar e exportar contas do TechHub' "\"$SCRIPTS/gerenciador.sh\"" "$ICONE_JANELA" 0
fi
dizer "Atalho TechHub pronto; atalho por conta: $([ "$POR_CONTA" = 1 ] && echo sim || echo não)."

# Atalho por conta: no Linux o .desktop, no Mac o .app; o nome do arquivo de cada
# conta fica anotado para apagar depois só os desta ferramenta que saíram da lista
ESPERADOS=()
for i in "${!C_NOME[@]}"; do
    nome="${C_NOME[$i]}"; email="${C_EMAIL[$i]}"; plat="${C_PLAT[$i]}"; titulo="$(titulo_conta "$i")"
    novo=0
    if [ "$plat" = claude ] && [ "${C_PRINC[$i]}" = 0 ]; then
        perfil="$(pasta_perfil "$nome")"; [ -d "$perfil" ] || novo=1; mkdir -p "$perfil"
    fi
    base="$(icone_conta "$i")"; svg="$base.svg"
    [ -f "$svg" ] || gerar_icone_svg "$nome" "$svg" '' "$plat"
    if [ "$POR_CONTA" = 1 ]; then
        if [ "$plat" = claude ] && [ "${C_PRINC[$i]}" = 0 ]; then id="$(slug "$nome")"; else id="$plat-$(slug "$nome")"; fi
        if [ "$SO" = mac ]; then
            icns="$base.icns"; [ -f "$icns" ] || gerar_icns "$svg" "$icns"
            mkdir -p "$APLICATIVOS"
            criar_app "$APLICATIVOS/$titulo.app" "$titulo" "conta-$id" "\"$SCRIPTS/abrir-conta.sh\" \"$nome\" $plat" "$icns" 1
            ESPERADOS+=("$titulo.app")
        else
            criar_desktop "claude-multiconta-conta-$id" "$titulo" "$(rotulo_plataforma "$plat") na conta $nome" "\"$SCRIPTS/abrir-conta.sh\" \"$nome\" $plat" "$svg" 1
            ESPERADOS+=("claude-multiconta-conta-$id.desktop")
        fi
    fi
    if [ "$novo" = 1 ]; then estado='perfil novo'
    else case "$(logado_conta "$i")" in 1) estado='com login' ;; 0) estado='sem login' ;; *) estado='' ;; esac; fi
    [ "${C_PRINC[$i]}" = 1 ] && estado="$estado, app padrão"
    dizer "$(printf '  [OK] %-24s %-22s %s' "$titulo" "$estado" "${email:-(sem e-mail)}")"
done

# Atalhos por conta desta ferramenta cuja conta saiu da lista, ou todos se a opção foi desligada
esperado() { local n; for n in "${ESPERADOS[@]}"; do [ "$n" = "$1" ] && return 0; done; return 1; }
if [ "$SO" = mac ]; then
    for app in "$APLICATIVOS"/*.app; do
        [ -f "$app/Contents/Info.plist" ] && grep -q ClaudeMulticonta "$app/Contents/Info.plist" || continue
        esperado "$(basename "$app")" && continue
        rm -rf "$app"; rm -f "$AREA_DE_TRABALHO/$(basename "$app" .app)"
        dizer "  [removido] atalho $(basename "$app" .app) (os dados da conta ficam no computador)"
    done
else
    for arq in "$APLICATIVOS"/claude-multiconta-conta-*.desktop "$AREA_DE_TRABALHO"/claude-multiconta-conta-*.desktop; do
        [ -f "$arq" ] && grep -q "^$MARCA" "$arq" || continue
        esperado "$(basename "$arq")" && continue
        rm -f "$arq"
        dizer "  [removido] $arq (os dados da conta ficam no computador)"
    done
fi
# --- Linux: o link claude:// passa pelo roteador ---
if [ "$SO" = linux ] && [ -z "$CMC_SEM_LINK" ]; then
    roteador="$APLICATIVOS/claude-multiconta-link.desktop"
    cat > "$roteador" <<DESKTOP
[Desktop Entry]
Type=Application
Name=TechHub (retorno de login)
Exec="$SCRIPTS/abrir-link.sh" %u
MimeType=x-scheme-handler/claude;
NoDisplay=true
Terminal=false
$MARCA
DESKTOP
    if command -v xdg-mime >/dev/null; then
        anterior="$(xdg-mime query default x-scheme-handler/claude 2>/dev/null)"
        [ -n "$anterior" ] && [ "$anterior" != claude-multiconta-link.desktop ] && echo "$anterior" > "$ESTADO/link-anterior"
        xdg-mime default claude-multiconta-link.desktop x-scheme-handler/claude
        command -v update-desktop-database >/dev/null && update-desktop-database "$APLICATIVOS" 2>/dev/null
        dizer "Link claude:// entregue ao TechHub (antes: ${anterior:-nenhum})."
    else
        dizer 'aviso: xdg-mime ausente; o login pelo Google numa conta com atalho não vai funcionar. Use e-mail e código.'
    fi
fi

[ -f "$ARQ_CONTAS" ] && mtime "$ARQ_CONTAS" > "$ESTADO/contas-aplicadas"
dizer 'Pronto. Abra as contas pelo atalho TechHub.'
