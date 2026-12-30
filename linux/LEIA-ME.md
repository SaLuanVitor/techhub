# TechHub para Linux

Autor: Luan Vitor, Analista Desenvolvedor.

Várias contas abertas ao mesmo tempo, cada uma com seu login e suas conversas: Claude, ChatGPT, Antigravity, Cursor, VS Code e Windsurf. Você cadastra as contas numa janela e escolhe qual abrir num atalho só.

> **Testado por script e uma vez em máquina real.** As 151 verificações de `testes/testar.sh` passam num Debian sem área de trabalho, com aplicativos falsos que só anotam as chamadas. A versão 1.0.0 foi aberta uma vez numa área de trabalho Linux real (niri, com o `zenity` e três navegadores): as janelas abriram, mas o ChatGPT não achou nenhum navegador e o campo de texto mostrava a marcação `<b>` crua. As duas coisas foram corrigidas na 1.1.0, e nem ela nem a 1.2.0 voltaram a ser abertas numa área de trabalho real. Os comandos usados para abrir cada aplicativo são os nomes que os instaladores costumam registrar, e não foram conferidos em máquina real.

## Requisitos

- O aplicativo de cada plataforma que você for usar (lista abaixo). O Claude Desktop oficial para Linux (beta desde 30/06/2026) sai pelo repositório apt descrito em `code.claude.com/docs/en/desktop-linux`, e o comando dele é `claude-desktop`.
- `zenity`, para as janelas: `sudo apt install zenity`.
- `python3` e `xdg-utils`, que já vêm no Ubuntu e no Debian com área de trabalho.
- `curl` ou `wget`, para as atualizações.
- `wmctrl`, opcional, para a janela de contas separar conta aberta de conta rodando sem janela. Sem ele, conta com processo vivo aparece como aberta.
- `xclip` ou `wl-clipboard`, opcional, para deixar o e-mail ou o código de login copiado.

## Instalar

```text
mkdir techhub && tar -xzf techhub-linux.tar.gz -C techhub
cd techhub
./instalar.sh
```

Não precisa de `sudo`. A ferramenta vai para `~/.local/share/claude-multiconta`, então a pasta extraída pode ser apagada depois. Na janela que abrir, use **Incluir conta** para cada conta: plataforma, nome e e-mail. Daí em diante, abra pelo atalho **TechHub**. Ele lista as contas com a situação de cada uma (aberta, sem janela, sem login), e a lista continua aberta depois de cada escolha, para abrir várias em sequência.

## Plataformas

| Plataforma | Comando procurado | Pasta de cada conta |
| --- | --- | --- |
| Claude | `claude-desktop` | `~/.config/Claude-<Nome>` |
| ChatGPT | navegador, em janela de app com `chatgpt.com` | `~/.local/share/multiconta/chatgpt/<Nome>` |
| Antigravity, Antigravity IDE | `antigravity`, `antigravity-ide` | `~/.local/share/multiconta/<plataforma>/<Nome>` |
| Cursor, VS Code, Windsurf | `cursor`, `code`, `windsurf` | `~/.local/share/multiconta/<plataforma>/<Nome>` |

Cada conta abre com `--user-data-dir` na própria pasta. Se o comando não existe, a ferramenta avisa e oferece a página de download.

**Codex não tem app para Linux.** Uma conta de Codex na lista (vinda de uma lista importada do Windows, por exemplo) aparece como não instalada.

**ChatGPT** abre no navegador padrão (`xdg-settings`), ou no primeiro instalado entre Chrome, Chromium, Edge, Brave, Vivaldi, Opera e Firefox. Ainda não foi testado em nenhum sistema.

**App padrão.** A conta que você já usa no Claude, sem a ferramenta, entra na lista sozinha, com o nome do e-mail, e abre na pasta de sempre. Tirada da lista, ela não volta.

## Lista de contas: contas.json

A lista fica em `contas.json`, na pasta da ferramenta, no mesmo formato do Windows:

```json
{
  "formato": "multiconta-contas",
  "versao": 1,
  "contas": [
    { "plataforma": "claude", "nome": "Trabalho", "email": "eu@empresa.com.br" },
    { "plataforma": "vscode", "nome": "Pessoal",  "email": "eu@exemplo.com" }
  ]
}
```

**Exportar lista** grava esse formato, só com plataforma, nome e e-mail: nenhum login, token ou conversa vai junto. **Importar lista** junta as contas de um arquivo assim às que já existem, sem duplicar nem sobrescrever. Quem vinha da versão com `contas.txt` tem a lista convertida sozinha; o arquivo antigo fica como `contas.txt.antigo`.

## O que ela cria

| Item | Onde |
| --- | --- |
| Atalho **TechHub**, que lista as contas | menu de aplicativos (`~/.local/share/applications`) e área de trabalho |
| Atalho **Gerenciar contas do TechHub**, que abre o cadastro | menu de aplicativos |
| Opcional: atalho de cada conta, com ícone próprio | menu de aplicativos e área de trabalho; ligado em **Mais opções** |
| Tratador do link `claude://` | `claude-multiconta-link.desktop`, registrado com `xdg-mime` |
| Lista de contas | `contas.json` na pasta da ferramenta |

O atalho chama cada aplicativo pelo nome do comando, então atualizar pelo `apt` não quebra nada.

## Login do Claude pelo Google

O Google devolve o login por um link `claude://`. Sem a ferramenta, o sistema entrega esse link ao Claude aberto sem perfil, que o recusa, e a conta do atalho fica deslogada. Parece que deu certo quando o Claude sem perfil já está logado na mesma conta, e no dia seguinte o atalho pede login de novo.

No Linux, quem decide para onde vai o link é o `xdg-mime`, e a ferramenta se registra como tratador dele. O link passa pelo `abrir-link.sh`, que o entrega à conta que está esperando o retorno: a escolhida em **Fazer login**, ou a que abriu o navegador para login nos últimos 15 minutos. Sem login pendente, o link segue para o Claude sem perfil, como seria sem a ferramenta. O código de login nunca vai para o registro. Também dá para entrar com e-mail e código.

## Conversas do Claude

Cada perfil guarda a própria lista de conversas. **Trazer conversas** copia para a conta as conversas que ela tem no Claude sem perfil (`~/.config/Claude`). É cópia: nada sai de lá e nada é substituído.

## Atualizações

Uma vez por dia, ao abrir, o TechHub consulta a última release no GitHub. Na abertura seguinte, havendo versão nova, ele oferece **Atualizar agora**. O pacote é conferido pelo SHA-256 da release, e a versão anterior volta se a instalação falhar. As contas, os logins e as conversas não mudam.

Em **Mais opções** ficam **Procurar atualização** e a opção de instalar sozinho, que vem desligada. O que aconteceu fica em `registros/atualizacao.log`.

## Remover

**Desinstalar**, no cadastro. Saem os atalhos, o tratador do link (o anterior volta) e a pasta da ferramenta. Ficam os aplicativos, as pastas `Claude-<Nome>` e `~/.local/share/multiconta`.

## Testes

```text
bash testes/testar.sh
bash testes/testar-atualizacao.sh
```

A segunda cobre só a atualização, com uma release falsa. A primeira, numa pasta temporária, com aplicativos, navegador e `wmctrl` falsos: instala, converte o `contas.txt`, abre cada tipo de conta, separa aberta de sem janela, acha o app padrão, faz o login do Codex com um CLI falso, roteia o retorno do Google, traz conversas, importa, exporta, remove, reinstala e desinstala.
