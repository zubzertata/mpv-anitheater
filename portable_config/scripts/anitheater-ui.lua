-- [[
--    anitheater-ui.lua - Decoupled UI, Menus, History & Diagnostics for mpv-anitheater
--    Communicates with uosc strictly through script-message-to / user-data APIs.
-- ]]

local mp = require 'mp'
local utils = require 'mp.utils'

-- ── Helpers ───────────────────────────────────────────────────────────────────
local function copy_table(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function get_user_data(prop, default)
    local val = mp.get_property_native(prop)
    if val == nil then return default end
    if type(val) == "string" then
        val = val:gsub('^"', ''):gsub('"$', '')
    end
    return val
end

local function notify(text, duration)
    mp.commandv("script-message-to", "uosc", "dynamic-island-message", text, tostring(duration or 2))
end

local function is_menu_open(menu_type)
    local cur = mp.get_property_native("user-data/uosc/menu/type")
    if not menu_type then return cur ~= nil and cur ~= "" end
    return cur == menu_type
end

local function send_menu(data, update_only)
    local json = utils.format_json(data)
    if not json then return end
    if update_only then
        mp.commandv("script-message-to", "uosc", "update-menu", json)
    else
        mp.commandv("script-message-to", "uosc", "open-menu", json)
    end
end

local function ensure_dir(dir)
    if not dir or dir == "" then return end
    local info = utils.file_info(dir)
    if not info or not info.is_dir then
        local is_win = package.config:sub(1, 1) == "\\"
        if is_win then
            local clean_dir = (dir:gsub("/", "\\"))
            mp.command_native({
                name = "subprocess", playback_only = false,
                args = {"cmd.exe", "/c", "mkdir", clean_dir},
                capture_stdout = true, capture_stderr = true
            })
        else
            mp.command_native({
                name = "subprocess", playback_only = false,
                args = {"mkdir", "-p", dir},
                capture_stdout = true, capture_stderr = true
            })
        end
    end
end

-- ── Enhanced Watch History Engine (~~state/uosc_history.json) ─────────────────
local function resolve_state_dir()
    local env_dir = os.getenv("MPV_ANITHEATER_STATE_DIR")
    if env_dir and env_dir ~= "" then return env_dir end
    local st_dir = mp.command_native({"expand-path", "~~state/"})
    if st_dir and st_dir ~= "" then return st_dir end
    return mp.command_native({"expand-path", "~~/"})
end

local function resolve_cache_dir()
    local env_dir = os.getenv("MPV_ANITHEATER_CACHE_DIR")
    if env_dir and env_dir ~= "" then return env_dir end
    local c_dir = mp.command_native({"expand-path", "~~cache/"})
    if c_dir and c_dir ~= "" then return c_dir end
    return mp.command_native({"expand-path", "~~/cache"})
end

local state_dir = resolve_state_dir()
local history_file = utils.join_path(state_dir, "uosc_history.json")
local legacy_history_file = mp.command_native({"expand-path", "~~/uosc_history.json"})
local watch_history = {}
local active_video = { path = nil, title = nil, percent = 0 }

local function load_watch_history()
    local f = io.open(history_file, "r")
    if not f and legacy_history_file and legacy_history_file ~= "" and legacy_history_file ~= history_file then
        f = io.open(legacy_history_file, "r")
    end
    if f then
        local content = f:read("*all")
        f:close()
        if content and content ~= "" then
            local parsed = utils.parse_json(content)
            if type(parsed) == "table" then
                watch_history = parsed
            end
        end
    end
end

local function save_watch_history()
    if type(watch_history) == "table" then
        while #watch_history > 50 do
            table.remove(watch_history)
        end
    end
    ensure_dir(state_dir)
    local f = io.open(history_file, "w")
    if f then
        local json = utils.format_json(watch_history)
        if json then f:write(json) end
        f:close()
    end
end

local function format_relative_time(ts)
    if type(ts) ~= "number" or ts <= 0 then return nil end
    local diff = math.max(0, os.time() - ts)
    if diff < 60 then return "Ahora" end
    if diff < 3600 then return string.format("Hace %dm", math.floor(diff / 60)) end
    if diff < 86400 then return string.format("Hace %dh", math.floor(diff / 3600)) end
    local days = math.floor(diff / 86400)
    if days == 1 then return "Ayer" end
    return string.format("Hace %dd", days)
end

local function is_local_missing(path)
    if not path or path == "" then return true end
    if path:match("^%a[%w.+-]-://") then return false end
    local info = utils.file_info(path)
    return info == nil
end

load_watch_history()

mp.register_event("file-loaded", function()
    active_video.path = mp.get_property("path")
    active_video.title = mp.get_property("media-title")
    if not active_video.title or active_video.title == "" then
        active_video.title = (active_video.path or ""):match("([^/\\]+)$") or active_video.path or "Unknown"
    end
    active_video.percent = 0
end)

mp.observe_property("percent-pos", "number", function(_, percent)
    if percent then active_video.percent = math.floor(percent) end
end)

mp.register_event("end-file", function(event)
    local is_url = active_video.path and active_video.path:match("^%a[%w.+-]-://")
    if active_video.path and not is_url then
        local final_percent = active_video.percent or 0
        if event.reason == "eof" then final_percent = 100 end
        if final_percent > 1 or event.reason == "eof" then
            for i, entry in ipairs(watch_history) do
                if entry.path == active_video.path then
                    table.remove(watch_history, i)
                    break
                end
            end
            table.insert(watch_history, 1, {
                path = active_video.path,
                title = active_video.title,
                percent = final_percent,
                timestamp = os.time(),
            })
            save_watch_history()
        end
    end
    active_video.path = nil
end)

local function open_history_menu(update_only)
    local items = {}

    if #watch_history > 0 then
        local latest = watch_history[1]
        if latest and latest.path and not is_local_missing(latest.path) then
            table.insert(items, {
                title = "▶️ Continuar último video",
                hint = latest.title or "",
                value = {"loadfile", latest.path},
            })
        end
        table.insert(items, {
            title = "🧹 Limpiar archivos inexistentes",
            hint = "Eliminar entradas rotas",
            value = "script-message anitheater-history-prune-missing",
            keep_open = true,
        })
        table.insert(items, {
            title = "🗑️ Vaciar historial",
            hint = tostring(#watch_history) .. " entradas",
            value = "script-message anitheater-history-clear",
            keep_open = true,
            separator = true,
        })
    end

    local bar_length = 10
    for _, entry in ipairs(watch_history) do
        local pct = tonumber(entry.percent) or 0
        local is_watched = pct >= 95
        local missing = is_local_missing(entry.path)
        local filled = math.min(bar_length, math.max(0, math.floor((pct / 100) * bar_length + 0.5)))
        local progress_bar = string.rep("■", filled) .. string.rep("□", bar_length - filled)
        local age = format_relative_time(entry.timestamp)
        local hint_parts = {}
        if missing then
            table.insert(hint_parts, "[No encontrado]")
        elseif is_watched then
            table.insert(hint_parts, "Visto")
        else
            table.insert(hint_parts, string.format("%s %d%%", progress_bar, pct))
        end
        if age then table.insert(hint_parts, age) end

        table.insert(items, {
            title = (missing and "⚠️ " or "") .. tostring(entry.title or entry.path or "Sin título"),
            hint = table.concat(hint_parts, " · "),
            icon = missing and "error_outline" or (is_watched and "check_circle" or "schedule"),
            value = missing and "ignore" or {"loadfile", entry.path},
            muted = (is_watched or missing),
        })
    end

    if #watch_history == 0 then
        table.insert(items, {
            title = "El historial de reproducción está vacío",
            value = "ignore",
            bold = true,
            icon = "info",
            muted = true,
        })
    end

    send_menu({
        type = "history",
        title = "🕘 Historial de Reproducción",
        items = items,
        search_style = "palette",
    }, update_only)
end

mp.register_script_message("anitheater-open-history", function()
    open_history_menu(false)
end)

mp.register_script_message("anitheater-history-resume-last", function()
    for _, entry in ipairs(watch_history) do
        if entry.path and not is_local_missing(entry.path) then
            mp.commandv("loadfile", entry.path)
            return
        end
    end
    notify("ℹ️ No hay ningún video reciente disponible", 3)
end)

mp.register_script_message("anitheater-history-prune-missing", function()
    local kept = {}
    local removed = 0
    for _, entry in ipairs(watch_history) do
        if is_local_missing(entry.path) then
            removed = removed + 1
        else
            table.insert(kept, entry)
        end
    end
    watch_history = kept
    save_watch_history()
    notify("🧹 Entradas inexistentes eliminadas: " .. tostring(removed), 3)
    if is_menu_open("history") then open_history_menu(true) end
end)

mp.register_script_message("anitheater-history-clear", function()
    watch_history = {}
    save_watch_history()
    notify("🗑️ Historial vaciado", 2)
    if is_menu_open("history") then open_history_menu(true) end
end)

-- ── Modular Controls Bar & Mutual Exclusion ───────────────────────────────────
local default_bar_controls = {
    subtitles    = true,
    audio        = true,
    volume_boost = true,
    equalizer    = false,
    ambient_crop = false,
    ab_loop      = false,
    loop         = true,
    shuffle      = true,
    speed        = true,
    screenshot   = true,
    playlist     = true,
    stats        = true,
}

local active_bar_controls = copy_table(default_bar_controls)
local script_opts_dir = mp.command_native({"expand-path", "~~/script-opts"})
local uosc_controls_conf_path = mp.command_native({"expand-path", "~~/script-opts/uosc_controls.conf"})

local function load_bar_controls()
    local f = io.open(uosc_controls_conf_path, "r")
    if not f then return copy_table(default_bar_controls) end
    local settings = copy_table(default_bar_controls)
    for line in f:lines() do
        local key, val = line:match("^([%w_]+)%s*=%s*(%w+)")
        if key and val and settings[key] ~= nil then
            settings[key] = (val == "yes" or val == "true")
        end
    end
    f:close()
    return settings
end

local function save_bar_controls(settings)
    ensure_dir(script_opts_dir)
    local f = io.open(uosc_controls_conf_path, "w")
    if f then
        local order = {"subtitles", "audio", "volume_boost", "equalizer", "ambient_crop", "ab_loop", "loop", "shuffle", "speed", "screenshot", "playlist", "stats"}
        for _, k in ipairs(order) do
            f:write(k .. "=" .. (settings[k] and "yes" or "no") .. "\n")
        end
        f:close()
    end
end

local function build_controls_string(cfg)
    local left_items = {"menu"}
    if cfg.subtitles then table.insert(left_items, "command:subtitles:script-message open-subtitles-menu?Subtítulos y Traducción") end
    if cfg.audio then table.insert(left_items, "command:graphic_eq:script-binding uosc/audio#audio>1?Pistas de Audio") end
    if cfg.volume_boost then table.insert(left_items, "button:volume_boost?Amplificador de Volumen (Boost)") end
    if cfg.equalizer then table.insert(left_items, "command:tune:script-message open-equalizer-menu?Ecualizador de Audio") end
    if cfg.ambient_crop then table.insert(left_items, "button:ambient_crop?Modo Ambient Crop") end
    if cfg.ab_loop then table.insert(left_items, "button:ab_loop?Loop A-B de Segmento") end
    if cfg.loop then table.insert(left_items, "cycle:repeat_one:loop-file:no/inf!?Repetir Archivo") end
    if cfg.shuffle then table.insert(left_items, "toggle:shuffle:shuffle?Mezclar Lista") end

    local center_items = {
        "space",
        "<has_chapter>command:fast_rewind:add chapter -1?Capítulo Anterior",
        "prev",
        "play-pause",
        "next",
        "<has_chapter>command:fast_forward:add chapter 1?Siguiente Capítulo",
        "space"
    }

    local right_items = {}
    if cfg.speed then table.insert(right_items, "command:speed:script-message toggle-speed-popover?Ajustar Velocidad") end
    if cfg.screenshot then table.insert(right_items, "command:photo_camera:async screenshot?Captura de Pantalla") end
    if cfg.playlist then table.insert(right_items, "playlist") end
    if cfg.stats then table.insert(right_items, "command:info:script-binding stats/display-stats-toggle?Estadísticas e Información") end
    table.insert(right_items, "fullscreen")

    local all_items = {}
    for _, it in ipairs(left_items) do table.insert(all_items, it) end
    for _, it in ipairs(center_items) do table.insert(all_items, it) end
    for _, it in ipairs(right_items) do table.insert(all_items, it) end
    return table.concat(all_items, ",")
end

local function push_controls_to_uosc(cfg)
    active_bar_controls = cfg
    mp.commandv("script-message-to", "uosc", "set-uosc-controls", build_controls_string(cfg))
end

active_bar_controls = load_bar_controls()
push_controls_to_uosc(active_bar_controls)
mp.add_timeout(0.15, function() push_controls_to_uosc(active_bar_controls) end)
mp.register_script_message("uosc-version", function()
    push_controls_to_uosc(active_bar_controls)
end)

-- ── Submenu Builders ──────────────────────────────────────────────────────────
local function build_spatial_audio_submenu_items(cur_audio_mode)
    local profiles = {
        {id = "normal",      name = "🔊 Estándar (Directo)",                hint = "Audio original sin filtros espaciales"},
        {id = "dolby_atmos", name = "🎬 Dolby Atmos / Surround Virtual",    hint = "Cine 3D (120°) + Subgraves LFE + Diálogos"},
        {id = "dolby_voice", name = "🗣️ Dolby Voice (Claridad Vocal 3D)",   hint = "Realce de canal central + Envolvente suave"},
        {id = "dts_x",       name = "🌐 DTS:X / Neural:X Espacial",         hint = "Escena 3D amplia (Haas) + TruBass + Detalle"},
        {id = "spatial",     name = "🎧 Binaural Pro (Audífonos / BS2B)",   hint = "Crossfeed acústico natural sin fatiga"},
        {id = "music_wide",  name = "🎵 Estéreo Expandido (Música / Live)", hint = "Ampliación de fase + Nitidez Crystalizer"},
        {id = "night",       name = "🌙 Modo Nocturno (DRC Inteligente)",   hint = "Nivela explosiones y susurros"},
        {id = "passthrough", name = "🔌 Passthrough HDMI / Óptico",         hint = "Bitstream puro Dolby/DTS a receptor externo"},
    }
    local sub_items = {}
    for _, p in ipairs(profiles) do
        local is_act = (cur_audio_mode == p.id)
        table.insert(sub_items, {
            title = (is_act and "● " or "○ ") .. p.name,
            hint = p.hint,
            active = is_act,
            value = "script-message set-audio-mode " .. p.id,
            keep_open = true
        })
    end
    return sub_items
end

local function build_audio_channels_submenu_items(cur_channels)
    local modes = {
        {id = "auto-safe", name = "🔄 Automático (Nativo)",            hint = "Se adapta al hardware conectado"},
        {id = "mono",      name = "🔈 Mono (1.0 - Canal Único)",       hint = "Mezcla todos los canales en uno"},
        {id = "stereo",    name = "🔉 Estéreo (2.0 - Izq / Der)",      hint = "Configuración clásica para audífonos y 2.0"},
        {id = "2.1",       name = "🔊 Estéreo 2.1 (Con Subwoofer)",    hint = "Frontales Izq/Der + Subgraves LFE"},
        {id = "4.0",       name = "🎛️ Cuadrafónico (4.0)",              hint = "Frontales + Traseros envolventes"},
        {id = "5.1",       name = "🎥 Surround 5.1 (Cine en Casa)",    hint = "6 canales (Frontales, Central, LFE, Traseros)"},
        {id = "7.1",       name = "🏛️ Surround 7.1 (Cine Completo)",   hint = "8 canales (Frontales, Central, LFE, Lat, Tras)"},
    }
    local sub_items = {}
    for _, m in ipairs(modes) do
        local is_act = (cur_channels == m.id)
        table.insert(sub_items, {
            title = (is_act and "● " or "○ ") .. m.name,
            hint = m.hint,
            active = is_act,
            value = "script-message set-audio-channels " .. m.id,
            keep_open = true
        })
    end
    return sub_items
end

local function build_volume_boost_submenu_items(cur_boost)
    local modes = {
        {id = "off",    name = "🔇 Desactivado (0 dB)",             hint = "Volumen natural sin ganancia adicional"},
        {id = "soft",   name = "📢 Suave (+4 dB)",                  hint = "Realce ligero con limitador anti-clipping"},
        {id = "medium", name = "🔊 Medio (+8 dB)",                  hint = "Nivel cine / equiparable a Modo Noche"},
        {id = "high",   name = "🚀 Fuerte (+12 dB)",                hint = "Gran potencia para pistas muy silenciosas"},
        {id = "auto",   name = "🌙 Auto DRC (Nivelador Continuo)",  hint = "Misma nivelación potente del Modo Noche en cualquier modo"},
    }
    local sub_items = {}
    for _, m in ipairs(modes) do
        local is_act = (cur_boost == m.id)
        table.insert(sub_items, {
            title = (is_act and "● " or "○ ") .. m.name,
            hint = m.hint,
            active = is_act,
            value = "script-message set-volume-boost " .. m.id,
            keep_open = true
        })
    end
    return sub_items
end

local function build_video_profiles_submenu_items(cur_video_mode)
    local profiles = {
        {id = "auto",        name = "✨ Automático (Adaptativo)",           hint = "Detecta Anime, Series/K-Drama o Cine"},
        {id = "low_power",   name = "🔋 Bajo Consumo (AMD CAS + Spline36)", hint = "Nitidez adaptativa ligera ideal para laptops"},
        {id = "balanced",    name = "⚖️ Intermedio / Equilibrado",          hint = "SSimSuperRes (si escala) + KrigBilateral"},
        {id = "series",      name = "📺 Series, K-Drama & TV",              hint = "Anti-Banding + KrigBilateral + AMD CAS"},
        {id = "anime_light", name = "🌸 Anime Ligero (Fast Restore)",       hint = "Restauración de trazos ligera"},
        {id = "anime",       name = "🔥 Anime Ultra (ArtCNN C4F32)",        hint = "ArtCNN solo si escala + Adaptive + Deband"},
        {id = "fidelity",    name = "🎬 Cine & Películas Ultra (FSRCNNX)",  hint = "FSRCNNX solo si escala + Krig + SSim"},
        {id = "clean",       name = "💎 Estándar Limpio (Spline64 Puro)",   hint = "Escalado clásico sin shaders"},
        {id = "eco",         name = "⚡ Modo Eco Extremo (Ahorro Batería)", hint = "Bilinear puro sin post-procesado"},
    }
    local sub_items = {}
    for _, p in ipairs(profiles) do
        local is_act = (cur_video_mode == p.id)
        table.insert(sub_items, {
            title = (is_act and "● " or "○ ") .. p.name,
            hint = p.hint,
            active = is_act,
            value = "script-message set-video-mode " .. p.id,
            keep_open = true
        })
    end
    return sub_items
end

local function build_image_and_display_submenu_items()
    local smooth = (get_user_data("user-data/controller/smooth-motion", "no") == "yes")
    local hdr = (get_user_data("user-data/controller/hdr-passthrough", "no") == "yes")
    local br = math.floor((mp.get_property_number("brightness", 0) or 0) + 0.5)
    local ct = math.floor((mp.get_property_number("contrast", 0) or 0) + 0.5)
    local sa = math.floor((mp.get_property_number("saturation", 0) or 0) + 0.5)
    local ga = math.floor((mp.get_property_number("gamma", 0) or 0) + 0.5)
    local rot = mp.get_property_number("video-rotate", 0) or 0
    local zm = mp.get_property_number("video-zoom", 0) or 0

    return {
        {
            title = (smooth and "● " or "○ ") .. "🎞️ Smooth Motion (Interpolación 24fps)",
            hint = smooth and "ACTIVADO (display-resample + oversample)" or "DESACTIVADO",
            active = smooth,
            value = "script-message toggle-smooth-motion",
            keep_open = true,
        },
        {
            title = (hdr and "● " or "○ ") .. "🌈 HDR Passthrough Nativo",
            hint = hdr and "ACTIVADO (target-colorspace-hint)" or "DESACTIVADO (Tone-mapping spline)",
            active = hdr,
            value = "script-message toggle-hdr-passthrough",
            keep_open = true,
            separator = true,
        },
        {title = string.format("☀️ Brillo: %+d  (+5)", br), value = "script-message adjust-image-prop brightness 5", keep_open = true},
        {title = string.format("☀️ Brillo: %+d  (-5)", br), value = "script-message adjust-image-prop brightness -5", keep_open = true},
        {title = string.format("◐ Contraste: %+d  (+5)", ct), value = "script-message adjust-image-prop contrast 5", keep_open = true},
        {title = string.format("◐ Contraste: %+d  (-5)", ct), value = "script-message adjust-image-prop contrast -5", keep_open = true},
        {title = string.format("🎨 Saturación: %+d  (+5)", sa), value = "script-message adjust-image-prop saturation 5", keep_open = true},
        {title = string.format("🎨 Saturación: %+d  (-5)", sa), value = "script-message adjust-image-prop saturation -5", keep_open = true},
        {title = string.format("📈 Gamma: %+d  (+5)", ga), value = "script-message adjust-image-prop gamma 5", keep_open = true},
        {title = string.format("📈 Gamma: %+d  (-5)", ga), value = "script-message adjust-image-prop gamma -5", keep_open = true, separator = true},
        {title = string.format("🔄 Rotar 90° (Actual: %d°)", rot), value = "script-message rotate-video", keep_open = true},
        {title = string.format("🔍 Zoom +0.10 (Actual: %+.2f)", zm), value = "script-message adjust-video-zoom 0.1", keep_open = true},
        {title = string.format("🔍 Zoom -0.10 (Actual: %+.2f)", zm), value = "script-message adjust-video-zoom -0.1", keep_open = true, separator = true},
        {title = "↺ Restablecer imagen, rotación y zoom", value = "script-message reset-image-props", keep_open = true},
    }
end

local function build_skip_intro_submenu_items(cur_skip_mode)
    local auto_next_ed = (get_user_data("user-data/skip-intro/auto-next-ed", "yes") == "yes")
    local aniskip = (get_user_data("user-data/skip-intro/aniskip", "no") == "yes")
    local modes = {
        {id = "manual",   name = "🖐️ Manual (Mostrar aviso ENTER)",        hint = "Muestra aviso cuando detecta Opening/Ending"},
        {id = "auto_all", name = "⚡ Automático (Saltar Opening y Ending)", hint = "Salta automáticamente Intro y Créditos"},
        {id = "auto_op",  name = "⏭️ Automático (Solo Opening)",           hint = "Salta Opening automáticamente; Ending manual"},
        {id = "off",      name = "🚫 Desactivado",                         hint = "No detectar ni saltar capítulos"},
    }
    local sub_items = {}
    for _, m in ipairs(modes) do
        local is_act = (cur_skip_mode == m.id)
        table.insert(sub_items, {
            title = (is_act and "● " or "○ ") .. m.name,
            hint = m.hint,
            active = is_act,
            value = "script-message set-skip-intro-mode " .. m.id,
            keep_open = true
        })
    end
    sub_items[#sub_items].separator = true
    table.insert(sub_items, {
        title = (auto_next_ed and "● " or "○ ") .. "⏭️ Siguiente episodio tras ED final",
        hint = auto_next_ed and "ACTIVADO" or "DESACTIVADO",
        active = auto_next_ed,
        value = "script-message toggle-skip-auto-next-ed",
        keep_open = true
    })
    table.insert(sub_items, {
        title = (aniskip and "● " or "○ ") .. "🌐 Usar AniSkip si faltan capítulos",
        hint = aniskip and "ACTIVADO (API pública + caché)" or "DESACTIVADO",
        active = aniskip,
        value = "script-message toggle-aniskip",
        keep_open = true
    })
    table.insert(sub_items, {
        title = "⏩ Salto rápido fijo (+85s)",
        hint = "Atajo: Shift + Enter",
        value = "script-message skip-fixed-intro",
    })
    return sub_items
end

-- ── Controls Customizer Menu ──────────────────────────────────────────────────
local function create_controls_customizer_items()
    local definitions = {
        {id = "subtitles",    label = "💬 Subtítulos & Traducción"},
        {id = "audio",        label = "🎧 Pistas de audio"},
        {id = "volume_boost", label = "📢 Amplificador de Volumen (Boost)"},
        {id = "equalizer",    label = "🎚️ Ecualizador de audio"},
        {id = "ambient_crop", label = "🖼️ Modo Ambient Crop"},
        {id = "ab_loop",      label = "🔁 Loop A-B de Segmento"},
        {id = "loop",         label = "🔁 Repetir archivo"},
        {id = "shuffle",      label = "🔀 Mezclar lista"},
        {id = "speed",        label = "⏱️ Ajustar velocidad"},
        {id = "screenshot",   label = "📸 Captura de pantalla"},
        {id = "playlist",     label = "📜 Lista de reproducción"},
        {id = "stats",        label = "📊 Información y estadísticas"},
    }
    local items = {
        {
            title = "🛠️ Personalizar barra de controles",
            hint = "Exclusión mutua: Si está en barra, desaparece del menú",
            muted = true,
            selectable = false
        }
    }
    for _, def in ipairs(definitions) do
        local is_on_bar = (active_bar_controls[def.id] == true)
        table.insert(items, {
            title = (is_on_bar and "● " or "○ ") .. def.label,
            hint = is_on_bar and "Visible en barra (Oculto en menú)" or "Oculto en barra (Visible en menú)",
            active = is_on_bar,
            value = "script-message toggle-bar-control " .. def.id,
            keep_open = true
        })
    end
    table.insert(items, {
        title = "↺ Restablecer barra por defecto",
        hint = "Configuración inicial",
        value = "script-message reset-bar-controls",
        keep_open = true,
        separator = true
    })
    return items
end

local refresh_master_menu = nil

mp.register_script_message("open-controls-customizer", function()
    send_menu({
        type = "controls_customizer",
        title = "🛠️ Personalizar barra de controles",
        items = create_controls_customizer_items()
    }, false)
end)

mp.register_script_message("toggle-bar-control", function(key)
    if key and active_bar_controls[key] ~= nil then
        active_bar_controls[key] = not active_bar_controls[key]
        save_bar_controls(active_bar_controls)
        push_controls_to_uosc(active_bar_controls)
        if is_menu_open("controls_customizer") then
            send_menu({type = "controls_customizer", title = "🛠️ Personalizar barra de controles", items = create_controls_customizer_items()}, true)
        end
        if refresh_master_menu then refresh_master_menu() end
        notify("Barra: " .. key:upper() .. " -> " .. (active_bar_controls[key] and "VISIBLE EN BARRA" or "OCULTO DE BARRA (EN MENÚ)"))
    end
end)

mp.register_script_message("reset-bar-controls", function()
    active_bar_controls = copy_table(default_bar_controls)
    save_bar_controls(active_bar_controls)
    push_controls_to_uosc(active_bar_controls)
    if is_menu_open("controls_customizer") then
        send_menu({type = "controls_customizer", title = "🛠️ Personalizar barra de controles", items = create_controls_customizer_items()}, true)
    end
    if refresh_master_menu then refresh_master_menu() end
    notify("Barra de controles restablecida")
end)

-- ── Language Priority Configurator (alang / slang) ────────────────────────────
local lang_priority_catalog = {
    {group = "es,spa,es-419,es-ES,lat", primary = "es", label = "Español (es, spa, lat, es-419)"},
    {group = "ja,jpn",                  primary = "ja", label = "Japonés (ja, jpn)"},
    {group = "en,eng",                  primary = "en", label = "Inglés (en, eng)"},
    {group = "ko,kor",                  primary = "ko", label = "Coreano (ko, kor)"},
    {group = "zh,chi,zho,chs,cht",      primary = "zh", label = "Chino (zh, chi, zho)"},
    {group = "fr,fre,fra",              primary = "fr", label = "Francés (fr, fre, fra)"},
    {group = "pt,por,pt-BR,pt-PT",      primary = "pt", label = "Portugués (pt, por, pt-BR)"},
    {group = "de,ger,deu",              primary = "de", label = "Alemán (de, ger, deu)"},
    {group = "it,ita",                  primary = "it", label = "Italiano (it, ita)"},
    {group = "ru,rus",                  primary = "ru", label = "Ruso (ru, rus)"},
}

local function get_token_rank_in_csv(csv_str, primary_code)
    local rank = 0
    local seen_groups = {}
    for token in (csv_str or ""):gmatch("[^,%s]+") do
        local t_low = token:lower()
        for _, entry in ipairs(lang_priority_catalog) do
            for g_tok in entry.group:gmatch("[^,%s]+") do
                if g_tok:lower() == t_low and not seen_groups[entry.primary] then
                    rank = rank + 1
                    seen_groups[entry.primary] = rank
                end
            end
        end
    end
    return seen_groups[primary_code]
end

local function create_lang_prefs_items()
    local alang_str = get_user_data("user-data/controller/alang-pref", mp.get_property("alang", ""))
    local slang_str = get_user_data("user-data/controller/slang-pref", mp.get_property("slang", ""))

    local alang_items = {
        {title = "Cola actual: " .. (alang_str ~= "" and alang_str or "(Vacía)"), hint = "Orden de llegada / prioridad", muted = true, selectable = false},
        {title = "⌨️ Escribir códigos manualmente (Texto libre)...", hint = "Ej: ja,jpn,es,spa,en", value = "script-message open-alang-input", separator = true},
        {title = "── Presets Rápidos de Audio ──────────────────", muted = true, selectable = false},
        {title = "⚡ Anime / Japonés → Español → Inglés", hint = "ja,jpn,es,spa,en,eng", value = "script-message set-alang-pref ja,jpn,es,spa,en,eng", keep_open = true},
        {title = "⚡ K-Drama / Coreano → Español → Inglés", hint = "ko,kor,es,spa,en,eng", value = "script-message set-alang-pref ko,kor,es,spa,en,eng", keep_open = true},
        {title = "⚡ Español → Inglés → Japonés", hint = "es,spa,es-419,en,eng,ja,jpn", value = "script-message set-alang-pref es,spa,es-419,en,eng,ja,jpn", keep_open = true},
        {title = "⚡ Inglés Original → Español", hint = "en,eng,es,spa", value = "script-message set-alang-pref en,eng,es,spa", keep_open = true, separator = true},
        {title = "── Armar Cola por Orden de Clic ──────────────", hint = "Clic para añadir al final o quitar", muted = true, selectable = false},
    }
    for _, entry in ipairs(lang_priority_catalog) do
        local rank = get_token_rank_in_csv(alang_str, entry.primary)
        local is_in = (rank ~= nil)
        table.insert(alang_items, {
            title = (is_in and string.format("● [#%d] ", rank) or "○ [ + ] ") .. entry.label,
            hint = is_in and ("Prioridad #" .. rank .. " (Clic para quitar)") or "Clic para encolar",
            active = is_in,
            value = "script-message toggle-alang-item " .. entry.group,
            keep_open = true
        })
    end
    table.insert(alang_items, {title = "🗑️ Vaciar cola de audio", hint = "Reiniciar para armar desde #1", value = "script-message clear-alang-pref", keep_open = true, separator = true})

    local slang_items = {
        {title = "Cola actual: " .. (slang_str ~= "" and slang_str or "(Vacía)"), hint = "Orden de llegada / prioridad", muted = true, selectable = false},
        {title = "⌨️ Escribir códigos manualmente (Texto libre)...", hint = "Ej: es,spa,es-419,en,eng", value = "script-message open-slang-input", separator = true},
        {title = "── Presets Rápidos de Subtítulos ─────────────", muted = true, selectable = false},
        {title = "⚡ Español (Todos) → Inglés", hint = "es,spa,es-419,es-ES,lat,en,eng", value = "script-message set-slang-pref es,spa,es-419,es-ES,lat,en,eng", keep_open = true},
        {title = "⚡ Inglés → Español", hint = "en,eng,es,spa,es-419", value = "script-message set-slang-pref en,eng,es,spa,es-419", keep_open = true},
        {title = "⚡ Español → Japonés → Inglés", hint = "es,spa,ja,jpn,en,eng", value = "script-message set-slang-pref es,spa,ja,jpn,en,eng", keep_open = true, separator = true},
        {title = "── Armar Cola por Orden de Clic ──────────────", hint = "Clic para añadir al final o quitar", muted = true, selectable = false},
    }
    for _, entry in ipairs(lang_priority_catalog) do
        local rank = get_token_rank_in_csv(slang_str, entry.primary)
        local is_in = (rank ~= nil)
        table.insert(slang_items, {
            title = (is_in and string.format("● [#%d] ", rank) or "○ [ + ] ") .. entry.label,
            hint = is_in and ("Prioridad #" .. rank .. " (Clic para quitar)") or "Clic para encolar",
            active = is_in,
            value = "script-message toggle-slang-item " .. entry.group,
            keep_open = true
        })
    end
    table.insert(slang_items, {title = "🗑️ Vaciar cola de subtítulos", hint = "Reiniciar para armar desde #1", value = "script-message clear-slang-pref", keep_open = true, separator = true})

    return {
        {title = "🌐 Preferencias de Idioma por Orden de Llegada", hint = "Se guarda automáticamente sin editar archivos", muted = true, selectable = false, separator = true},
        {id = "alang_priority_submenu", title = "🎧 Prioridad de Audio (alang)", hint = alang_str ~= "" and alang_str or "Sin definir", items = alang_items},
        {id = "slang_priority_submenu", title = "💬 Prioridad de Subtítulos (slang)", hint = slang_str ~= "" and slang_str or "Sin definir", items = slang_items},
    }
end

local function refresh_lang_prefs_menu()
    if is_menu_open("lang_prefs_menu") then
        send_menu({type = "lang_prefs_menu", title = "🌐 Idiomas Preferidos (Audio & Subtítulos)", items = create_lang_prefs_items()}, true)
    elseif is_menu_open("alang_input_menu") or is_menu_open("slang_input_menu") then
        send_menu({type = "lang_prefs_menu", title = "🌐 Idiomas Preferidos (Audio & Subtítulos)", items = create_lang_prefs_items()}, false)
    end
end

mp.register_script_message("open-lang-prefs-menu", function()
    send_menu({
        type = "lang_prefs_menu",
        title = "🌐 Idiomas Preferidos (Audio & Subtítulos)",
        items = create_lang_prefs_items()
    }, is_menu_open("lang_prefs_menu"))
end)

mp.register_script_message("open-alang-input", function()
    local cur = get_user_data("user-data/controller/alang-pref", mp.get_property("alang", ""))
    send_menu({
        type = "alang_input_menu",
        title = "Escribir Cola de Audio (alang)",
        search_style = "palette",
        search_debounce = "submit",
        on_search = "script-message set-alang-pref",
        items = {
            {title = "⌨️ Escribe los códigos separados por coma y pulsa ENTER", hint = "Actual: " .. (cur ~= "" and cur or "Vacío"), muted = true, selectable = false, separator = true},
            {title = "Ejemplo 1: ja,jpn,es,spa,en,eng", value = "script-message set-alang-pref ja,jpn,es,spa,en,eng"},
            {title = "Ejemplo 2: ko,kor,es,spa,en,eng", value = "script-message set-alang-pref ko,kor,es,spa,en,eng"},
            {title = "Ejemplo 3: es,spa,es-419,en,eng", value = "script-message set-alang-pref es,spa,es-419,en,eng"},
            {title = "↩ Volver a Preferencias de Idioma", value = "script-message open-lang-prefs-menu", separator = true},
        }
    }, false)
end)

mp.register_script_message("open-slang-input", function()
    local cur = get_user_data("user-data/controller/slang-pref", mp.get_property("slang", ""))
    send_menu({
        type = "slang_input_menu",
        title = "Escribir Cola de Subtítulos (slang)",
        search_style = "palette",
        search_debounce = "submit",
        on_search = "script-message set-slang-pref",
        items = {
            {title = "⌨️ Escribe los códigos separados por coma y pulsa ENTER", hint = "Actual: " .. (cur ~= "" and cur or "Vacío"), muted = true, selectable = false, separator = true},
            {title = "Ejemplo 1: es,spa,es-419,es-ES,lat,en,eng", value = "script-message set-slang-pref es,spa,es-419,es-ES,lat,en,eng"},
            {title = "Ejemplo 2: en,eng,es,spa", value = "script-message set-slang-pref en,eng,es,spa"},
            {title = "Ejemplo 3: es,spa,ja,jpn,en,eng", value = "script-message set-slang-pref es,spa,ja,jpn,en,eng"},
            {title = "↩ Volver a Preferencias de Idioma", value = "script-message open-lang-prefs-menu", separator = true},
        }
    }, false)
end)

-- ── Interactive Audio Equalizer Menu ──────────────────────────────────────────
local function build_eq_fader(gain)
    gain = math.max(-12, math.min(12, gain or 0))
    if gain == 0 then return "─────●─────" end
    local slots = {"─", "─", "─", "─", "─", "│", "─", "─", "─", "─", "─"}
    if gain > 0 then
        slots[6 + math.min(5, math.max(1, math.floor(gain / 12 * 5 + 0.5)))] = "●"
    else
        slots[6 - math.min(5, math.max(1, math.floor(math.abs(gain) / 12 * 5 + 0.5)))] = "●"
    end
    return table.concat(slots)
end

local function create_equalizer_items()
    local cur_profile = get_user_data("user-data/controller/eq-profile", "off")
    local cur_label = get_user_data("user-data/controller/eq-label", "Plano (Desactivado)")
    local audio_mode = get_user_data("user-data/controller/audio-mode", "normal")
    local audio_label = get_user_data("user-data/controller/audio-label", "Estándar (Directo)")
    local audio_channels = get_user_data("user-data/controller/audio-channels", "auto-safe")
    local audio_channels_label = get_user_data("user-data/controller/audio-channels-label", "Automático (Nativo)")
    local volume_boost = get_user_data("user-data/controller/volume-boost", "off")
    local volume_boost_label = get_user_data("user-data/controller/volume-boost-label", "Desactivado (0 dB)")
    local audio_delay = mp.get_property_number("audio-delay", 0) or 0
    local audio_delay_str = string.format("%s%.2fs", audio_delay > 0.001 and "+" or "", audio_delay)

    local items = {
        {id = "eq_spatial_submenu", title = "🎧 Sonido Espacial (Dolby / DTS)", hint = audio_label, items = build_spatial_audio_submenu_items(audio_mode)},
        {id = "eq_channels_submenu", title = "🔈 Modo de Canales (Mono / 2.0 / 5.1 / 7.1)", hint = audio_channels_label, items = build_audio_channels_submenu_items(audio_channels)},
        {id = "eq_volume_boost_submenu", title = "📢 Amplificador de Volumen (Boost)", hint = volume_boost_label, items = build_volume_boost_submenu_items(volume_boost)},
        {
            id = "eq_audio_delay_submenu",
            title = "⏱️ Sincronización de Audio (Delay)",
            hint = math.abs(audio_delay) < 0.005 and "0.00s (Exacto)" or audio_delay_str,
            separator = true,
            items = {
                {title = "Desfase actual de audio: " .. audio_delay_str, hint = "Positivo = retrasa el audio", muted = true, selectable = false},
                {title = "⏩ +0.50s (Retrasar medio segundo)", value = "script-message add-audio-delay 0.50", keep_open = true},
                {title = "▶️ +0.10s (Ajuste fino adelante)", value = "script-message add-audio-delay 0.10", keep_open = true},
                {title = "⏹️  0.00s (Restablecer sincronía)", value = "script-message reset-audio-delay", keep_open = true, active = math.abs(audio_delay) < 0.005},
                {title = "◀️ -0.10s (Ajuste fino atrás)", value = "script-message add-audio-delay -0.10", keep_open = true},
                {title = "⏪ -0.50s (Adelantar medio segundo)", value = "script-message add-audio-delay -0.50", keep_open = true},
            }
        },
        {title = "🎚️ Ecualizador de Audio", hint = "Perfil actual: " .. cur_label, muted = true, selectable = false}
    }

    local presets = {
        {id = "off",    name = "Plano (Desactivado)",       hint = "Sin filtros"},
        {id = "vocal",  name = "Claridad Vocal (Diálogos)", hint = "Voces nítidas (+3 a +4 dB en medios)"},
        {id = "cinema", name = "Cine / Inmersivo",          hint = "Graves profundos y agudos abiertos"},
        {id = "bass",   name = "Graves Potentes",           hint = "+6 dB en sub-graves (con anti-clipping)"},
        {id = "anime",  name = "Anime / Brillo Acústico",   hint = "Realce en agudos y voces"},
        {id = "night",  name = "Suavizado Nocturno",        hint = "Anti-estruendos y diálogo suave"},
    }
    for _, p in ipairs(presets) do
        local is_act = (cur_profile == p.id)
        table.insert(items, {
            title = (is_act and "● " or "○ ") .. p.name,
            hint = p.hint,
            active = is_act,
            value = "script-message set-equalizer-profile " .. p.id,
            keep_open = true
        })
    end

    local is_custom = (cur_profile == "custom")
    table.insert(items, {
        title = (is_custom and "● " or "○ ") .. "Personalizado (6 Bandas)",
        hint = is_custom and "Desplegado" or "Seleccionar para ajustar",
        active = is_custom,
        value = "script-message set-equalizer-profile custom",
        keep_open = true,
        separator = true
    })

    if is_custom then
        local bands = {
            {idx = 1, freq = "64 Hz",  name = "64 Hz (Sub-Graves)",       prop = "b64"},
            {idx = 2, freq = "250 Hz", name = "250 Hz (Graves)",         prop = "b250"},
            {idx = 3, freq = "1 kHz",  name = "1 kHz (Voces / Medios)",   prop = "b1000"},
            {idx = 4, freq = "2.5 kHz",name = "2.5 kHz (Presencia)",      prop = "b2500"},
            {idx = 5, freq = "6 kHz",  name = "6 kHz (Agudos)",           prop = "b6000"},
            {idx = 6, freq = "14 kHz", name = "14 kHz (Aire / Apertura)", prop = "b14000"},
        }
        table.insert(items, {title = "── Rack de Faders (±12 dB) ───────────────", hint = "Escala: -12 · 0 · +12", muted = true, selectable = false})
        for _, b in ipairs(bands) do
            local gain = tonumber(get_user_data("user-data/controller/eq-" .. b.prop, 0)) or 0
            local sign = gain > 0 and "+" or ""
            local gain_str = sign .. gain .. " dB"
            table.insert(items, {
                id = "eq_band_" .. b.idx,
                title = b.freq,
                hint = gain_str,
                keep_open = true,
                slider = {min = -12, max = 12, value = gain, step = 1, band_idx = b.idx},
                items = {
                    {title = string.format("Banda: %s", b.name), hint = string.format("%s  [%s]", gain_str, build_eq_fader(gain)), muted = true, selectable = false},
                    {title = "  ▲▲ +3 dB  (Aumento rápido)", value = string.format("script-message set-equalizer-band %d 3", b.idx), keep_open = true},
                    {title = "  ▲  +1 dB  (Paso fino)", value = string.format("script-message set-equalizer-band %d 1", b.idx), keep_open = true},
                    {title = "  ■   0 dB  (Nivel central plano)", value = string.format("script-message set-equalizer-band-exact %d 0", b.idx), keep_open = true},
                    {title = "  ▼  -1 dB  (Paso fino)", value = string.format("script-message set-equalizer-band %d -1", b.idx), keep_open = true},
                    {title = "  ▼▼ -3 dB  (Atenuación rápida)", value = string.format("script-message set-equalizer-band %d -3", b.idx), keep_open = true},
                    {title = "  ▲▲▲ +6 dB (Realce fuerte)", value = string.format("script-message set-equalizer-band-exact %d 6", b.idx), keep_open = true},
                    {title = "  ▼▼▼ -6 dB (Corte fuerte)", value = string.format("script-message set-equalizer-band-exact %d -6", b.idx), keep_open = true},
                }
            })
        end
        table.insert(items, {title = "↺ Restablecer todas las bandas a 0 dB", value = "script-message reset-equalizer-custom", keep_open = true})
    end
    return items
end

local eq_refresh_pending = false
local function schedule_equalizer_refresh()
    if eq_refresh_pending or not is_menu_open("equalizer_menu") then return end
    eq_refresh_pending = true
    mp.add_timeout(0, function()
        eq_refresh_pending = false
        if is_menu_open("equalizer_menu") then
            send_menu({type = "equalizer_menu", title = "🎚️ Audio, Espacial & Ecualizador", items = create_equalizer_items()}, true)
        end
    end)
end

mp.register_script_message("open-equalizer-menu", function()
    send_menu({
        type = "equalizer_menu",
        title = "🎚️ Audio, Espacial & Ecualizador",
        items = create_equalizer_items()
    }, is_menu_open("equalizer_menu"))
end)

-- ── System Diagnostics (Health Check) ─────────────────────────────────────────
local diag_cache = {
    checked = false,
    ffmpeg = "Comprobando...",
    curl = "Comprobando...",
    ytdlp = "Comprobando...",
}

local function read_translation_provider()
    local p = mp.command_native({"expand-path", "~~/script-opts/traduccion.conf"})
    local f = io.open(p, "r")
    if not f then return "google" end
    local prov = "google"
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k == "provider" and v ~= "" then prov = v end
    end
    f:close()
    return prov
end

local function probe_tool_async(bin_name, args, cache_key, on_done)
    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        args = args,
        capture_stdout = true,
        capture_stderr = true,
    }, function(ok, res)
        if ok and res and res.status == 0 then
            local first_line = (res.stdout or ""):match("([^\r\n]+)") or "OK"
            diag_cache[cache_key] = "OK (" .. first_line:sub(1, 36) .. ")"
        else
            diag_cache[cache_key] = "No encontrado"
        end
        if on_done then on_done() end
    end)
end

local function build_diagnostics_items()
    local mpv_ver = mp.get_property("mpv-version", "desconocida")
    local plat = mp.get_property("platform", "desconocida")
    local vo = mp.get_property("current-vo", mp.get_property("vo", "N/D"))
    local gpu_api = mp.get_property("gpu-api", "auto")
    local hwdec = mp.get_property("hwdec-current", "no")
    local dfps = mp.get_property_number("display-fps", 0) or 0
    local cfg_dir = mp.command_native({"expand-path", "~~/"})
    local prov = read_translation_provider()

    return {
        {title = "🔄 Actualizar comprobaciones", value = "script-message anitheater-refresh-diagnostics", keep_open = true, separator = true},
        {title = "mpv", hint = mpv_ver, muted = true, selectable = false},
        {title = "Sistema / Plataforma", hint = tostring(plat), muted = true, selectable = false},
        {title = "Salida Video (VO / GPU API / HWDEC)", hint = string.format("%s · %s · %s", tostring(vo), tostring(gpu_api), tostring(hwdec)), muted = true, selectable = false},
        {title = "Frecuencia Pantalla", hint = dfps > 0 and string.format("%.2f Hz", dfps) or "N/D", muted = true, selectable = false, separator = true},
        {title = "FFmpeg", hint = diag_cache.ffmpeg, muted = true, selectable = false},
        {title = "curl", hint = diag_cache.curl, muted = true, selectable = false},
        {title = "yt-dlp (Streams opcional)", hint = diag_cache.ytdlp, muted = true, selectable = false},
        {title = "Motor de Traducción activo", hint = prov, muted = true, selectable = false, separator = true},
        {title = "Configuración (~~/)", hint = tostring(cfg_dir), muted = true, selectable = false},
        {title = "Caché (~~cache/)", hint = tostring(resolve_cache_dir()), muted = true, selectable = false},
        {title = "Estado (~~state/)", hint = tostring(state_dir), muted = true, selectable = false},
    }
end

local function refresh_diagnostics_probes(force)
    if diag_cache.checked and not force then return end
    diag_cache.checked = true
    diag_cache.ffmpeg = "Comprobando..."
    diag_cache.curl = "Comprobando..."
    diag_cache.ytdlp = "Comprobando..."

    local function update_if_open()
        if is_menu_open("diagnostics_menu") then
            send_menu({type = "diagnostics_menu", title = "🩺 Diagnóstico del Sistema", items = build_diagnostics_items()}, true)
        end
    end

    local is_win = package.config:sub(1, 1) == "\\"
    local ff_exe = is_win and "ffmpeg.exe" or "ffmpeg"
    local ff_candidates = {
        mp.command_native({"expand-path", "~~exe_dir/" .. ff_exe}),
        mp.command_native({"expand-path", "~~/" .. ff_exe}),
    }
    local ff_bin = "ffmpeg"
    for _, c in ipairs(ff_candidates) do
        local f = c and io.open(c, "rb")
        if f then f:close(); ff_bin = c; break end
    end

    probe_tool_async(ff_bin, {ff_bin, "-version"}, "ffmpeg", update_if_open)
    probe_tool_async("curl", {"curl", "--version"}, "curl", update_if_open)
    probe_tool_async("yt-dlp", {"yt-dlp", "--version"}, "ytdlp", update_if_open)
end

mp.register_script_message("open-diagnostics-menu", function()
    send_menu({type = "diagnostics_menu", title = "🩺 Diagnóstico del Sistema", items = build_diagnostics_items()}, is_menu_open("diagnostics_menu"))
    refresh_diagnostics_probes(false)
end)

mp.register_script_message("anitheater-refresh-diagnostics", function()
    refresh_diagnostics_probes(true)
    send_menu({type = "diagnostics_menu", title = "🩺 Diagnóstico del Sistema", items = build_diagnostics_items()}, true)
end)

-- ── Master Menu Builder ───────────────────────────────────────────────────────
local function create_default_menu_items()
    local video_mode = get_user_data("user-data/controller/video-mode", "auto")
    local video_label = get_user_data("user-data/controller/video-label", "Auto")
    local video_shaders = get_user_data("user-data/controller/video-shaders", "Spline64")
    local audio_mode = get_user_data("user-data/controller/audio-mode", "normal")
    local audio_label = get_user_data("user-data/controller/audio-label", "Estándar (Directo)")
    local audio_channels = get_user_data("user-data/controller/audio-channels", "auto-safe")
    local audio_channels_label = get_user_data("user-data/controller/audio-channels-label", "Automático (Nativo)")
    local volume_boost = get_user_data("user-data/controller/volume-boost", "off")
    local volume_boost_label = get_user_data("user-data/controller/volume-boost-label", "Desactivado (0 dB)")
    local is_eco = (get_user_data("user-data/controller/eco-mode", "no") == "yes")
    local is_ambient = (get_user_data("user-data/ambient-active", "no") == "yes")
    local eq_label = get_user_data("user-data/controller/eq-label", "Plano (Desactivado)")
    local skip_mode = get_user_data("user-data/skip-intro/mode", "manual")
    local skip_label = get_user_data("user-data/skip-intro/label", "Manual (Aviso ENTER)")
    local alang_pref = get_user_data("user-data/controller/alang-pref", mp.get_property("alang", ""))
    local slang_pref = get_user_data("user-data/controller/slang-pref", mp.get_property("slang", ""))

    local speed = mp.get_property_number("speed", 1.0) or 1.0
    local is_looping = (mp.get_property("loop-file", "no") ~= "no")
    local is_shuffle = mp.get_property_bool("shuffle", false)
    local cur_ar = mp.get_property_number("video-aspect-override", -1) or -1
    local ab_a = mp.get_property_native("ab-loop-a")
    local ab_b = mp.get_property_native("ab-loop-b")
    local is_ab_active = (type(ab_a) == "number")
    local ab_hint = "Desactivado (Tecla L)"
    if type(ab_a) == "number" and type(ab_b) == "number" then
        ab_hint = string.format("Activo (%02d:%02d → %02d:%02d)", math.floor(ab_a/60), math.floor(ab_a%60), math.floor(ab_b/60), math.floor(ab_b%60))
    elseif type(ab_a) == "number" then
        ab_hint = string.format("Punto A fijado (%02d:%02d) - Clic para B", math.floor(ab_a/60), math.floor(ab_a%60))
    end

    local w = mp.get_property_native("width")
    local h = mp.get_property_native("height")
    local res_str = (w and h) and (w .. "x" .. h) or "N/D"
    local fps = mp.get_property_native("container-fps") or mp.get_property_native("estimated-vf-fps")
    local fps_str = fps and string.format("%.2f fps", fps) or ""
    local video_display = is_eco and "⚡ Modo Eco (Ahorro)" or video_label

    local items = {}

    -- 1. Medios & Subtítulos (Exclusión Mutua con la Barra)
    if not active_bar_controls.subtitles then
        table.insert(items, {title = "💬 Subtítulos & Traducción", hint = "Pistas, bilingüe y estilos", value = "script-message open-subtitles-menu"})
    end
    if not active_bar_controls.audio then
        table.insert(items, {title = "Pistas de Audio", hint = mp.get_property("current-tracks/audio/lang", ""):upper(), value = "script-binding uosc/audio"})
    end
    if not active_bar_controls.equalizer then
        table.insert(items, {title = "🎚️ Ecualizador: " .. eq_label, hint = "Perfiles, 6 bandas y delay", value = "script-message open-equalizer-menu"})
    end
    if not active_bar_controls.playlist then
        table.insert(items, {title = "Lista de reproducción", hint = tostring(mp.get_property_number("playlist-count", 0)) .. " archivos", value = "script-binding uosc/items"})
    end
    table.insert(items, {title = "Capítulos", value = "script-binding uosc/chapters", separator = true})

    -- 2. Video, Imagen, Audio & Controles Directos
    table.insert(items, {
        id = "video_profiles_menu",
        title = "🎨 Perfil de Video: " .. video_display,
        hint = is_eco and "Aceleración pura" or video_shaders,
        items = build_video_profiles_submenu_items(is_eco and "eco" or video_mode)
    })
    table.insert(items, {
        id = "image_display_menu",
        title = "🖼️ Imagen, Smooth Motion & HDR",
        hint = "Brillo, rotación, zoom, interpolación",
        items = build_image_and_display_submenu_items()
    })
    table.insert(items, {
        id = "spatial_audio_menu",
        title = "🎧 Sonido Espacial (Dolby / DTS)",
        hint = audio_label,
        items = build_spatial_audio_submenu_items(audio_mode)
    })
    table.insert(items, {
        id = "audio_channels_menu",
        title = "🔈 Modo de Canales",
        hint = audio_channels_label,
        items = build_audio_channels_submenu_items(audio_channels)
    })
    if not active_bar_controls.volume_boost then
        table.insert(items, {
            id = "volume_boost_menu",
            title = "📢 Amplificador de Volumen (Boost)",
            hint = volume_boost_label,
            items = build_volume_boost_submenu_items(volume_boost)
        })
    end
    table.insert(items, {
        id = "skip_intro_menu",
        title = "⏭️ Saltar Opening / Ending",
        hint = skip_label,
        items = build_skip_intro_submenu_items(skip_mode)
    })
    if not active_bar_controls.ambient_crop then
        table.insert(items, {
            title = "🖼️ Modo Ambient Crop: " .. (is_ambient and "ACTIVADO" or "DESACTIVADO"),
            hint = is_ambient and "Recorte + Resplandor activo" or "Sin barras negras / Resplandor",
            active = is_ambient,
            value = "script-message toggle-crop-ambient",
            keep_open = true
        })
    end
    if not active_bar_controls.ab_loop then
        table.insert(items, {title = "🔁 Loop A-B de Segmento", hint = ab_hint, active = is_ab_active, value = "script-message cycle-ab-loop", keep_open = true})
    end
    if not active_bar_controls.speed then
        table.insert(items, {title = string.format("⏱ Velocidad: %.2fx", speed) .. (math.abs(speed - 1.0) < 0.05 and " (Normal)" or ""), hint = "Clic para alternar", value = "script-message cycle-speed", keep_open = true})
    end
    if not active_bar_controls.loop then
        table.insert(items, {title = "🔁 Repetir archivo: " .. (is_looping and "ACTIVADO" or "DESACTIVADO"), hint = is_looping and "Repite infinitamente" or "Desactivado", active = is_looping, value = "script-message toggle-loop-file", keep_open = true})
    end
    if not active_bar_controls.shuffle then
        table.insert(items, {title = "🔀 Mezclar lista: " .. (is_shuffle and "ACTIVADO" or "DESACTIVADO"), hint = is_shuffle and "Orden aleatorio activo" or "Orden normal", active = is_shuffle, value = "script-binding uosc/shuffle", keep_open = true})
    end
    items[#items].separator = true

    -- 3. Información, Idiomas, Navegación & Utilidades
    if not active_bar_controls.stats then
        table.insert(items, {title = "📊 Información: " .. res_str .. " " .. fps_str, hint = "Tecla I", value = "script-binding stats/display-stats-toggle"})
    end
    table.insert(items, {
        title = "🌐 Idiomas Preferidos (Audio y Subtítulos)",
        hint = (alang_pref ~= "" and alang_pref:sub(1, 10) or "Auto") .. " / " .. (slang_pref ~= "" and slang_pref:sub(1, 10) or "Auto"),
        value = "script-message open-lang-prefs-menu"
    })
    table.insert(items, {title = "🛠️ Personalizar barra de controles", hint = "Elegir botones visibles", value = "script-message open-controls-customizer"})

    local nav_items = {}
    if #watch_history > 0 then
        table.insert(nav_items, {title = "▶️ Continuar último video", hint = watch_history[1].title or "", value = "script-message anitheater-history-resume-last"})
    end
    table.insert(nav_items, {title = "📋 Pegar y reproducir URL", hint = "Ctrl + V (yt-dlp)", value = "script-binding uosc/paste-to-open"})
    table.insert(nav_items, {title = "📺 Calidad de Stream (yt-dlp)", value = "script-binding uosc/stream-quality"})
    table.insert(nav_items, {title = "🕘 Historial de Reproducción", hint = tostring(#watch_history) .. " vistos", value = "script-message anitheater-open-history", separator = true})
    table.insert(nav_items, {title = "Siguiente", hint = "lista o archivo", value = "script-binding uosc/next"})
    table.insert(nav_items, {title = "Anterior", hint = "lista o archivo", value = "script-binding uosc/prev"})
    table.insert(nav_items, {title = "Abrir archivo", value = "script-binding uosc/open-file"})
    table.insert(items, {title = "Navegación", id = "nav_submenu", items = nav_items})

    local util_items = {
        {title = "🩺 Diagnóstico del Sistema", hint = "mpv, GPU, FFmpeg, rutas", value = "script-message open-diagnostics-menu"},
        {
            title = "Relación de aspecto",
            id = "aspect_submenu",
            items = {
                {title = "Predeterminada", value = "set video-aspect-override no", active = (cur_ar < 0), keep_open = true},
                {title = "16:9", value = 'set video-aspect-override "16:9"', active = (cur_ar > 0 and math.abs(cur_ar - 16/9) < 0.02), keep_open = true},
                {title = "4:3", value = 'set video-aspect-override "4:3"', active = (cur_ar > 0 and math.abs(cur_ar - 4/3) < 0.02), keep_open = true},
                {title = "2.35:1", value = 'set video-aspect-override "2.35:1"', active = (cur_ar > 0 and math.abs(cur_ar - 2.35) < 0.05), keep_open = true},
            },
        },
        {title = "Dispositivos de audio", value = "script-binding uosc/audio-device"},
    }
    if not active_bar_controls.screenshot then
        table.insert(util_items, {title = "Captura de pantalla", value = "async screenshot"})
    end
    table.insert(util_items, {title = "Atajos de teclado", value = "script-binding uosc/keybinds"})
    table.insert(util_items, {title = "Mostrar en carpeta", value = "script-binding uosc/show-in-directory"})

    table.insert(items, {title = "Utilidades", id = "utils_submenu", items = util_items})
    table.insert(items, {title = "Salir", value = "quit"})
    return items
end

refresh_master_menu = function()
    if is_menu_open("menu") then
        send_menu({type = "menu", items = create_default_menu_items(), search_style = "palette"}, true)
    end
end

local menu_refresh_pending = false
local function schedule_menu_refresh()
    if menu_refresh_pending or not is_menu_open("menu") then return end
    menu_refresh_pending = true
    mp.add_timeout(0, function()
        menu_refresh_pending = false
        refresh_master_menu()
    end)
end

local function open_master_menu(mouse_nav_flag)
    if is_menu_open("menu") then
        mp.commandv("script-message-to", "uosc", "close-menu", "menu")
    else
        send_menu({
            type = "menu",
            items = create_default_menu_items(),
            search_style = "palette",
            mouse_nav = (mouse_nav_flag == "true" or mouse_nav_flag == true),
        }, false)
    end
end

mp.register_script_message("anitheater-open-menu", function(mouse_nav_flag)
    open_master_menu(mouse_nav_flag)
end)
mp.register_script_message("open-dashboard", function()
    open_master_menu(false)
end)

mp.register_script_message("refresh-master-menu", schedule_menu_refresh)
mp.register_script_message("refresh-equalizer-menu", schedule_equalizer_refresh)
mp.register_script_message("refresh-audio-menu", schedule_equalizer_refresh)
mp.register_script_message("refresh-lang-prefs-menu", function()
    mp.add_timeout(0, refresh_lang_prefs_menu)
end)

-- Reactive property observers
for _, prop in ipairs({
    "shuffle", "video-aspect-override", "speed", "loop-file",
    "ab-loop-a", "ab-loop-b", "brightness", "contrast", "saturation", "gamma",
    "video-rotate", "video-zoom",
    "user-data/controller/audio-mode", "user-data/controller/audio-label",
    "user-data/controller/audio-channels", "user-data/controller/audio-channels-label",
    "user-data/controller/video-mode", "user-data/controller/video-label",
    "user-data/controller/video-shaders", "user-data/controller/eco-mode",
    "user-data/controller/smooth-motion", "user-data/controller/hdr-passthrough",
    "user-data/ambient-active", "user-data/controller/eq-profile", "user-data/controller/eq-label",
    "user-data/controller/volume-boost", "user-data/controller/volume-boost-label",
    "user-data/skip-intro/mode", "user-data/skip-intro/label",
    "user-data/skip-intro/auto-next-ed", "user-data/skip-intro/aniskip",
    "user-data/controller/alang-pref", "user-data/controller/slang-pref",
}) do
    mp.observe_property(prop, "native", schedule_menu_refresh)
end
mp.observe_property("audio-delay", "number", schedule_equalizer_refresh)
