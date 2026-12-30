@echo off
:: Instala ou atualiza o TechHub. Grava só na pasta do usuário; o "Executar como administrador"
:: serve para passar pelo Controle de Aplicativo Inteligente do Windows 11, que bloqueia o arquivo
:: baixado sem assinatura digital.
:: Aberto de dentro do zip, o Windows copia só este arquivo para uma pasta temporária: sem o
:: instalar.ps1 e a pasta app ao lado, explica o que fazer em vez de falhar.
:: Os echo ficam sem acento: a janela do cmd não mostra UTF-8 sem trocar a página de código.
if not exist "%~dp0instalar.ps1" goto dentro_do_zip
if not exist "%~dp0app\scripts\" goto dentro_do_zip
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1"
if errorlevel 1 (
    echo.
    echo A instalacao falhou. A mensagem acima diz o motivo.
    pause
)
exit /b

:dentro_do_zip
echo.
echo O Instalar.cmd foi aberto de dentro do zip, ou faltam arquivos ao lado dele.
echo.
echo   1. Feche esta janela.
echo   2. Clique com o botao direito no zip e escolha "Extrair tudo".
echo   3. Na pasta extraida, clique com o botao direito em Instalar.cmd
echo      e escolha "Executar como administrador".
echo.
pause
exit /b 1
