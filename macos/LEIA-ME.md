# TechHub para macOS

Várias contas de Claude, Codex, ChatGPT, Antigravity, Cursor, VS Code e Windsurf abertas ao mesmo
tempo, escolhidas num atalho só. Cada conta tem a própria pasta de dados, com login, conversas e
configuração separados.

## Instalar

Abra `Instalar TechHub.app`. Ele copia a ferramenta para `~/Library/Application Support/TechHub` e
cria dois atalhos em `~/Applications`:

- **TechHub**: a janela "Qual conta abrir?", com um cartão por conta, agrupados por app. A janela
  continua aberta depois de cada escolha, e as contas já abertas aparecem em cinza.
- **Gerenciar contas do TechHub**: incluir, tirar, editar e-mail, fazer login, trazer conversas,
  importar e exportar a lista, ligar o atalho por conta e desinstalar.

Na primeira vez o macOS pode recusar o app por ele não ter assinatura de desenvolvedor: clique com
o botão direito no instalador e escolha **Abrir**. Se a instalação falhar, um aviso aparece, e o
detalhe fica em `~/Library/Logs/techhub-instalacao.log`.

O login e os dados de cada conta do Claude ficam em `~/Library/Application Support/TechHub-<Nome>`.
Os dos outros apps ficam em `~/Library/Application Support/TechHub Apps`. Desinstalar não apaga
essas pastas.

O que cada pasta da instalação guarda e o que fazer quando algo dá errado está no `LEIA-ME.md` que
o instalador deixa em `~/Library/Application Support/TechHub`.

O fonte vai dentro do instalador, em `Contents/Resources/pacote` (botão direito no app, **Mostrar
Conteúdo do Pacote**): os scripts em `app/scripts`, as janelas em Swift em `app/mac` (com
`compilar.sh` e o binário `TechHub` já compilado, para Intel e Apple Silicon) e a suíte em
`testes/testar.sh`.

## Atualizações

Uma vez por dia, ao abrir, o TechHub consulta a última release no GitHub. Na abertura seguinte,
havendo versão nova, ele oferece **Atualizar agora**. O pacote é conferido pelo SHA-256 da release,
e a versão anterior volta se a instalação falhar. As contas, os logins e as conversas não mudam.

Depois da primeira atualização ele pergunta se instala as próximas sozinho. Para mudar a resposta:

```text
"$HOME/Library/Application Support/TechHub/scripts/atualizar.sh" --sozinho desligar
```

## Estado da verificação, em 2026-12-10

- Os números abaixo são da 1.0.0. A atualização pelas releases e o ícone entraram na 1.2.0 e ainda
  não foram abertos num Mac com janela.
- A suíte passou em 122 de 124 verificações num Mac Intel com macOS 26.1 (Darwin 25.1.0), antes e
  depois da troca de nome, com os mesmos resultados teste a teste. As duas que falham supõem Linux.
  As duas janelas foram abertas e conferidas com quatro contas do Claude.
- Não verificado: Apple Silicon, o login pelo Google de ponta a ponta, a abertura de contas reais
  dos outros apps e os menus Importar, Exportar e Atalho por conta clicados na janela.
