#!/usr/bin/env bash
# Confere que os três sistemas e o Info.plist têm a mesma versão, e que ela está no CHANGELOG.
#   ferramentas/conferir-versao.sh [versão esperada]
cd "$(dirname "$0")/.." || exit 1
w="$(sed -n "s/^\$Versao *= *'\([^']*\)'.*/\1/p" windows/app/scripts/comum.ps1)"
l="$(sed -n "s/^VERSAO='\([^']*\)'.*/\1/p" linux/app/scripts/comum.sh)"
m="$(sed -n "s/^VERSAO='\([^']*\)'.*/\1/p" macos/app/scripts/comum.sh)"
p="$(grep -A1 CFBundleShortVersionString macos/instalador/Info.plist | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p')"
echo "Windows $w, Linux $l, macOS $m, Info.plist $p"
[ -n "$w" ] && [ "$w" = "$l" ] && [ "$w" = "$m" ] && [ "$w" = "$p" ] || { echo 'As versões são diferentes.' >&2; exit 1; }
[ -z "$1" ] || [ "$1" = "$w" ] || { echo "A versão esperada era $1." >&2; exit 1; }
grep -q "^## $w\$" CHANGELOG.md || { echo "O CHANGELOG não tem a seção $w." >&2; exit 1; }
