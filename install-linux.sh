#!/usr/bin/env bash
# ==============================================================================
#  🎬 mpv-anitheater — Linux Installer (Modo Normal: ~/.config/mpv)
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_CONFIG="$SCRIPT_DIR/portable_config"
TARGET_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"

echo "================================================================="
echo "  🎬 Instalador de mpv-anitheater para Linux (Modo Normal)"
echo "================================================================="
echo "Origen:  $SOURCE_CONFIG"
echo "Destino: $TARGET_CONFIG"
echo ""

if [ ! -d "$SOURCE_CONFIG" ] || [ ! -f "$SOURCE_CONFIG/mpv.conf" ]; then
    echo "❌ Error: No se encontró la carpeta 'portable_config' en $SCRIPT_DIR"
    exit 1
fi

# 1. Crear respaldo si ya existe una configuración previa
if [ -d "$TARGET_CONFIG" ]; then
    BACKUP_PATH="${TARGET_CONFIG}.backup.$(date +%Y%m%d_%H%M%S)"
    echo "⚠️ Se detectó una configuración previa en $TARGET_CONFIG."
    echo "📦 Creando respaldo de seguridad en: $BACKUP_PATH"
    cp -a "$TARGET_CONFIG" "$BACKUP_PATH"
else
    mkdir -p "$TARGET_CONFIG"
fi

# 2. Copiar archivos principales sin destruir preferencias del usuario
echo "📂 Instalando archivos de configuración en $TARGET_CONFIG..."
cp -f "$SOURCE_CONFIG/mpv.conf" "$TARGET_CONFIG/mpv.conf"
cp -f "$SOURCE_CONFIG/input.conf" "$TARGET_CONFIG/input.conf"

for dir_name in fonts scripts shaders; do
    if [ -d "$SOURCE_CONFIG/$dir_name" ]; then
        mkdir -p "$TARGET_CONFIG/$dir_name"
        cp -a "$SOURCE_CONFIG/$dir_name/." "$TARGET_CONFIG/$dir_name/"
    fi
done

TARGET_OPTS="$TARGET_CONFIG/script-opts"
SOURCE_OPTS="$SOURCE_CONFIG/script-opts"
mkdir -p "$TARGET_OPTS"
if [ -d "$SOURCE_OPTS" ]; then
    echo "⚙️ Verificando opciones de scripts en script-opts/..."
    for f in "$SOURCE_OPTS"/*; do
        [ -e "$f" ] || continue
        fname="$(basename "$f")"
        if [ ! -f "$TARGET_OPTS/$fname" ]; then
            cp -a "$f" "$TARGET_OPTS/$fname"
            echo "  [NUEVO] $fname instalado."
        else
            echo "  [PRESERVADO] $fname existente mantenido sin cambios."
        fi
    done
fi

# 3. Permisos de ejecución para ziggy-linux
ZIGGY_BIN="$TARGET_CONFIG/scripts/uosc/bin/ziggy-linux"
if [ -f "$ZIGGY_BIN" ]; then
    chmod +x "$ZIGGY_BIN" 2>/dev/null || true
fi

# 4. Comprobar dependencias y versión mínima de mpv (>= 0.39.0)
echo ""
echo "🔍 Comprobando dependencias del sistema:"
if command -v mpv >/dev/null 2>&1; then
    MPV_VER="$(mpv --version 2>/dev/null | head -n 1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1 || true)"
    echo "  [OK] mpv instalado (versión detectada: ${MPV_VER:-desconocida})."
    if [ -n "$MPV_VER" ]; then
        MPV_MAJOR="$(printf '%s' "$MPV_VER" | cut -d. -f1)"
        MPV_MINOR="$(printf '%s' "$MPV_VER" | cut -d. -f2)"
        if [ "${MPV_MAJOR:-0}" -eq 0 ] && [ "${MPV_MINOR:-0}" -lt 39 ]; then
            echo "  ⚠️ [AVISO] Se recomienda mpv >= 0.39.0 para soporte completo de perfiles de subtítulos."
        fi
    fi
else
    echo "  [FALTA] mpv no encontrado."
fi

for cmd in ffmpeg curl; do
    if command -v "$cmd" >/dev/null 2>&1; then
        echo "  [OK] $cmd instalado."
    else
        echo "  [FALTA] $cmd no encontrado."
    fi
done

# 5. Consejo de fuentes emoji en Linux para iconos del menú/OSD
if command -v fc-list >/dev/null 2>&1; then
    if ! fc-list : family | grep -qiE "Noto Color Emoji|Apple Color Emoji|Twemoji"; then
        echo "  ℹ️ [SUGERENCIA] Para renderizar todos los iconos de menú correctamente, instala:"
        echo "     Arch: sudo pacman -S noto-fonts-emoji | Ubuntu/Debian: sudo apt install fonts-noto-color-emoji | Fedora: sudo dnf install google-noto-emoji-color-fonts"
    fi
fi

echo ""
echo "================================================================="
echo "✅ Instalación completada con éxito en Modo Normal."
echo "Puedes ejecutar mpv normalmente abriendo cualquier video."
echo "Si prefieres el Modo Portable, simplemente usa './mpv-anitheater.sh'."
echo "================================================================="
