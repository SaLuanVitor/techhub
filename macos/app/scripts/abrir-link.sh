#!/usr/bin/env bash
# Linux: tratador do link claude://, registrado no xdg-mime pelo configurar.sh.
#   abrir-link.sh <url>
#
# O retorno do login pelo Google chega como claude://... Sem este roteador, o
# sistema o entrega ao Claude sem perfil, que o recusa, e a conta do atalho
# fica sem login. Aqui o link vai para a conta que está esperando o retorno:
# 1. a marcada pelo entrar-google.sh nos últimos 15 minutos;
# 2. senão, a que abriu o navegador para login por último (registro do Claude);
# 3. senão, o Claude sem perfil, como seria sem a ferramenta.
# O link carrega o código de login: nunca vai inteiro para o registro.

. "$(dirname "$0")/comum.sh"
URL="$1"
LIMITE=$(( $(date +%s) - 900 ))
DESTINO=''

if [ -f "$ESTADO/login-pendente" ]; then
    nome="$(sed -n 1p "$ESTADO/login-pendente")"; quando="$(sed -n 2p "$ESTADO/login-pendente")"
    [ -n "$nome" ] && [ "${quando:-0}" -ge "$LIMITE" ] && DESTINO="$nome"
fi

if [ -z "$DESTINO" ]; then
    ler_contas
    melhor=0
    for i in "${!C_NOME[@]}"; do
        [ "${C_PLAT[$i]}" = claude ] && [ "${C_PRINC[$i]}" = 0 ] || continue
        nome="${C_NOME[$i]}"
        for log in "$(pasta_perfil "$nome")/logs/main.log" "${XDG_CONFIG_HOME:-$HOME/.config}/TechHub-$nome/logs/main.log"; do
            [ -f "$log" ] || continue
            ultimo="$(tail -c 1048576 "$log" | grep -a '\[Auth\] Using system browser' | tail -1 | cut -c1-19)"
            [ -z "$ultimo" ] && continue
            t="$(date -d "$ultimo" +%s 2>/dev/null)" || continue
            [ "$t" -ge "$LIMITE" ] && [ "$t" -gt "$melhor" ] && { melhor=$t; DESTINO="$nome"; }
        done
    done
fi

resumo="${URL%%\?*}"
if [ -n "$DESTINO" ]; then
    registrar "link $resumo -> conta $DESTINO"
    iniciar_claude "$(pasta_perfil "$DESTINO")" "$URL"
else
    registrar "link $resumo -> Claude sem perfil (nenhum login pendente)"
    iniciar_claude '' "$URL"
fi
