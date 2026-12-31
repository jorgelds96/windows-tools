@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem WinRE offline diagnostics. No repair, no network, no original hive loading.
if /i not "%SystemDrive%"=="X:" (
  echo Execute somente no CMD do WinRE, unidade X:.
  exit /b 1
)
if /i "%~1"=="chrome" goto chrome
if /i "%~1"=="compare" goto compare
if /i "%~1"=="teste" goto compare
if not "%~1"=="" (
  echo Modos validos: compare, teste, chrome ou sem argumento.
  exit /b 1
)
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
call :stage "%CFG%\SOFTWARE" "%WORK%"
if errorlevel 1 goto afterreg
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

:compare
rem Work on isolated copies in RAM. Never load C: hives or import WIM data.
set "CFG=C:\Windows\System32\config"
if not exist "%CFG%\SYSTEM" goto cmp_target_error
if not exist "C:\Windows\System32\ntoskrnl.exe" goto cmp_target_error
set "REG=X:\Windows\System32\reg.exe"
if not exist "%REG%" set "REG=C:\Windows\System32\reg.exe"
if not exist "%REG%" (
  echo reg.exe indisponivel. Comparacao cancelada.
  exit /b 3
)
set "FIND=X:\Windows\System32\findstr.exe"
if not exist "%FIND%" set "FIND=C:\Windows\System32\findstr.exe"
set "WIM=C:\RecoverySource\sources\install.wim"
set "SEVEN=X:\7Zip\7z.exe"
set "TAG=%RANDOM%_%RANDOM%"
set "WORK=X:\DiagWinRE\cmp_%TAG%"
if exist "%WORK%" exit /b 4
md "%WORK%" || exit /b 4
set "REPORT=%WORK%\comparacao.txt"
set "CV=Microsoft\Windows\CurrentVersion"
set "NT=Microsoft\Windows NT\CurrentVersion"
set "WARN="
set "CANDIDATE="
for %%S in (A B W) do for %%K in (MS CL CV NT SBS CBS WL PL UN SV ED BL UB SH UI) do set "%%S_%%K=--"
for %%S in (A B W) do set "%%S_count=--"
if /i "%~1"=="teste" goto lab
echo Comparando copias locais em X: sem importar dados no Windows instalado.
>"%REPORT%" echo COMPARACAO SOFTWARE - v4 - consulta offline
>>"%REPORT%" echo A = Windows em C:   B = software-backup.hiv   W = WIM 6, referencia
call :cmp_source A "%CFG%\SOFTWARE"
call :cmp_source B "C:\software-backup.hiv"
call :cmp_source W "%WIM%"
>>"%REPORT%" echo.
>>"%REPORT%" echo A   B   W    Chave ou valor consultado
>>"%REPORT%" echo %A_MS%  %B_MS%  %W_MS%   Microsoft
>>"%REPORT%" echo %A_CL%  %B_CL%  %W_CL%   Classes
>>"%REPORT%" echo %A_CV%  %B_CV%  %W_CV%   Windows\CurrentVersion
>>"%REPORT%" echo %A_NT%  %B_NT%  %W_NT%   Windows NT\CurrentVersion
>>"%REPORT%" echo %A_SBS%  %B_SBS%  %W_SBS%   SideBySide
>>"%REPORT%" echo %A_CBS%  %B_CBS%  %W_CBS%   Component Based Servicing
>>"%REPORT%" echo %A_WL%  %B_WL%  %W_WL%   Winlogon
>>"%REPORT%" echo %A_PL%  %B_PL%  %W_PL%   ProfileList
>>"%REPORT%" echo %A_UN%  %B_UN%  %W_UN%   Uninstall
>>"%REPORT%" echo %A_SV%  %B_SV%  %W_SV%   Svchost
>>"%REPORT%" echo %A_ED%  %B_ED%  %W_ED%   NT: EditionID
>>"%REPORT%" echo %A_BL%  %B_BL%  %W_BL%   NT: CurrentBuild
>>"%REPORT%" echo %A_UB%  %B_UB%  %W_UB%   NT: UBR
>>"%REPORT%" echo %A_SH%  %B_SH%  %W_SH%   Winlogon: Shell
>>"%REPORT%" echo %A_UI%  %B_UI%  %W_UI%   Winlogon: Userinit
>>"%REPORT%" echo Consultas OK de 15: A=%A_count%   B=%B_count%   W=%W_count%
>>"%REPORT%" echo OK=lido  NF=nao encontrado  AD=acesso negado  ??=erro  --=sem teste
>>"%REPORT%" echo A presenca nao comprova integridade. O WIM nao e backup deste PC.
>>"%REPORT%" echo.
>>"%REPORT%" echo Possiveis copias renomeadas na pasta config, sem abrir:
for %%F in (SOFTWARE.old SOFTWARE.bak SOFTWARE.orig SOFTWARE.sav SOFTWARE.bkp SOFTWARE.backup SOFTWARE.bad SOFTWARE.001) do if exist "%CFG%\%%F" (
  call :file "%CFG%\%%F" "%%F"
  set "CANDIDATE=1"
)
if not defined CANDIDATE >>"%REPORT%" echo Nenhuma com os nomes testados.
if defined WARN >>"%REPORT%" echo ATENCAO: uma copia ficou montada no WinRE. Ela e temporaria.
echo Relatorio temporario: %REPORT%
notepad "%REPORT%"
if defined WARN exit /b 6
if "%A_count%"=="--" exit /b 7
exit /b 0

:cmp_target_error
echo O Windows esperado em C: nao esta acessivel. Confira a unidade e o BitLocker com a TI.
exit /b 2

:cmp_source
set "COL=%~1"
set "D=%WORK%\%COL%"
set "MOUNT=HKLM\DiagCmp_%TAG%_%COL%"
if not exist "%~2" (
  >>"%REPORT%" echo %COL%: arquivo nao localizado ou inacessivel.
  exit /b 0
)
if exist "%D%" goto cmp_dir_error
md "%D%" || goto cmp_dir_error
set "HIVE=%D%\SOFTWARE"
if "%COL%"=="W" goto cmp_wim
call :stage "%~2" "%D%"
if errorlevel 1 goto cmp_clean
set "HIVE=%D%\%~nx2"
goto cmp_load

:cmp_wim
if not exist "%SEVEN%" (
  >>"%REPORT%" echo W: 7-Zip indisponivel em X:\7Zip. Resultados de A e B independentes.
  exit /b 0
)
echo Lendo apenas SOFTWARE do indice 6 do install.wim...
"%SEVEN%" e -tWIM -bd -aos -o"%D%" "%WIM%" "6\Windows\System32\config\SOFTWARE" >nul 2>&1
if not "%errorlevel%"=="0" goto cmp_copy_error
if not exist "%D%\SOFTWARE" goto cmp_copy_error

:cmp_load
if exist "X:\Windows\System32\attrib.exe" X:\Windows\System32\attrib.exe -R "%HIVE%" >nul 2>&1
for %%I in ("%HIVE%") do >>"%REPORT%" echo %COL%: %%~zI bytes antes de carregar a copia.
"%REG%" query "%MOUNT%" >nul 2>&1
if "%errorlevel%"=="0" (
  >>"%REPORT%" echo %COL%: nome de montagem ocupado. Teste ignorado.
  goto cmp_clean
)
"%REG%" load "%MOUNT%" "%HIVE%" >nul 2>&1
if not "%errorlevel%"=="0" (
  >>"%REPORT%" echo %COL%: nao foi possivel carregar a copia. Resultado inconclusivo.
  goto cmp_clean
)
call :scan
"%REG%" unload "%MOUNT%" >nul 2>&1
if not "%errorlevel%"=="0" (
  set "WARN=1"
  exit /b 6
)
goto cmp_clean

:cmp_dir_error
>>"%REPORT%" echo %COL%: nao foi possivel preparar a pasta temporaria em X:.
exit /b 0

:cmp_copy_error
>>"%REPORT%" echo %COL%: falha de copia ou extracao. Confira o espaco em X: e a origem.
goto cmp_clean

:cmp_clean
rem Only this run's temporary files on the WinRE RAM drive.
for %%F in (SOFTWARE SOFTWARE.LOG1 SOFTWARE.LOG2 software-backup.hiv software-backup.hiv.LOG1 software-backup.hiv.LOG2 err.txt check.txt) do if exist "%D%\%%F" del /a /f /q "%D%\%%F" >nul 2>&1
exit /b 0

:cmp_probe
if "%~3"=="" (
  "%REG%" query "%MOUNT%\%~2" >nul 2>"%D%\err.txt"
) else (
  "%REG%" query "%MOUNT%\%~2" /v "%~3" >nul 2>"%D%\err.txt"
)
if "%errorlevel%"=="0" (
  set "%COL%_%~1=OK"
  set /a hits+=1 >nul
  exit /b 0
)
rem Unknown language or error stays inconclusive, never presumed missing.
set "%COL%_%~1=??"
if not exist "%FIND%" exit /b 0
"%FIND%" /i /l /c:"unable to find the specified registry key or value" "%D%\err.txt" >nul 2>&1
if "%errorlevel%"=="0" set "%COL%_%~1=NF"
"%FIND%" /i /l /c:"Access is denied" /c:"Acesso negado" "%D%\err.txt" >nul 2>&1
if "%errorlevel%"=="0" set "%COL%_%~1=AD"
exit /b 0

:scan
set /a hits=0 >nul
call :cmp_probe MS "Microsoft"
call :cmp_probe CL "Classes"
call :cmp_probe CV "%CV%"
call :cmp_probe NT "%NT%"
call :cmp_probe SBS "%CV%\SideBySide"
call :cmp_probe CBS "%CV%\Component Based Servicing"
call :cmp_probe WL "%NT%\Winlogon"
call :cmp_probe PL "%NT%\ProfileList"
call :cmp_probe UN "%CV%\Uninstall"
call :cmp_probe SV "%NT%\Svchost"
call :cmp_probe ED "%NT%" EditionID
call :cmp_probe BL "%NT%" CurrentBuild
call :cmp_probe UB "%NT%" UBR
call :cmp_probe SH "%NT%\Winlogon" Shell
call :cmp_probe UI "%NT%\Winlogon" Userinit
set "%COL%_count=%hits%"
exit /b 0

:stage
rem XCOPY /H handles hidden and system logs. Both arguments are internal.
set "XC=X:\Windows\System32\xcopy.exe"
if not exist "%XC%" set "XC=C:\Windows\System32\xcopy.exe"
if not exist "%XC%" (
  >>"%REPORT%" echo XCOPY indisponivel. Copia cancelada.
  exit /b 1
)
if /i not "%~d2"=="X:" exit /b 1
if not exist "%~2\" exit /b 1
call :part "%~1" "%~2"
if errorlevel 1 exit /b 1
call :logpart "%~1.LOG1" "%~2"
if errorlevel 1 exit /b 1
call :logpart "%~1.LOG2" "%~2"
exit /b %errorlevel%

:logpart
if not exist "%~1" (
  >>"%REPORT%" echo %~nx1 ausente ou inacessivel.
  exit /b 0
)
if "%~z1"=="0" (
  >>"%REPORT%" echo %~nx1 vazio, ignorado.
  exit /b 0
)
:part
if not exist "%~1" goto part_error
if "%~z1"=="" goto part_error
if "%~z1"=="0" goto part_error
"%XC%" /h /y "%~1" "%~2" <nul >nul 2>&1
if errorlevel 1 goto part_error
if not exist "%~2\%~nx1" goto part_error
for %%I in ("%~2\%~nx1") do if not "%%~zI"=="%~z1" goto part_error
>>"%REPORT%" echo %~nx1 copiado em X: - %~z1 bytes.
exit /b 0

:part_error
>>"%REPORT%" echo ERRO copiando %~nx1 para X:. Verifique acesso e espaco.
exit /b 1

:lab
rem This mode handles only the private scratch hive, never the live SOFTWARE key.
set "REPORT=%WORK%\teste.txt"
set "D=%WORK%\Lab"
set "MOUNT=HKLM\DiagLab_%TAG%"
set "WL=%MOUNT%\%NT%\Winlogon"
set "RC=1"
set "SH_ACTION=sem teste"
set "UI_ACTION=sem teste"
set "FAILED="
set "T_count=--"
for %%K in (MS CL CV NT SBS CBS WL PL UN SV ED BL UB SH UI) do set "T_%%K=--"
if /i not "%SystemRoot%"=="X:\Windows" exit /b 2
if not exist "X:\Windows\System32\reg.exe" exit /b 3
set "REG=X:\Windows\System32\reg.exe"
md "%D%" || exit /b 4
echo Teste v4 apenas em X:. Nenhum reparo ou reinicio.
>"%REPORT%" echo TESTE v4 - SOFTWARE em X: - INICIALIZACAO NAO TESTADA
if errorlevel 1 exit /b 4
>>"%REPORT%" echo C: usado apenas para leitura. Nenhum dado enviado.
call :stage "%CFG%\SOFTWARE" "%D%"
if errorlevel 1 goto lab_end
if not exist "%FIND%" (
  >>"%REPORT%" echo FINDSTR indisponivel. Teste interrompido.
  goto lab_end
)
"%REG%" query "%MOUNT%" >nul 2>&1
if not errorlevel 1 (
  >>"%REPORT%" echo Nome temporario ja em uso. Teste cancelado.
  goto lab_end
)
"%REG%" load "%MOUNT%" "%D%\SOFTWARE" >nul 2>&1
if errorlevel 1 goto lab_load_error
set "COL=A"
call :scan
if not "%A_NT%"=="OK" goto lab_skip
if not "%A_WL%"=="OK" if not "%A_WL%"=="NF" goto lab_skip
if not "%A_SH%"=="OK" if not "%A_SH%"=="NF" goto lab_skip
if not "%A_UI%"=="OK" if not "%A_UI%"=="NF" goto lab_skip
call :lab_insert SH Shell "%A_SH%" "explorer.exe" "C:\Windows\explorer.exe"
call :lab_insert UI Userinit "%A_UI%" "C:\Windows\System32\userinit.exe," "C:\Windows\System32\userinit.exe"
goto lab_reload

:lab_skip
>>"%REPORT%" echo Consulta inconclusiva ou chave pai indisponivel. Sem inclusoes.
set "FAILED=1"

:lab_reload
"%REG%" unload "%MOUNT%" >nul 2>&1
if errorlevel 1 goto lab_unload_error
"%REG%" load "%MOUNT%" "%D%\SOFTWARE" >nul 2>&1
if errorlevel 1 goto lab_load_error
set "COL=T"
call :scan
if "%SH_ACTION%"=="gravado" call :lab_check SH Shell "explorer.exe"
if "%UI_ACTION%"=="gravado" call :lab_check UI Userinit "C:\Windows\System32\userinit.exe,"
"%REG%" unload "%MOUNT%" >nul 2>&1
if errorlevel 1 goto lab_unload_error
if not defined FAILED set "RC=0"
goto lab_end

:lab_load_error
>>"%REPORT%" echo ERRO ao abrir ou reabrir a copia. Resultado inconclusivo.
goto lab_end

:lab_unload_error
>>"%REPORT%" echo ERRO ao descarregar %MOUNT%. Arquivo temporario mantido em X:.
set "WARN=1"

:lab_end
>>"%REPORT%" echo.
>>"%REPORT%" echo Antes    Depois Item
>>"%REPORT%" echo %A_MS%       %T_MS%     Microsoft
>>"%REPORT%" echo %A_CL%       %T_CL%     Classes
>>"%REPORT%" echo %A_CV%       %T_CV%     Windows\CurrentVersion
>>"%REPORT%" echo %A_NT%       %T_NT%     Windows NT\CurrentVersion
>>"%REPORT%" echo %A_SBS%       %T_SBS%     SideBySide
>>"%REPORT%" echo %A_CBS%       %T_CBS%     Component Based Servicing
>>"%REPORT%" echo %A_WL%       %T_WL%     Winlogon
>>"%REPORT%" echo %A_PL%       %T_PL%     ProfileList
>>"%REPORT%" echo %A_UN%       %T_UN%     Uninstall
>>"%REPORT%" echo %A_SV%       %T_SV%     Svchost
>>"%REPORT%" echo %A_ED%       %T_ED%     NT: EditionID
>>"%REPORT%" echo %A_BL%       %T_BL%     NT: CurrentBuild
>>"%REPORT%" echo %A_UB%       %T_UB%     NT: UBR
>>"%REPORT%" echo %A_SH%       %T_SH%     Winlogon: Shell
>>"%REPORT%" echo %A_UI%       %T_UI%     Winlogon: Userinit
>>"%REPORT%" echo OK=lido  NF=ausente  AD=acesso negado  ??=erro  --=sem teste
>>"%REPORT%" echo Leituras de 15 antes=%A_count% depois=%T_count% itens.
>>"%REPORT%" echo Shell - %SH_ACTION%
>>"%REPORT%" echo Userinit - %UI_ACTION%
if not "%RC%"=="0" >>"%REPORT%" echo Teste incompleto. Confira os avisos.
>>"%REPORT%" echo OK indica presenca, sem validar integridade. Nenhum boot realizado.
>>"%REPORT%" echo Nao copie o arquivo de teste para o Windows.
if not defined WARN call :cmp_clean
echo Relatorio: %REPORT%
notepad "%REPORT%"
exit /b %RC%

:lab_insert
rem Only the two literal defaults supplied by :lab. Never force an overwrite.
if "%~3"=="OK" (
  set "%~1_ACTION=existente, preservado"
  exit /b 0
)
if not "%~3"=="NF" goto lab_insert_error
if not exist "%~5" (
  set "%~1_ACTION=executavel ausente ou inacessivel, ignorado"
  set "FAILED=1"
  exit /b 1
)
if /i not "%MOUNT%"=="HKLM\DiagLab_%TAG%" goto lab_insert_error
if /i not "%D%"=="X:\DiagWinRE\cmp_%TAG%\Lab" goto lab_insert_error
"%REG%" query "%MOUNT%\%NT%" >nul 2>&1
if errorlevel 1 goto lab_insert_error
"%REG%" add "%WL%" /v "%~2" /t REG_SZ /d "%~4" <nul >nul 2>&1
if errorlevel 1 goto lab_insert_error
set "%~1_ACTION=gravado"
exit /b 0

:lab_insert_error
set "%~1_ACTION=inclusao falhou em X:"
set "FAILED=1"
exit /b 1

:lab_check
rem Only report status. Never evaluate or display the registry data.
"%REG%" query "%WL%" /v "%~2" /t REG_SZ /f "%~3" /d /e >"%D%\check.txt" 2>nul
if errorlevel 1 goto lab_check_error
"%FIND%" /i /l /c:"REG_SZ" "%D%\check.txt" >nul 2>&1
if errorlevel 1 goto lab_check_error
set "%~1_ACTION=inserido e confirmado apos reabrir em X:"
exit /b 0

:lab_check_error
set "%~1_ACTION=nao confirmado apos reabrir"
set "FAILED=1"
exit /b 1
