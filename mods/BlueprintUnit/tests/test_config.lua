-- test_config.lua: bpu_config load/save/migration checks. Run: lua test_config.lua (from any dir). Exit code 1 when a check fails.
local dir = (arg and arg[0] or ""):match("^(.*[/\\])") or "./"
package.path = dir .. "../Scripts/?.lua;" .. package.path
local C = require("bpu_config")

local pass, fail = 0, 0
local function check(name, cond)
    if cond then pass = pass + 1; print("PASS " .. name) else fail = fail + 1; print("FAIL " .. name) end
end

local SEP = package.config:sub(1, 1)
local TMP = os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp"
local prefix = TMP .. SEP .. "bpu_cfg_" .. os.time() .. "_"
local NAMES = { "config.json", "restore_off.txt", "probe_on.txt" }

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
local function ex(name) return rd(prefix .. name) ~= nil end
local function clean()
    for _, n in ipairs(NAMES) do os.remove(prefix .. n) end
end
local traces = {}
local function trace(m) traces[#traces + 1] = m end

-- (a) nothing -> defaults, no file created
clean()
local cfg = C.load(prefix, trace)
check("a defaults", cfg.restore == true and cfg.probe == false)
check("a no config.json created", not ex("config.json"))

-- (b) restore_off.txt only
clean()
wr(prefix .. "restore_off.txt", "")
cfg = C.load(prefix, trace)
check("b restore false", cfg.restore == false and cfg.probe == false)
check("b config.json written", ex("config.json"))
check("b restore_off.txt removed", not ex("restore_off.txt"))

-- (c) probe_on.txt only
clean()
wr(prefix .. "probe_on.txt", "")
cfg = C.load(prefix, trace)
check("c probe true", cfg.probe == true and cfg.restore == true)
check("c probe_on.txt removed", not ex("probe_on.txt"))

-- (d) both txt
clean()
wr(prefix .. "restore_off.txt", "")
wr(prefix .. "probe_on.txt", "")
cfg = C.load(prefix, trace)
check("d restore false probe true", cfg.restore == false and cfg.probe == true)
check("d both txt removed", not ex("restore_off.txt") and not ex("probe_on.txt"))

-- (e) config {"restore":false}
clean()
wr(prefix .. "config.json", '{"restore":false}')
cfg = C.load(prefix, trace)
check("e restore false probe false", cfg.restore == false and cfg.probe == false)

-- (f) garbage config -> defaults, bytes unchanged
clean()
wr(prefix .. "config.json", "garbage{")
local before = rd(prefix .. "config.json")
local n0 = #traces
local good
cfg, good = C.load(prefix, trace)
check("f defaults on garbage", cfg.restore == true and cfg.probe == false)
check("f good false", good == false)
check("f garbage bytes unchanged", rd(prefix .. "config.json") == before)
check("f one trace line", #traces == n0 + 1)

-- (f2) garbage config + restore_off.txt -> restore false in memory, txt kept
clean()
wr(prefix .. "config.json", "garbage{")
wr(prefix .. "restore_off.txt", "")
before = rd(prefix .. "config.json")
cfg = C.load(prefix, trace)
check("f2 restore false in memory", cfg.restore == false)
check("f2 restore_off.txt kept", ex("restore_off.txt"))
check("f2 garbage bytes unchanged", rd(prefix .. "config.json") == before)

-- (g) wrong type -> default
clean()
wr(prefix .. "config.json", '{"restore":"no"}')
cfg = C.load(prefix, trace)
check("g wrong type restore true", cfg.restore == true)

-- (h) config restore:true + restore_off.txt -> txt wins, file updated
clean()
wr(prefix .. "config.json", '{"restore":true}')
wr(prefix .. "restore_off.txt", "")
cfg = C.load(prefix, trace)
check("h txt wins", cfg.restore == false)
check("h txt removed", not ex("restore_off.txt"))
check("h file updated", (rd(prefix .. "config.json") or ""):find('"restore":false', 1, true) ~= nil)

-- (i) save then load roundtrip
clean()
check("i save ok", C.save(prefix, { restore = false, probe = true }) == true)
check("i exact text", rd(prefix .. "config.json") == '{"version":1,"restore":false,"probe":true}')
cfg, good = C.load(prefix, trace)
check("i roundtrip", cfg.restore == false and cfg.probe == true)
check("i good true", good == true)

clean()
print(string.format("%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
