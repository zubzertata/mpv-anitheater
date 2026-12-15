#!/usr/bin/env bash
# ==============================================================================
#  🎬 mpv-anitheater — macOS Installer (Modo Normal: ~/.config/mpv)
# ==============================================================================

set -e

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_CONFIG="$SCRIPT_DIR/portable_config"
TARGET_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"

echo "================================================================="
echo "  🎬 Instalador de mpv-anitheater para macOS (Modo Normal)"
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

# 3. Permisos de ejecución y remoción de cuarentena Gatekeeper para ziggy-darwin
ZIGGY_BIN="$TARGET_CONFIG/scripts/uosc/bin/ziggy-darwin"
if [ -f "$ZIGGY_BIN" ]; then
    chmod +x "$ZIGGY_BIN" 2>/dev/null || true
    xattr -dr com.apple.quarantine "$ZIGGY_BIN" 2>/dev/null || true
fi

# 4. Detectar binario de mpv y comprobar dependencias
find_mpv_macos() {
    if command -v mpv >/dev/null 2>&1; then
        command -v mpv
        return 0
    fi
    for candidate in /opt/homebrew/bin/mpv /usr/local/bin/mpv /Applications/mpv.app/Contents/MacOS/mpv; do
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

echo ""
echo "🔍 Comprobando dependencias del sistema:"
MPV_BIN="$(find_mpv_macos || true)"
if [ -n "$MPV_BIN" ]; then
    MPV_VER="$("$MPV_BIN" --version 2>/dev/null | head -n 1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1 || true)"
    echo "  [OK] mpv encontrado en: $MPV_BIN (versión: ${MPV_VER:-desconocida})"
    if [ -n "$MPV_VER" ]; then
        MPV_MAJOR="$(printf '%s' "$MPV_VER" | cut -d. -f1)"
        MPV_MINOR="$(printf '%s' "$MPV_VER" | cut -d. -f2)"
        if [ "${MPV_MAJOR:-0}" -eq 0 ] && [ "${MPV_MINOR:-0}" -lt 39 ]; then
            echo "  ⚠️ [AVISO] Se recomienda mpv >= 0.39.0 para soporte completo."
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

if [ -f /opt/homebrew/lib/libMoltenVK.dylib ] || [ -f /usr/local/lib/libMoltenVK.dylib ] || \
   (command -v brew >/dev/null 2>&1 && brew list molten-vk >/dev/null 2>&1); then
    echo "  [OK] MoltenVK detectado (requerido para gpu-api=vulkan / ArtCNN_C4F32)."
else
    echo "  ⚠️ [AVISO] MoltenVK no detectado. Para shaders de cómputo (ArtCNN_C4F32) en gpu-next instala:"
    echo "     brew install mpv ffmpeg curl molten-vk"
fi

echo ""
echo "================================================================="
echo "✅ Instalación completada con éxito en Modo Normal ($TARGET_CONFIG)."
echo "Si aún te faltan dependencias ejecuta:"
echo "  brew install mpv ffmpeg curl molten-vk"
echo "Si prefieres el Modo Portable, ejecuta './mpv-anitheater.sh'."
echo "================================================================="
