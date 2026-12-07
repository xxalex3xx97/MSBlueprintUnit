-- test_probe.lua: bpu_live probe_start + io.restore_mode read/write config.json. Run: lua test_probe.lua (from any dir). Exit code 1 when a check fails.
local dir = (arg and arg[0] or ""):match("^(.*[/\\])") or "./"
local scripts = dir .. "../Scripts/"
package.path = scripts .. "?.lua;" .. package.path

-- bpu_live takes MOD_DIR from its own file location (<dir>/../), so load a copy from a temp Scripts folder:
-- config.json then lands in the temp folder, never in the repo.
local SEP = package.config:sub(1, 1)
local TMP = os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp"
local root = TMP .. SEP .. "bpu_probe_" .. os.time()
local sdir = root .. SEP .. "Scripts" .. SEP
os.execute(SEP == "\\" and ('mkdir "' .. sdir .. '" 2>nul') or ('mkdir -p "' .. sdir .. '"'))
do
    local src = assert(io.open(scripts .. "bpu_live.lua", "rb"))
    local s = src:read("a")
    src:close()
    local dst = assert(io.open(sdir .. "bpu_live.lua", "wb"))
    dst:write(s)
    dst:close()
end
local Live = dofile(sdir .. "bpu_live.lua")
local mio = Live.make_io({ buildables = {}, plan_mod = require("bpu_plan") })

local pass, fail = 0, 0
local function check(name, cond)
    if cond then pass = pass + 1; print("PASS " .. name) else fail = fail + 1; print("FAIL " .. name) end
end
local function wr(path, s)
    local f = assert(io.open(path, "wb"))
    f:write(s)
    f:close()
end
local function rd(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end
local CFG = root .. SEP .. "config.json"
local function clean()
    os.remove(CFG)
    os.remove(root .. SEP .. "restore_off.txt")
    os.remove(root .. SEP .. "probe_on.txt")
    os.remove(root .. SEP .. "bpu_trace.log")
end

-- probe_start: probe false -> nil, file untouched
clean()
wr(CFG, '{"version":1,"restore":true,"probe":false}')
local before = rd(CFG)
check("probe false -> nil", Live.probe_start({}, nil, nil) == nil)
check("probe false -> config untouched", rd(CFG) == before)

-- probe_start: probe true -> tick fn, config rewritten probe:false
clean()
wr(CFG, '{"version":1,"restore":true,"probe":true}')
local tick = Live.probe_start({}, nil, nil)
check("probe true -> function", type(tick) == "function")
check("probe true -> config probe:false", rd(CFG) == '{"version":1,"restore":true,"probe":false}')

-- one-shot: second start after the first one is nil
check("one-shot: second start -> nil", Live.probe_start({}, nil, nil) == nil)

-- probe_on.txt marker migrates into config, then one-shot
clean()
wr(root .. SEP .. "probe_on.txt", "")
check("probe_on.txt -> function", type(Live.probe_start({}, nil, nil)) == "function")
check("probe_on.txt -> config probe:false", (rd(CFG) or ""):find('"probe":false', 1, true) ~= nil)
check("probe_on.txt removed", rd(root .. SEP .. "probe_on.txt") == nil)

-- io.restore_mode: restore:false -> "off"
clean()
wr(CFG, '{"version":1,"restore":false,"probe":false}')
check("restore:false -> off", mio.restore_mode() == "off")

-- io.restore_mode: restore:true -> "on"
wr(CFG, '{"version":1,"restore":true,"probe":false}')
check("restore:true -> on", mio.restore_mode() == "on")

-- io.restore_mode: no config -> "on" (default)
clean()
check("no config -> on", mio.restore_mode() == "on")

-- io.restore_mode: restore_off.txt alone -> "off" (migrated)
wr(root .. SEP .. "restore_off.txt", "")
check("restore_off.txt -> off", mio.restore_mode() == "off")
check("restore_off.txt removed", rd(root .. SEP .. "restore_off.txt") == nil)

clean()
os.remove(sdir .. "bpu_live.lua")
os.remove(root .. SEP .. "Scripts")
os.remove(root)
print(string.format("%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
