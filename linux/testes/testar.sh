#!/usr/bin/env bash
# Testa instalar, a lista de contas, os atalhos, as contas que se criam sozinhas,
# a abertura de cada tipo de app, o login do Codex, o roteamento do login do
# Google, trazer conversas, exportar, importar e desinstalar numa pasta
# temporária. Não toca nos atalhos, perfis nem no tratador de links reais: os
# apps, o navegador e o Codex são trocados por falsos que anotam a chamada.
#
#   bash testes/testar.sh

PACOTE="$(cd "$(dirname "$0")/.." && pwd)"
RAIZ="$(mktemp -d)"
export CMC_DESTINO="$RAIZ/app" CMC_PERFIS="$RAIZ/perfis" CMC_APLICATIVOS="$RAIZ/aplicativos" CMC_MULTI="$RAIZ/multi"
export CMC_DESKTOP="$RAIZ/desktop" CMC_PASTA_PADRAO="$RAIZ/perfis/Claude" CMC_RAIZ_APPS="$RAIZ/apps"
export CMC_ATUALIZACAO="$RAIZ/sem-release"   # nada de internet nos testes
export CMC_SEM_JANELA=1 CMC_SEM_LINK=1 CMC_CLAUDE_BIN="$RAIZ/claude-falso" CMC_CODEX_PRINCIPAL="$RAIZ/codex-principal"
mkdir -p "$CMC_PERFIS" "$CMC_APLICATIVOS" "$CMC_DESKTOP" "$RAIZ/bin"
CHAMADAS="$RAIZ/chamadas.txt"
printf '#!/bin/bash\necho "$@" >> "%s"\n' "$CHAMADAS" > "$CMC_CLAUDE_BIN"; chmod +x "$CMC_CLAUDE_BIN"
# App falso para as outras plataformas e para o navegador: anota os argumentos e o CODEX_HOME
APP_FALSO="$RAIZ/app-falso"
printf '#!/bin/bash\necho "CODEX_HOME=$CODEX_HOME $*" >> "%s"\n' "$CHAMADAS" > "$APP_FALSO"; chmod +x "$APP_FALSO"

total=0; falhas=0
conferir() {
    total=$((total + 1))
    if eval "$2"; then printf '  ok    %s\n' "$1"; else printf '  FALHA %s\n' "$1"; falhas=$((falhas + 1)); fi
}
SO=linux; [ "$(uname -s)" = Darwin ] && SO=mac
atalho() { if [ "$SO" = mac ]; then echo "$CMC_APLICATIVOS/$1.app/Contents/Info.plist"; else echo "$CMC_APLICATIVOS/claude-multiconta-conta-$2.desktop"; fi; }
# Token de login com o e-mail na parte pública, como o do Codex
jwt() { printf 'eyJhbGciOiJub25lIn0.%s.assinatura' "$(printf '{"email":"%s"}' "$1" | base64 | tr -d '\n=' | tr '+/' '-_')"; }
login_codex() { mkdir -p "$1"; printf '{"tokens":{"id_token":"%s","access_token":"x"}}' "$(jwt "$2")" > "$1/auth.json"; }
lista() { python3 -c 'import json,sys; [print(c["plataforma"], c["nome"], c.get("email",""), "principal" if c.get("principal") else "") for c in json.load(open(sys.argv[1]))["contas"]]' "$CMC_DESTINO/contas.json"; }

echo 'Instalação'
mkdir -p "$CMC_DESTINO/recursos"; echo laranja > "$CMC_DESTINO/recursos/claude-multiconta.svg"   # o ícone da 1.0.0
bash "$PACOTE/instalar.sh" --sem-janela >/dev/null
conferir 'copia os scripts para scripts/' '[ -x "$CMC_DESTINO/scripts/gerenciador.sh" ]'
conferir 'copia os ajudantes de JSON' '[ -f "$CMC_DESTINO/scripts/dados.py" ] && [ -f "$CMC_DESTINO/scripts/dados.js" ]'
conferir 'copia o LEIA-ME para a raiz' '[ -f "$CMC_DESTINO/LEIA-ME.md" ]'
conferir 'gera o ícone do TechHub com nome novo e tira o da 1.0.0' 'grep -q "#F7B3D0" "$CMC_DESTINO/recursos/icone-techhub.svg" && [ ! -f "$CMC_DESTINO/recursos/claude-multiconta.svg" ]'
[ "$SO" = linux ] && conferir 'o atalho TechHub usa o ícone novo' 'grep -q "^Icon=.*recursos/icone-techhub.svg" "$CMC_APLICATIVOS/claude-multiconta.desktop"'
if [ "$SO" = linux ]; then
    conferir 'o atalho TechHub abre a janela de escolha' 'grep -q "escolher-conta.sh" "$CMC_APLICATIVOS/claude-multiconta.desktop"'
    conferir 'e fica também na área de trabalho' '[ -f "$CMC_DESKTOP/claude-multiconta.desktop" ]'
    conferir 'o atalho de gerenciar contas abre o cadastro' 'grep -q "gerenciador.sh" "$CMC_APLICATIVOS/claude-multiconta-gerenciar.desktop"'
fi

echo 'Lista da versão anterior (contas.txt)'
printf '%s\n' '# comentário' 'Trabalho = eu@empresa.com.br' 'pessoal.da.silva@exemplo.com' 'Sem Email' 'Ruim = nao-e-email' 'trabalho = repetida@x.com' '=@@' > "$CMC_DESTINO/contas.txt"
saida="$(bash "$CMC_DESTINO/scripts/configurar.sh" 2>&1)"
conferir 'vira contas.json' '[ -f "$CMC_DESTINO/contas.json" ] && [ ! -f "$CMC_DESTINO/contas.txt" ] && [ -f "$CMC_DESTINO/contas.txt.antigo" ]'
conferir 'as quatro contas válidas entram como Claude' '[ "$(lista | grep -c "^claude ")" = 4 ]'
conferir 'mantém o e-mail' 'lista | grep -q "^claude Trabalho eu@empresa.com.br"'
conferir 'avisa o e-mail inválido' '[[ "$saida" == *"e-mail inválido '"'"'nao-e-email'"'"'"* ]]'
conferir 'ignora o nome repetido sem diferenciar maiúscula' '[[ "$saida" == *"'"'"'trabalho'"'"' repetida em Claude"* ]]'
conferir 'instalação nova não cria atalho por conta' '[ ! -e "$(atalho "Claude Trabalho" trabalho)" ]'
conferir 'mas cria o perfil e o ícone da conta' '[ -d "$CMC_PERFIS/Claude-Trabalho" ] && [ -f "$CMC_DESTINO/icones/trabalho.svg" ]'

echo 'Atalho por conta, de cada app'
date > "$CMC_DESTINO/.estado/atalhos-por-conta"
python3 - "$CMC_DESTINO/contas.json" <<'PY'
import json, sys
j = json.load(open(sys.argv[1]))
j["contas"] += [{"plataforma": "vscode", "nome": "Estudos", "email": ""}, {"plataforma": "codex", "nome": "Pessoal", "email": "eu@pessoal.com"},
                {"plataforma": "inventado", "nome": "X"}]
json.dump(j, open(sys.argv[1], "w"))
PY
saida="$(bash "$CMC_DESTINO/scripts/configurar.sh" 2>&1)"
for par in 'Claude Trabalho:trabalho' 'Claude pessoal.da.silva:pessoal-da-silva' 'Claude Sem Email:sem-email' 'VS Code Estudos:vscode-estudos' 'Codex Pessoal:codex-pessoal'; do
    n="${par%%:*}"; s="${par#*:}"
    conferir "atalho de $n" "[ -f \"\$(atalho '$n' '$s')\" ]"
done
conferir 'avisa a plataforma desconhecida' '[[ "$saida" == *"plataforma desconhecida '"'"'inventado'"'"'"* ]]'
conferir 'o ícone do Claude traz as iniciais' 'grep -q ">TR</text>" "$CMC_DESTINO/icones/trabalho.svg"'
conferir 'o ícone do VS Code traz a sigla do app' 'grep -q ">VS</text>" "$CMC_DESTINO/icones/vscode-estudos.svg"'
conferir 'os ícones são SVG válidos' 'python3 -c "import xml.dom.minidom,sys; [xml.dom.minidom.parse(a) for a in sys.argv[1:]]" "$CMC_DESTINO"/icones/*.svg'
if [ "$SO" = linux ]; then
    conferir 'o atalho chama abrir-conta.sh com nome e app' 'grep -q "abrir-conta.sh\" \"Sem Email\" claude" "$CMC_APLICATIVOS/claude-multiconta-conta-sem-email.desktop"'
    conferir 'o atalho do VS Code leva o app' 'grep -q "abrir-conta.sh\" \"Estudos\" vscode" "$CMC_APLICATIVOS/claude-multiconta-conta-vscode-estudos.desktop"'
    conferir 'o atalho aponta para o ícone' 'grep -q "^Icon=$CMC_DESTINO/icones/trabalho.svg" "$CMC_APLICATIVOS/claude-multiconta-conta-trabalho.desktop"'
    conferir 'o atalho leva a marca da ferramenta' 'grep -q "^X-Claude-Multiconta=true" "$CMC_APLICATIVOS/claude-multiconta-conta-trabalho.desktop"'
    conferir 'copia o atalho para a área de trabalho' '[ -x "$CMC_DESKTOP/claude-multiconta-conta-trabalho.desktop" ]'
fi

echo 'Situação de login'
. "$CMC_DESTINO/scripts/comum.sh"
conferir 'perfil sem config.json conta como sem login' '! conta_logada Trabalho'
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"x"*44}, open(sys.argv[1],"w"))' "$CMC_PERFIS/Claude-Trabalho/config.json"
conferir 'sessão vazia (44 caracteres) conta como sem login' '! conta_logada Trabalho'
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"x"*2400,"lastKnownAccountUuid":"11111111-2222-3333-4444-555555555555"}, open(sys.argv[1],"w"))' "$CMC_PERFIS/Claude-Trabalho/config.json"
conferir 'sessão preenchida conta como com login' 'conta_logada Trabalho'
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"r"*28,"lastKnownAccountUuid":"11111111-2222-3333-4444-555555555555"}, open(sys.argv[1],"w"))' "$CMC_PERFIS/Claude-Trabalho/config.json"
conferir 'no macOS, referência curta ao Keychain com conta conta como com login' '( SO=mac; _json() { python3 "$SCRIPTS/dados.py" "$@" 2>/dev/null; }; conta_logada Trabalho )'
conferir 'no Linux, a mesma referência curta não conta como login' '( SO=linux; ! conta_logada Trabalho )'
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"r"*28}, open(sys.argv[1],"w"))' "$CMC_PERFIS/Claude-Trabalho/config.json"
conferir 'no macOS, referência curta sem conta conhecida não conta como login' '( SO=mac; _json() { python3 "$SCRIPTS/dados.py" "$@" 2>/dev/null; }; ! conta_logada Trabalho )'
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"x"*44,"lastKnownAccountUuid":"11111111-2222-3333-4444-555555555555"}, open(sys.argv[1],"w"))' "$CMC_PERFIS/Claude-Trabalho/config.json"
conferir 'no macOS, sessão vazia (44 caracteres) com conta antiga não conta como login' '( SO=mac; _json() { python3 "$SCRIPTS/dados.py" "$@" 2>/dev/null; }; ! conta_logada Trabalho )'
ler_contas; I="$(indice_conta codex Pessoal)"
conferir 'Codex sem arquivo de login conta como sem login' '[ "$(logado_conta "$I")" = 0 ]'
login_codex "$CMC_MULTI/codex/Pessoal/codex" pessoal@exemplo.com
conferir 'Codex com o arquivo de login conta como com login' '[ "$(logado_conta "$I")" = 1 ]'
conferir 'o e-mail do Codex sai do login' '[ "$(email_conta "$I")" = pessoal@exemplo.com ]'
conferir 'VS Code não tem login lido pela ferramenta' '[ -z "$(logado_conta "$(indice_conta vscode Estudos)")" ]'

echo 'Os dois ajudantes de JSON respondem igual'
if command -v node >/dev/null 2>&1; then
    for cmd in "ler-contas $CMC_DESTINO/contas.json" "campo $CMC_PERFIS/Claude-Trabalho/config.json lastKnownAccountUuid" "email-jwt $CMC_MULTI/codex/Pessoal/codex/auth.json" "login-codex $CMC_MULTI/codex/Pessoal/codex/auth.json"; do
        conferir "json ${cmd%% *}" '[ "$(python3 "$SCRIPTS/dados.py" $cmd)" = "$(node "$SCRIPTS/dados.js" $cmd)" ]'
    done
else
    echo '  (node ausente: a versão do Mac é conferida só onde houver node)'
fi

echo 'Abrir cada tipo de conta'
export CMC_EXE_FALSO="$APP_FALSO"
: > "$CHAMADAS"; bash "$SCRIPTS/abrir-conta.sh" Estudos vscode; sleep 0.5
conferir 'VS Code abre com a pasta da conta' 'grep -q -- "--user-data-dir=$CMC_MULTI/vscode/Estudos" "$CHAMADAS"'
: > "$CHAMADAS"; bash "$SCRIPTS/abrir-conta.sh" Pessoal codex; sleep 0.5
conferir 'Codex abre com a pasta do app e o CODEX_HOME da conta' 'grep -q "CODEX_HOME=$CMC_MULTI/codex/Pessoal/codex --user-data-dir=$CMC_MULTI/codex/Pessoal/app" "$CHAMADAS"'
: > "$CHAMADAS"; bash "$SCRIPTS/abrir-conta.sh" 'Nunca Vista' cursor; sleep 0.5
conferir 'conta fora da lista entra nela ao abrir' 'lista | grep -q "^cursor Nunca Vista"'
conferir 'e abre com a pasta dela' 'grep -q -- "--user-data-dir=$CMC_MULTI/cursor/Nunca Vista" "$CHAMADAS"'
: > "$CHAMADAS"; bash "$SCRIPTS/abrir-conta.sh" Web chatgpt; sleep 0.5
conferir 'ChatGPT abre no navegador, como app, com a pasta da conta' 'grep -q -- "--user-data-dir=$CMC_MULTI/chatgpt/Web .*--app=https://chatgpt.com" "$CHAMADAS"'
: > "$CHAMADAS"; bash "$SCRIPTS/abrir-conta.sh" Trabalho; sleep 0.5
conferir 'sem app, abre o Claude com o perfil' 'grep -q -- "--user-data-dir=$CMC_PERFIS/Claude-Trabalho" "$CHAMADAS"'

echo 'Aberta ou sem janela'
ler_contas; I="$(indice_conta vscode Estudos)"
bash -c 'exec -a "app --user-data-dir=$1" sleep 30' _ "$CMC_MULTI/vscode/Estudos" & PID_FALSO=$!
sleep 0.3
FOTO_PS=''
conferir 'processo com a pasta da conta é achado' '[ "$(pids_da_conta "$I")" = "$PID_FALSO" ]'
printf '#!/bin/bash\necho "0x01 0 99999 maquina Outra janela"\n' > "$RAIZ/bin/wmctrl"; chmod +x "$RAIZ/bin/wmctrl"
printf '#!/bin/bash\necho 0\n' > "$RAIZ/bin/osascript"; chmod +x "$RAIZ/bin/osascript"   # no Mac, quem conta as janelas é ele
conferir 'sem janela à vista é segundo plano' '[ "$(PATH="$RAIZ/bin:$PATH" estado_abertura "$I")" = "segundo plano" ]'
printf '#!/bin/bash\necho "0x01 0 %s maquina VS Code"\n' "$PID_FALSO" > "$RAIZ/bin/wmctrl"; printf '#!/bin/bash\necho 1\n' > "$RAIZ/bin/osascript"
conferir 'com janela é aberta' '[ "$(PATH="$RAIZ/bin:$PATH" estado_abertura "$I")" = aberta ]'
conferir 'sem como ver janelas, processo vivo conta como aberta' '[ "$(PATH=/usr/bin:/bin estado_abertura "$I")" = aberta ]'
kill "$PID_FALSO" 2>/dev/null; wait "$PID_FALSO" 2>/dev/null
conferir 'sem processo não está aberta' '[ -z "$(estado_abertura "$I")" ]'

echo 'Contas que já estão logadas nos apps'
mkdir -p "$CMC_PASTA_PADRAO/IndexedDB/https_claude.ai_0.indexeddb.leveldb"
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"y"*2400,"lastKnownAccountUuid":"aaaaaaaa-0000-0000-0000-000000000000"}, open(sys.argv[1],"w"))' "$CMC_PASTA_PADRAO/config.json"
for k in 1 2 3 4 5 6; do echo "xx dono.principal@exemplo.com yy" >> "$CMC_PASTA_PADRAO/IndexedDB/https_claude.ai_0.indexeddb.leveldb/000003.log"; done
echo "citado@outro.com" >> "$CMC_PASTA_PADRAO/IndexedDB/https_claude.ai_0.indexeddb.leveldb/000003.log"
login_codex "$CMC_CODEX_PRINCIPAL" sempre@exemplo.com
sincronizar_contas
conferir 'o Claude sem perfil entra como app padrão, com o nome do e-mail' 'lista | grep -q "^claude dono.principal dono.principal@exemplo.com principal"'
conferir 'o Codex de sempre entra como app padrão' 'lista | grep -q "^codex sempre sempre@exemplo.com principal"'
sincronizar_contas
conferir 'não entra duas vezes' '[ "$(lista | grep -c principal)" = 2 ]'
gravar_contas "$RAIZ/exportada.json" exportacao
conferir 'a exportação não leva principal nem navegador' '! grep -q "\"principal\"\|\"navegador\"" "$RAIZ/exportada.json" && grep -q exportado_em "$RAIZ/exportada.json"'
ler_contas; I="$(indice_conta claude dono.principal)"
: > "$CHAMADAS"; iniciar_conta "$I"; sleep 0.5
conferir 'o app padrão abre sem pasta separada' '[ -s "$CHAMADAS" ] && ! grep -q -- "--user-data-dir" "$CHAMADAS"'
echo claude >> "$CMC_DESTINO/.estado/principais-ignoradas"; remover_conta "$I"; gravar_contas
sincronizar_contas
conferir 'tirado da lista, o app padrão não volta' '! lista | grep -q "^claude dono.principal"'
rm -f "$CMC_DESTINO/.estado/principais-ignoradas"
python3 -c 'import json,sys; json.dump({"oauth:tokenCacheV2":"z"*2400,"lastKnownAccountUuid":"11111111-2222-3333-4444-555555555555"}, open(sys.argv[1],"w"))' "$CMC_PASTA_PADRAO/config.json"
sincronizar_contas
conferir 'o mesmo login de uma conta da lista não vira app padrão' '! lista | grep -q "^claude .* principal"'

echo 'Login feito dentro do app'
ler_contas; _acrescentar_conta codex 'Nova conta 101010' '' 0 '' 0; gravar_contas
login_codex "$CMC_MULTI/codex/Nova conta 101010/codex" recem.chegada@exemplo.com
sincronizar_contas
conferir 'a conta nova passa a se chamar pelo e-mail' 'lista | grep -q "^codex recem.chegada recem.chegada@exemplo.com"'
conferir 'e a pasta dela vai junto' '[ -f "$CMC_MULTI/codex/recem.chegada/codex/auth.json" ]'
login_codex "$CMC_MULTI/codex/Pessoal/codex" trocou@exemplo.com; touch -d '+2 seconds' "$CMC_MULTI/codex/Pessoal/codex/auth.json"
sincronizar_contas
conferir 'o e-mail que mudou no login é atualizado' 'lista | grep -q "^codex Pessoal trocou@exemplo.com"'

echo 'Login do Codex pela ferramenta'
CLI="$RAIZ/codex-cli"; export CMC_CODEX_CLI="$CLI" CMC_NAVEGADOR_FALSO="$APP_FALSO"
cat > "$CLI" <<CLI
#!/bin/bash
echo "Abra https://auth.openai.com/codex/device e digite"
echo "   ABCD-EFGH1"
sleep 1
mkdir -p "\$CODEX_HOME"
printf '{"tokens":{"id_token":"%s"}}' "\$(cat "$RAIZ/email-do-login")" > "\$CODEX_HOME/auth.json"
CLI
chmod +x "$CLI"
jwt nova.pessoa@exemplo.com > "$RAIZ/email-do-login"
ler_contas; _acrescentar_conta codex 'Nova conta 2' '' 0 '' 0; gravar_contas
: > "$CHAMADAS"; bash "$SCRIPTS/entrar-codex.sh" 'Nova conta 2' --novo 2>/dev/null
conferir 'a página de login abre no navegador' 'grep -q "https://auth.openai.com/codex/device" "$CHAMADAS"'
conferir 'a conta nova fica com o nome e o e-mail do login' 'lista | grep -q "^codex nova.pessoa nova.pessoa@exemplo.com"'
conferir 'o login fica na pasta da conta' '[ -f "$CMC_MULTI/codex/nova.pessoa/codex/auth.json" ]'
conferir 'e o Codex abre nela' 'grep -q "CODEX_HOME=$CMC_MULTI/codex/nova.pessoa/codex --user-data-dir" "$CHAMADAS"'
jwt trocou@exemplo.com > "$RAIZ/email-do-login"
ler_contas; _acrescentar_conta codex 'Nova conta 3' '' 0 '' 0; gravar_contas
CMC_RESPOSTA=nao bash "$SCRIPTS/entrar-codex.sh" 'Nova conta 3' --novo 2>/dev/null
conferir 'login que cai numa conta da lista é desfeito' '[ ! -f "$CMC_MULTI/codex/Nova conta 3/codex/auth.json" ]'
conferir 'e a conta provisória sai da lista' '! lista | grep -q "Nova conta 3"'
cat > "$RAIZ/codex-cli-tira" <<CLI
#!/bin/bash
echo "Abra https://auth.openai.com/codex/device e digite"
echo "   ABCD-EFGH1"
sleep 1
[ -n "\$CMC_TESTE_LOGIN" ] && { mkdir -p "\$CODEX_HOME"; printf '{"tokens":{"id_token":"%s"}}' "\$(cat "$RAIZ/email-do-login")" > "\$CODEX_HOME/auth.json"; }
. "$SCRIPTS/comum.sh"; ler_contas; j="\$(indice_conta codex 'Nova conta 4')" && { remover_conta "\$j"; gravar_contas; }
[ -n "\$CMC_TESTE_LOGIN" ]
CLI
chmod +x "$RAIZ/codex-cli-tira"
ANTES="$(ls "$CMC_MULTI/codex" | sort | tr '\n' ' ')"
ler_contas; _acrescentar_conta codex 'Nova conta 4' '' 0 '' 0; gravar_contas
jwt trocou@exemplo.com > "$RAIZ/email-do-login"   # cai na conta Pessoal, e a lista é relida
CMC_TESTE_LOGIN=1 CMC_RESPOSTA=nao CMC_CODEX_CLI="$RAIZ/codex-cli-tira" bash "$SCRIPTS/entrar-codex.sh" 'Nova conta 4' --novo >/dev/null 2>&1
conferir 'conta tirada da lista no meio do login não apaga as outras contas do Codex' '[ "$(ls "$CMC_MULTI/codex" | sort | tr "\n" " ")" = "$ANTES" ] && [ -f "$CMC_MULTI/codex/nova.pessoa/codex/auth.json" ]'
mkdir -p "$CMC_MULTI/codex/Nova conta 5/codex"; echo '{}' > "$CMC_MULTI/codex/Nova conta 5/codex/auth.json"
ler_contas; _acrescentar_conta codex 'Nova conta 5' '' 0 '' 0; gravar_contas
CMC_CODEX_CLI="$RAIZ/codex-cli-tira" bash "$SCRIPTS/entrar-codex.sh" 'Nova conta 5' --novo >/dev/null 2>&1
conferir 'pasta com login gravado nunca é apagada' '[ -f "$CMC_MULTI/codex/Nova conta 5/codex/auth.json" ]'
rm -rf "$CMC_MULTI/codex/Nova conta 5"; ler_contas; j="$(indice_conta codex 'Nova conta 5')" && { remover_conta "$j"; gravar_contas; }
# A conta de antes sai da lista durante o login: o índice do início fica fora da lista
ler_contas; _acrescentar_conta codex 'Descartavel' '' 0 '' 0; _acrescentar_conta codex 'Nova conta 7' '' 0 '' 0; gravar_contas
mkdir -p "$CMC_MULTI/codex/Descartavel" "$CMC_MULTI/codex/Nova conta 7"
CLI2="$RAIZ/codex-cli-tira-conta"
cat > "$CLI2" <<CLI
#!/bin/bash
python3 -c 'import json,sys; j=json.load(open(sys.argv[1])); j["contas"]=[c for c in j["contas"] if c["nome"]!="Descartavel"]; json.dump(j,open(sys.argv[1],"w"))' "$CMC_DESTINO/contas.json"
exec "$CLI" "\$@"
CLI
chmod +x "$CLI2"
CMC_CODEX_CLI="$CLI2" CMC_RESPOSTA=nao bash "$SCRIPTS/entrar-codex.sh" 'Nova conta 7' --novo 2>/dev/null
conferir 'índice vencido no descarte não apaga as outras contas' '[ -f "$CMC_MULTI/codex/Pessoal/codex/auth.json" ] && [ -d "$CMC_MULTI/codex/Descartavel" ] && [ -d "$CMC_MULTI/vscode/Estudos" ]'
conferir 'e a conta provisória sai da lista e do disco' '! lista | grep -q "Nova conta 7" && [ ! -e "$CMC_MULTI/codex/Nova conta 7" ]'
conferir 'apagar pasta de conta recusa a raiz e caminho vazio' '! apagar_pasta_conta codex "" "$CMC_MULTI/codex/" && ! apagar_pasta_conta codex x "" && [ -d "$CMC_MULTI/codex" ]'
unset CMC_EXE_FALSO CMC_NAVEGADOR_FALSO CMC_CODEX_CLI

echo 'Claude Code não é o Claude sem perfil'
mkdir -p "$RAIZ/bin2/.local/bin"
# Cópia do bash, e não do sleep: no Ubuntu 26.04 o sleep é o coreutils, que recusa outro nome
cp "$(command -v bash)" "$RAIZ/bin2/.local/bin/claude"; cp "$(command -v bash)" "$RAIZ/bin2/claude-desktop"
mkdir -p "$RAIZ/bin3/.local/bin"; printf '#!/bin/bash\nsleep 30\n' > "$RAIZ/bin3/.local/bin/claude"; chmod +x "$RAIZ/bin3/.local/bin/claude"
"$RAIZ/bin2/.local/bin/claude" -c 'sleep 30; :' & CODE=$!
"$RAIZ/bin3/.local/bin/claude" & CODE2=$!   # aberto sem argumentos, como no terminal
"$RAIZ/bin2/claude-desktop" -c 'sleep 30; :' & DESK=$!
sleep 0.3; PADRAO="$(pids_claude_padrao | tr '\n' ' ')"
conferir 'o Claude Code (claude no terminal) fica de fora' 'kill -0 "$CODE" && kill -0 "$CODE2" && ! printf " %s" "$PADRAO" | grep -qw "$CODE" && ! printf " %s" "$PADRAO" | grep -qw "$CODE2"'
conferir 'o app do Claude entra' 'printf " %s" "$PADRAO" | grep -qw "$DESK"'
for p in "$CODE" "$CODE2" "$DESK"; do pkill -P "$p" 2>/dev/null; done; kill "$CODE" "$CODE2" "$DESK" 2>/dev/null


echo 'Janela de escolha única'
mkdir -p "$RAIZ/velha"; printf '#!/bin/bash\nsleep 60 &\nwait\n' > "$RAIZ/velha/escolher-conta.sh"; chmod +x "$RAIZ/velha/escolher-conta.sh"
"$RAIZ/velha/escolher-conta.sh" & VELHA=$!
sleep 0.5; FILHO="$(pgrep -P "$VELHA" | head -1)"
echo "$VELHA" > "$CMC_DESTINO/.estado/escolher-conta.pid"
( janela_unica escolher-conta; cat "$CMC_DESTINO/.estado/escolher-conta.pid" > "$RAIZ/pid-nova" ) 2>/dev/null
sleep 0.5
conferir 'abrir de novo fecha a janela anterior e o diálogo dela' '! kill -0 "$VELHA" 2>/dev/null && { [ -z "$FILHO" ] || ! kill -0 "$FILHO" 2>/dev/null; }'
conferir 'e a nova passa a ser a registrada, que some ao fechar' '[ -n "$(cat "$RAIZ/pid-nova")" ] && [ ! -f "$CMC_DESTINO/.estado/escolher-conta.pid" ]'
sleep 30 & OUTRO=$!; echo "$OUTRO" > "$CMC_DESTINO/.estado/escolher-conta.pid"
( janela_unica escolher-conta ) 2>/dev/null
conferir 'não mata processo que não é a janela de escolha (pid reaproveitado)' 'kill -0 "$OUTRO" 2>/dev/null'
kill "$OUTRO" 2>/dev/null; rm -f "$CMC_DESTINO/.estado/escolher-conta.pid"

if [ "$SO" = linux ]; then
    echo 'Escolha do navegador (Linux)'
    # Três navegadores instalados por .desktop, um deles em Flatpak, mais dois que não servem
    NAVS="$RAIZ/navs"; mkdir -p "$NAVS"
    for b in zen brave-browser flatpak; do printf '#!/bin/bash\necho "%s $*" >> "%s"\n' "$b" "$CHAMADAS" > "$RAIZ/bin/$b"; chmod +x "$RAIZ/bin/$b"; done
    desk() { printf '[Desktop Entry]\nName=%s\nExec=%s\n%s\n' "$2" "$3" "$4" > "$NAVS/$1"; }
    desk zen.desktop 'Zen Browser' "$RAIZ/bin/zen %u" 'Categories=Network;WebBrowser;'
    desk brave-browser.desktop 'Brave' "$RAIZ/bin/brave-browser %U" 'MimeType=text/html;x-scheme-handler/https;'
    desk io.gitlab.librewolf-community.desktop 'LibreWolf' "$RAIZ/bin/flatpak run --branch=stable --command=librewolf --file-forwarding io.gitlab.librewolf-community @@u %u @@" 'Categories=WebBrowser;'
    desk org.gnome.Epiphany.desktop 'Web' "$RAIZ/bin/zen %u" 'Categories=WebBrowser;'
    printf '[Desktop Entry]\nName=Oculto\nExec=%s\nCategories=WebBrowser;\nNoDisplay=true\n' "$RAIZ/bin/zen" > "$NAVS/oculto.desktop"
    HOME_ANTES="$HOME"; export HOME="$RAIZ/home" CMC_PASTAS_DESKTOP="$NAVS" CMC_NAVEGADOR_PADRAO='brave-browser.desktop' CMC_ABERTOS=''
    navegador_usuario
    conferir 'nenhum aberto: usa o padrão do sistema' '[ "$NAV_ID" = desktop:brave-browser.desktop ] && [ "$NAV_TIPO" = chromium ] && [ "$NAV_NOME" = Brave ]'
    CMC_ABERTOS='zen'; navegador_usuario
    conferir 'usa o navegador que está aberto, mesmo não sendo o padrão' '[ "$NAV_ID" = desktop:zen.desktop ] && [ "$NAV_TIPO" = firefox ]'
    CMC_ABERTOS='zen brave'; navegador_usuario
    conferir 'com o padrão também aberto, fica o padrão' '[ "$NAV_ID" = desktop:brave-browser.desktop ]'
    CMC_ABERTOS='io.gitlab.librewolf-community'; navegador_usuario
    conferir 'reconhece navegador em Flatpak aberto' '[ "$NAV_ID" = desktop:io.gitlab.librewolf-community.desktop ] && [ "$NAV_SANDBOX" = flatpak:io.gitlab.librewolf-community ] && [ "$NAV_TIPO" = firefox ]'
    # Sem os navegadores conhecidos: a máquina do teste pode ter Chrome ou Firefox de verdade
    CONHECIDOS=("${NAVEGADORES[@]}"); NAVEGADORES=()
    CMC_NAVEGADOR_PADRAO=''; CMC_ABERTOS=''; navegador_usuario; NAVEGADORES=("${CONHECIDOS[@]}")
    conferir 'sem padrão e sem aberto: o primeiro instalado' '[ "$NAV_ID" = desktop:brave-browser.desktop ]'
    conferir 'ignora navegador oculto e os que não aceitam pasta de perfil' '! _navegadores_desktop | grep -q oculto && ! resolver_navegador desktop:org.gnome.Epiphany.desktop'
    : > "$CHAMADAS"; resolver_navegador desktop:zen.desktop; abrir_navegador_isolado "$CMC_MULTI/chatgpt/Teste" 'https://chatgpt.com/' app
    sleep 1
    conferir 'derivado do Firefox abre com perfil próprio' 'grep -q "^zen -profile $CMC_MULTI/chatgpt/Teste -no-remote -new-instance https://chatgpt.com/" "$CHAMADAS"'
    : > "$CHAMADAS"; resolver_navegador desktop:io.gitlab.librewolf-community.desktop; abrir_navegador_isolado "$CMC_MULTI/chatgpt/Teste" 'https://chatgpt.com/' app
    sleep 1
    conferir 'em Flatpak, a pasta de perfil fica na área dele' 'grep -q "^flatpak run --branch=stable --command=librewolf --file-forwarding io.gitlab.librewolf-community -profile $HOME/.var/app/io.gitlab.librewolf-community/data/techhub/chatgpt_Teste " "$CHAMADAS" && [ -d "$HOME/.var/app/io.gitlab.librewolf-community/data/techhub/chatgpt_Teste" ]'
    conferir 'o navegador escolhido para a conta é aceito na lista' 'navegador_valido desktop:zen.desktop && ! navegador_valido desktop:'
    export HOME="$HOME_ANTES"; unset CMC_PASTAS_DESKTOP CMC_NAVEGADOR_PADRAO CMC_ABERTOS
fi

if [ "$SO" = linux ]; then
    echo 'Retorno do login pelo Google (roteador do link)'
    : > "$CHAMADAS"
    bash "$CMC_DESTINO/scripts/abrir-link.sh" 'claude://login/google-auth?code=SEGREDO'; sleep 1
    conferir 'sem login pendente, vai ao Claude sem perfil' '! grep -q -- "--user-data-dir" "$CHAMADAS" && grep -q "claude://login/google-auth" "$CHAMADAS"'
    printf 'Ruim\n%s\n' "$(date +%s)" > "$CMC_DESTINO/.estado/login-pendente"
    : > "$CHAMADAS"; bash "$CMC_DESTINO/scripts/abrir-link.sh" 'claude://login/google-auth?code=SEGREDO'; sleep 1
    conferir 'com login pendente, vai à conta que pediu' 'grep -q -- "--user-data-dir=$CMC_PERFIS/Claude-Ruim claude://login/google-auth" "$CHAMADAS"'
    printf 'Ruim\n%s\n' "$(( $(date +%s) - 3600 ))" > "$CMC_DESTINO/.estado/login-pendente"
    mkdir -p "$CMC_PERFIS/Claude-Sem Email/logs"
    echo "$(date '+%Y-%m-%d %H:%M:%S') [info] [Auth] Using system browser for: /login/app-google-auth" > "$CMC_PERFIS/Claude-Sem Email/logs/main.log"
    : > "$CHAMADAS"; bash "$CMC_DESTINO/scripts/abrir-link.sh" 'claude://login/google-auth?code=SEGREDO'; sleep 1
    conferir 'marca vencida é ignorada; vale o registro de quem abriu o navegador' 'grep -q -- "Claude-Sem Email claude://" "$CHAMADAS"'
    conferir 'o código do login não vai para o registro' '! grep -q SEGREDO "$CMC_DESTINO/registros/configurar.log"'
fi

echo 'Processos do Claude sem perfil'
FOTO_PS="$(printf '%s\n' '101 node /opt/homebrew/bin/claude' '102 /Users/x/.local/bin/claude' '103 /Applications/Claude.app/Contents/MacOS/Claude' \
    '104 /Applications/Claude.app/Contents/MacOS/Claude --user-data-dir=/p/Claude-Bar' '105 /Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper --type=renderer' \
    '106 /usr/lib/claude-desktop/electron /usr/lib/claude-desktop/app.asar' \
    "201 /Applications/Claude.app/Contents/MacOS/Claude --user-data-dir=$RAIZ/p/Claude-Foo Bar" "202 /Applications/Claude.app/Contents/MacOS/Claude --user-data-dir=$RAIZ/p/Claude-Foo" \
    "203 /usr/bin/claude-desktop --user-data-dir=$RAIZ/p/Claude-Foo claude://login/google-auth")"
mkdir -p "$RAIZ/p/Claude-Foo" "$RAIZ/p/Claude-Foo Bar"
conferir 'o Claude Code (comando claude) não entra no Claude sem perfil' '! pids_claude_padrao | grep -qE "^(101|102)$"'
if [ "$SO" = mac ]; then conferir 'só o executável do Claude.app é o Claude sem perfil' '[ "$(pids_claude_padrao)" = 103 ]'
else conferir 'só o claude-desktop é o Claude sem perfil' '[ "$(pids_claude_padrao)" = 106 ]'; fi
conferir 'a conta Foo não pega o processo da conta Foo Bar' '[ "$(pids_dados "$RAIZ/p/Claude-Foo" | tr "\n" " ")" = "202 203 " ]'
conferir 'e a Foo Bar acha o dela' '[ "$(pids_dados "$RAIZ/p/Claude-Foo Bar")" = 201 ]'
FOTO_PS=''

echo 'Pasta padrão trocada pelo login pelo Google (macOS)'
PP="$RAIZ/pp/Claude"; PPP="$PP.cmc-pausado"
reparo() { ( SO=mac; FOTO_PS='1 nada'; PASTA_PADRAO="$PP"; PAUSADA_PADRAO="$PPP"; reparar_pasta_padrao ); }
mkdir -p "$RAIZ/outro-disco/Claude" "$RAIZ/pp"; ln -s "$RAIZ/outro-disco/Claude" "$PP"
reparo
conferir 'link do usuário no lugar da pasta padrão não é removido' '[ -L "$PP" ] && [ "$(readlink "$PP")" = "$RAIZ/outro-disco/Claude" ]'
rm -f "$PP"; mkdir -p "$PPP"; echo minha > "$PPP/conversa"; ln -s "$CMC_PERFIS/Claude-Trabalho" "$PP"
printf '99999999\n%s\n' "$CMC_PERFIS/Claude-Trabalho" > "$CMC_DESTINO/.estado/login-google"
reparo
conferir 'troca interrompida é desfeita: a pasta padrão volta' '[ ! -L "$PP" ] && [ "$(cat "$PP/conversa")" = minha ] && [ ! -e "$PPP" ]'
conferir 'sem apagar a pasta da conta nem deixar a marca' '[ -f "$CMC_PERFIS/Claude-Trabalho/config.json" ] && [ ! -e "$CMC_DESTINO/.estado/login-google" ]'
mkdir -p "$PPP"; echo guardada > "$PPP/conversa"
printf '99999999\n%s\n' "$CMC_PERFIS/Claude-Trabalho" > "$CMC_DESTINO/.estado/login-google"
aviso="$( ( SO=mac; FOTO_PS='1 nada'; PASTA_PADRAO="$PP"; PAUSADA_PADRAO="$PPP"; reparar_pasta_padrao; echo "codigo=$? $AVISO_PASTA_PADRAO" ) )"
conferir 'com a pasta padrão e a pausada juntas, nada é apagado nem trocado' '[ "$(cat "$PP/conversa")" = minha ] && [ "$(cat "$PPP/conversa")" = guardada ]'
conferir 'e o aviso diz os dois caminhos' '[[ "$aviso" == "codigo=1 "*"$PP"*"$PPP"* ]]'
rm -rf "$PP"; ln -s "$RAIZ/outro-disco/Claude" "$PP"
reparo
conferir 'link do usuário com a pausada ao lado também fica' '[ -L "$PP" ] && [ -d "$PPP" ]'
rm -rf "$RAIZ/pp" "$CMC_DESTINO/.estado/login-google"
conferir 'todo script repara ao carregar o comum.sh' 'tail -1 "$SCRIPTS/comum.sh" | grep -q "^reparar_pasta_padrao"'

echo 'Pergunta de login de conta sem login'
cp -Rp "$CMC_DESTINO" "$RAIZ/copia"; mtime "$RAIZ/copia/contas.json" > "$RAIZ/copia/.estado/contas-aplicadas"
printf '#!/bin/bash\necho "entrar-google $*" >> "%s"\n' "$CHAMADAS" > "$RAIZ/copia/scripts/entrar-google.sh"
: > "$CHAMADAS"; bash "$RAIZ/copia/scripts/abrir-conta.sh" 'Sem Email'; sleep 0.5
if [ "$SO" = mac ]; then conferir 'no Mac o botão padrão é o e-mail, não o Google' '! grep -q "entrar-google" "$CHAMADAS"'
else conferir 'no Linux o botão padrão segue o Google' 'grep -q "entrar-google Sem Email" "$CHAMADAS"'; fi
rm -rf "$RAIZ/copia"

echo 'Trazer conversas'
UUID=11111111-2222-3333-4444-555555555555
mkdir -p "$CMC_PASTA_PADRAO/claude-code-sessions/$UUID/org-1" "$CMC_PASTA_PADRAO/claude-code-sessions/99999999-0000-0000-0000-000000000000"
echo do-padrao > "$CMC_PASTA_PADRAO/claude-code-sessions/$UUID/org-1/local_a.json"
echo do-padrao > "$CMC_PASTA_PADRAO/claude-code-sessions/$UUID/org-1/local_b.json"
echo outra > "$CMC_PASTA_PADRAO/claude-code-sessions/99999999-0000-0000-0000-000000000000/local_x.json"
DEST="$CMC_PERFIS/Claude-Trabalho/claude-code-sessions/$UUID/org-1"; mkdir -p "$DEST"; echo da-conta > "$DEST/local_a.json"
listar_conversas_para_trazer Trabalho
conferir 'acha só a conversa que falta na conta' '[ "$TRAZER_CONVERSAS" = 1 ]'
copiar_conversas Trabalho >/dev/null
conferir 'copia a conversa que faltava' '[ "$(cat "$DEST/local_b.json")" = do-padrao ]'
conferir 'não substitui a conversa que a conta já tinha' '[ "$(cat "$DEST/local_a.json")" = da-conta ]'
conferir 'não traz conversa de outra conta' '[ ! -e "$CMC_PERFIS/Claude-Trabalho/claude-code-sessions/99999999-0000-0000-0000-000000000000" ]'
conferir 'não tira nada do Claude sem perfil' '[ -f "$CMC_PASTA_PADRAO/claude-code-sessions/$UUID/org-1/local_b.json" ]'
listar_conversas_para_trazer Trabalho
conferir 'na segunda vez não há nada a trazer' '[ "$TRAZER_CONVERSAS" = 0 ]'

echo 'Importar lista'
printf '{"formato":"multiconta-contas","versao":1,"contas":[{"plataforma":"claude","nome":"Trabalho","email":"eu@empresa.com.br"},{"plataforma":"windsurf","nome":"Lab","email":"lab@exemplo.com","principal":true}]}' > "$RAIZ/importar.json"
ler_contas; antes=${#C_NOME[@]}
importar_contas "$RAIZ/importar.json"; gravar_contas
conferir 'traz só a conta que faltava' '[ "$IMPORT_NOVAS" = 1 ] && [ "$IMPORT_REPETIDAS" = 1 ]'
conferir 'conta importada nunca entra como app padrão' 'lista | grep -q "^windsurf Lab lab@exemplo.com $"'
conferir 'arquivo que não é lista é recusado' 'echo nada > "$RAIZ/ruim.json"; ! importar_contas "$RAIZ/ruim.json"'

echo 'Saída para a janela do macOS (contas.sh)'
CS="$SCRIPTS/contas.sh"
json() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1]))' "$1"; }
conta_json() { bash "$CS" listar | python3 -c 'import json,sys; c=[c for c in json.load(sys.stdin)["contas"] if c["nome"]==sys.argv[1]]; print(c[0][sys.argv[2]] if c else "AUSENTE")' "$1" "$2"; }
conferir 'listar devolve JSON com todas as contas da lista' '[ "$(bash "$CS" listar | json "len(d[\"contas\"])")" = "$(lista | wc -l | tr -d " ")" ]'
conferir 'nome com espaço e e-mail vazio saem como estão' '[ "$(conta_json "Sem Email" email)" = "" ] && [ "$(conta_json "Sem Email" rotulo)" = Claude ]'
conferir 'conta sem login sai como sem-login, com a frase do cartão' '[ "$(conta_json "Sem Email" estado)" = sem-login ] && [ "$(conta_json "Sem Email" texto_estado)" = "Sem login: abre e ajuda a entrar" ]'
[ -d /Applications/Windsurf.app ] || conferir 'app não instalado sai como nao-instalado' '[ "$(conta_json Lab estado)" = nao-instalado ]'
conferir 'conta com login e app instalado sai como pronta' '[ "$(CMC_EXE_FALSO="$APP_FALSO" conta_json Pessoal estado)" = pronta ]'
bash -c 'exec -a "app --user-data-dir=$1" sleep 30' _ "$CMC_PERFIS/Claude-Trabalho" & PID_FALSO=$!; sleep 0.3
conferir 'conta com processo aberto sai como aberta' '[ "$(conta_json Trabalho estado)" = aberta ]'
kill "$PID_FALSO" 2>/dev/null; wait "$PID_FALSO" 2>/dev/null
conferir 'o ícone da conta é o arquivo gerado pelo pacote' 'case "$(conta_json Trabalho icone)" in "$CMC_DESTINO/icones/trabalho."icns|"$CMC_DESTINO/icones/trabalho."svg) true ;; *) false ;; esac && [ "$(conta_json Trabalho iniciais)" = TR ]'
conferir 'validar recusa nome repetido' '! bash "$CS" validar claude trabalho "" >/dev/null && bash "$CS" validar claude trabalho "" | grep -q "Nome repetido"'
conferir 'validar recusa e-mail inválido' 'bash "$CS" validar vscode Novo nao-e-email | grep -q "E-mail inválido"'
conferir 'validar aceita conta nova' 'bash "$CS" validar vscode Novo novo@exemplo.com >/dev/null'
bash "$CS" incluir vscode 'Ana "Dev"' 'ana"x@exemplo.com' > "$RAIZ/resp.json"
conferir 'incluir grava a conta e pergunta se abre agora' 'lista | grep -q "^vscode Ana Dev ana\"x@exemplo.com" && [ "$(json "d[\"tipo\"]" < "$RAIZ/resp.json")" = pergunta ] && [ "$(json "d[\"nome\"]" < "$RAIZ/resp.json")" = "Ana Dev" ]'
conferir 'nome sem as aspas e e-mail com aspas saem em JSON válido' '[ "$(conta_json "Ana Dev" email)" = "ana\"x@exemplo.com" ]'
conferir 'editar-email troca o e-mail' 'bash "$CS" editar-email vscode "Ana Dev" ana@exemplo.com >/dev/null && lista | grep -q "^vscode Ana Dev ana@exemplo.com"'
conferir 'editar-email recusa e-mail inválido e mantém o anterior' '! bash "$CS" editar-email vscode "Ana Dev" xx >/dev/null && lista | grep -q "^vscode Ana Dev ana@exemplo.com"'
conferir 'confirmar remover traz a pergunta do script' 'bash "$CS" confirmar remover vscode "Ana Dev" | grep -q "Tirar VS Code Ana Dev da lista?"'
conferir 'remover tira a conta da lista' 'bash "$CS" remover vscode "Ana Dev" >/dev/null && ! lista | grep -q "Ana Dev"'
conferir 'conta que não está na lista é recusada' '! bash "$CS" remover vscode "Ana Dev" >/dev/null'
conferir 'atalhos desligar apaga os atalhos' 'bash "$CS" atalhos desligar >/dev/null && [ ! -e "$CMC_DESTINO/.estado/atalhos-por-conta" ] && [ ! -e "$(atalho "Claude Trabalho" trabalho)" ]'
conferir 'atalhos ligar cria o atalho de cada conta' 'bash "$CS" atalhos ligar >/dev/null && [ -f "$CMC_DESTINO/.estado/atalhos-por-conta" ] && [ -f "$(atalho "Claude Trabalho" trabalho)" ]'
conferir 'exportar grava a lista' 'bash "$CS" exportar "$RAIZ/pela-janela.json" | grep -q "Lista exportada" && grep -q exportado_em "$RAIZ/pela-janela.json"'
printf '{"formato":"multiconta-contas","versao":1,"contas":[{"plataforma":"cursor","nome":"Importada","email":""}]}' > "$RAIZ/importar2.json"
conferir 'importar junta as contas novas' 'bash "$CS" importar "$RAIZ/importar2.json" | grep -q "1 conta(s) nova(s)" && lista | grep -q "^cursor Importada"'
conferir 'importar recusa arquivo que não é lista' '! bash "$CS" importar "$RAIZ/ruim.json" >/dev/null'
if [ "$SO" = mac ]; then
    JANELA_FALSA="$RAIZ/janela-falsa"
    printf '#!/bin/bash\necho "janela $*" >> "%s"\nexit "${JANELA_SAI:-0}"\n' "$CHAMADAS" > "$JANELA_FALSA"; chmod +x "$JANELA_FALSA"
    : > "$CHAMADAS"; CMC_JANELA_NATIVA="$JANELA_FALSA" bash "$SCRIPTS/escolher-conta.sh"
    conferir 'no Mac a escolha abre a janela própria' 'grep -q "^janela escolher $SCRIPTS$" "$CHAMADAS" && [ "$(wc -l < "$CHAMADAS" | tr -d " ")" = 1 ]'
    : > "$CHAMADAS"; CMC_JANELA_NATIVA="$JANELA_FALSA" bash "$SCRIPTS/gerenciador.sh"
    conferir 'e o gerenciar também' 'grep -q "^janela gerenciar $SCRIPTS$" "$CHAMADAS"'
    # Sem a janela, a lista do osascript volta: aqui ela escolhe a primeira conta e abre
    recuo() {
        : > "$CHAMADAS"
        CMC_EXE_FALSO="$APP_FALSO" bash "$SCRIPTS/escolher-conta.sh" >/dev/null 2>&1 & local p=$!
        local t; for t in $(seq 1 40); do grep -q -- "--user-data-dir" "$CHAMADAS" && break; sleep 0.5; done   # a primeira volta lê todas as contas
        pkill -P "$p" 2>/dev/null; kill "$p" 2>/dev/null; wait "$p" 2>/dev/null
    }
    CMC_JANELA_NATIVA="$RAIZ/nao-existe" recuo
    conferir 'sem o binário, a escolha cai na lista e abre a conta' 'grep -q -- "--user-data-dir" "$CHAMADAS"'
    JANELA_SAI=3 CMC_JANELA_NATIVA="$JANELA_FALSA" recuo
    conferir 'janela que não abre também cai na lista' 'grep -q "^janela escolher" "$CHAMADAS" && grep -q -- "--user-data-dir" "$CHAMADAS"'
    : > "$CHAMADAS"; bash "$SCRIPTS/escolher-conta.sh" >/dev/null 2>&1 & p=$!; sleep 3; pkill -P "$p" 2>/dev/null; kill "$p" 2>/dev/null; wait "$p" 2>/dev/null
    conferir 'nos testes sem CMC_JANELA_NATIVA a janela própria nunca abre' '! grep -q "^janela" "$CHAMADAS"'
    conferir 'instalar copia o binário da janela, quando o pacote traz' '[ ! -x "$PACOTE/app/mac/TechHub" ] || [ -x "$CMC_DESTINO/mac/TechHub" ]'
fi

if [ "$SO" = linux ]; then
    echo 'Voltar do cadastro para a escolha'
    # zenity falso: no cadastro clica em Voltar, na escolha clica em Fechar
    mkdir -p "$RAIZ/zen"; : > "$RAIZ/zen/janelas"
    cat > "$RAIZ/zen/zenity" <<ZEN
#!/bin/bash
case "\$*" in
    *'Suas contas'*)       echo cadastro >> "$RAIZ/zen/janelas"; echo Voltar; exit 1 ;;
    *'Qual conta abrir?'*) echo escolha >> "$RAIZ/zen/janelas"; exit 1 ;;
    *) exit 1 ;;
esac
ZEN
    chmod +x "$RAIZ/zen/zenity"
    env -u CMC_SEM_JANELA PATH="$RAIZ/zen:$PATH" timeout 60 bash "$CMC_DESTINO/scripts/gerenciador.sh" >/dev/null 2>&1
    conferir 'Voltar no cadastro abre a janela de escolha' '[ "$(paste -sd, "$RAIZ/zen/janelas")" = "cadastro,escolha" ]'
fi

echo 'Lista com defeito'
cp "$CMC_DESTINO/contas.json" "$RAIZ/boa.json"; printf '{"contas": [' > "$CMC_DESTINO/contas.json"
sincronizar_contas; _acrescentar_conta vscode Nova '' 0 '' 0; gravar_contas
conferir 'contas.json ilegível não é regravado' '[ "$(cat "$CMC_DESTINO/contas.json")" = "{\"contas\": [" ]'
conferir 'a janela de contas avisa e sai' 'CMC_SEM_JANELA=1 bash "$CMC_DESTINO/scripts/escolher-conta.sh" 2>&1 | grep -q "Lista de contas com defeito"'
cp "$RAIZ/boa.json" "$CMC_DESTINO/contas.json"

echo 'Remover conta'
OUTRO="$CMC_APLICATIVOS/claude-outro-programa.desktop"; printf '[Desktop Entry]\nName=Claude Notas\n' > "$OUTRO"
ler_contas; remover_conta "$(indice_conta claude Ruim)"; remover_conta "$(indice_conta vscode Estudos)"; gravar_contas
bash "$CMC_DESTINO/scripts/configurar.sh" --silencioso
conferir 'apaga o atalho da conta que saiu da lista' '[ ! -e "$(atalho "Claude Ruim" ruim)" ] && [ ! -e "$(atalho "VS Code Estudos" vscode-estudos)" ]'
conferir 'mantém a pasta de perfil (conversas)' '[ -d "$CMC_PERFIS/Claude-Ruim" ]'
conferir 'mantém o atalho das outras contas' '[ -f "$(atalho "Codex Pessoal" codex-pessoal)" ]'
conferir 'não toca em atalho de outro programa' '[ -f "$OUTRO" ]'
[ "$SO" = linux ] && conferir 'mantém o atalho TechHub' '[ -f "$CMC_APLICATIVOS/claude-multiconta.desktop" ]'
rm -f "$CMC_DESTINO/.estado/atalhos-por-conta"; bash "$CMC_DESTINO/scripts/configurar.sh" --silencioso
conferir 'desligar o atalho por conta apaga os que existiam' '[ ! -e "$(atalho "Claude Trabalho" trabalho)" ] && [ ! -e "$(atalho "Codex Pessoal" codex-pessoal)" ]'

echo 'Atualização'
bash "$PACOTE/instalar.sh" --sem-janela >/dev/null
conferir 'reinstalar preserva a lista' 'lista | grep -q "^claude Trabalho eu@empresa.com.br"'

echo 'Desinstalação'
date > "$CMC_DESTINO/.estado/atalhos-por-conta"; bash "$CMC_DESTINO/scripts/configurar.sh" --silencioso
bash "$CMC_DESTINO/scripts/desinstalar.sh" >/dev/null
conferir 'remove os atalhos das contas' '[ ! -e "$(atalho "Claude Trabalho" trabalho)" ] && [ ! -e "$(atalho "Codex Pessoal" codex-pessoal)" ]'
conferir 'remove a pasta da ferramenta' '[ ! -d "$CMC_DESTINO" ]'
conferir 'mantém os perfis' '[ -f "$CMC_PERFIS/Claude-Trabalho/config.json" ]'
conferir 'mantém os dados das outras contas' '[ -f "$CMC_MULTI/codex/Pessoal/codex/auth.json" ]'
conferir 'mantém atalho de outro programa' '[ -f "$OUTRO" ]'

mkdir -p "$RAIZ/solto/x"; date > "$RAIZ/solto/importante.txt"
cp "$PACOTE/app/scripts/"*.sh "$RAIZ/solto/x/"
CMC_APLICATIVOS="$RAIZ/vazio" CMC_RAIZ_APPS="$RAIZ/vazio" bash "$RAIZ/solto/x/desinstalar.sh" >/dev/null 2>&1
conferir 'desinstalar fora da pasta da ferramenta não apaga a pasta de cima' '[ -f "$RAIZ/solto/importante.txt" ]'

echo 'Modo escuro'
cor_tema() { CMC_TEMA="$1" bash -c '. "$1/comum.sh"; . "$1/ui.sh"; printf %s "$COR_MARCA"' _ "$SCRIPTS_TESTE"; }
SCRIPTS_TESTE="$(cd "$(dirname "$0")/../app/scripts" && pwd)"
if [ "$SO" = mac ]; then
    conferir 'no Mac o roxo não muda (os diálogos são do sistema)' '[ "$(cor_tema escuro)" = "#6B46A5" ]'
else
    conferir 'tema escuro: roxo do título mais claro' '[ "$(cor_tema escuro)" = "#D3BDF8" ]'
fi
conferir 'tema claro: roxo da marca' '[ "$(cor_tema claro)" = "#6B46A5" ]'

rm -rf "$RAIZ"
echo "$((total - falhas)) de $total verificações passaram"
exit $falhas
