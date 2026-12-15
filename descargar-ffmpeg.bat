@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul

set "SCRIPT_DIR=%~dp0"
set "MODE="
set "NO_PAUSE=0"
:parse_args
if "%~1"=="" goto args_done
if /I "%~1"=="--portable" set "MODE=portable"
if /I "%~1"=="--normal" set "MODE=normal"
if /I "%~1"=="--no-pause" set "NO_PAUSE=1"
shift /1
goto parse_args
:args_done

echo ========================================================
echo  mpv-anitheater - Descargador de FFmpeg para Windows
echo ========================================================
echo.
echo FFmpeg es necesario para extraer pistas de subtitulos internas
echo de videos (MKV/MP4) para su traduccion automatica.
echo.
echo Comprobando si FFmpeg ya esta disponible en el sistema...
where ffmpeg >nul 2>nul
if %ERRORLEVEL% EQU 0 (
    echo [OK] FFmpeg ya esta instalado en el sistema (PATH).
    echo No es necesario descargar nada.
    echo.
    if "%NO_PAUSE%"=="0" pause
    exit /b 0
)

if "%MODE%"=="" (
    if exist "%SCRIPT_DIR%mpv.exe" (
        set "MODE=portable"
    ) else if exist "%APPDATA%\mpv\mpv.conf" if exist "%SCRIPT_DIR%portable_config\" (
        echo Se detecto configuracion tanto Portable como Normal ^(%%APPDATA%%\mpv^).
        echo   [1] Modo Portable ^(%SCRIPT_DIR%portable_config\ffmpeg.exe^)
        echo   [2] Modo Normal   ^(%APPDATA%\mpv\ffmpeg.exe^)
        set /p "SEL=Elige destino [1/2]: "
        if "!SEL!"=="2" (set "MODE=normal") else (set "MODE=portable")
    ) else if exist "%SCRIPT_DIR%portable_config\" (
        set "MODE=portable"
    ) else (
        set "MODE=normal"
    )
)

if /I "%MODE%"=="normal" (
    set "TARGET_DIR=%APPDATA%\mpv"
    set "TARGET_LABEL=%%APPDATA%%\mpv"
) else (
    set "TARGET_DIR=%SCRIPT_DIR%portable_config"
    set "TARGET_LABEL=portable_config"
)
set "TARGET_BIN=%TARGET_DIR%\ffmpeg.exe"

if exist "%TARGET_BIN%" (
    echo [OK] ffmpeg.exe ya existe en %TARGET_LABEL%\
    echo.
    if "%NO_PAUSE%"=="0" pause
    exit /b 0
)

if not exist "%TARGET_DIR%" mkdir "%TARGET_DIR%"

echo No se encontro FFmpeg en el sistema.
echo Destino seleccionado: "%TARGET_BIN%"
echo Descargando version ligera de FFmpeg (GPL essentials)...
echo Espere un momento por favor...
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$ProgressPreference = 'SilentlyContinue';" ^
    "$url = 'https://github.com/GyanD/codexffmpeg/releases/download/7.1/ffmpeg-7.1-essentials_build.zip';" ^
    "$zip = Join-Path $env:TEMP 'ffmpeg_build.zip';" ^
    "$extract = Join-Path $env:TEMP 'ffmpeg_extracted';" ^
    "$dest = '%TARGET_BIN%';" ^
    "Write-Host 'Descargando archivo ZIP...';" ^
    "Invoke-WebRequest -Uri $url -OutFile $zip;" ^
    "Write-Host 'Extrayendo ffmpeg.exe...';" ^
    "Expand-Archive -Path $zip -DestinationPath $extract -Force;" ^
    "$bin = Get-ChildItem -Path $extract -Filter 'ffmpeg.exe' -Recurse | Select-Object -First 1;" ^
    "if ($bin) { Copy-Item $bin.FullName -Destination $dest -Force; Write-Host ('[OK] ffmpeg.exe copiado exitosamente a ' + $dest) -ForegroundColor Green } else { Write-Host '[ERROR] No se pudo extraer ffmpeg.exe' -ForegroundColor Red };" ^
    "Remove-Item $zip -Force -ErrorAction SilentlyContinue;" ^
    "Remove-Item $extract -Recurse -Force -ErrorAction SilentlyContinue;"

echo.
if exist "%TARGET_BIN%" (
    echo Instalacion completada con exito.
) else (
    echo Ocurrio un inconveniente al descargar. Si tienes FFmpeg instalado en Windows,
    echo simplemente asegurate de que este en tu PATH.
)
echo.
if "%NO_PAUSE%"=="0" pause
exit /b 0
