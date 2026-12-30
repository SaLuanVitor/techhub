<p align="center"><img src="docs/imagens/icone.png" width="112" alt=""></p>
<h1 align="center">TechHub</h1>
<p align="center">Várias contas de Claude, Codex, ChatGPT, Antigravity, Cursor, VS Code e Windsurf abertas ao mesmo tempo, cada uma com seu login e suas conversas.</p>

![Janela de escolha do TechHub, com um cartão por conta](docs/imagens/escolher.png)

Você cadastra as contas uma vez e escolhe qual abrir num atalho só. Cada conta tem a própria pasta de dados, então não é preciso sair de uma para entrar na outra.

## Baixar

Na página da [última release](https://github.com/SaLuanVitor/techhub/releases/latest):

| Sistema | Arquivo | Como instalar |
| --- | --- | --- |
| Windows 10 e 11 | `techhub-windows.zip` | extraia tudo e rode `Instalar.cmd` ([detalhes](windows/LEIA-ME.md#instalar)) |
| Linux | `techhub-linux.tar.gz` | extraia e rode `./instalar.sh` ([detalhes](linux/LEIA-ME.md#instalar)) |
| macOS 11 ou mais novo | `techhub-macos.zip` | extraia e abra `Instalar TechHub.app` ([detalhes](macos/LEIA-ME.md#instalar)) |

Os pacotes não têm assinatura digital paga, e por isso o Windows e o macOS podem pedir confirmação na primeira vez.

## O que faz

| | Windows | Linux | macOS |
| --- | --- | --- | --- |
| Várias contas abertas ao mesmo tempo | sim | sim | sim |
| Login do Claude pelo Google na conta certa | sim | sim | sim |
| Trazer as conversas do Claude aberto sem perfil | sim | sim | sim |
| Exportar e importar a lista de contas, sem logins | sim | sim | sim |
| Atualização pelas releases | sim | sim | sim |
| Reabrir as contas depois que o Claude se atualiza | sim | não | não |
| Manter uma conta aberta depois de reiniciar | sim | não | não |
| Copiar conversas do Claude Code entre duas contas | sim | não | não |
| Diagnóstico sem dados pessoais | sim | não | não |

O que foi testado em máquina real e o que não foi está no LEIA-ME de cada sistema.

![Janela de gerenciar contas](docs/imagens/gerenciar.png)

## Atualizações

Uma vez por dia, ao abrir, o TechHub lê o arquivo `versao.txt` da última release. Havendo versão nova, ele oferece **Atualizar agora**. O pacote é baixado, conferido pelo SHA-256 publicado na release e instalado por cima; se a instalação falhar, a versão anterior volta. A lista de contas, os logins e as conversas não são tocados, e nenhum aplicativo aberto é fechado.

Instalar sem perguntar vem desligado e pode ser ligado no cadastro.

O SHA-256 pega download corrompido ou trocado no caminho. Ele vem da mesma release, então não provaria a autoria se a conta do GitHub fosse invadida.

## Privacidade

A única conexão que o TechHub faz por conta própria é a consulta de versão ao GitHub, sem dado sobre você. Logins e conversas ficam nas pastas dos próprios aplicativos, no seu computador. A lista exportada leva só plataforma, nome e e-mail.

## Desenvolvimento

Cada sistema tem o código numa pasta (`windows`, `linux`, `macos`), sem dependência para instalar. Os testes usam uma pasta temporária e aplicativos falsos:

```text
powershell -NoProfile -ExecutionPolicy Bypass -File windows\testes\testar.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File windows\testes\testar-novidades.ps1
bash linux/testes/testar.sh && bash linux/testes/testar-atualizacao.sh
bash macos/testes/testar.sh && bash macos/testes/testar-atualizacao.sh
```

Para publicar uma versão: mude o número em `windows/app/scripts/comum.ps1`, `linux/app/scripts/comum.sh`, `macos/app/scripts/comum.sh` e `macos/instalador/Info.plist`, descreva a mudança em `CHANGELOG.md` e envie a tag `v<versão>`. O GitHub roda os testes, monta os três pacotes e publica a release.

## Créditos e licença

Feito por Luan Vitor. Licença [MIT](LICENSE).

O [Claude Code Desktop Switcher](https://github.com/PriyanshuGeTRekT/Claude-Code-Desktop-Switcher), de Priyanshu (MIT), resolve o mesmo problema para o Claude no Windows. Os dois projetos foram feitos de forma independente. Vieram dele as ideias de manter uma conta aberta, de copiar conversas entre contas e do diagnóstico; o código daqui é próprio.

O TechHub não é um produto oficial. Claude, Codex, ChatGPT, Antigravity, Cursor, VS Code e Windsurf são marcas dos respectivos donos, sem vínculo com este projeto.
