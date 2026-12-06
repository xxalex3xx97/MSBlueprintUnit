-- bpu_config.lua: Blueprint Unit settings in <prefix>config.json ({"version":1,"restore":..,"probe":..}).
-- Migrates the old marker files at each load: restore_off.txt -> restore=false, probe_on.txt -> probe=true.
-- A bad config file is never overwritten; the markers then apply in memory only and stay on disk.
-- Pure Lua 5.4, no game globals. Uses bpu_json for reading.

local J = require("bpu_json")
local M = {}

local CONFIG, RESTORE_OFF, PROBE_ON = "config.json", "restore_off.txt", "probe_on.txt"

function M.defaults()
    return { restore = true, probe = false }
end

local function exists(path)
    local ok, r = pcall(function()
        local f = _G.io.open(path, "rb")
        if f then f:close() return true end
        return false
    end)
    return ok and r == true
end

local function read(path)
    local ok, s = pcall(function()
        local f = _G.io.open(path, "rb")
        if not f then return nil end
        local d = f:read("a")
        f:close()
        return d
    end)
    if ok then return s end
    return nil
end

local function write(path, text)
    local ok, r = pcall(function()
        local f = _G.io.open(path, "wb")
        if not f then return false end
        local okw = f:write(text)
        f:close()
        return okw ~= nil
    end)
    return ok and r == true
end

function M.save(prefix, cfg)
    local text = string.format('{"version":1,"restore":%s,"probe":%s}',
        cfg.restore and "true" or "false", cfg.probe and "true" or "false")
    return write(prefix .. CONFIG, text)
end

function M.load(prefix, trace)
    local cfg = M.defaults()
    local cfgPath = prefix .. CONFIG
    local restoreTxt, probeTxt = prefix .. RESTORE_OFF, prefix .. PROBE_ON
    local hasConfig = exists(cfgPath)
    local hasRestoreOff, hasProbeOn = exists(restoreTxt), exists(probeTxt)
    local good = true

    if hasConfig then
        local text = read(cfgPath)
        local v, err = nil, nil
        if text then v, err = J.decode(text) end
        if type(v) == "table" then
            if type(v.restore) == "boolean" then cfg.restore = v.restore end
            if type(v.probe) == "boolean" then cfg.probe = v.probe end
        else
            good = false
            if trace then
                trace("bpu config: " .. cfgPath .. " is not valid (" .. tostring(err or "not an object") .. "); using defaults")
            end
        end
    end

    if hasRestoreOff then cfg.restore = false end
    if hasProbeOn then cfg.probe = true end

    if good and (hasRestoreOff or hasProbeOn) then
        if M.save(prefix, cfg) then
            if hasRestoreOff then pcall(os.remove, restoreTxt) end
            if hasProbeOn then pcall(os.remove, probeTxt) end
        elseif trace then
            trace("bpu config: could not write " .. cfgPath .. "; marker files kept")
        end
    end
    return cfg, good
end

return M
