#!/usr/bin/env bash
# Monta os pacotes da release em saida/.
#   ferramentas/montar-pacotes.sh windows|linux|macos    (macos só roda num Mac)
set -e
cd "$(dirname "$0")/.."
raiz="$PWD"; mkdir -p saida
case "$1" in
    windows)
        rm -f saida/techhub-windows.zip
        (cd windows && zip -qr "$raiz/saida/techhub-windows.zip" Instalar.cmd instalar.ps1 LEIA-ME.md app testes) ;;
    linux)
        tar -czf saida/techhub-linux.tar.gz --owner=0 --group=0 -C linux instalar.sh LEIA-ME.md app testes ;;
    macos)
        bash macos/app/mac/compilar.sh
        app="saida/Instalar TechHub.app"; rm -rf "$app"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/pacote"
        cp macos/instalador/Info.plist "$app/Contents/"
        cp macos/instalador/instalar "$app/Contents/MacOS/"; chmod +x "$app/Contents/MacOS/instalar"
        cp macos/app/recursos/icone-techhub.icns "$app/Contents/Resources/icone.icns"
        cp -R macos/instalar.sh macos/LEIA-ME.md macos/app macos/testes "$app/Contents/Resources/pacote/"
        codesign --force --sign - "$app"   # assinatura local, sem conta de desenvolvedor
        ditto -c -k --keepParent "$app" saida/techhub-macos.zip ;;
    *) echo 'uso: montar-pacotes.sh windows|linux|macos' >&2; exit 1 ;;
esac
