--!nonstrict
-- Starts the clipboard watcher itself; no systemd service needed.
local hide_at = 0
local last_shown = 0
local last_key = nil
local last_preview = ""
local first = true
local helper_path = nil

local function get_max_chars()
    local v = noctalia.getConfig("max_chars")
    if type(v) ~= "number" then return 120 end
    if v < 10 then return 10 end
    if v > 2000 then return 2000 end
    return math.floor(v)
end

local function get_duration_ms()
    local v = noctalia.getConfig("duration_ms")
    if type(v) ~= "number" then return 3000 end
    if v < 300 then return 300 end
    if v > 60000 then return 60000 end
    return math.floor(v)
end

local function get_show_image()
    local v = noctalia.getConfig("show_image_preview")
    if v == false then return false end
    return true
end

local function get_hide_sensitive()
    local v = noctalia.getConfig("hide_sensitive")
    if v == false then return false end
    return true
end

local function shell_quote(value)
    return "'" .. string.gsub(value, "'", "'\\''") .. "'"
end

local function cleanup_preview()
    if last_preview ~= "" then
        noctalia.removeFile(last_preview)
        last_preview = ""
    end
end

local function trim_text(text)
    local max_chars = get_max_chars()
    if #text <= max_chars then return text end
    return string.sub(text, 1, max_chars) .. "..."
end

local function show(text, preview)
    preview = preview or ""
    local now = noctalia.nowMs()
    local key = text .. "|" .. preview

    -- Bundle multiple events for the same copy (e.g. images).
    if hide_at > now and key == last_key then return end
    if now - last_shown < 500 then return end

    -- Remove old preview file when it is no longer needed.
    if last_preview ~= "" and preview ~= last_preview then
        noctalia.removeFile(last_preview)
        last_preview = ""
    end

    last_shown = now
    last_key = key
    if preview ~= "" then last_preview = preview end

    noctalia.state.set("clipboard_text", text)
    noctalia.state.set("clipboard_preview", preview)
    hide_at = now + get_duration_ms()
    noctalia.layer.show("toast")
end

local function start_stream()
    local plugin_dir = noctalia.pluginDir()
    if plugin_dir == nil then
        noctalia.log("clipboard-toast: pluginDir() is nil, watcher not started")
        return
    end

    local helper = plugin_dir .. "/clipboard-line.sh"
    helper_path = helper
    local show_image = get_show_image() and "1" or "0"
    local hide_sensitive = get_hide_sensitive() and "1" or "0"
    local cmd = "sh " .. shell_quote(helper) .. " --cleanup && CLIPBOARD_TOAST_SHOW_IMAGE=" .. show_image
        .. " CLIPBOARD_TOAST_HIDE_SENSITIVE=" .. hide_sensitive
        .. " wl-paste --watch sh " .. shell_quote(helper)

    -- wl-paste --watch emits one line per change: "state|text".
    -- The first event on startup is ignored (avoids a toast on load).
    noctalia.runStream(cmd, function(line)
        if line == "" then return end

        local state, text = string.match(line, "^([^|]*)|(.*)$")
        local preview = ""
        if state == "image" and text and text ~= "1" and text ~= "0" then
            preview = text
        end

        if first then
            first = false
            if preview ~= "" then noctalia.removeFile(preview) end
            return
        end

        if state == "nil" or state == "clear" then
            if preview ~= "" then noctalia.removeFile(preview) end
            return
        end

        local now = noctalia.nowMs()
        local msg = ""
        if state == "sensitive" then
            if get_hide_sensitive() then
                msg = noctalia.tr("toast.sensitive_hidden")
                preview = ""
            else
                msg = noctalia.tr("toast.sensitive")
                preview = ""
            end
        elseif state == "image" then
            if get_show_image() and preview ~= "" then
                msg = noctalia.tr("toast.image")
            else
                if preview ~= "" and preview ~= last_preview then
                    noctalia.removeFile(preview)
                end
                msg = noctalia.tr("toast.image")
                preview = ""
            end
        else
            msg = trim_text(text or "")
            preview = ""
        end

        local key = msg .. "|" .. preview
        if (hide_at > now and key == last_key) or (now - last_shown < 500) then
            if preview ~= "" and preview ~= last_preview then
                noctalia.removeFile(preview)
            end
            return
        end

        show(msg, preview)
    end)
end

function onExit()
    cleanup_preview()
    if helper_path ~= nil then
        noctalia.runAsync({ "sh", helper_path, "--cleanup" })
    end
end

start_stream()

noctalia.setUpdateInterval(100)
function update()
    if hide_at > 0 and noctalia.nowMs() >= hide_at then
        noctalia.layer.hide("toast")
        cleanup_preview()
        hide_at = 0
    end
end

-- For manual testing via IPC.
function onIpc(event, payload)
    if event == "show" then
        show(trim_text(payload or ""), "")
    elseif event == "hide" then
        noctalia.layer.hide("toast")
        cleanup_preview()
        hide_at = 0
    end
end
