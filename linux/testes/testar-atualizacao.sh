#!/usr/bin/env bash
# Testa a atualização pelas releases numa pasta temporária: a "release" é uma pasta local, sem
# internet, e a instalação real não é tocada.
#
#   bash testes/testar-atualizacao.sh

PACOTE="$(cd "$(dirname "$0")/.." && pwd)"
RAIZ="$(mktemp -d)" || exit 1
export CMC_DESTINO="$RAIZ/app" CMC_PERFIS="$RAIZ/perfis" CMC_APLICATIVOS="$RAIZ/aplicativos" CMC_MULTI="$RAIZ/multi"
export CMC_DESKTOP="$RAIZ/desktop" CMC_PASTA_PADRAO="$RAIZ/perfis/Claude" CMC_RAIZ_APPS="$RAIZ/apps" CMC_CODEX_PRINCIPAL="$RAIZ/codex"
export CMC_SEM_JANELA=1 CMC_SEM_LINK=1 CMC_ATUALIZACAO="$RAIZ/release"
mkdir -p "$CMC_PERFIS" "$CMC_APLICATIVOS" "$CMC_DESKTOP" "$CMC_ATUALIZACAO"
MAC=0; ARQ=techhub-linux.tar.gz; [ "$(uname -s)" = Darwin ] && { MAC=1; ARQ=techhub-macos.zip; }

total=0; falhas=0
conferir() {
    total=$((total + 1))
    if eval "$2"; then printf '  ok    %s\n' "$1"; else printf '  FALHA %s\n' "$1"; falhas=$((falhas + 1)); fi
}
soma() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
versao() { sed -n "s/^VERSAO='\(.*\)'/\1/p" "$CMC_DESTINO/scripts/comum.sh"; }
atualizar() { "$CMC_DESTINO/scripts/atualizar.sh" "$@" 2>&1; }

# Publica este mesmo código com outro número; $2 é um comando que mexe no pacote antes
publicar() {
    rm -rf "${RAIZ:?}/montagem" "${RAIZ:?}/release"; mkdir -p "$RAIZ/release"
    P="$RAIZ/montagem"
    [ "$MAC" = 1 ] && P="$RAIZ/montagem/Instalar TechHub.app/Contents/Resources/pacote"
    mkdir -p "$P"; cp -R "$PACOTE/app" "$PACOTE/instalar.sh" "$P/"; [ -f "$P/app/LEIA-ME.md" ] || cp "$PACOTE/LEIA-ME.md" "$P/app/"
    sed "s/^VERSAO='.*'/VERSAO='$1'/" "$PACOTE/app/scripts/comum.sh" > "$P/app/scripts/comum.sh"
    [ -n "$2" ] && eval "$2"
    if [ "$MAC" = 1 ]; then ditto -c -k --keepParent "$RAIZ/montagem/Instalar TechHub.app" "$RAIZ/release/$ARQ"; else tar -czf "$RAIZ/release/$ARQ" -C "$P" .; fi
    printf '%s  %s\n' "$(soma "$RAIZ/release/$ARQ")" "$ARQ" > "$RAIZ/release/SHA256SUMS.txt"
    echo "$1" > "$RAIZ/release/versao.txt"
}

bash "$PACOTE/instalar.sh" --sem-janela >/dev/null
ORIGINAL="$(versao)"; E="$CMC_DESTINO/.estado"
printf '{"formato":"multiconta-contas","versao":1,"contas":[{"plataforma":"claude","nome":"Trabalho","email":"eu@empresa.com.br"}]}' > "$CMC_DESTINO/contas.json"
LISTA="$(cat "$CMC_DESTINO/contas.json")"

echo 'Consulta da release'
atualizar --consultar >/dev/null; conferir 'sem release, a consulta falha sem gravar nada' '[ ! -f "$E/atualizacao" ]'
conferir 'e não oferece nada' '! atualizar --novidade'
publicar 9.0.0; atualizar --consultar >/dev/null
conferir 'acha a versão nova, sem instalar' 'atualizar --novidade && [ "$(versao)" = "$ORIGINAL" ]'
publicar 9.1.0; atualizar --consultar >/dev/null
conferir 'não consulta de novo no mesmo dia' '[ "$(cat "$E/atualizacao")" = 9.0.0 ]'
date > "$E/atualizacao-oferecida"; conferir 'oferecida hoje, não insiste' '! atualizar --novidade'; rm -f "$E/atualizacao-oferecida"
echo "$ORIGINAL" > "$E/atualizacao"; conferir 'a mesma versão não é novidade' '! atualizar --novidade'
echo 0.9.0 > "$E/atualizacao"; conferir 'versão mais antiga não é novidade' '! atualizar --novidade'
echo '9.9.9;id' > "$E/atualizacao"; conferir 'texto que não é versão é recusado' '! atualizar --novidade'

echo 'Pacote recusado: nada é instalado'
publicar 9.0.0; printf '%064d  %s\n' 0 "$ARQ" > "$RAIZ/release/SHA256SUMS.txt"
s="$(atualizar)"; conferir 'SHA-256 diferente' '[ "$(versao)" = "$ORIGINAL" ] && printf %s "$s" | grep -q "não confere"'
publicar 9.0.0; : > "$RAIZ/release/SHA256SUMS.txt"
s="$(atualizar)"; conferir 'release sem o SHA-256 do pacote' '[ "$(versao)" = "$ORIGINAL" ] && printf %s "$s" | grep -q "não traz"'
publicar 8.0.0; echo 9.0.0 > "$RAIZ/release/versao.txt"
s="$(atualizar)"; conferir 'pacote de outra versão' '[ "$(versao)" = "$ORIGINAL" ] && printf %s "$s" | grep -q "versão anunciada"'
publicar 9.0.0 'echo "if then (" >> "$P/app/scripts/ui.sh"'
s="$(atualizar)"; conferir 'script com defeito' '[ "$(versao)" = "$ORIGINAL" ] && printf %s "$s" | grep -q "defeito"'
publicar 9.0.0; echo $$ > "$E/login-google"
s="$(atualizar)"; conferir 'login pelo Google em andamento' '[ "$(versao)" = "$ORIGINAL" ] && printf %s "$s" | grep -q "login pelo Google"'
rm -f "$E/login-google"
s="$(CMC_RESPOSTA=nao atualizar)"; conferir 'resposta Depois não instala' '[ "$(versao)" = "$ORIGINAL" ]'

echo 'Instalação que falha no meio: a versão anterior volta'
publicar 9.0.0 'echo "#" > "$P/app/scripts/so-na-nova.sh"; echo "exit 3" > "$P/app/scripts/configurar.sh"'
s="$(atualizar)"
conferir 'avisa que a versão anterior foi restaurada' 'printf %s "$s" | grep -q "foi restaurada"'
conferir 'os scripts voltam, ainda executáveis' '[ "$(versao)" = "$ORIGINAL" ] && [ -x "$CMC_DESTINO/scripts/configurar.sh" ] && [ "$(wc -l < "$CMC_DESTINO/scripts/configurar.sh")" -gt 20 ]'
conferir 'arquivo que só existia na versão nova sai' '[ ! -f "$CMC_DESTINO/scripts/so-na-nova.sh" ]'
conferir 'a lista de contas não muda' '[ "$(cat "$CMC_DESTINO/contas.json")" = "$LISTA" ]'

echo 'Atualização'
publicar 9.0.0; s="$(atualizar)"
conferir 'instala a versão nova' '[ "$(versao)" = 9.0.0 ]'
conferir 'a lista de contas fica' '[ "$(cat "$CMC_DESTINO/contas.json")" = "$LISTA" ]'
conferir 'guarda a versão anterior e solta a trava' '[ -f "$E/versao-anterior/scripts/comum.sh" ] && [ ! -d "$E/atualizando" ]'
conferir 'depois da primeira, pergunta se instala as próximas sozinho' '[ -f "$E/atualizar-sozinho" ]'
publicar 9.2.0; rm -f "$E/atualizacao" "$E/atualizacao-oferecida"; atualizar --sozinho desligar; atualizar --consultar >/dev/null
conferir 'com a opção desligada, só avisa' '[ "$(versao)" = 9.0.0 ] && atualizar --novidade'
rm -f "$E/atualizacao"; atualizar --sozinho ligar; atualizar --consultar >/dev/null
conferir 'com a opção ligada, instala sozinho' '[ "$(versao)" = 9.2.0 ]'

rm -rf "${RAIZ:?}"
echo "$((total - falhas)) de $total verificações passaram"
exit $falhas
