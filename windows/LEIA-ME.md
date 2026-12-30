# TechHub

Autor: Luan Vitor, Analista Desenvolvedor.

Várias contas abertas ao mesmo tempo no Windows, cada uma com seu login e suas conversas: Claude, Codex, ChatGPT, Antigravity, Cursor, VS Code e Windsurf. Você cadastra as contas numa janela e escolhe qual abrir num atalho só.

## Instalar

1. Clique com o botão direito no zip e escolha **Extrair tudo**. Não rode o instalador de dentro do zip: aberto ali, o Windows copia só o `Instalar.cmd` para uma pasta temporária, e ele avisa que faltam os outros arquivos.
2. Na pasta extraída, clique com o botão direito em `Instalar.cmd` e escolha **Executar como administrador**.
3. Na janela que abrir, clique em **Incluir conta** para cada conta: plataforma, nome e e-mail.
4. Daí em diante, use o atalho **TechHub**. Ele mostra as contas em blocos: as que já estão abertas ficam em cinza, e um clique abre a conta escolhida. Conta nova incluída depois aparece ali sem atalho novo.

**Quem já usava atalhos por conta** (os feitos à mão, com `claude.exe --user-data-dir="%APPDATA%\Claude-<Nome>"`, ou os da versão em `%USERPROFILE%\ClaudeMultiConta`) pode instalar por cima, com as contas abertas. A instalação não fecha nenhum programa. Cada atalho antigo vira uma conta da lista, com o nome da pasta `Claude-<Nome>`, e é trocado por um atalho novo `Claude <Nome>` que abre a mesma pasta, com o mesmo login e as mesmas conversas. Se a pasta antiga tem um `contas.txt`, os e-mails vêm dele. Atalho que aponta para uma pasta de perfil fora de `%APPDATA%\Claude-<Nome>` fica como está, e a instalação avisa.

**Por que como administrador:** o `Instalar.cmd` não tem assinatura digital, e o Controle de Aplicativo Inteligente do Windows 11 bloqueia arquivo assim quando vem da internet. Numa máquina com essa proteção ligada, o arquivo aberto de dentro do zip foi bloqueado; extraído e executado como administrador, instalou. A instalação em si grava só na pasta do seu usuário. Se o Windows pedir a senha de **outra** conta para executar como administrador, a ferramenta é instalada para aquela conta: nesse caso, rode com dois cliques.

A ferramenta vai para `%LOCALAPPDATA%\Programs\ClaudeMulticonta`, então a pasta extraída pode ser apagada depois. Quem já tem o TechHub instala por cima, e a lista de contas continua. A partir da 1.2.0 ele também se atualiza sozinho ou avisa (veja **Atualizações**).

Para voltar ao cadastro, use **Gerenciar contas** na janela de escolha, ou o atalho **Gerenciar contas do TechHub** no menu Iniciar.

Requisitos: Windows 10 ou 11 e o Claude Desktop. Foi testado com o Claude da Microsoft Store (versão 6.28899.6.0). O instalador do site (`claude.ai/download`) também é reconhecido, mas não foi testado.

## Plataformas

| Plataforma | Como as contas ficam separadas | A janela mostra o login? |
| --- | --- | --- |
| Claude | `--user-data-dir` em `%APPDATA%\Claude-<Nome>` | sim; e tem o login pelo Google e a cópia de conversas |
| Codex (app da Store) | `--user-data-dir` e `CODEX_HOME` próprios, em `%LOCALAPPDATA%\Multiconta\codex\<Nome>`: o Codex guarda o login no `CODEX_HOME` | sim |
| ChatGPT (app web no Edge) | `chatgpt.com` numa janela própria do Edge, sem barra de endereço, com `--user-data-dir` em `%LOCALAPPDATA%\Multiconta\chatgpt\<Nome>` | não |
| Antigravity, Antigravity IDE, Cursor, VS Code, Windsurf | `--user-data-dir` em `%LOCALAPPDATA%\Multiconta\<plataforma>\<Nome>` | não |

Testado aqui: Claude de ponta a ponta; Codex, Antigravity, Antigravity IDE e VS Code abrindo isolados, pedindo login e sem mexer na conta principal, e um segundo clique trazendo a mesma janela em vez de abrir outra. Cursor e Windsurf usam o mesmo mecanismo e não estavam instalados para teste.

**Por que o ChatGPT é app web, e não o app instalado:** o app do ChatGPT, da Store ou não, fixa a pasta de dados por código e abre uma instância só (lido no código do app e medido: ele ignora o `--user-data-dir`). Com o app, duas contas ao mesmo tempo não dão. No Edge, cada conta tem a própria pasta e a própria janela, e um segundo clique traz a janela que já existe em vez de abrir outra. O login pelo Google dos outros aplicativos pode cair na mesma armadilha do Claude (o retorno ir para a janela errada); se acontecer, entre por e-mail.

## Lista de contas: contas.json

A lista fica em `contas.json`, na pasta da ferramenta. Dá para editar à mão:

```json
{
  "formato": "multiconta-contas",
  "versao": 1,
  "contas": [
    { "plataforma": "claude", "nome": "Trabalho", "email": "eu@empresa.com.br" },
    { "plataforma": "codex",  "nome": "Pessoal",  "email": "eu@exemplo.com" }
  ]
}
```

Plataformas aceitas: `claude`, `codex`, `chatgpt`, `antigravity`, `antigravity-ide`, `cursor`, `vscode`, `windsurf`.

**Exportar lista** grava esse mesmo formato, com plataforma, nome e e-mail: nenhum login, token ou conversa vai junto. **Importar lista** junta as contas de um arquivo assim às que já existem, sem duplicar nem sobrescrever. Serve para levar a lista para outro computador ou passar para um colega, que faz o próprio login em cada conta. Quem vinha da versão com `contas.txt` tem a lista convertida sozinha; o arquivo antigo fica como `contas.txt.antigo`.

## O que ela cria

| Item | Onde |
| --- | --- |
| Atalho **TechHub**, que abre a janela de escolha de conta | área de trabalho e menu Iniciar |
| Atalho **Gerenciar contas do TechHub**, que abre o cadastro | menu Iniciar |
| Opcional: atalho `Claude <Nome>` de cada conta, com ícone próprio | área de trabalho e menu Iniciar, pasta Claude Contas; ligado pela caixa "Criar também um atalho para cada conta" no cadastro |
| Perfil de cada conta: login, conversas, configurações | `%APPDATA%\Claude-<Nome>` |
| Tarefa agendada `TechHub` | refaz os atalhos no logon e 30 s depois de cada atualização de app pela Store |
| Tarefa agendada `TechHub manter abertas` | só enquanto houver conta com **Manter aberta**; confere a cada 2 minutos |
| Lista de contas | `contas.json` na pasta da ferramenta |

O atalho procura o Claude a cada abertura. O caminho da versão da Store muda a cada atualização, e um atalho com o caminho fixo quebraria.

## Primeiro login de cada conta

Quando uma conta abre sem login, o atalho pergunta como entrar e deixa o e-mail da conta copiado. As duas formas funcionam, e a conta continua logada nas próximas aberturas.

**Entrar com Google**, pelo botão da ferramenta: na janela que o atalho mostra, ou em **Entrar com Google** na janela de contas. Uma janela de acompanhamento mostra cada etapa:

1. A ferramenta fecha o Claude sem perfil e abre o Claude já na pasta da conta.
2. Você clica em Continuar com Google e conclui o login no navegador.
3. A ferramenta espera o Claude gravar a sessão, devolve tudo ao normal e abre a conta pelo atalho, já logada.

**Entrar com e-mail**: na tela do Claude, digite o e-mail, escolha continuar com e-mail e digite o código que chegar.

### Por que o botão do Google do Claude, sozinho, não funciona

O Google faz o login no navegador e devolve o resultado por um link `claude://`. O Windows entrega esse link sempre ao Claude aberto sem perfil, isto é, ao que usa a pasta de dados padrão. Esse Claude recusa o código, porque não foi ele que pediu o login, e a conta do atalho continua deslogada. Na versão da Store o link é declarado no pacote, e não dá para desviá-lo.

A armadilha é que parece funcionar. Se o Claude sem perfil já estava logado na mesma conta, ele aparece na frente, logado, e a impressão é de que o login deu certo. No dia seguinte o atalho pede login outra vez, e parece que a conta "não guarda o login". Guarda: ela nunca chegou a fazer o login.

O botão da ferramenta inverte o problema: em vez de levar o link até a conta, põe a conta onde o link chega. Durante o login, a pasta de dados padrão é renomeada e, no lugar dela, entra uma junção (um atalho de pasta do Windows) apontando para a pasta da conta. O Claude aberto sem perfil passa a ser a conta, e o retorno do Google chega à janela que pediu o login. No fim a junção sai e a pasta padrão volta com o nome original. Ela nunca é apagada, e se o login for interrompido no meio, a próxima abertura de qualquer conta ou da janela de contas termina a restauração.

## Dia a dia

- Abra as contas pelo atalho **TechHub**. Escolher uma conta que já está aberta (em cinza) só traz a janela dela para a frente.
- Fechar pelo X não encerra o Claude: ele continua na bandeja do Windows, perto do relógio. Para reiniciar uma conta, use o botão direito no ícone da bandeja e Sair.
- O Claude do menu Iniciar, sem nome de conta, é um perfil à parte, com login e conversas próprios.
- Quando o Claude se atualiza, ele fecha todas as janelas e reabre sozinho só o Claude sem perfil. A tarefa da ferramenta roda logo depois da atualização e reabre as contas que estavam abertas. O Codex faz o mesmo ao se atualizar, e as contas extras dele também são reabertas, com a pasta de login de cada uma. As outras plataformas não são reabertas.
- **Manter aberta**, no cadastro da conta (**Editar**), vale para as contas do Claude: a conta volta quando uma atualização, o fim da sessão ou o reinício do Windows a fechar. O TechHub descobre quem fechou pelo log do próprio Claude. Se você saiu pela bandeja, ou se o processo foi encerrado à força, ela fica fechada.
- O Claude da Microsoft Store grava os dados de cada conta em `%LOCALAPPDATA%\Packages\Claude_...\LocalCache\Roaming\Claude-<Nome>`, e não em `%APPDATA%\Claude-<Nome>`, que fica vazia para quem olha de fora do Claude. A ferramenta lê e grava no lugar certo.
- Mudou `contas.json` à mão? Abra qualquer conta e a mudança é aplicada em segundo plano, ou salve pela janela.

## Conversas que ficaram no Claude sem perfil

Cada perfil guarda a própria lista de conversas. Quem usava uma conta no Claude sem perfil e passa a abri-la pelo atalho não vê aquelas conversas. Elas continuam no computador.

Depois do login pelo Google, e na primeira abertura de uma conta logada que ainda não tem conversas, a ferramenta pergunta se deve trazê-las. Também dá para pedir a qualquer momento: na janela, selecione a conta e clique em **Trazer conversas**. A ferramenta copia a lista de conversas daquela conta do Claude sem perfil para o perfil do atalho. É cópia: nada sai de lá e nada é substituído. A conta precisa ter feito login uma vez, porque é o login que diz quais conversas são dela. Se estiver aberta, ela é fechada antes da cópia.

O histórico das sessões do Claude Code fica em `%USERPROFILE%\.claude`, comum a todos os perfis, por isso só a lista precisa ser copiada.

## Copiar conversas entre contas

Para continuar em outra conta uma conversa do Claude Code, selecione a conta de origem, clique em **Copiar conversas**, marque as conversas e escolha quem recebe. É cópia: a conversa continua nas duas contas, e nada do que o destino já tem é substituído. A conta de destino precisa ter login e ter aberto o Claude Code pelo menos uma vez, porque é nessa hora que o Claude cria o lugar das conversas dela. Se estiver aberta, o TechHub pergunta antes de fechá-la.

A partir daí são duas cópias da mesma sessão, com o mesmo histórico em `%USERPROFILE%\.claude`. Continue numa conta só, para as duas não escreverem na mesma sessão.

## Atualizações

Uma vez por dia, ao abrir, o TechHub consulta a última release no GitHub. Havendo versão nova, aparece **Atualizar para X** na janela de escolha e no cadastro. O pacote é conferido pelo SHA-256 da release antes de instalar, a versão atual fica guardada em `estado\versao-anterior` e volta se a instalação falhar. A lista de contas, os logins e as conversas não mudam, e nenhum aplicativo aberto é fechado.

A caixa **Instalar sozinho as atualizações do TechHub** dispensa a pergunta. Vem desligada. O que aconteceu em cada atualização fica em `registros\atualizacao.log`.

## Diagnóstico

O link **Diagnóstico**, no cadastro, abre um texto com versões, situação das contas, tarefas e o fim dos registros. Nome de usuário, nome do computador, e-mails, identificadores e nomes das contas são trocados por rótulos. Leia antes de enviar a alguém.

## Remover

- Uma conta: selecione e clique em **Remover**. Ela sai da lista; o perfil e as conversas ficam.
- A ferramenta: **Desinstalar** na janela. Saem os atalhos, as tarefas e a pasta da ferramenta. Ficam o Claude Desktop e as pastas `Claude-<Nome>`. Reinstalar e incluir os mesmos nomes reaproveita login e conversas.

## Testes

```text
powershell -NoProfile -ExecutionPolicy Bypass -File testes\testar.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File testes\testar-novidades.ps1
```

A primeira instala, configura contas válidas e inválidas, remove uma conta, reinstala e desinstala numa pasta temporária, sem tocar na área de trabalho, nos perfis nem nas tarefas reais. Também confere a troca e a devolução da pasta padrão do login pelo Google, inclusive um login interrompido, e a cópia de conversas, que não pode trazer conversa de outra conta nem substituir o que a conta já tem. A segunda cobre a atualização (com uma release falsa numa pasta local), **Manter aberta**, a cópia de conversas, o diagnóstico e o zoom das janelas.

## Arquivos

| Arquivo | Papel |
| --- | --- |
| `Instalar.cmd`, `instalar.ps1` | instalam ou atualizam; reorganizam uma instalação antiga com arquivos soltos |
| `app\LEIA-ME.md` | o guia curto que fica na pasta instalada |
| `app\scripts\gerenciador.ps1` | a janela de contas |
| `app\scripts\configurar.ps1` | cria perfis, ícones, atalhos e a tarefa a partir de `contas.json`, e reabre as contas fechadas por uma atualização |
| `app\scripts\abrir-conta.ps1` | abre uma conta; é o que os atalhos chamam |
| `app\scripts\entrar-google.ps1` | o login pelo Google numa conta com atalho |
| `app\scripts\atualizacao.ps1`, `app\scripts\atualizar.ps1` | a atualização pelas releases |
| `app\scripts\manter-abertas.ps1` | reabre as contas marcadas em **Manter aberta** |
| `app\scripts\conversas.ps1` | a cópia de conversas entre contas |
| `app\scripts\diagnostico.ps1` | o diagnóstico sem dados pessoais |
| `app\scripts\desinstalar.ps1` | remove a ferramenta |
| `app\scripts\comum.ps1`, `app\scripts\ui.ps1` | funções e visual das janelas, usados pelos outros scripts |
| `app\recursos\claude-base.png` | imagem base dos ícones |
| `testes\testar.ps1`, `testes\testar-novidades.ps1` | as suítes de testes |

Depois de instalada, a pasta fica assim: `contas.json` e `LEIA-ME.md` na raiz, e as pastas `scripts`, `recursos`, `icones`, `registros` e `estado` (oculta).