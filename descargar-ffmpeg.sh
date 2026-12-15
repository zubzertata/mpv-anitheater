#!/usr/bin/env bash
# ==============================================================================
#  🎬 mpv-anitheater — Verificador / Instalador de FFmpeg (Linux & macOS)
# ==============================================================================

set -e

echo "🔍 Comprobando disponibilidad de FFmpeg..."
if command -v ffmpeg >/dev/null 2>&1; then
    FF_VER="$(ffmpeg -version | head -n 1)"
    echo "✅ [OK] FFmpeg ya está instalado y disponible en el sistema:"
    echo "   $FF_VER"
    exit 0
fi

echo "⚠️ FFmpeg no se encontró en el PATH del sistema."
echo "Para habilitar la extracción de subtítulos integrados en archivos MKV/MP4,"
echo "instale FFmpeg mediante el gestor de paquetes de su sistema:"
echo ""

if command -v pacman >/dev/null 2>&1; then
    echo "👉 Comando sugerido para Arch Linux / CachyOS / Manjaro:"
    echo "   sudo pacman -S ffmpeg"
elif command -v apt >/dev/null 2>&1; then
    echo "👉 Comando sugerido para Ubuntu / Debian / Linux Mint:"
    echo "   sudo apt update && sudo apt install ffmpeg"
elif command -v dnf >/dev/null 2>&1; then
    echo "👉 Comando sugerido para Fedora:"
    echo "   sudo dnf install ffmpeg"
elif command -v zypper >/dev/null 2>&1; then
    echo "👉 Comando sugerido para openSUSE:"
    echo "   sudo zypper install ffmpeg"
elif command -v brew >/dev/null 2>&1; then
    echo "👉 Comando sugerido para macOS / Homebrew:"
    echo "   brew install ffmpeg"
else
    echo "Instale 'ffmpeg' usando el gestor de paquetes de su distribución."
fi
