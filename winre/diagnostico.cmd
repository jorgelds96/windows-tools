@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem WinRE offline diagnostics. No repair, no network, no original hive loading.
if /i not "%SystemDrive%"=="X:" (
  echo Execute somente no CMD do WinRE, unidade X:.
  exit /b 1
)
if /i "%~1"=="chrome" goto chrome
set "OS=C:"
set "BASE=X:\DiagWinRE"
set "REPORT=%BASE%\relatorio.txt"
set "TAG=%RANDOM%_%RANDOM%"
set "WORK=%BASE%\temp_%TAG%"
set "KEY=HKLM\DiagSoftware_%TAG%"
set "CFG=%OS%\Windows\System32\config"
set "REG=X:\Windows\System32\reg.exe"
if not exist "%REG%" set "REG=%OS%\Windows\System32\reg.exe"
set "FIND=X:\Windows\System32\findstr.exe"
if not exist "%FIND%" set "FIND=%OS%\Windows\System32\findstr.exe"
set "WIM=%OS%\RecoverySource\sources\install.wim"
if not exist "%CFG%\SOFTWARE" (
  echo SOFTWARE nao foi localizado em C:. Nao foi realizado nenhum diagnostico.
  exit /b 2
)
if not exist "%BASE%\" md "%BASE%"
if not exist "%BASE%\" exit /b 3
if exist "%WORK%\" exit /b 4
md "%WORK%"
if not exist "%WORK%\" exit /b 5

echo Gerando o relatorio em X:. Aguarde...
> "%REPORT%" echo ===== DIAGNOSTICO WINRE - SOMENTE LEITURA DO WINDOWS ALVO =====
>>"%REPORT%" echo Data: %date% %time%
>>"%REPORT%" echo Windows alvo: %OS%\Windows
>>"%REPORT%" echo.
>>"%REPORT%" echo [1] Registro: tamanho em bytes e data local
for %%F in (SOFTWARE SOFTWARE.LOG1 SOFTWARE.LOG2 SYSTEM COMPONENTS DRIVERS DEFAULT) do call :file "%CFG%\%%F" "%%F"
>>"%REPORT%" echo.
>>"%REPORT%" echo [2] Backups e fontes conhecidos
call :file "%CFG%\RegBack\SOFTWARE" "RegBack SOFTWARE"
call :file "%OS%\software-backup.hiv" "software-backup.hiv"
call :file "%OS%\Windows.old\Windows\System32\config\SOFTWARE" "Windows.old SOFTWARE"
call :file "%OS%\Win11.iso" "ISO"
call :file "%WIM%" "install.wim"
call :file "%OS%\RecoverySource\sources\boot.wim" "boot.wim"
>>"%REPORT%" echo.
>>"%REPORT%" echo [3] Presenca de arquivos essenciais - nao verifica integridade
for %%F in (ntoskrnl.exe winload.efi csrss.exe smss.exe winlogon.exe services.exe lsass.exe) do call :file "%OS%\Windows\System32\%%F" "%%F"
>>"%REPORT%" echo.
>>"%REPORT%" echo [4] Chaves esperadas - consulta em copia temporaria do SOFTWARE
if not exist "%REG%" (
  >>"%REPORT%" echo reg.exe indisponivel.
  goto afterreg
)
"%REG%" query "%KEY%" >nul 2>&1
if not errorlevel 1 (
  >>"%REPORT%" echo Nome temporario ocupado; consulta ignorada.
  goto afterreg
)
copy /b /y "%CFG%\SOFTWARE" "%WORK%\SOFTWARE" >nul 2>&1
if errorlevel 1 (
  >>"%REPORT%" echo Nao foi possivel copiar SOFTWARE para X:.
  goto afterreg
)
for %%F in (SOFTWARE.LOG1 SOFTWARE.LOG2) do if exist "%CFG%\%%F" copy /b /y "%CFG%\%%F" "%WORK%\%%F" >nul 2>&1
"%REG%" load "%KEY%" "%WORK%\SOFTWARE" >nul 2>&1
if errorlevel 1 (
  >>"%REPORT%" echo Nao foi possivel carregar a copia do SOFTWARE.
  goto afterreg
)
call :key "Microsoft\Windows\CurrentVersion\SideBySide"
call :key "Microsoft\Windows\CurrentVersion\Component Based Servicing"
call :key "Microsoft\Windows NT\CurrentVersion\ProfileList"
call :key "Microsoft\Windows NT\CurrentVersion\Winlogon"
call :key "Microsoft\Windows NT\CurrentVersion"
call :key "Microsoft\Windows\CurrentVersion\Uninstall"
for %%V in (EditionID DisplayVersion CurrentBuild UBR InstallationType) do "%REG%" query "%KEY%\Microsoft\Windows NT\CurrentVersion" /v %%V >>"%REPORT%" 2>&1
"%REG%" unload "%KEY%" >nul 2>&1
if errorlevel 1 >>"%REPORT%" echo Aviso: nao foi possivel descarregar a copia de X:; reiniciar elimina o ambiente temporario.

:afterreg
>>"%REPORT%" echo.
>>"%REPORT%" echo [5] Indicadores em logs - apenas presenca, sem exportar linhas
call :indicator "X:\Windows\Logs\DISM\dism.log" "0x800f0801"
call :indicator "X:\Windows\Logs\DISM\dism.log" "Failed to get offline CSI store"
call :indicator "X:\Windows\Logs\DISM\dism.log" "SideBySide"
call :indicator "X:\Windows\Logs\DISM\dism.log" "0x80070002"
call :indicator "%OS%\Windows\Logs\CBS\CBS.log" "0x800f0801"
call :indicator "%OS%\Windows\Logs\CBS\CBS.log" "0x80070002"
call :indicator "%OS%\Windows\Logs\CBS\CBS.log" "CSI Payload Corrupt"
call :file "%OS%\Windows\System32\LogFiles\Srt\SrtTrail.txt" "SrtTrail.txt"
>>"%REPORT%" echo.
>>"%REPORT%" echo [6] Metadados da imagem de reparo - indice 6
if exist "%WIM%" (
  if exist "X:\Windows\System32\dism.exe" (
    X:\Windows\System32\dism.exe /Get-WimInfo /WimFile:"%WIM%" /Index:6 /LogPath:"%WORK%\wim-dism.log" >>"%REPORT%" 2>&1
  ) else (
    >>"%REPORT%" echo DISM do WinRE indisponivel.
  )
) else (
  >>"%REPORT%" echo WIM nao encontrado.
)
>>"%REPORT%" echo.
>>"%REPORT%" echo [7] Verificacao SFC
>>"%REPORT%" echo Nao executada por padrao: pode gerar logs no volume alvo.
>>"%REPORT%" echo Nenhum reparo ou importacao executado. Nenhum dado transmitido.
>>"%REPORT%" echo ===== FIM =====
echo Relatorio pronto: %REPORT%
echo Revise o relatorio antes de compartilhar por canal autorizado.
notepad "%REPORT%"
exit /b 0

:file
if exist "%~1" (
  for %%I in ("%~1") do >>"%REPORT%" echo %~2 : %%~zI bytes - %%~tI
) else (
  >>"%REPORT%" echo %~2 : ausente
)
exit /b 0

:key
"%REG%" query "%KEY%\%~1" >nul 2>&1
if errorlevel 1 (
  >>"%REPORT%" echo %~1 : ausente ou inacessivel
) else (
  >>"%REPORT%" echo %~1 : presente
)
exit /b 0

:indicator
if not exist "%~1" (
  >>"%REPORT%" echo %~1 : log indisponivel
  exit /b 0
)
if not exist "%FIND%" (
  >>"%REPORT%" echo findstr indisponivel
  exit /b 0
)
"%FIND%" /i /l /c:"%~2" "%~1" >nul 2>&1
if errorlevel 2 (
  >>"%REPORT%" echo %~2 : consulta falhou
) else if errorlevel 1 (
  >>"%REPORT%" echo %~2 : nao encontrado
) else (
  >>"%REPORT%" echo %~2 : encontrado
)
exit /b 0

:chrome
rem Optional Chrome startup diagnostics only; no security flags or policy changes.
set "CHROME=C:\Program Files\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=C:\Program Files (x86)\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" (
  echo Chrome nao localizado nos caminhos padrao.
  exit /b 2
)
set "CHLOG=X:\chrome-%RANDOM%-%RANDOM%.log"
if exist "%CHLOG%" exit /b 3
set "CHROME_LOG_FILE=%CHLOG%"
echo Iniciando Chrome com registro de diagnostico...
start "" /wait "%CHROME%" --enable-logging --v=1 --log-file="%CHLOG%"
set "RC=%errorlevel%"
echo Codigo de saida: %RC%
if exist "%CHLOG%" (
  echo Log: %CHLOG%
  echo Revise e oculte dados sensiveis antes de compartilhar.
  notepad "%CHLOG%"
) else (
  echo Nenhum log foi criado. O Chrome pode ter falhado antes de inicializar.
)
exit /b %RC%
