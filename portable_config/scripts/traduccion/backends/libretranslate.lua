local mp = require "mp"
local msg = require "mp.msg"
local utils = require "mp.utils"

local M = {}

local SEP = "※※※"

local function chunk_lines(lines, max_lines)
    local chunks = {}
    local i = 1
    while i <= #lines do
        local chunk = {}
        for j = i, math.min(i + max_lines - 1, #lines) do
            table.insert(chunk, lines[j])
        end
        table.insert(chunks, chunk)
        i = i + max_lines
    end
    return chunks
end

local function resolve_cache_base()
    local env_dir = os.getenv("MPV_ANITHEATER_CACHE_DIR")
    if env_dir and env_dir ~= "" then return env_dir end
    local cache_dir = mp.command_native({"expand-path", "~~cache/"})
    if cache_dir and cache_dir ~= "" then return cache_dir end
    return mp.command_native({"expand-path", "~~/cache"})
end

local cached_temp_dir = nil
local function ensure_temp_dir()
    if cached_temp_dir then return cached_temp_dir end
    local temp_dir = utils.join_path(resolve_cache_base(), "traduccion")
    local info = utils.file_info(temp_dir)
    if not info or not info.is_dir then
        local is_windows = package.config:sub(1, 1) == "\\"
        if is_windows then
            local clean_dir = (temp_dir:gsub("/", "\\"))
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
                args = {"mkdir", "-p", temp_dir},
                capture_stdout = true,
                capture_stderr = true
            })
        end
    end
    cached_temp_dir = temp_dir
    return temp_dir
end

local function split_http_response(stdout)
    if not stdout or stdout == "" then return "", 0 end
    local body, code_str = stdout:match("^(.*)\n(%d%d%d)%s*$")
    if body then
        return body, tonumber(code_str) or 0
    end
    local only_code = stdout:match("^(%d%d%d)%s*$")
    if only_code then
        return "", tonumber(only_code) or 0
    end
    return stdout, 0
end

function M.translate(texts, target_lang, callback, session_id, on_progress, cfg, is_session_active_fn)
    if #texts == 0 then
        callback(true, {})
        return
    end

    local endpoint = (cfg and cfg.libretranslate_url and cfg.libretranslate_url ~= "")
        and cfg.libretranslate_url
        or "http://127.0.0.1:5000/translate"
    local api_key = cfg and cfg.libretranslate_api_key or ""

    local function active()
        if is_session_active_fn then
            return is_session_active_fn(session_id)
        end
        return true
    end

    local chunks = chunk_lines(texts, 40)
    local results = {}
    local pending = #chunks
    local completed = 0
    local has_error = false
    local max_retries = 3
    local retry_delays = {2, 5, 10}
    local max_concurrent = 2
    local next_chunk_idx = 1

    local temp_dir = ensure_temp_dir()
    local temp_id = tostring(os.time()) .. tostring(math.random(1000, 9999))

    local send_chunk
    local function dispatch_next()
        if not active() or has_error then return end
        if next_chunk_idx <= #chunks then
            local idx = next_chunk_idx
            next_chunk_idx = next_chunk_idx + 1
            send_chunk(idx, 0)
        end
    end

    send_chunk = function(i, retry_count)
        if not active() or has_error then return end

        local chunk = chunks[i]
        local joined = table.concat(chunk, "\n" .. SEP .. "\n")
        local req = {
            q = joined,
            source = "auto",
            target = (target_lang or "es"):lower(),
            format = "text",
        }
        if api_key ~= "" then
            req.api_key = api_key
        end

        local payload = utils.format_json(req)
        if not payload then
            msg.error("LibreTranslate: failed to serialize JSON payload")
            has_error = true
            callback(false)
            return
        end

        local temp_file = utils.join_path(temp_dir, "mpv_tr_lt_" .. temp_id .. "_" .. i .. "_" .. retry_count .. ".json")
        local f = io.open(temp_file, "wb")
        if f then
            f:write(payload)
            f:close()
        end

        local args = {
            "curl", "-s",
            "--connect-timeout", "5",
            "--max-time", "25",
            "-w", "\n%{http_code}",
            "-H", "Content-Type: application/json",
            "--data-binary", "@" .. temp_file,
            endpoint
        }

        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            args = args,
            capture_stdout = true,
            capture_stderr = true
        }, function(success, res, err)
            os.remove(temp_file)

            if not active() or has_error then return end

            local body, http_code = split_http_response(res and res.stdout or "")
            local is_retryable = (http_code == 0 or http_code == 429 or http_code >= 500)
            local data = (success and res and res.status == 0 and http_code >= 200 and http_code < 300)
                and utils.parse_json(body) or nil

            if not data or not data.translatedText then
                if is_retryable and retry_count < max_retries then
                    local delay = retry_delays[retry_count + 1] or 10
                    msg.warn(string.format("LibreTranslate chunk %d failed (HTTP %d, attempt %d/%d). Retrying in %ds...", i, http_code, retry_count + 1, max_retries + 1, delay))
                    mp.add_timeout(delay, function()
                        if active() and not has_error then
                            send_chunk(i, retry_count + 1)
                        end
                    end)
                    return
                else
                    msg.error("LibreTranslate request failed permanently (chunk " .. i .. ", HTTP " .. tostring(http_code) .. "): " .. tostring(body ~= "" and body or (res and res.stderr or err)))
                    has_error = true
                    callback(false)
                    return
                end
            end

            local translated_full = tostring(data.translatedText):gsub("\r", "")
            local translated_chunk = {}
            for part in (translated_full .. SEP):gmatch("(.-)" .. SEP) do
                part = part:gsub("^\n+", ""):gsub("\n+$", "")
                table.insert(translated_chunk, part)
            end

            while #translated_chunk > #chunk do
                local extra = table.remove(translated_chunk)
                if extra and extra ~= "" then
                    translated_chunk[#translated_chunk] = translated_chunk[#translated_chunk] .. " " .. extra
                end
            end
            while #translated_chunk < #chunk do
                local missing_idx = #translated_chunk + 1
                table.insert(translated_chunk, chunk[missing_idx] or "")
            end

            results[i] = translated_chunk
            pending = pending - 1
            completed = completed + 1

            if on_progress then
                on_progress(completed, #chunks)
            end

            if pending == 0 then
                local all_translated = {}
                for j = 1, #chunks do
                    for _, t in ipairs(results[j] or {}) do
                        table.insert(all_translated, t)
                    end
                end
                callback(true, all_translated)
            else
                dispatch_next()
            end
        end)
    end

    for _ = 1, math.min(max_concurrent, #chunks) do
        dispatch_next()
    end
end

return M
