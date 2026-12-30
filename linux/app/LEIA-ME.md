# TechHub

Várias contas de Claude, Codex (só macOS), ChatGPT, Antigravity, Cursor, VS Code e Windsurf abertas ao mesmo tempo, escolhidas num atalho só.

## Para usar

- **Abrir uma conta:** atalho **TechHub** (menu de aplicativos e área de trabalho no Linux; `~/Applications` e Mesa no macOS). Ele lista as contas com a situação de cada uma e continua aberto depois de cada escolha.
- **Incluir, tirar ou mudar contas, fazer login, trazer conversas, importar e exportar a lista:** **Gerenciar contas**, na janela de escolha, ou o atalho **Gerenciar contas do TechHub**. No cadastro, **Voltar** (Linux) reabre a janela de escolha.
- **Um atalho para cada conta:** opcional, em **Mais opções**, no cadastro.
- **Primeiro login de uma conta do Claude:** use **Fazer login** no cadastro, ou entre com e-mail e código na tela do Claude. O botão do Google da tela do Claude, sozinho, não chega a uma conta com atalho. No macOS, a pergunta de login já vem com **Usar e-mail** como botão padrão.
- **Atualizar o TechHub:** ele avisa quando há versão nova, confere o pacote e volta à versão anterior se a instalação falhar.
- **Conta do Codex:** **Incluir conta** e escolha Codex. A ferramenta mostra o código de login, já copiado, e abre a página no navegador.

## O que tem nesta pasta

| Item | O que é | Pode mexer? |
| --- | --- | --- |
| `contas.json` | a lista de contas: plataforma, nome e e-mail de cada uma | sim, com cuidado com o formato; a mudança vale na próxima abertura |
| `LEIA-ME.md` | este arquivo | |
| `scripts/` | o programa: janela de contas, abertura das contas, login, configuração | não; reinstalar substitui |
| `mac/` | só no macOS: `TechHub`, o app das janelas de contas; sem ele, as janelas são as listas do `osascript` | não; reinstalar substitui |
| `recursos/` | a imagem base dos ícones e o ícone da janela de contas | não |
| `icones/` | o ícone de cada conta, gerado na primeira vez | pode apagar um: ele é gerado de novo |
| `registros/` | `configurar.log` com o que a ferramenta fez, e a lista de cada cópia de conversas | pode apagar |
| `.estado/` | marcas internas e a versão anterior do TechHub (pasta oculta) | não |

O login e os dados de cada conta **não ficam aqui**. Os do Claude ficam em `~/.config/Claude-<Nome>` (Linux) ou `~/Library/Application Support/Claude-<Nome>` (macOS); os dos outros aplicativos, em `~/.local/share/multiconta` (Linux) ou `~/Library/Application Support/Multiconta` (macOS). Desinstalar ou apagar esta pasta não os afeta.

## Se algo der errado

- **Uma conta do Claude pede login toda vez:** ela provavelmente nunca concluiu o login. Use **Fazer login** no cadastro, ou entre com e-mail e código.
- **No Linux, o login não fica salvo depois de fechar:** os aplicativos guardam a sessão no chaveiro do sistema (GNOME Keyring ou KDE Wallet). Sem chaveiro destravado, eles pedem login a cada abertura, com ou sem esta ferramenta.
- **`contas.json` não é um JSON válido:** a janela avisa e não abre a lista. Corrija o arquivo ou importe uma lista exportada.
- **O atalho sumiu ou não abre:** abra o cadastro e salve a lista de novo, ou rode `scripts/configurar.sh`.
- **Para ver o que aconteceu:** `registros/configurar.log`.
- **Para remover tudo:** **Desinstalar**, no cadastro.
