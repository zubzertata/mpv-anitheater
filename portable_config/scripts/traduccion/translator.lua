local mp             = require "mp"
local msg            = require "mp.msg"
local utils          = require "mp.utils"
local google         = require "backends.google"
local deepl          = require "backends.deepl"
local libretranslate = require "backends.libretranslate"
local parser         = require "parser"

local M = {}

-- ─── Session management (unified across all backends) ─────────────────────────

local current_session = 0

function M.new_session()
    current_session = current_session + 1
    google.new_session()
    return current_session
end

function M.is_session_active(id)
    if id == nil then return true end
    return id == current_session
end

-- ─── Deterministic pure-Lua hash for collision-free cache filenames ───────────

local function short_hash(str)
    local h = 5381
    for i = 1, #str do
        h = (h * 33 + str:byte(i)) % 4294967296
    end
    return string.format("%08x", h)
end

local function normalize_for_hash(p)
    if not p or type(p) ~= "string" then return "" end
    local norm = p:gsub("\\", "/"):gsub("/+$", "")
    if package.config:sub(1, 1) == "\\" then
        norm = norm:lower()
    end
    return norm
end

function M.get_cache_stem(video_dir, video_base, resolved_video_path)
    local size_str = "0"
    if resolved_video_path and resolved_video_path ~= "" and not resolved_video_path:match("^%a+://") then
        local info = utils.file_info(resolved_video_path)
        if info and info.size then
            size_str = tostring(info.size)
        end
    end
    local key = normalize_for_hash(video_dir or "") .. "|" .. (video_base or "") .. "|" .. size_str
    return (video_base or "video") .. "_" .. short_hash(key)
end

-- ─── Helpers ──────────────────────────────────────────────────────────────────

local function resolve_cache_base()
    local env_dir = os.getenv("MPV_ANITHEATER_CACHE_DIR")
    if env_dir and env_dir ~= "" then return env_dir end
    local cache_dir = mp.command_native({"expand-path", "~~cache/"})
    if cache_dir and cache_dir ~= "" then return cache_dir end
    return mp.command_native({"expand-path", "~~/cache"})
end

local cached_cache_dir = nil
local function get_cache_dir()
    if cached_cache_dir then return cached_cache_dir end
    local dir = utils.join_path(resolve_cache_base(), "traduccion")
    local info = utils.file_info(dir)
    if not info or not info.is_dir then
        local is_windows = package.config:sub(1, 1) == "\\"
        if is_windows then
            local clean_dir = (dir:gsub("/", "\\"))
            mp.command_native({
                name = "subprocess",
                playback_only = false,
                args = {"cmd.exe", "/c", "mkdir", clean_dir},
                capture_stdout = true,
                capture_stderr = true
            })
        else
            mp.command_native({
                name = "subprocess",
                playback_only = false,
                args = {"mkdir", "-p", dir},
                capture_stdout = true,
                capture_stderr = true
            })
        end
    end
    cached_cache_dir = dir
    return dir
end
M.get_cache_dir = get_cache_dir

local function escape_lua_pattern(s)
    return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local cached_ffmpeg_path = nil
local function get_ffmpeg_path()
    if cached_ffmpeg_path then return cached_ffmpeg_path end
    local is_windows = package.config:sub(1, 1) == "\\"
    local exe_name = is_windows and "ffmpeg.exe" or "ffmpeg"
    local candidates = {
        mp.command_native({"expand-path", "~~exe_dir/" .. exe_name}),
        mp.command_native({"expand-path", "~~/" .. exe_name}),
        mp.command_native({"expand-path", "~~/../" .. exe_name}),
    }
    local script_dir = mp.get_script_directory()
    if script_dir then
        table.insert(candidates, utils.join_path(script_dir, "../../" .. exe_name))
        table.insert(candidates, utils.join_path(script_dir, "../../../" .. exe_name))
    end
    if not is_windows then
        table.insert(candidates, "/usr/bin/ffmpeg")
        table.insert(candidates, "/usr/local/bin/ffmpeg")
        table.insert(candidates, "/opt/homebrew/bin/ffmpeg")
    end
    for _, path in ipairs(candidates) do
        if path and path ~= "" then
            local f = io.open(path, "rb")
            if f then
                f:close()
                cached_ffmpeg_path = path
                return path
            end
        end
    end
    cached_ffmpeg_path = "ffmpeg"
    return "ffmpeg"
end

local cached_has_ffmpeg = nil
local function has_ffmpeg()
    if cached_has_ffmpeg == true then return true end
    local res = mp.command_native({
        name = "subprocess",
        playback_only = false,
        args = {get_ffmpeg_path(), "-version"},
        capture_stdout = true
    })
    if res and res.status == 0 then
        cached_has_ffmpeg = true
        return true
    end
    cached_ffmpeg_path = nil
    return false
end

local bitmap_codecs = {
    hdmv_pgs_subtitle = true,
    dvd_subtitle      = true,
    dvb_subtitle      = true,
    xsub              = true,
    pgssub            = true,
    vobsub            = true,
}

local function extract_subtitle_async(video_path, ff_index, out_path, on_done)
    msg.info("Extracting subtitle stream ff-index=" .. ff_index .. " to " .. out_path)
    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        args = {get_ffmpeg_path(), "-y", "-hide_banner", "-loglevel", "error",
                "-i", video_path, "-map", "0:" .. ff_index, out_path},
        capture_stdout = true,
        capture_stderr = true,
    }, function(success, res, err)
        if not success or not res or res.status ~= 0 then
            msg.error("FFmpeg failed: " .. tostring((res and res.stderr) or err or "unknown error"))
            on_done(false)
            return
        end
        on_done(true)
    end)
end

local function is_valid_sub_file(path)
    if not path or path == "" then return false end
    local f = io.open(path, "rb")
    if not f then return false end
    local data = f:read("*all")
    f:close()
    if not data or data == "" or data:find("%z") ~= nil then return false end
    local is_ass = data:find("%[Events%]") and data:find("Dialogue:")
    local is_srt = data:find("%d%d:%d%d:%d%d[,.]%d%d%d %-%-> ")
    local is_vtt = data:match("^WEBVTT") or data:find("%d%d:%d%d%.%d%d%d %-%-> ")
    return (is_ass or is_srt or is_vtt) ~= nil
end

local function select_backend(backend_cfg)
    local provider = (backend_cfg and backend_cfg.provider or "google"):lower()
    if provider == "deepl" then
        if backend_cfg and backend_cfg.deepl_api_key and backend_cfg.deepl_api_key ~= "" then
            return deepl, "deepl"
        end
        mp.commandv("script-message-to", "uosc", "dynamic-island-message",
            "⚠️ DeepL sin API Key: usando Google Translate", "4")
        return google, "google"
    elseif provider == "libretranslate" then
        return libretranslate, "libretranslate"
    end
    return google, "google"
end

-- ─── Main translation entry-point ─────────────────────────────────────────────

function M.start_translation(track, target_lang, callback, session_id, save_subtitles, on_progress, force_retranslate, backend_cfg)
    if not track then callback(false); return end

    if not track.external and track.codec and bitmap_codecs[track.codec:lower()] then
        msg.warn("Skipping bitmap subtitle track " .. tostring(track.id) .. " (codec=" .. tostring(track.codec) .. ")")
        mp.commandv("script-message-to", "uosc", "dynamic-island-message",
            "⚠️ Subtítulo de imagen (" .. tostring(track.codec) .. "): no traducible como texto", "4")
        callback(false)
        return
    end

    local video_path = mp.get_property("path")
    if not video_path then callback(false); return end

    -- Resolve video directory (handle relative paths)
    local video_dir, video_name = utils.split_path(video_path)
    local is_relative = not video_path:match("^%a+://") and not video_path:match("^\\\\")
        and not video_path:match("^%a:[/\\]") and not video_path:match("^/")
    if is_relative then
        local wd = mp.get_property("working-directory")
        if wd and video_dir ~= "" then
            video_dir = utils.join_path(wd, video_dir)
        elseif wd then
            video_dir = wd
        end
    end

    local resolved_video_path = video_path
    if is_relative and video_dir and video_dir ~= "" and video_name and video_name ~= "" then
        resolved_video_path = utils.join_path(video_dir, video_name)
    end

    local video_base = video_name:match("(.+)%..+$") or video_name
    local cache_stem = M.get_cache_stem(video_dir, video_base, resolved_video_path)
    local is_network = video_path:find("^https?://") ~= nil

    local cache_dir = get_cache_dir()
    local save_to_disk = (save_subtitles ~= false)
    local exts = {"ass", "srt", "vtt"}

    if not force_retranslate then
        -- Check if valid translated subtitle ALREADY exists on disk next to video (.ass / .srt / .vtt)
        if save_to_disk and not is_network and video_dir and video_dir ~= "" then
            for _, ext in ipairs(exts) do
                local disk_candidate = utils.join_path(video_dir, video_base .. "." .. target_lang .. "." .. ext)
                if is_valid_sub_file(disk_candidate) then
                    msg.info("Translated subtitle already exists next to video: " .. disk_candidate)
                    callback(true, disk_candidate)
                    return
                end
            end
        end

        -- Check collision-free hashed cache filename (.ass / .srt / .vtt)
        for _, ext in ipairs(exts) do
            local cache_candidate = utils.join_path(cache_dir, cache_stem .. "." .. target_lang .. "." .. ext)
            if is_valid_sub_file(cache_candidate) then
                msg.info("Translated subtitle already exists in cache: " .. cache_candidate)
                callback(true, cache_candidate)
                return
            end
        end

        -- Check legacy patterns (e.g. video_base_ja-es.ass) with escaped metacharacters
        local safe_base = escape_lua_pattern(video_base)
        local safe_lang = escape_lua_pattern(target_lang)
        local legacy_ass = "^" .. safe_base .. "_%a%a%-" .. safe_lang .. "%.ass$"
        local legacy_srt = "^" .. safe_base .. "_%a%a%-" .. safe_lang .. "%.srt$"
        if video_dir and video_dir ~= "" then
            local files = utils.readdir(video_dir, "files")
            if files then
                for _, fn in ipairs(files) do
                    if fn:match(legacy_ass) or fn:match(legacy_srt) then
                        local leg_path = utils.join_path(video_dir, fn)
                        if is_valid_sub_file(leg_path) then
                            msg.info("Found valid legacy translated subtitle: " .. leg_path)
                            callback(true, leg_path)
                            return
                        end
                    end
                end
            end
        end
    end

    local active_backend, active_provider_name = select_backend(backend_cfg)

    local function continue_after_extract(src_path)
        if session_id and not M.is_session_active(session_id) then
            if not track.external then os.remove(src_path) end
            return
        end

        -- ── Parse ─────────────────────────────────────────────────────────────
        local blocks, format = parser.parse_file(src_path)
        if not blocks or #blocks == 0 then
            msg.error("Failed to parse subtitle file: " .. tostring(src_path))
            if not track.external then os.remove(src_path) end
            callback(false)
            return
        end

        -- Collect only non-empty dialogue lines, tracking their original indices
        local texts    = {}
        local indices  = {}
        for i, block in ipairs(blocks) do
            if block.type == "dialogue" then
                local t = block.text
                if t and t ~= "" and not t:match("^%s*$") then
                    table.insert(texts, t)
                    table.insert(indices, i)
                end
            end
        end

        if #texts == 0 then
            msg.warn("No translatable text found in subtitle")
            if not track.external then os.remove(src_path) end
            callback(false)
            return
        end

        local out_ext = (format == "vtt") and "vtt" or ((format == "srt") and "srt" or "ass")
        local disk_out_name  = video_base .. "." .. target_lang .. "." .. out_ext
        local cache_out_name = cache_stem .. "." .. target_lang .. "." .. out_ext
        local target_disk_path = nil
        if save_to_disk and not is_network and video_dir and video_dir ~= "" then
            target_disk_path = utils.join_path(video_dir, disk_out_name)
        end
        local target_cache_path = utils.join_path(cache_dir, cache_out_name)
        local final_out_path = target_disk_path or target_cache_path

        msg.info("Translating " .. #texts .. " lines via provider=" .. active_provider_name .. " -> " .. target_lang)

        -- ── Translate ─────────────────────────────────────────────────────────
        active_backend.translate(texts, target_lang, function(success, translated)
            if not success then
                if not track.external then os.remove(src_path) end
                callback(false)
                return
            end

            for k, translated_text in ipairs(translated) do
                local orig_idx = indices[k]
                if orig_idx then
                    blocks[orig_idx].text = translated_text
                end
            end

            local ok = parser.write_file(blocks, format, final_out_path)
            if not ok then
                local fallback = utils.join_path(cache_dir, cache_out_name)
                msg.warn("Cannot write to video folder. Saving to cache: " .. fallback)
                mp.osd_message("Sin permiso para escribir junto al vídeo. Guardando en caché.", 5)
                ok = parser.write_file(blocks, format, fallback)
                if ok then final_out_path = fallback end
            end

            if not track.external then os.remove(src_path) end

            if ok then
                callback(true, final_out_path)
            else
                msg.error("Failed to write translated subtitle to any location")
                callback(false)
            end
        end, session_id, on_progress, backend_cfg, M.is_session_active)
    end

    -- ── Extract subtitle if it is embedded ───────────────────────────────────
    if track.external then
        continue_after_extract(track["external-filename"])
    else
        if not has_ffmpeg() then
            msg.error("FFmpeg not found")
            local plat = mp.get_property("platform") or (package.config:sub(1, 1) == "\\" and "windows" or "")
            if plat == "windows" then
                mp.osd_message("⚠️ FFmpeg no encontrado: ejecuta 'descargar-ffmpeg.bat' en la carpeta de mpv", 7)
            elseif plat == "darwin" then
                mp.osd_message("⚠️ FFmpeg no encontrado: instálalo con 'brew install ffmpeg'", 7)
            else
                mp.osd_message("⚠️ FFmpeg no encontrado: instálalo con 'sudo pacman -S ffmpeg', 'sudo apt install ffmpeg' o 'sudo dnf install ffmpeg'", 7)
            end
            callback(false)
            return
        end
        local src_path = utils.join_path(cache_dir, cache_stem .. "_track" .. track.id .. ".src.ass")
        extract_subtitle_async(resolved_video_path, track["ff-index"], src_path, function(ext_ok)
            if session_id and not M.is_session_active(session_id) then
                os.remove(src_path)
                return
            end
            if not ext_ok then
                os.remove(src_path)
                callback(false)
                return
            end
            continue_after_extract(src_path)
        end)
    end
end

return M
