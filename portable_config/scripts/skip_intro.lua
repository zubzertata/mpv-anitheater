-- [[
--    FILENAME: skip_intro.lua
--    VERSION:  v3.0 (Rosario Font, Menu Guard, Last-ED Next Episode, +85s Skip & Optional AniSkip)
--    DESC:     OP/ED/PV/Intro/Avant chapter detection + optional AniSkip interval support.
-- ]]

local mp = require("mp")
local msg = require("mp.msg")
local utils = require("mp.utils")

local opts = {
    enabled = true,
    mode = "manual", -- manual, auto_all, auto_op, off
    auto_next_on_ed = true,
    aniskip_enabled = false,
    skip_key = "ENTER",
    timeout = 6
}

local mode_labels = {
    manual   = "Aviso en pantalla (Manual)",
    auto_all = "Automático (Opening y Ending)",
    auto_op  = "Automático (Solo Opening)",
    off      = "Desactivado"
}

local script_opts_dir = mp.command_native({"expand-path", "~~/script-opts"})
local conf_path = mp.command_native({"expand-path", "~~/script-opts/skip_intro.conf"})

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

local function resolve_aniskip_cache_dir()
    local env_dir = os.getenv("MPV_ANITHEATER_CACHE_DIR")
    local base = (env_dir and env_dir ~= "") and env_dir or mp.command_native({"expand-path", "~~cache/"})
    if not base or base == "" then
        base = mp.command_native({"expand-path", "~~/cache"})
    end
    return utils.join_path(base, "aniskip")
end

local function load_skip_conf()
    local f = io.open(conf_path, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k == "mode" and mode_labels[v] then
            opts.mode = v
            opts.enabled = (v ~= "off")
        elseif k == "auto_next_on_ed" then
            opts.auto_next_on_ed = (v == "yes" or v == "true")
        elseif k == "aniskip_enabled" then
            opts.aniskip_enabled = (v == "yes" or v == "true")
        end
    end
    f:close()
end

local function save_skip_conf()
    ensure_dir(script_opts_dir)
    local f = io.open(conf_path, "w")
    if f then
        f:write("mode=" .. opts.mode .. "\n")
        f:write("auto_next_on_ed=" .. (opts.auto_next_on_ed and "yes" or "no") .. "\n")
        f:write("aniskip_enabled=" .. (opts.aniskip_enabled and "yes" or "no") .. "\n")
        f:close()
    end
end

local function sync_skip_props()
    mp.set_property("user-data/skip-intro/mode", opts.mode)
    mp.set_property("user-data/skip-intro/label", mode_labels[opts.mode] or "Aviso en pantalla (Manual)")
    mp.set_property("user-data/skip-intro/auto-next-ed", opts.auto_next_on_ed and "yes" or "no")
    mp.set_property("user-data/skip-intro/aniskip", opts.aniskip_enabled and "yes" or "no")
    mp.commandv("script-message-to", "uosc", "refresh-master-menu")
end

load_skip_conf()
sync_skip_props()

local function is_uosc_menu_open()
    local mt = mp.get_property_native("user-data/uosc/menu/type")
    return mt ~= nil and mt ~= ""
end

local function has_next_playlist_item()
    local pos = mp.get_property_number("playlist-pos-1", 1) or 1
    local count = mp.get_property_number("playlist-count", 1) or 1
    return pos < count
end

-- [COMPREHENSIVE PATTERN MATCHING]
local categories = {
    {
        label = "OP",
        keywords = {
            "opening", " op ", "♪ OP", "♪OP", "^op$", "op%d", "theme song", "main theme",
            "オープニング", "オープニングテーマ", "OPテーマ", "主題歌",
            "ncop", "creditless op", "creditless opening"
        }
    },
    {
        label = "ED",
        keywords = {
            "ending", " ed ", "♪ ED", "♪ED", "^ed$", "ed%d", "credits", "outro", "end roll",
            "エンディング", "エンディングテーマ", "EDテーマ", "結び",
            "nced", "creditless ed", "creditless ending"
        }
    },
    {
        label = "PV",
        keywords = {
            "preview", " pv ", "^pv$", "pv%d", "trailer", "next episode",
            "予告", "次回予告", "特報", "プロモーション",
            "jikai", "yokoku"
        }
    },
    {
        label = "Intro",
        keywords = {
            "intro", "introduction", "prologue", "cold open",
            "アバン", "アバンタイトル", "序章", "前説"
        }
    }
}

-- [COLOR PALETTE] (ASS BGR hex)
local label_colors = {
    Intro = "FF00FF",
    OP    = "00FF00",
    PV    = "0099FF",
    ED    = "FF8000"
}

local state = {
    key_bound = false,
    mouse_bound = false,
    active_label = nil,
    active_target_time = nil,
    active_next_ep = false,
    is_skipping = false,
    timer = nil,
    tick_timer = nil,
    current_chapter_idx = -1,
    active_aniskip_idx = -1,
    remaining_seconds = 0,
    cached_chapters = nil,
    aniskip_intervals = {},
    aniskip_session = 0,
    canvas_dirty = false
}

local function get_chapter_label(title)
    if not title then return nil end
    local title_lower = title:lower()
    for _, category in ipairs(categories) do
        for _, keyword in ipairs(category.keywords) do
            if title_lower:find(keyword) or title:find(keyword) then
                return category.label
            end
        end
    end
    return nil
end

local osd_overlay = mp.create_osd_overlay("ass-events")
osd_overlay.res_x = 1920
osd_overlay.res_y = 1080

local function paint_canvas(ass_text)
    if ass_text == "" then
        if not state.canvas_dirty then return end
        state.canvas_dirty = false
        osd_overlay:remove()
        return
    end
    state.canvas_dirty = true
    osd_overlay.data = ass_text
    osd_overlay:update()
end

local function clear_bindings()
    if state.key_bound then
        mp.remove_key_binding("skip-intro-action")
        state.key_bound = false
    end
    if state.mouse_bound then
        mp.remove_key_binding("mouse-skip-action")
        state.mouse_bound = false
    end
end

local function stop_tick_timer()
    if state.tick_timer then
        state.tick_timer:stop()
    end
end

local function draw_button(label, remaining, is_hovering, is_next_ep)
    local cx, cy = 1620, 980
    local text_tag = is_next_ep and (string.upper(label) .. " → NEXT") or string.upper(label)
    local ass = "{\\an5}{\\pos(" .. cx .. "," .. cy .. ")}"
    ass = ass .. "{\\fnRosario}{\\fs34}{\\b1}"
    ass = ass .. "{\\bord3.5}{\\shad2}{\\blur2}{\\3c&H000000&}{\\4c&H000000&}"

    if is_hovering then
        ass = ass .. "{\\1c&HFFFF00&}"
        ass = ass .. "▶ SKIP " .. text_tag .. " [" .. opts.skip_key .. "] (" .. remaining .. ")"
    else
        local specific_color = label_colors[label] or "0099FF"
        ass = ass .. "{\\1c&H" .. specific_color .. "&}▶ "
        ass = ass .. "{\\1c&HFFFFFF&}SKIP "
        ass = ass .. "{\\1c&H" .. specific_color .. "&}" .. text_tag .. " "
        ass = ass .. "{\\1c&HFFFFFF&}[" .. opts.skip_key .. "] (" .. remaining .. ")"
    end
    paint_canvas(ass)
end

local function draw_feedback(label, color_hex, is_next_ep)
    local cx, cy = 1620, 980
    local text_tag = is_next_ep and (string.upper(label) .. " → NEXT") or string.upper(label)
    local ass = "{\\an5}{\\pos(" .. cx .. "," .. cy .. ")}"
    ass = ass .. "{\\fnRosario}{\\fs34}{\\b1}"
    ass = ass .. "{\\bord3.5}{\\shad2}{\\blur2}{\\3c&H000000&}{\\4c&H000000&}"
    ass = ass .. "{\\1c&H" .. color_hex .. "&}▶ "
    ass = ass .. "{\\1c&HFFFFFF&}SKIPPED "
    ass = ass .. "{\\1c&H" .. color_hex .. "&}" .. text_tag
    paint_canvas(ass)
end

local function skip_action()
    local label = state.active_label or "Chapter"
    local is_next = state.active_next_ep
    local target_time = state.active_target_time

    state.is_skipping = true
    stop_tick_timer()
    clear_bindings()

    if is_next and has_next_playlist_item() then
        mp.commandv("script-message-to", "uosc", "dynamic-island-message", "⏭️ Ending saltado → Siguiente episodio", "2.5")
        mp.command("playlist-next")
    elseif target_time then
        mp.commandv("seek", tostring(target_time), "absolute+exact")
    else
        mp.command("no-osd add chapter 1")
    end

    local color = label_colors[label] or "0099FF"
    draw_feedback(label, color, is_next)

    if state.timer then state.timer:kill() end
    state.timer = mp.add_timeout(2.0, function()
        state.is_skipping = false
        state.active_target_time = nil
        state.active_next_ep = false
        paint_canvas("")
    end)
end

local function check_mouse_hover()
    local mx, my = mp.get_mouse_pos()
    local osd_w, osd_h = mp.get_osd_size()
    if not osd_w or osd_w == 0 then return false end
    local scale_x = 1920 / osd_w
    local scale_y = 1080 / osd_h
    local target_x = mx * scale_x
    local target_y = my * scale_y
    if target_x > 1340 and target_x < 1880 and target_y > 945 and target_y < 1015 then
        return true
    end
    return false
end

local function find_active_aniskip_interval(time_pos)
    if not time_pos or #state.aniskip_intervals == 0 then return nil, -1 end
    for idx, iv in ipairs(state.aniskip_intervals) do
        if time_pos >= iv.start_time and time_pos < (iv.end_time - 1.5) then
            return iv, idx
        end
    end
    return nil, -1
end

local function has_chapter_op_or_ed()
    local list = state.cached_chapters or {}
    for _, ch in ipairs(list) do
        if ch.parsed_label == "OP" or ch.parsed_label == "ED" then
            return true
        end
    end
    return false
end

local function on_tick()
    if not opts.enabled or state.is_skipping then
        stop_tick_timer()
        return
    end

    -- Never intercept ENTER or clicks while a uosc menu / search input is open
    if is_uosc_menu_open() then
        clear_bindings()
        paint_canvas("")
        return
    end

    local time = mp.get_property_number("time-pos")
    if not time or time < 0.5 then return end

    local current = mp.get_property_number("chapter")
    local list = state.cached_chapters
    local ch_entry = (current ~= nil and list) and list[current + 1] or nil
    local label = ch_entry and ch_entry.parsed_label or nil
    local is_last_ed = false
    local target_time = nil
    local interval_changed = false

    if label then
        local is_last_ch = list and (current + 1) >= #list
        if is_last_ch and label == "ED" and has_next_playlist_item() then
            is_last_ed = true
        end
        if current ~= state.current_chapter_idx then
            state.current_chapter_idx = current
            interval_changed = true
        end
    elseif #state.aniskip_intervals > 0 then
        local iv, iv_idx = find_active_aniskip_interval(time)
        if iv then
            label = iv.label
            target_time = iv.end_time
            local duration = mp.get_property_number("duration", 0) or 0
            if label == "ED" and duration > 0 and (duration - iv.end_time) < 15 and has_next_playlist_item() then
                is_last_ed = true
            end
            if iv_idx ~= state.active_aniskip_idx then
                state.active_aniskip_idx = iv_idx
                interval_changed = true
            end
        end
    end

    if not label then
        state.current_chapter_idx = -1
        state.active_aniskip_idx = -1
        state.active_target_time = nil
        state.active_next_ep = false
        paint_canvas("")
        clear_bindings()
        if #state.aniskip_intervals == 0 then
            stop_tick_timer()
        end
        return
    end

    if interval_changed then
        state.remaining_seconds = opts.timeout
    end

    -- Check auto-skip for AniSkip intervals
    if target_time then
        local should_auto_skip = (opts.mode == "auto_all" and (label == "OP" or (label == "ED" and (not is_last_ed or opts.auto_next_on_ed))))
            or (opts.mode == "auto_op" and label == "OP")
        if should_auto_skip then
            state.active_label = label
            state.active_target_time = target_time
            state.active_next_ep = is_last_ed
            skip_action()
            return
        end
    end

    local is_paused = mp.get_property_bool("pause")
    if not is_paused then
        state.remaining_seconds = state.remaining_seconds - 0.1
    end

    if state.remaining_seconds > 0 then
        local is_hovering = check_mouse_hover()
        state.active_label = label
        state.active_target_time = target_time
        state.active_next_ep = is_last_ed
        draw_button(label, math.ceil(state.remaining_seconds), is_hovering, is_last_ed)

        if is_hovering and not state.mouse_bound then
            mp.add_forced_key_binding("MBTN_LEFT", "mouse-skip-action", skip_action)
            state.mouse_bound = true
        elseif not is_hovering and state.mouse_bound then
            mp.remove_key_binding("mouse-skip-action")
            state.mouse_bound = false
        end

        if not state.key_bound then
            mp.add_forced_key_binding(opts.skip_key, "skip-intro-action", skip_action)
            state.key_bound = true
        end
    else
        paint_canvas("")
        clear_bindings()
        if #state.aniskip_intervals == 0 then
            stop_tick_timer()
        end
    end
end

state.tick_timer = mp.add_periodic_timer(0.1, on_tick)
state.tick_timer:stop()

local function evaluate_active_chapter()
    if not opts.enabled or opts.mode == "off" or state.is_skipping then return end
    local current = mp.get_property_number("chapter")
    local list = state.cached_chapters
    local ch_entry = (current ~= nil and list) and list[current + 1] or nil
    local label = ch_entry and ch_entry.parsed_label or nil

    if label then
        local is_last_ch = list and (current + 1) >= #list
        local is_last_ed = (is_last_ch and label == "ED" and has_next_playlist_item())
        state.current_chapter_idx = current
        state.active_label = label
        state.active_target_time = nil
        state.active_next_ep = is_last_ed

        local should_auto_skip = false
        if opts.mode == "auto_all" then
            if label == "OP" or label == "Intro" then
                should_auto_skip = true
            elseif label == "ED" and (not is_last_ch or (is_last_ed and opts.auto_next_on_ed)) then
                should_auto_skip = true
            end
        elseif opts.mode == "auto_op" and (label == "OP" or label == "Intro") then
            should_auto_skip = true
        end

        if should_auto_skip and ((not is_last_ch) or is_last_ed) then
            mp.add_timeout(0.2, function()
                if not state.is_skipping and opts.enabled and not is_uosc_menu_open() then
                    state.active_label = label
                    state.active_target_time = nil
                    state.active_next_ep = is_last_ed
                    skip_action()
                end
            end)
            return
        end

        if is_last_ch and not is_last_ed then
            state.current_chapter_idx = -1
            paint_canvas("")
            clear_bindings()
            return
        end

        state.remaining_seconds = opts.timeout
        state.tick_timer:resume()
    else
        state.current_chapter_idx = -1
        state.active_target_time = nil
        state.active_next_ep = false
        paint_canvas("")
        clear_bindings()
        if #state.aniskip_intervals == 0 then
            stop_tick_timer()
        end
    end
end

-- ── Optional AniSkip lookup (Jikan + AniSkip API, cached locally) ─────────────
local function url_encode(str)
    if not str then return "" end
    str = str:gsub("([^%w%-_%.~])", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    return str
end

local function sanitize_key(str)
    return (str:lower():gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", ""))
end

local function parse_anime_title_and_ep(filename)
    if not filename then return nil, nil end
    local clean = filename:gsub("%.%w+$", "")
    clean = clean:gsub("%b[]", " "):gsub("%b()", " ")
    clean = clean:gsub("_", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")

    local title, ep = clean:match("^(.-)%s*%-%s*(%d%d?%d?)%s*$")
    if not title then
        title, ep = clean:match("^(.-)%s+[Ee][Pp]?%.?(%d%d?%d?)%s*$")
    end
    if not title then
        title, ep = clean:match("^(.-)%s+[Ss]%d+[Ee](%d%d?%d?)%s*$")
    end
    if title and ep then
        title = title:gsub("^%s+", ""):gsub("%s+$", "")
        local ep_num = tonumber(ep)
        if #title >= 2 and ep_num and ep_num > 0 then
            return title, ep_num
        end
    end
    return nil, nil
end

local function apply_aniskip_intervals(raw_data)
    local intervals = {}
    if type(raw_data) == "table" and raw_data.found and type(raw_data.results) == "table" then
        for _, res in ipairs(raw_data.results) do
            local iv = res.interval
            if iv and tonumber(iv.startTime) and tonumber(iv.endTime) then
                local st = res.skipType
                local lbl = (st == "op" or st == "mixed-op") and "OP" or ((st == "ed" or st == "mixed-ed") and "ED" or nil)
                if lbl then
                    table.insert(intervals, {
                        label = lbl,
                        start_time = tonumber(iv.startTime),
                        end_time = tonumber(iv.endTime)
                    })
                end
            end
        end
    end
    state.aniskip_intervals = intervals
    if #intervals > 0 and opts.enabled then
        msg.info("AniSkip loaded " .. #intervals .. " interval(s)")
        state.tick_timer:resume()
    end
end

local function fetch_aniskip_if_needed()
    if not opts.aniskip_enabled or not opts.enabled then return end
    if has_chapter_op_or_ed() then return end

    local path = mp.get_property("path")
    if not path or path:match("^%a+://") then return end
    local _, filename = utils.split_path(path)
    local title, ep_num = parse_anime_title_and_ep(filename)
    if not title or not ep_num then return end

    local my_session = state.aniskip_session
    local cache_dir = resolve_aniskip_cache_dir()
    local cache_file = utils.join_path(cache_dir, sanitize_key(title) .. "_ep" .. tostring(ep_num) .. ".json")

    local f = io.open(cache_file, "r")
    if f then
        local content = f:read("*all")
        f:close()
        local cached = content and utils.parse_json(content)
        if cached then
            apply_aniskip_intervals(cached)
            return
        end
    end

    local jikan_url = "https://api.jikan.moe/v4/anime?limit=1&q=" .. url_encode(title)
    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        args = {"curl", "-s", "--connect-timeout", "5", "--max-time", "8", jikan_url},
        capture_stdout = true,
        capture_stderr = true,
    }, function(ok, res)
        if state.aniskip_session ~= my_session then return end
        if not ok or not res or res.status ~= 0 or not res.stdout then return end
        local jdata = utils.parse_json(res.stdout)
        local mal_id = jdata and jdata.data and jdata.data[1] and jdata.data[1].mal_id
        if not mal_id then return end

        local aniskip_url = string.format(
            "https://api.aniskip.com/v2/skip-times/%d/%d?types=op&types=ed&episodeLength=0",
            mal_id, ep_num
        )
        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            args = {"curl", "-s", "--connect-timeout", "5", "--max-time", "8", aniskip_url},
            capture_stdout = true,
            capture_stderr = true,
        }, function(ok2, res2)
            if state.aniskip_session ~= my_session then return end
            if not ok2 or not res2 or res2.status ~= 0 or not res2.stdout then return end
            local adata = utils.parse_json(res2.stdout)
            if not adata then return end
            ensure_dir(cache_dir)
            local wf = io.open(cache_file, "w")
            if wf then
                wf:write(res2.stdout)
                wf:close()
            end
            apply_aniskip_intervals(adata)
        end)
    end)
end

local function update_chapter_cache()
    state.aniskip_session = state.aniskip_session + 1
    state.aniskip_intervals = {}
    state.active_aniskip_idx = -1
    state.active_target_time = nil
    state.active_next_ep = false

    local raw = mp.get_property_native("chapter-list") or {}
    for _, ch in ipairs(raw) do
        ch.parsed_label = get_chapter_label(ch.title)
    end
    state.cached_chapters = raw
    state.is_skipping = false
    state.current_chapter_idx = -1
    paint_canvas("")
    clear_bindings()
    evaluate_active_chapter()
    fetch_aniskip_if_needed()
end

local function apply_skip_mode(new_mode, notify)
    if not mode_labels[new_mode] then new_mode = "manual" end
    opts.mode = new_mode
    opts.enabled = (new_mode ~= "off")
    save_skip_conf()
    sync_skip_props()
    if not opts.enabled then
        paint_canvas("")
        state.is_skipping = false
        state.current_chapter_idx = -1
        state.active_aniskip_idx = -1
        clear_bindings()
        stop_tick_timer()
    else
        evaluate_active_chapter()
        if #state.aniskip_intervals > 0 then
            state.tick_timer:resume()
        else
            fetch_aniskip_if_needed()
        end
    end
    if notify then
        mp.commandv("script-message-to", "uosc", "dynamic-island-message", "⏭️ Salto OP/ED: " .. mode_labels[new_mode])
    end
end

mp.register_script_message("set-skip-intro-mode", function(mode)
    apply_skip_mode(mode, true)
end)

mp.register_script_message("cycle-skip-intro-mode", function()
    local order = {"manual", "auto_op", "auto_all", "off"}
    local idx = 1
    for i, m in ipairs(order) do
        if m == opts.mode then idx = i; break end
    end
    local next_m = order[(idx % #order) + 1]
    apply_skip_mode(next_m, true)
end)

mp.register_script_message("toggle-skip-auto-next-ed", function()
    opts.auto_next_on_ed = not opts.auto_next_on_ed
    save_skip_conf()
    sync_skip_props()
    mp.commandv("script-message-to", "uosc", "dynamic-island-message",
        "⏭️ Pasar al sig. episodio tras ED final: " .. (opts.auto_next_on_ed and "ACTIVADO" or "DESACTIVADO"))
end)

mp.register_script_message("toggle-aniskip", function()
    opts.aniskip_enabled = not opts.aniskip_enabled
    save_skip_conf()
    sync_skip_props()
    if opts.aniskip_enabled then
        fetch_aniskip_if_needed()
    else
        state.aniskip_session = state.aniskip_session + 1
        state.aniskip_intervals = {}
        state.active_aniskip_idx = -1
    end
    mp.commandv("script-message-to", "uosc", "dynamic-island-message",
        "🌐 AniSkip (sin capítulos): " .. (opts.aniskip_enabled and "ACTIVADO" or "DESACTIVADO"))
end)

mp.register_script_message("skip-fixed-intro", function()
    mp.commandv("no-osd", "seek", "85", "relative")
    mp.commandv("script-message-to", "uosc", "dynamic-island-message", "⏭️ Salto rápido (+85s)", "2")
end)

mp.register_script_message("toggle-state", function(val)
    apply_skip_mode(val == "true" and "manual" or "off", false)
end)

mp.observe_property("chapter", "number", function()
    evaluate_active_chapter()
end)

mp.register_event("file-loaded", update_chapter_cache)
