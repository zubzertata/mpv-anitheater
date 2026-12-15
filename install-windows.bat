@echo off
setlocal EnableExtensions
chcp 65001 >nul

set "SCRIPT_DIR=%~dp0"
set "NO_PAUSE=0"
set "SKIP_FFMPEG=0"
:parse_args
if "%~1"=="" goto args_done
if /I "%~1"=="--no-pause" set "NO_PAUSE=1"
if /I "%~1"=="--skip-ffmpeg" set "SKIP_FFMPEG=1"
shift /1
goto parse_args
:args_done

set "SOURCE_CONFIG=%SCRIPT_DIR%portable_config"
set "TARGET_CONFIG=%APPDATA%\mpv"

echo =================================================================
echo   mpv-anitheater - Instalador para Windows (Modo Normal)
echo =================================================================
echo Origen:  %SOURCE_CONFIG%
echo Destino: %TARGET_CONFIG%
echo.

if not exist "%SOURCE_CONFIG%\mpv.conf" (
    echo [ERROR] No se encontro la carpeta 'portable_config' en "%SCRIPT_DIR%".
    if "%NO_PAUSE%"=="0" pause
    exit /b 1
)

if exist "%TARGET_CONFIG%" call :backup_existing
if errorlevel 1 (
    if "%NO_PAUSE%"=="0" pause
    exit /b 1
)
if not exist "%TARGET_CONFIG%" mkdir "%TARGET_CONFIG%"

echo.
echo Instalando archivos principales en "%TARGET_CONFIG%"...
copy /Y "%SOURCE_CONFIG%\mpv.conf" "%TARGET_CONFIG%\mpv.conf" >nul
copy /Y "%SOURCE_CONFIG%\input.conf" "%TARGET_CONFIG%\input.conf" >nul

for %%D in (fonts scripts shaders) do (
    if exist "%SOURCE_CONFIG%\%%D" (
        robocopy "%SOURCE_CONFIG%\%%D" "%TARGET_CONFIG%\%%D" /E /NFL /NDL /NJH /NJS /NC /NS /NP >nul
        if errorlevel 8 (
            echo [ERROR] Fallo al copiar la carpeta "%%D".
            if "%NO_PAUSE%"=="0" pause
            exit /b 1
        )
    )
)

set "SOURCE_OPTS=%SOURCE_CONFIG%\script-opts"
set "TARGET_OPTS=%TARGET_CONFIG%\script-opts"
if not exist "%TARGET_OPTS%" mkdir "%TARGET_OPTS%"
if exist "%SOURCE_OPTS%" (
    echo.
    echo Verificando opciones de scripts en script-opts\...
    for %%F in ("%SOURCE_OPTS%\*") do (
        if not exist "%TARGET_OPTS%\%%~nxF" (
            copy /Y "%%~fF" "%TARGET_OPTS%\%%~nxF" >nul
            echo   [NUEVO] %%~nxF instalado.
        ) else (
            echo   [PRESERVADO] %%~nxF existente mantenido sin cambios.
        )
    )
)

echo.
echo Comprobando dependencias del sistema:
where mpv >nul 2>nul
if %ERRORLEVEL% EQU 0 (
    echo   [OK] mpv encontrado en el PATH.
) else (
    echo   [AVISO] mpv no esta en el PATH del sistema. Descarga mpv desde shinchiro/mpv-winbuild-cmake y agregalo al PATH.
)

set "HAS_FFMPEG=0"
where ffmpeg >nul 2>nul
if %ERRORLEVEL% EQU 0 set "HAS_FFMPEG=1"
if exist "%TARGET_CONFIG%\ffmpeg.exe" set "HAS_FFMPEG=1"

if "%HAS_FFMPEG%"=="1" (
    echo   [OK] ffmpeg disponible.
) else (
    echo   [FALTA] ffmpeg no encontrado.
    if "%SKIP_FFMPEG%"=="0" if "%NO_PAUSE%"=="0" (
        set /p "DL_CHOICE=Deseas descargar ffmpeg.exe ahora en %TARGET_CONFIG%\? [S/N]: "
        if /I "!DL_CHOICE!"=="S" (
            call "%SCRIPT_DIR%descargar-ffmpeg.bat" --normal --no-pause
        )
    )
)

echo.
echo =================================================================
echo Instalacion completada con exito en Modo Normal (%TARGET_CONFIG%).
echo Puedes abrir cualquier video con mpv del sistema.
echo =================================================================
if "%NO_PAUSE%"=="0" pause
exit /b 0

:backup_existing
for /f "usebackq delims=" %%T in (`powershell -NoProfile -Command "Get-Date -Format 'yyyyMMdd_HHmmss'"`) do set "STAMP=%%T"
set "BACKUP_PATH=%APPDATA%\mpv.backup.%STAMP%"
echo [AVISO] Se detecto una configuracion previa en "%TARGET_CONFIG%".
echo Creando respaldo de seguridad en: "%BACKUP_PATH%"
robocopy "%TARGET_CONFIG%" "%BACKUP_PATH%" /E /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] No se pudo crear el respaldo de seguridad.
    exit /b 1
)
exit /b 0
