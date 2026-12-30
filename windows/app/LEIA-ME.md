# TechHub

Várias contas de Claude, Codex, ChatGPT, Antigravity, Cursor, VS Code e Windsurf abertas ao mesmo tempo, escolhidas num atalho só.

## Para usar

- **Abrir uma conta:** atalho **TechHub**. Ele mostra as contas em blocos; as que já estão abertas ficam em cinza.
- **Incluir, tirar ou mudar contas, entrar com Google, trazer conversas:** botão **Gerenciar contas** na janela de escolha, ou atalho **Gerenciar contas do TechHub** no menu Iniciar. **Voltar para a escolha de contas**, no alto do cadastro, reabre a janela anterior.
- **Um atalho para cada conta:** opcional, pela caixa "Criar também um atalho para cada conta" no cadastro.
- **Conta que não pode ficar fechada:** no cadastro, **Editar** e marque **Manter aberta** (contas do Claude).
- **Levar conversas do Claude Code para outra conta:** **Copiar conversas**, no cadastro.
- **Atualizar o TechHub:** ele avisa quando há versão nova. A caixa **Instalar sozinho as atualizações do TechHub** dispensa a pergunta.
- **Primeiro login de uma conta:** use **Entrar com Google** na janela de contas, ou entre com e-mail e código na tela do Claude. O botão do Google da tela do Claude, sozinho, não chega a uma conta com atalho.

## O que tem nesta pasta

| Item | O que é | Pode mexer? |
| --- | --- | --- |
| `contas.json` | a lista de contas (plataforma, nome, e-mail). O cadastro edita por você; à mão também vale | sim |
| `contas.txt.antigo` | a lista da versão anterior, já convertida (só em quem atualizou) | pode apagar |
| `LEIA-ME.md` | este arquivo | |
| `scripts\` | o programa: janela de contas, abertura das contas, login pelo Google, configuração | não; reinstalar substitui |
| `recursos\` | a imagem base dos ícones e o ícone da janela de contas | não |
| `icones\` | o ícone de cada conta, gerado na primeira vez | pode apagar um: ele é gerado de novo |
| `registros\` | `configurar.log` com o que a ferramenta fez, `atualizacao.log`, o último diagnóstico e a lista de cada cópia de conversas | pode apagar |
| `estado\` | marcas internas e a versão anterior do TechHub, pasta oculta | não |

O login e as conversas de cada conta **não ficam aqui**: ficam em `%APPDATA%\Claude-<Nome>` (Claude) e em `%LOCALAPPDATA%\Multiconta\<plataforma>\<Nome>` (as outras). Desinstalar ou apagar esta pasta não os afeta.

## Se algo der errado

- **Uma conta pede login toda vez:** ela provavelmente nunca concluiu o login. Use **Entrar com Google** na janela de contas, ou entre com e-mail e código.
- **O atalho sumiu ou não abre:** instale de novo por cima; a lista de contas continua.
- **Para ver o que aconteceu:** `registros\configurar.log`, ou **Diagnóstico** no cadastro, que esconde os dados pessoais.
- **Para remover tudo:** **Desinstalar**, na janela de contas.
