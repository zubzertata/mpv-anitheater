#!/usr/bin/env bash
# ==============================================================================
#  🎬 mpv-anitheater — Linux & macOS Portable Launcher
# ==============================================================================
#  Este lanzador ejecuta MPV en Modo Portable utilizando 'portable_config'
#  sin alterar ni leer tu configuración normal (~/.config/mpv) ni sus cachés.
# ==============================================================================

set -e

# 1. Determinar el directorio base del script (independiente del directorio de trabajo actual)
SCRIPT_SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SCRIPT_SOURCE" ]; do
    DIR="$(cd -P "$(dirname "$SCRIPT_SOURCE")" && pwd)"
    SCRIPT_SOURCE="$(readlink "$SCRIPT_SOURCE")"
    [[ $SCRIPT_SOURCE != /* ]] && SCRIPT_SOURCE="$DIR/$SCRIPT_SOURCE"
done
ROOT_DIR="$(cd -P "$(dirname "$SCRIPT_SOURCE")" && pwd)"
PORTABLE_DIR="$ROOT_DIR/portable_config"

OS_TYPE="$(uname -s)"
if [ "$OS_TYPE" = "Darwin" ]; then
    export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
fi

# 2. Localizar binario de mpv
find_mpv_bin() {
    if command -v mpv >/dev/null 2>&1; then
        command -v mpv
        return 0
    fi
    if [ "$OS_TYPE" = "Darwin" ]; then
        for candidate in /opt/homebrew/bin/mpv /usr/local/bin/mpv /Applications/mpv.app/Contents/MacOS/mpv; do
            if [ -x "$candidate" ]; then
                printf '%s\n' "$candidate"
                return 0
            fi
        done
    fi
    return 1
}

MPV_BIN="$(find_mpv_bin || true)"
if [ -z "$MPV_BIN" ]; then
    echo "================================================================="
    echo "❌ Error: 'mpv' no está instalado o no se encontró en el sistema."
    echo "Por favor, instala mpv utilizando el gestor de paquetes de tu sistema:"
    echo "  - Arch Linux / CachyOS / Manjaro: sudo pacman -S mpv ffmpeg curl"
    echo "  - Ubuntu / Debian / Linux Mint:    sudo apt install mpv ffmpeg curl"
    echo "  - Fedora:                         sudo dnf install mpv ffmpeg curl"
    echo "  - macOS (Homebrew):               brew install mpv ffmpeg curl molten-vk"
    echo "================================================================="
    exit 1
fi

# 3. Comprobar permisos del helper de uosc (ziggy) y cuarentena en macOS
if [ "$OS_TYPE" = "Linux" ]; then
    ZIGGY_BIN="$PORTABLE_DIR/scripts/uosc/bin/ziggy-linux"
    if [ -f "$ZIGGY_BIN" ] && [ ! -x "$ZIGGY_BIN" ]; then
        chmod +x "$ZIGGY_BIN" 2>/dev/null || true
    fi
elif [ "$OS_TYPE" = "Darwin" ]; then
    ZIGGY_BIN="$PORTABLE_DIR/scripts/uosc/bin/ziggy-darwin"
    if [ -f "$ZIGGY_BIN" ]; then
        if [ ! -x "$ZIGGY_BIN" ]; then
            chmod +x "$ZIGGY_BIN" 2>/dev/null || true
        fi
        xattr -dr com.apple.quarantine "$ZIGGY_BIN" 2>/dev/null || true
    fi
fi

# 4. Comprobar herramientas opcionales recomendadas
if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "⚠️ [Aviso] 'ffmpeg' no está instalado. La extracción de subtítulos integrados en MKV requerirá ffmpeg."
fi

# 5. Ejecutar en Modo Portable completamente aislado o fallback a Modo Normal
if [ -d "$PORTABLE_DIR" ] && [ -f "$PORTABLE_DIR/mpv.conf" ]; then
    mkdir -p "$PORTABLE_DIR/cache/shaders" "$PORTABLE_DIR/watch_later"

    export MPV_HOME="$PORTABLE_DIR"
    export XDG_CACHE_HOME="$PORTABLE_DIR/cache"
    export XDG_STATE_HOME="$PORTABLE_DIR"
    export MPV_ANITHEATER_CACHE_DIR="$PORTABLE_DIR/cache"
    export MPV_ANITHEATER_STATE_DIR="$PORTABLE_DIR"

    exec "$MPV_BIN" \
        --config-dir="$PORTABLE_DIR" \
        --gpu-shader-cache-dir="$PORTABLE_DIR/cache/shaders" \
        --watch-later-dir="$PORTABLE_DIR/watch_later" \
        "$@"
else
    echo "ℹ️ Carpeta 'portable_config' no detectada. Iniciando en Modo Normal..."
    exec "$MPV_BIN" "$@"
fi
