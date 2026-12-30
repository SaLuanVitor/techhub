#!/usr/bin/env python3
# Leitura e gravação de JSON para os scripts do Linux (o Mac usa dados.js, com a
# mesma interface, porque o macOS não traz Python). Só lê e escreve: validar a
# lista de contas é trabalho do comum.sh.
#
#   dados.py ler-contas ARQ            uma conta por linha: plataforma, nome, e-mail, principal (0/1), navegador
#   dados.py gravar-contas ARQ TSV [exportacao]
#   dados.py campo ARQ chave           valor de uma chave do primeiro nível; vazio se não existe
#   dados.py email-jwt ARQ             e-mail do id_token do login do Codex (só a parte pública do token)
#   dados.py login-codex ARQ           1 se o arquivo de login do Codex tem sessão, senão 0
# Código de saída 1: arquivo ausente ou JSON inválido.
import base64, datetime, json, sys


def ler(arq):
    with open(arq, encoding='utf-8-sig') as f:
        return json.load(f)


def limpo(v):
    return ' '.join(str(v if v is not None else '').split())


def ler_contas(arq):
    dados = ler(arq)
    lista = dados.get('contas', []) if isinstance(dados, dict) else dados
    linhas = []
    for c in lista if isinstance(lista, list) else []:
        if not isinstance(c, dict):
            continue
        linhas.append('\t'.join([limpo(c.get('plataforma')), limpo(c.get('nome')), limpo(c.get('email')),
                                 '1' if c.get('principal') is True else '0', limpo(c.get('navegador'))]))
    return '\n'.join(linhas)


def gravar_contas(arq, tsv, exportacao=False):
    obj = {'formato': 'multiconta-contas', 'versao': 1}
    if exportacao:
        obj['exportado_em'] = datetime.datetime.now().strftime('%Y-%m-%dT%H:%M:%S')
    contas = []
    with open(tsv, encoding='utf-8') as f:
        for linha in f.read().splitlines():
            if not linha.strip():
                continue
            p = (linha.split('\t') + [''] * 5)[:5]
            c = {'plataforma': p[0], 'nome': p[1], 'email': p[2]}
            # Na exportação a conta vai sem "principal" e sem "navegador": no outro
            # computador o app padrão e os navegadores são outros
            if not exportacao:
                if p[3] == '1':
                    c['principal'] = True
                if p[4]:
                    c['navegador'] = p[4]
            contas.append(c)
    obj['contas'] = contas
    with open(arq, 'w', encoding='utf-8') as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
        f.write('\n')
    return ''


def campo(arq, chave):
    v = ler(arq).get(chave, '')
    return v if isinstance(v, str) else json.dumps(v)


def email_jwt(arq):
    token = ((ler(arq).get('tokens') or {}).get('id_token') or '')
    partes = token.split('.')
    if len(partes) < 2:
        return ''
    carga = partes[1] + '=' * (-len(partes[1]) % 4)
    try:
        email = json.loads(base64.urlsafe_b64decode(carga)).get('email') or ''
    except Exception:
        return ''
    return email if isinstance(email, str) else ''


def login_codex(arq):
    j = ler(arq)
    return '1' if (j.get('tokens') or j.get('OPENAI_API_KEY')) else '0'


def main(a):
    if len(a) < 2:
        return 2, 'uso: dados.py comando arquivo'
    try:
        if a[0] == 'ler-contas':
            return 0, ler_contas(a[1])
        if a[0] == 'gravar-contas':
            return 0, gravar_contas(a[1], a[2], len(a) > 3 and a[3] == 'exportacao')
        if a[0] == 'campo':
            return 0, campo(a[1], a[2])
        if a[0] == 'email-jwt':
            return 0, email_jwt(a[1])
        if a[0] == 'login-codex':
            return 0, login_codex(a[1])
    except (OSError, ValueError, AttributeError):
        return 1, ''
    return 2, 'comando desconhecido: ' + a[0]


if __name__ == '__main__':
    codigo, saida = main(sys.argv[1:])
    if saida:
        print(saida)
    sys.exit(codigo)
