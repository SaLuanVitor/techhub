// Leitura e gravação de JSON para os scripts do macOS, com a mesma interface do
// dados.py do Linux (o macOS não traz Python; traz o JavaScript do osascript).
//   osascript -l JavaScript dados.js <comando> <arquivo> [...]
// Comandos e saídas: ver dados.py. O mesmo arquivo roda no node, para os testes
// conferirem que as duas versões respondem igual.

var noNode = (typeof ObjC === 'undefined');
if (!noNode) { ObjC.import('Foundation'); }

function lerTexto(arq) {
    if (noNode) { return require('fs').readFileSync(arq, 'utf8'); }
    var t = $.NSString.stringWithContentsOfFileEncodingError(arq, $.NSUTF8StringEncoding, null);
    if (t.isNil()) { throw new Error('sem arquivo'); }
    return t.js;
}
function gravarTexto(arq, texto) {
    if (noNode) { require('fs').writeFileSync(arq, texto, 'utf8'); return; }
    $(texto).writeToFileAtomicallyEncodingError(arq, true, $.NSUTF8StringEncoding, null);
}
function base64Texto(b64) {
    if (noNode) { return Buffer.from(b64, 'base64').toString('utf8'); }
    var d = $.NSData.alloc.initWithBase64EncodedStringOptions(b64, 0);
    if (d.isNil()) { return ''; }
    return $.NSString.alloc.initWithDataEncoding(d, $.NSUTF8StringEncoding).js;
}
function ler(arq) { return JSON.parse(lerTexto(arq).replace(/^﻿/, '')); }
function limpo(v) { return String(v === undefined || v === null ? '' : v).split(/\s+/).filter(function (x) { return x; }).join(' '); }
function dois(n) { return (n < 10 ? '0' : '') + n; }

function lerContas(arq) {
    var dados = ler(arq);
    var lista = Array.isArray(dados) ? dados : (dados && dados.contas) || [];
    if (!Array.isArray(lista)) { lista = []; }
    return lista.filter(function (c) { return c && typeof c === 'object' && !Array.isArray(c); }).map(function (c) {
        return [limpo(c.plataforma), limpo(c.nome), limpo(c.email), c.principal === true ? '1' : '0', limpo(c.navegador)].join('\t');
    }).join('\n');
}

function gravarContas(arq, tsv, exportacao) {
    var obj = { formato: 'multiconta-contas', versao: 1 };
    if (exportacao) {
        var d = new Date();
        obj.exportado_em = d.getFullYear() + '-' + dois(d.getMonth() + 1) + '-' + dois(d.getDate()) + 'T' + dois(d.getHours()) + ':' + dois(d.getMinutes()) + ':' + dois(d.getSeconds());
    }
    obj.contas = lerTexto(tsv).split(/\r?\n/).filter(function (l) { return l.trim(); }).map(function (l) {
        var p = (l.split('\t').concat(['', '', '', '', ''])).slice(0, 5);
        var c = { plataforma: p[0], nome: p[1], email: p[2] };
        if (!exportacao) { if (p[3] === '1') { c.principal = true; } if (p[4]) { c.navegador = p[4]; } }
        return c;
    });
    gravarTexto(arq, JSON.stringify(obj, null, 2) + '\n');
    return '';
}

function campo(arq, chave) {
    var v = ler(arq)[chave];
    if (v === undefined) { return ''; }
    return typeof v === 'string' ? v : JSON.stringify(v);
}

function emailJwt(arq) {
    var t = ((ler(arq).tokens || {}).id_token || '').split('.');
    if (t.length < 2) { return ''; }
    var b = t[1].replace(/-/g, '+').replace(/_/g, '/');
    while (b.length % 4) { b += '='; }
    try { var e = JSON.parse(base64Texto(b)).email; return typeof e === 'string' ? e : ''; } catch (x) { return ''; }
}

function loginCodex(arq) { var j = ler(arq); return (j.tokens || j.OPENAI_API_KEY) ? '1' : '0'; }

// Devolve [código de saída, texto]
function executar(a) {
    if (a.length < 2) { return [2, 'uso: dados.js comando arquivo']; }
    try {
        switch (a[0]) {
            case 'ler-contas': return [0, lerContas(a[1])];
            case 'gravar-contas': return [0, gravarContas(a[1], a[2], a[3] === 'exportacao')];
            case 'campo': return [0, campo(a[1], a[2])];
            case 'email-jwt': return [0, emailJwt(a[1])];
            case 'login-codex': return [0, loginCodex(a[1])];
        }
    } catch (e) { return [1, '']; }
    return [2, 'comando desconhecido: ' + a[0]];
}

// osascript chama run() e imprime o que ela devolve; erro sai com código diferente de 0
function run(argv) {
    var r = executar(argv.map(String));
    if (r[0] !== 0) { throw new Error(r[1] || 'falhou'); }
    return r[1];
}

if (noNode) {
    var r = executar(process.argv.slice(2));
    if (r[1]) { console.log(r[1]); }
    process.exitCode = r[0];
}
