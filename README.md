# 🎬 mpv-anitheater v1.2 — Anime, K-Drama & Cinema Media Suite (Auto Translator, Dual-Subs, GLSL Shaders & 3D Spatial Audio)

![Version](https://img.shields.io/badge/release-v1.2.0-00d4ff?style=for-the-badge)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-22c55e?style=for-the-badge)
![MPV](https://img.shields.io/badge/mpv-%3E%3D0.39.0-a855f7?style=for-the-badge)
![License](https://img.shields.io/badge/license-MIT-f59e0b?style=for-the-badge)

**mpv-anitheater** is a high-performance, cross-platform media player suite engineered specifically for **Anime, Asian dramas (K-Dramas), and Cinema lovers**. It features **built-in real-time subtitle translation into 16 languages**, **smart bilingual dual subtitles**, **9 GPU-accelerated GLSL upscaling profiles** (*ArtCNN, FSRCNNX, SSimSuperRes, Anime4K, AMD CAS*), **studio-grade 3D spatial audio** (*Dolby Atmos, DTS:X, BS2B*), an **interactive 6-band graphic equalizer**, **Volume Boost**, and a customized **UOSC glass interface**.

---

## 📑 Table of Contents

1. [✨ Key Features (v1.2)](#-key-features-v12)
2. [📥 How to Download MPV & Install This Build](#-how-to-download-mpv--install-this-build)
   - [🪟 Windows Installation (Portable & Normal)](#-windows-installation)
   - [🍎 macOS Installation (Portable & Normal)](#-macos-installation)
   - [🐧 Linux Installation (Portable & Normal)](#-linux-installation)
3. [🎨 Video & GLSL Shader Profiles](#-video--glsl-shader-profiles)
4. [🎧 Spatial Audio, Channel Modes, Volume Boost & Equalizer](#-spatial-audio-channel-modes-volume-boost--equalizer)
5. [💬 Subtitle Translation, Dual-Sub & Style Manager](#-subtitle-translation-dual-sub--style-manager)
6. [⌨️ Keyboard Shortcuts Reference](#️-keyboard-shortcuts-reference)
7. [📂 Repository Structure](#-repository-structure)
8. [🔧 Troubleshooting & FAQ](#-troubleshooting--faq)

---

## ✨ Key Features (v1.2)

### 💬 1. Real-Time Subtitle Translator & Smart Bilingual (Dual-Sub) Mode
* **Multi-Provider Async Engine (Google, DeepL & LibreTranslate):** Extracts embedded (`.mkv`, `.mp4`) or reads external (`.ass`, `.srt`, `.vtt`) text subtitles asynchronously without freezing playback, supporting **Google Translate** (default, with timeouts & HTTP 429 backoff), **DeepL API** (Free/Pro), and self-hosted **LibreTranslate** across **16 languages**, with in-flight cancellation and cache-bypass re-translation.
* **Collision-Free Hashed Cache & Auto-Pruning:** Prevents collisions across episodes sharing filenames (e.g. `Season 1/01.mkv` vs `Season 2/01.mkv`) and automatically prunes cached files older than 30 days (max 200 entries).
* **Full ASS, SRT & WebVTT Tag Preservation:** Protects `.ass` override tags (`{\pos}`, `\N`, `\h`), skips `.ass` vector drawings (`\p1`–`\p9`) untouched, parses WebVTT `WEBVTT`/`NOTE`/`STYLE`/`REGION` headers safely, and preserves HTML/WebVTT inline tags (`<i>`, `<b>`, `<font>`) during translation.
* **Smart Bilingual / Dual-Sub Engine:** Display two subtitle tracks simultaneously (**Original Language on Top + Translated Target Language on Bottom**) with cross-platform path normalization.
* **On-the-Fly Secondary Track Translation:** If a video does not include subtitles in the language you want for the top track, select **Translate on the fly for Top Subtitle** to generate and display that language at the top (`secondary-sid`) without replacing your primary bottom subtitle.
* **Smart Forced-Track & Bitmap Filtering:** Automatically bypasses short "Signs & Songs" tracks and warns cleanly on bitmap image tracks (PGS/VobSub/DVB) that cannot be text-translated.

### 🎨 2. Live Subtitle Style Customizer & User Profile Manager
* **🚫 "Off Custom" (Native Video Style Mode):** Disables external style overrides (`sub-ass-override=no`) with a single click to render embedded fansub or Blu-ray subtitles exactly as authored.
* **5 Built-In Curated Presets:**
  * *🎨 Hey Comic Signature* (High-contrast legibility)
  * *🌸 Anime / Sharp Fansub* (Crisp dark outline & elevated margin)
  * *🎬 Classic Cinema / Movies* (Warm amber tone without visual fatigue)
  * *📺 Series / Streaming Opaque Box* (Translucent dark background box)
  * *✨ K-Drama / Comfort Reading* (Clean rounded sans-serif typography)
* **Custom User Profiles:** Tweak font size, text color (*White, Cinema Yellow, Cyan, Green*), border/opaque box style, font family, and vertical screen position in real time, then **save your own named profiles** (e.g., *My Anime*, *Night Movies*, *Sitcoms*) persisted in `sub_profiles.json`.

### 🖥️ 3. 9 GPU-Accelerated GLSL Video Profiles, Resolution-Aware Scaling & Image Controls
* **3-Way Automatic Content Classifier:** Evaluates release tags, subtitle codecs, audio channels/languages, chapter structure, and aspect ratio to route content automatically to **Anime**, **Series/K-Drama**, or **Cinema**.
* **Resolution-Aware Upscaling:** Automatically skips heavy 2× upscalers (`ArtCNN_C4F32.glsl`, `FSRCNNX_x2_16-0-4-1.glsl`, `SSimSuperRes.glsl`) when playback height already matches or exceeds display height (e.g. 4K on a 1080p/1440p monitor), saving GPU load and battery.
* **Smooth Motion, HDR Passthrough & Image Controls:** Toggle **24 fps interpolation** (`display-resample` + `oversample`), optional native **HDR Passthrough** (`target-colorspace-hint`), and live brightness/contrast/saturation/gamma/rotation/zoom controls from **🖼️ Imagen, Smooth Motion & HDR**.
* **Organized High-Bit-Depth Screenshots:** Captures PNG screenshots directly to `~/Pictures/mpv-anitheater` with clean `%F-%p` filenames.
* **Ambient Crop & Glow Engine:** Crops ultrawide black bars (`autocrop`) or adds a soft ambient light glow around letterboxed content, persisting seamlessly across playlist episodes.

### 🎧 4. Studio Audio Suite: Virtual Surround, 6-Band EQ & Volume Boost
* **8 Spatial Audio Modes:** *Standard Direct*, *Dolby Atmos Virtual Surround*, *Dolby Voice 3D Dialogue*, *DTS:X / Neural:X Spatial*, *Binaural Pro (BS2B Headphones)*, *Expanded Stereo (Music/Live)*, *Night Mode (Smart DRC)*, and *HDMI/Optical Bitstream Passthrough*.
* **7 Channel Layouts:** Switch instantly between *Auto-Safe*, *Mono (1.0)*, *Stereo (2.0)*, *Stereo 2.1 (LFE)*, *Quadraphonic (4.0)*, *Surround 5.1*, and *Surround 7.1*.
* **5-Level Volume Boost (`+4 dB` to `+12 dB` & `Auto DRC`):** Compensates for quiet multi-channel movies or low-volume tracks using anti-clipping soft limiters (`alimiter`) and dynamic normalization (`dynaudnorm`), complete with live badge indicators (`+4`, `+8`, `+12`, `DRC`) on the control bar.
* **Interactive 6-Band Graphic Equalizer (with Auto Anti-Clipping):** Drag the visual fader knobs (`64 Hz`, `250 Hz`, `1 kHz`, `2.5 kHz`, `6 kHz`, `14 kHz`) directly with your mouse, scroll with the mouse wheel, or choose from 6 acoustic presets; positive EQ gain automatically engages `alimiter=limit=0.98`.

### ⏱️ 5. Enhanced Timeline, Chapter/AniSkip, History & System Diagnostics
* **Color-Coded Chapter Ranges:** Distinct **Emerald Green** markers for *Openings (OP)* and **Vivid Purple** markers for *Endings (ED)* on the timeline.
* **4 Intro/Ending Skip Modes + Last-ED Next Episode & Optional AniSkip:** Supports *Manual (ENTER)*, *Auto-Skip OP & ED*, *Auto-Skip OP Only*, *Disabled*, automatic next-episode advance on final ED chapters, fixed `+85s` quick skip (`Shift + Enter`), and optional **AniSkip** lookup (cached locally) for files without chapters.
* **Decoupled UI Architecture (`anitheater-ui.lua`):** Keeps all custom menus, controls customizer, watch history, and diagnostics cleanly separated from `uosc` core.
* **Enhanced Watch History & Clipboard URL Play:** Stores timestamps, relative age, missing-file flags, **Continue last video**, missing-entry pruning, and quick **Paste & Play URL (`Ctrl + V`, `yt-dlp` optional)**.
* **Built-In System Diagnostics (`🩺 Diagnóstico del Sistema`):** One-click check for `mpv`, `vo`/`gpu-api`/`hwdec`, `ffmpeg`, `curl`, `yt-dlp`, active translation backend, and resolved `~~/` / `~~cache/` / `~~state/` paths.
* **Visual Audio & Subtitle Delay Panels:** Fine-tune audio or subtitle synchronization (`+0.50s`, `+0.10s`, `0.00s Reset`, `-0.10s`, `-0.50s`) directly from the UI menus.
* **In-Player Language Priority Configurator (`alang` / `slang`):** Build your preferred audio and subtitle language arrival queues via click-to-order badges (`[#1]`, `[#2]`, `[#3]`) or free-text input without editing `.conf` files manually.

---

## 📥 How to Download MPV & Install This Build

This repository (`mpv >= 0.39.0`) supports both **Modo Portable** (self-contained folder, zero impact on system config) and **Modo Normal** (native OS config/cache/state integration) across Windows, macOS, and Linux.

---

### 🪟 Windows Installation

#### Option A: Modo Portable (Recommended Standalone Setup)
1. Download the latest Windows build by **shinchiro** (`mpv-x86_64-v3-*.7z` for modern CPUs or `mpv-x86_64-*.7z`) from [mpv-winbuild-cmake Releases (GitHub)](https://github.com/shinchiro/mpv-winbuild-cmake/releases) or [SourceForge Mirror](https://sourceforge.net/projects/mpv-player-windows/files/64bit/), and extract it with [7-Zip](https://www.7-zip.org/).
2. Download or clone this repository and copy **`portable_config/`** and **`descargar-ffmpeg.bat`** into the **same folder where `mpv.exe` is located**:
   ```text
   📁 Your MPV Folder/
   ├── mpv.exe
   ├── descargar-ffmpeg.bat
   └── 📁 portable_config/
       ├── mpv.conf
       ├── input.conf
       ├── 📁 fonts/
       ├── 📁 script-opts/
       ├── 📁 scripts/
       └── 📁 shaders/
   ```
3. Double-click **`descargar-ffmpeg.bat`** to place `ffmpeg.exe` inside `portable_config\` (skipped automatically if `ffmpeg` is already in your system `PATH`).
4. Double-click **`mpv.exe`** (or run `installer\mpv-install.bat` as Administrator inside your MPV folder to associate video files).

#### Option B: Modo Normal (`%APPDATA%\mpv\`)
If you already have `mpv` installed globally (in `PATH`, via Winget, Scoop, Chocolatey, or file associations):
1. Download or clone this repository.
2. Double-click **`install-windows.bat`**.
   * Creates an automatic backup if `%APPDATA%\mpv\` already exists.
   * Installs configs, fonts, scripts, and shaders while **preserving your existing files in `script-opts\`**.
   * Offers to download `ffmpeg.exe` directly into `%APPDATA%\mpv\` if not already available.

---

### 🍎 macOS Installation

#### Step 1: Install Dependencies via Homebrew
Open **Terminal** and install `mpv`, `ffmpeg`, `curl`, and `molten-vk`:
```bash
brew install mpv ffmpeg curl molten-vk
```
> [!NOTE]
> **`mpv-anitheater`** automatically enables Vulkan (`gpu-api=vulkan`, which selects MoltenVK/`macvk`) on macOS (`[platform-darwin]`) so `vo=gpu-next` can execute compute GLSL shaders such as `ArtCNN_C4F32.glsl`. You can also pair it with the `mpv.app` bundle from [mpv.io/installation](https://mpv.io/installation/).

#### Step 2: Choose Your Execution Mode

##### Option A: Modo Portable (Self-Contained Runner)
```bash
git clone https://github.com/zubzertata/mpv-anitheater.git
cd mpv-anitheater
chmod +x mpv-anitheater.sh
./mpv-anitheater.sh "/path/to/your/video.mkv"
```
*(Isolates `MPV_HOME`, shader cache, `watch_later`, translation cache, and playback history strictly inside `./portable_config/`.)*

##### Option B: Modo Normal (`~/.config/mpv/`)
```bash
git clone https://github.com/zubzertata/mpv-anitheater.git
cd mpv-anitheater
chmod +x install-macos.sh
./install-macos.sh
```
*(Automatically backs up `~/.config/mpv`, preserves existing `script-opts/`, sets execution bits and clears Gatekeeper quarantine on `ziggy-darwin`, and stores caches in `~/Library/Caches/io.mpv/`.)*

---

### 🐧 Linux Installation

#### Step 1: Install Dependencies (`mpv >= 0.39.0`)
* **Arch Linux / CachyOS / Manjaro:**
  ```bash
  sudo pacman -S mpv ffmpeg curl noto-fonts-emoji
  ```
* **Ubuntu / Debian / Linux Mint:**
  ```bash
  sudo apt update && sudo apt install mpv ffmpeg curl fonts-noto-color-emoji
  ```
* **Fedora:**
  ```bash
  sudo dnf install mpv ffmpeg curl google-noto-emoji-color-fonts
  ```

#### Step 2: Choose Your Execution Mode

##### Option A: Modo Portable (Zero-Installation / Isolated Cache & State)
```bash
git clone https://github.com/zubzertata/mpv-anitheater.git
cd mpv-anitheater
chmod +x mpv-anitheater.sh
./mpv-anitheater.sh "path/to/your/video.mkv"
```
*(Exports `MPV_HOME`, `XDG_CACHE_HOME`, and `XDG_STATE_HOME` into `./portable_config/` so your system `~/.config/mpv/`, `~/.cache/mpv/`, and `~/.local/state/mpv/` remain completely untouched.)*

##### Option B: Modo Normal (System Integration in `~/.config/mpv/`)
```bash
cd mpv-anitheater
chmod +x install-linux.sh
./install-linux.sh
```
*(Backs up any previous config, preserves existing files in `script-opts/`, sets `chmod +x` on `ziggy-linux`, and stores runtime cache/state cleanly in `~/.cache/mpv/` and `~/.local/state/mpv/`.)*

> [!TIP]
> **Using Flatpak (`io.mpv.Mpv`)?** Copy `portable_config/*` into `~/.var/app/io.mpv.Mpv/config/mpv/` and verify file permissions inside Flatpak.

---

## 🎨 Video & GLSL Shader Profiles

Access these at any time via **Right-Click → 🎨 Perfil de Video** or by pressing **`b`**:

| Profile | Active Shaders & Scalers | Best Used For | GPU Load |
| :--- | :--- | :--- | :--- |
| **✨ Automático (Adaptativo)** | Dynamic selection based on content | Everyday mixed playback (Anime, Movies, TV) | Adaptive |
| **🔋 Bajo Consumo** | `AMD_CAS.glsl` + `spline36` | Laptops, integrated GPUs, cool & quiet operation | Very Low |
| **⚖️ Intermedio / Equilibrado** | `SSimSuperRes.glsl` + `KrigBilateral.glsl` | 1080p → 1440p/4K upscaling on mid-range GPUs | Medium |
| **📺 Series, K-Drama & TV** | `KrigBilateral.glsl` + `AMD_CAS.glsl` + `SSimDownscaler.glsl` + `Deband` | Streaming episodes with dark-scene banding | Low–Med |
| **🌸 Anime Ligero** | `Anime4K_Fast_Restore.glsl` + `KrigBilateral.glsl` + `Deband` | 1080p Anime line restoration on modest GPUs | Low–Med |
| **🔥 Anime Ultra** | `ArtCNN_C4F32.glsl` + `adaptive-sharpen-modern-1080p.glsl` + `SSimDownscaler.glsl` + `Deband` | Maximum neural line reconstruction for Anime | High |
| **🎬 Cine & Películas Ultra** | `FSRCNNX_x2_16-0-4-1.glsl` + `KrigBilateral.glsl` + `SSimDownscaler.glsl` + `adaptive-sharpen-modern-1080p.glsl` | Live-action movies, Blu-ray Remuxes & 4K downscaling | High |
| **💎 Estándar Limpio** | Pure `spline64` (0 shaders, `deband=no`) | Reference-grade neutral scaling without sharpening | Low |
| **⚡ Modo Eco Extremo** | Hardware `bilinear` (0 shaders, `deband=no`) | Maximum battery life on unplugged laptops | Minimal |

---

## 🎧 Spatial Audio, Channel Modes, Volume Boost & Equalizer

Access via **Right-Click → 🎚️ Ecualizador / Sonido Espacial** or press **`E`**:

* **Spatial Audio Profiles:**
  * **🔊 Standard (Direct):** Bit-accurate original audio without spatial filters.
  * **🎬 Dolby Atmos / Virtual Surround:** 120° 3D soundstage (`extrastereo` + `aecho`) + LFE sub-bass boost + center dialogue clarity.
  * **🗣️ Dolby Voice (3D Vocal Clarity):** Emphasizes 1 kHz–3 kHz speech frequencies with gentle spatial width.
  * **🌐 DTS:X / Neural:X Spatial:** Wide Haas acoustic delay stage + TruBass harmonic punch + high-frequency detail.
  * **🎧 Binaural Pro (BS2B):** Bauer stereophonic-to-binaural crossfeed for fatigue-free headphone listening.
  * **🎵 Expanded Stereo (Music / Live):** Phase widening + crystalizer treble definition for concerts and OSTs.
  * **🌙 Night Mode (Smart DRC):** Tames loud explosions while boosting whispered dialogue (`dynaudnorm`).
  * **🔌 HDMI / Optical Passthrough:** Pure bitstream passthrough (`ac3`, `eac3`, `dts`, `dtshd`, `truehd`) to external AV receivers.
* **Volume Boost (`V` key or Control Bar Button):**
  * **🔇 Off (0 dB)** · **📢 Soft (+4 dB)** · **🔊 Medium (+8 dB)** · **🚀 High (+12 dB)** · **🌙 Auto DRC (Continuous Leveler)**.

---

## 💬 Subtitle Translation, Dual-Sub & Style Manager

Press **`T`** or **`c`** (or click the **💬 Subtitles** icon on the control bar) to open the unified subtitle hub:

1. **⚡ Traducir subtítulo actual ahora:** Translates the active subtitle track into your chosen target language and loads it automatically.
2. **🌐 Modo Bilingüe (Subtítulo Superior):**
   * Enable **1-Click Smart Dual Sub** to put the original track at the top of the screen and the translated track at the bottom.
   * Choose any existing subtitle track from the file for the top position, or use **Translate on the fly for Top Subtitle** to translate any missing language directly into the top slot.
3. **🎨 Estilo y Perfiles de Subtítulos:**
   * Switch to **🚫 Off Custom (Native Video Style)** to preserve embedded ASS typesetting and fonts.
   * Switch between the 5 built-in presets or customize font size, color, border/opaque box, font family, and vertical position, then save your own custom profiles.

---

## ⌨️ Keyboard Shortcuts Reference

| Shortcut | Action |
| :--- | :--- |
| **`Right-Click`** / **`TAB`** | Open **Master Control Menu** |
| **`ENTER`** | **Skip Intro / Opening / Ending** (when prompt is active) |
| **`Shift + ENTER`** | **Quick Fixed Skip (`+85s`)** for videos without chapters |
| **`Ctrl + V`** | **Paste & Play URL / Path** (supports `yt-dlp` streams) |
| **`T`** / **`c`** | Open **Unified Subtitles, Dual-Sub & Translation Menu** |
| **`E`** | Open **Audio, Spatial Sound & 6-Band Equalizer Menu** |
| **`V`** | Cycle **Volume Boost** (`Off` → `+4 dB` → `+8 dB` → `+12 dB` → `Auto DRC`) |
| **`B`** | Open **Control Bar Customizer** (Show/Hide buttons) |
| **`b`** | Cycle **Video & Shader Profile** |
| **`e`** | Toggle **Extreme Eco Mode** (Battery Saver) |
| **`m`** | Toggle **Binaural Spatial Audio** |
| **`n`** | Toggle **Night Audio Mode (DRC)** |
| **`l`** / **`L`** | Cycle **A-B Segment Loop** (`Set A` → `Set B` → `Clear`) / Clear Loop |
| **`s`** / **`v`** | Cycle subtitle track / Toggle subtitle visibility |
| **`Ctrl + s`** | Cycle secondary (top) subtitle track |
| **`a`** | Cycle audio track |
| **`[`** / **`]`** | Adjust subtitle delay (`-0.10s` / `+0.10s`) |
| **`{`** / **`}`** | Adjust audio delay (`-0.10s` / `+0.10s`) |
| **`Space`** | Play / Pause |
| **`f`** / **`Esc`** | Toggle Fullscreen / Exit Fullscreen |
| **`Shift + Right / Left`** | Exact 1-second seek forward / backward |
| **`Right / Left`** | 5-second keyframe seek forward / backward |
| **`Up / Down`** / **`Wheel`** | Increase / Decrease Volume (`±2%`) |
| **`F5`** | Take clean video screenshot |
| **`i`** | Toggle technical playback statistics (`stats`) |
| **`q`** | Quit and save playback position (`watch-later`) |

---

## 📂 Repository Structure

```text
├── .gitattributes                       # Normalized LF/CRLF line endings across OSes
├── descargar-ffmpeg.bat                 # FFmpeg downloader for Windows (Portable & Normal)
├── descargar-ffmpeg.sh                  # FFmpeg verification & install helper for Linux/macOS
├── install-windows.bat                  # Non-destructive Windows Normal Mode installer (%APPDATA%\mpv)
├── install-linux.sh                     # Non-destructive Linux Normal Mode installer (~/.config/mpv)
├── install-macos.sh                     # Non-destructive macOS Normal Mode installer (~/.config/mpv)
├── mpv-anitheater.sh                    # Isolated Portable Mode launcher for Linux & macOS
├── README.md                            # Multiplatform documentation & guide
└── portable_config/                     # Cross-platform MPV configuration root
    ├── mpv.conf                         # Core video/audio/subtitle defaults + platform profiles
    ├── input.conf                       # Custom keyboard & mouse bindings
    ├── fonts/                           # Bundled UI icon fonts & subtitle typography
    ├── script-opts/                     # Persistent configuration files for Lua modules
    │   ├── autoload.conf
    │   ├── controller.conf
    │   ├── thumbfast.conf
    │   ├── traduccion.conf
    │   ├── uosc.conf
    │   └── uosc_controls.conf
    ├── scripts/
    │   ├── ambient-manager.lua          # Dynamic Ambient Crop & letterbox glow manager
    │   ├── anitheater-ui.lua            # Decoupled menus, EQ UI, history & system diagnostics
    │   ├── autocrop.lua                 # Automatic black-bar detection
    │   ├── autoload.lua                 # Automatic folder episode playlist loader
    │   ├── controller.lua               # Smart classifier, video/audio/EQ/HDR/image engine
    │   ├── skip_intro.lua               # OP/ED detector, last-ED next, +85s skip & AniSkip
    │   ├── thumbfast.lua                # High-speed on-the-fly timeline thumbnail generator
    │   ├── window_border.lua            # Windows 11 DWM rounded corners & macOS dark titlebar
    │   ├── traduccion/                  # Multi-provider async subtitle translation engine
    │   │   ├── main.lua
    │   │   ├── parser.lua               # ASS (vector-safe), SRT & WebVTT tag-preserving parser
    │   │   ├── translator.lua           # Hashed cache, unified sessions & backend dispatcher
    │   │   └── backends/
    │   │       ├── google.lua           # Google Translate (timeouts & 429 backoff)
    │   │       ├── deepl.lua            # DeepL API (Free/Pro)
    │   │       └── libretranslate.lua   # LibreTranslate (local/self-hosted)
    │   └── uosc/                        # Slimmed UOSC core with EQ sliders & A-B timeline
    └── shaders/                         # Curated GLSL GPU shaders
        ├── AMD_CAS.glsl
        ├── Anime4K_Fast_Restore.glsl
        ├── ArtCNN_C4F32.glsl
        ├── FSRCNNX_x2_16-0-4-1.glsl
        ├── KrigBilateral.glsl
        ├── SSimDownscaler.glsl
        ├── SSimSuperRes.glsl
        └── adaptive-sharpen-modern-1080p.glsl
```

---

## 🔧 Troubleshooting & FAQ

* **Subtitles inside `.mkv` files aren't translating automatically:**
  Make sure `ffmpeg` is installed. On Windows, run `descargar-ffmpeg.bat` (`portable_config\` for Portable, `%APPDATA%\mpv\` for Normal). On macOS/Linux, verify `ffmpeg -version` works in your terminal.
* **Image-based subtitles (`hdmv_pgs_subtitle` / `vobsub` / `.sub`+`.idx`) are skipped:**
  Text translation works with text subtitle formats (`.ass`, `.ssa`, `.srt`, `.vtt`). Bitmap subtitles embedded in Blu-ray or DVD rips are detected and skipped with a notification because they are raster images rather than text.
* **macOS `ArtCNN_C4F32.glsl` compute shader errors or black screen:**
  Ensure `molten-vk` is installed (`brew install molten-vk`). `[platform-darwin]` configures `gpu-api=vulkan` (selecting MoltenVK / `macvk`) so `vo=gpu-next` runs compute shaders over Metal.
* **Where are caches and playback history stored in Normal vs Portable Mode?**
  * **Portable Windows:** Self-contained inside `portable_config/` (`portable_config/cache/`, `portable_config/watch_later/`, `portable_config/uosc_history.json`).
  * **Portable Linux/macOS (`./mpv-anitheater.sh`):** Isolated inside `./portable_config/cache/`, `./portable_config/watch_later/`, and `./portable_config/uosc_history.json`.
  * **Normal Linux:** Config in `~/.config/mpv/`, state/history in `~/.local/state/mpv/`, cache in `~/.cache/mpv/`.
  * **Normal macOS:** Config/state in `~/.config/mpv/`, shader & translation caches in `~/Library/Caches/io.mpv/`.
* **Embedded Anime fansub styles look different from the original release:**
  Open the Subtitles menu (`T` or `c`) → **🎨 Estilo y Perfiles de Subtítulos** → select **🚫 Off Custom (Estilo Nativo del Video)**.
* **High GPU usage on a laptop or integrated graphics:**
  Open the main menu (`Right-Click`) → **🎨 Perfil de Video** → select **🔋 Bajo Consumo (AMD CAS + Spline36)** or press **`e`** for **⚡ Modo Eco Extremo**.

---

## 📜 Credits & Acknowledgments

* **[MPV Player](https://mpv.io/)** — Core multimedia engine.
* **[uosc](https://github.com/tomasklaen/uosc)** & **[thumbfast](https://github.com/po5/thumbfast)** — Base UI framework and thumbnailing engine, customized with interactive graphic EQ sliders, dynamic island notifications, and A-B loop timeline markers.
* **Shader Authors:** Artoriuz (`ArtCNN`), igv (`FSRCNNX`, `KrigBilateral`, `SSimSuperRes`, `SSimDownscaler`), bloc97 (`Anime4K`), AMD (`FidelityFX CAS`).
