-- bpu_live: game adapter for Blueprint Unit. The only file that reads UE4SS globals (FindAllOf, FindFirstOf).
-- Every game read is pcall-guarded. valid(o) = o:IsValid() == true, so tests can pass plain tables.
-- Pure modules (bpu_plan, bpu_build) never see this file; they get the values it returns.
-- Never call ForEach on a TrivialObject: each() checks for it first (P0 R1d).

local L = {}
local Blk = require("bpu_blocks")
L.mscore = nil  -- set by main.lua (the MSCore handle, factory_native.read_station)

-- game class names come from MSCore (class(logical), 0.8.10+). nil = MSCore too old: that lookup is off.
local warnedOld = false
local function mscls(k)
    local M = L.mscore
    local f = M and M.class
    if type(f) ~= "function" then
        if not warnedOld then warnedOld = true; print("[BPU] MSCore too old (needs 0.8.10): container and station lookups are off\n") end
        return nil
    end
    local ok, n = pcall(f, k)
    return ok and n or nil
end

-- Trace trail for native crashes: print + append to <mod dir>bpu_trace.log (open/append/flush/close per call).
local MOD_DIR = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "../"   -- Mods/BlueprintUnit/, not the process cwd
local TRACE_PATH = MOD_DIR .. "bpu_trace.log"
-- ponytail: cap bpu_trace.log: truncate at start when over 2 MB
pcall(function()
    local f = io.open(TRACE_PATH, "rb")
    if f then
        local n = f:seek("end"); f:close()
        if n and n > 2 * 1024 * 1024 then local w = io.open(TRACE_PATH, "wb"); if w then w:close() end end
    end
end)
local function TRACE(m)
    m = tostring(m)
    print("[BPUnit] " .. m)
    pcall(function()
        local f = io.open(TRACE_PATH, "a")
        if f then
            f:write(os.date("%Y-%m-%d %H:%M:%S ") .. m .. "\n")
            f:flush()
            f:close()
        end
    end)
end
L.trace = TRACE

-- many lines, one io open (prints each line too)
local function TRACE_MANY(lines)
    for _, m in ipairs(lines) do print("[BPUnit] " .. m) end
    pcall(function()
        local f = io.open(TRACE_PATH, "a")
        if f then
            local ts = os.date("%Y-%m-%d %H:%M:%S ")
            for _, m in ipairs(lines) do f:write(ts .. m .. "\n") end
            f:flush()
            f:close()
        end
    end)
end

local function rd(o, k)
    if o == nil then return nil end
    local ok, v = pcall(function() return o[k] end)
    if ok then return v end
    return nil
end

local function unw(x)
    if type(x) == "userdata" then
        local ok, r = pcall(function() return x:get() end)
        if ok and r ~= nil then return r end
    end
    return x
end

local function valid(o)
    if type(o) ~= "table" and type(o) ~= "userdata" then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function nm(o)
    -- IsValid before GetFName: a native call on a freed UObject crashes the game (access violation), pcall cannot catch it
    local okV, v = pcall(function() return o:IsValid() end)
    if not okV or v ~= true then return "" end
    local ok, s = pcall(function() return o:GetFName():ToString() end)
    if ok and type(s) == "string" then return s end
    return ""
end

-- "/Game/Path/BP_X.BP_X_C" or "BlueprintGeneratedClass /Game/BP_X.BP_X_C" -> "BP_X"
local function short(s)
    s = tostring(s or "")
    s = s:match("([^/\\ ]+)$") or s
    s = s:match("^.*%.(.+)$") or s
    return (s:gsub("_C$", ""))
end

-- class short name of a UObject via GetClass():GetFName() (proven in P0 cls()).
-- Never call on struct values (Blocks / Machines / slot / ItemCost entries): structs have no GetClass.
local function clsname(o)
    local ok, s = pcall(function() return o:GetClass():GetFName():ToString() end)
    if ok and type(s) == "string" then return short(s) end
    return ""
end

-- array walker. Lua table: ipairs (a table holding only .get is unwrapped first).
-- userdata: ForEach when it exists; else a:get() once and retry; last resort GetArrayNum + index loop.
local function each(a, fn, depth)
    depth = depth or 0
    if a == nil or depth > 2 then return end
    if type(a) == "table" then
        if a[1] == nil and type(rawget(a, "get")) == "function" then
            return each(a:get(), fn, depth + 1)
        end
        for _, e in ipairs(a) do fn(e) end
        return
    end
    if type(a) ~= "userdata" then return end
    -- index loop first: TArray:ForEach callbacks leave the Lua stack inconsistent in UE4SS (later bogus errors like
    -- "bad argument #2 to 'for iterator'", "index a number value"); GetArrayNum + a[i] does not
    local okC, cnt = pcall(function() return a:GetArrayNum() end)
    if okC and type(cnt) == "number" then
        for i = 1, cnt do
            local okI, e = pcall(function() return a[i] end)
            if okI then fn(unw(e)) end
        end
        return
    end
    local okF, fe = pcall(function() return a.ForEach end)
    if okF and type(fe) == "function" then
        -- collect inside the native callback (no field reads there), process after it returns
        local items, n = {}, 0
        a:ForEach(function(_, e) n = n + 1; items[n] = unw(e) end)
        for i = 1, n do fn(items[i]) end
        return
    end
    local okG, g = pcall(function() return a:get() end)
    if okG and g ~= nil and g ~= a then return each(g, fn, depth + 1) end
    local okN, n = pcall(function() return a:GetArrayNum() end)
    if okN and type(n) == "number" then
        for i = 1, n do
            local okI, e = pcall(function() return a[i] end)
            if okI then fn(unw(e)) end
        end
    end
end

local function idOf(o)
    return unw(rd(o, "ID"))
end

local function find_by_id(sid)
    local c = mscls("station"); if not c then return nil end
    for _, s in ipairs(FindAllOf(c) or {}) do
        if valid(s) and nm(s):find("^Default__") == nil and idOf(s) == sid then return s end
    end
    return nil
end

-- Station id candidates, best first. GetFrame (pcall) first, then block.ParentID, then the block's own ID as a
-- last-resort key (matches a container only by coincidence). No reads on Blocks entries (structs): no ID scan.
local function station_ids(block)
    local out, seen = {}, {}
    local function add(v)
        if v ~= nil and not seen[v] then seen[v] = true; out[#out + 1] = v end
    end
    local okF, fr = pcall(function() return block:GetFrame() end)
    if okF and fr then add(idOf(fr)) end
    add(unw(rd(block, "ParentID")))
    add(idOf(block))
    return out
end

-- block: the station block the console is on. Container: BP_BPUnitStoreObj_01 with ParentID == a station id.
function L.find_unit(block, player_hint)
    if not valid(block) then return nil, "no block" end
    local cands = station_ids(block)
    local conts = {}
    local cc = mscls("container"); if not cc then return nil, "MSCore too old (needs 0.8.10)" end
    for _, c in ipairs(FindAllOf(cc) or {}) do
        if valid(c) and clsname(c) == "BP_BPUnitStoreObj_01" then conts[#conts + 1] = c end
    end
    local tl = { "find_unit block=" .. tostring(idOf(block)) .. " cands=" .. table.concat(cands, ",") .. " nconts=" .. #conts }
    for _, c in ipairs(conts) do
        tl[#tl + 1] = "  cont id=" .. tostring(idOf(c)) .. " parent=" .. tostring(unw(rd(c, "ParentID"))) .. " inv=" .. tostring(idOf(rd(c, "Inventory")))
    end
    TRACE_MANY(tl)
    local bid = idOf(block)
    local pool = {}
    for _, sid in ipairs(cands) do
        for _, c in ipairs(conts) do
            if unw(rd(c, "ParentID")) == sid then pool[#pool + 1] = c end
        end
        if #pool > 0 then break end
    end
    local cont
    if #pool == 1 then
        cont = pool[1]
    elseif #pool > 1 and type(bid) == "number" then
        -- ponytail: ID order guess (unit container id = smallest container id above its block id); confirm with the trace
        for _, c in ipairs(pool) do
            local cid = idOf(c)
            if type(cid) == "number" and cid > bid and (not cont or cid < idOf(cont)) then cont = c end
        end
    elseif #pool == 0 and #conts == 1 then
        cont = conts[1]
    end
    if not cont then return nil, "no Blueprint Unit container for block " .. tostring(bid) .. " on station " .. tostring(cands[1]) end
    TRACE("find_unit chosen cont=" .. tostring(idOf(cont)) .. " pool=" .. #pool)
    local station_id = unw(rd(cont, "ParentID"))
    local unit_inv = rd(cont, "Inventory")
    if unit_inv == nil then return nil, "unit inventory unreadable" end
    local st = find_by_id(station_id)
    if not st then return nil, "station object not found" end
    return { block = block, cont = cont, unit_inv = unit_inv, station = station_id, station_obj = st }
end

function L.player()
    return FindFirstOf("DMSPlayerObject")
end

-- MSCore 0.7.2 native read: one call per station gives blocks and machines (plain tables, no struct reads).
-- Cached per station id; snapshot() and reset() clear it.
local cache
local function station_data(st)
    local sid = idOf(st)
    if cache and cache.sid == sid then return cache end
    local FN = L.mscore and L.mscore.factory_native
    if not (FN and FN.read_station) then
        error("MSCore 0.7.2 or newer is needed (factory_native.read_station missing)", 0)
    end
    TRACE("read_station native sid=" .. tostring(sid))
    local b, m = FN.read_station(sid)
    if not b then error("read_station: " .. tostring(m), 0) end
    -- bid = live BlockID (MSCore 0.8.3), -1/nil when unreadable. id = bid (bpu_plan renames).
    -- mids = MachineIDs of the block's child machines (MSCore B row column 9): the dock rename matches on them.
    for _, x in ipairs(b) do
        if type(x.bid) == "number" and x.bid >= 0 then x.id = x.bid end
        x.mids = x.mids or {}
    end
    cache = { sid = sid, blocks = b, machines = m }
    TRACE("read_station done blocks=" .. #b .. " machines=" .. #m)
    return cache
end

function L.read_blocks(st)
    return station_data(st).blocks
end

function L.read_machines(st)
    return station_data(st).machines
end

local BUILDABLES
function L.read_buildables(F)
    if BUILDABLES then return BUILDABLES end
    BUILDABLES = {}
    for _, b in ipairs(FindAllOf("Buildable") or {}) do
        -- IsValid first: GetFName on a freed UObject is a native null deref (crash at address 0x18)
        local name = valid(b) and nm(b) or ""
        if name ~= "" and name:find("^Default__") == nil then
            local cost = {}
            TRACE("buildable " .. name)
            each(rd(b, "ItemCost"), function(c)
                cost[nm(rd(c, "Item"))] = unw(rd(c, "Amount"))
            end)
            -- the Buildable's own "Class" PROPERTY = machine class it builds (GetClass() would give "Buildable")
            BUILDABLES[name] = { bcls = short(nm(rd(b, "Class"))), cost = cost }
        end
    end
    return BUILDABLES
end

-- Recipe.Name is an FText: ToString() gives the text the game shows and the plan keys on.
L._recobj = {}
function L.read_recipes()
    local out = {}
    L._recobj = {}
    for _, r in ipairs(FindAllOf("Recipe") or {}) do
        if valid(r) then
            local okT, t = pcall(function() return rd(r, "Name"):ToString() end)
            if okT and type(t) == "string" then
                out[nm(r)] = t
                if L._recobj[t] == nil then L._recobj[t] = r end
            end
        end
    end
    return out
end

local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

-- Live overlay. The game's blueprint view (station.Blueprint.Machines, read_station) lags ~30 s behind a build, so after a
-- build run (io.note_build) its placed machines and removed ids are merged into every fresh read: placed machines not
-- matched in the fresh read by (bcls,x,y,h,rot) are added with a negative id, removed ids are dropped. A batch ends as soon
-- as the fresh read shows all its placed machines and none of its removed ids, or after OV_MS. Module level: survives reopen.
L.now = function() return os.clock() * 1000 end   -- ms clock (tests replace it)
local OV_MS = 120000
local OV = {}   -- batches { t = ms, placed = {plan machines}, removed = {ids} }

function L.note_build(placed, removed)
    if #placed + #removed == 0 then return end
    OV[#OV + 1] = { t = L.now(), placed = placed, removed = removed }
end

local function cell_key(e) return tostring(e.bcls) .. "|" .. tostring(e.x) .. "|" .. tostring(e.y) .. "|" .. tostring(e.h) .. "|" .. tostring(e.rot) end

-- fresh = read_machines list (not modified). Returns a new list: fresh minus removed ids, plus virtual placed machines.
function L.overlay(fresh)
    if #OV == 0 then return fresh end
    local now = L.now()
    local byKey, ids = {}, {}
    for k, e in ipairs(fresh) do
        if e.id ~= nil then ids[e.id] = true end
        local key = cell_key(e)
        byKey[key] = byKey[key] or {}
        table.insert(byKey[key], k)
    end
    local used, gone, virt, active = {}, {}, {}, {}
    for _, b in ipairs(OV) do
        if now - b.t < OV_MS then
            local complete = true
            for _, p in ipairs(b.placed) do
                local hit
                for _, k in ipairs(byKey[cell_key(p)] or {}) do
                    if not used[k] then hit = k break end
                end
                if hit then used[hit] = true else complete = false; virt[#virt + 1] = p end
            end
            for _, id in ipairs(b.removed) do
                if ids[id] then complete = false end
                gone[id] = true
            end
            if not complete then active[#active + 1] = b end
        end
    end
    OV = active
    local out = {}
    for _, e in ipairs(fresh) do if not gone[e.id] then out[#out + 1] = e end end
    for i, p in ipairs(virt) do
        local v = {}
        for k, x in pairs(p) do v[k] = x end
        v.id = -i
        v.cls = v.cls or v.bcls
        out[#out + 1] = v
    end
    return out
end

-- container contents memory: cell key bcls|x|y|h|rot -> list {name, count}. Session only (not saved), survives L.reset.
local MEM = {}
function L.remember(key, list) MEM[key] = list end
function L.memory()
    local out = {}
    for k, v in pairs(MEM) do out[k] = v end
    return out
end

-- inventory map (item -> amount) as a list {name, count}, item order
local function contents_list(inv)
    local map = {}
    for _, s in ipairs(inv.slots or {}) do
        if s.item ~= "" and s.amount > 0 then map[s.item] = (map[s.item] or 0) + s.amount end
    end
    local names = {}
    for k in pairs(map) do names[#names + 1] = k end
    table.sort(names)
    local out = {}
    for _, k in ipairs(names) do out[#out + 1] = { name = k, count = map[k] } end
    return out
end

-- Station Build needs the MSCore 0.8.0 natives (add_block, remove_block, pending, read_block_class). Returns true, or false + reason.
function L.station_build_capable()
    local M = L.mscore
    local N, FN = M and M.native, M and M.factory_native
    if N and N.add_block and N.remove_block and N.pending and N.read_block_class
        and FN and FN.add_block and FN.remove_block and FN.pending and FN.read_block_class then
        return true
    end
    return false, "Station Build needs MSCore 0.8.0 or newer."
end

-- class defaults per class path (read once, cached): {station, bounds, cost={ITEM=n}} | nil.
-- BlockBounds comes raw (65536 = 1.0). MSCore native read_block_class (0.8.0).
local BINFO = {}
local function static_info(path)
    if BINFO[path] == nil then
        local FN = L.mscore and L.mscore.factory_native
        local ok, info = false, nil
        if FN and FN.read_block_class then ok, info = pcall(FN.read_block_class, path) end
        local r = false
        if ok and type(info) == "table" and info.min and info.max then
            local cost = {}
            for _, c in ipairs(info.cost or {}) do cost[c.item] = c.amount end
            -- BlockBounds raw/65536 is 4x the grid unit in all 3 axes (probe 2026-11-08: Station_01 spans 16 but its blocks sit 4 apart,
            -- Station_02A spans 32 at 8 apart). Vertical was /2 until 2026-11-30: Main_Base (15).json showed 90 overlaps between its own
            -- blocks (solar panel on a station, elevators 2 apart) and 9 wrong removals, and the game placed nothing; with /4 it has none.
            -- The game keeps each box a hair under its size so inclusive compares do not touch.
            local s, sxy, sz = 65536, 4, 4
            r = { station = info.station == true, cost = cost,
                  bounds = { x0 = info.min.x / s / sxy, x1 = info.max.x / s / sxy, y0 = info.min.y / s / sxy, y1 = info.max.y / s / sxy,
                             z0 = info.min.z / s / sz, z1 = info.max.z / s / sz } }
        end
        BINFO[path] = r
    end
    return BINFO[path] or nil
end

-- research state of one block class, Lua only: DMSWorld:GetResearchState():IsBlockUnlocked(class object).
-- Returns true | false | nil (unknown: bpu_blocks skips it), plus a detail text for the trace. Every step is pcall-guarded.
local function unlock_state(path)
    local okw, world = pcall(FindFirstOf, "DMSWorld")
    if not okw or not valid(world) then return nil, "world=no (" .. (okw and "not valid" or tostring(world)) .. ")" end
    local okr, rs = pcall(function() return world:GetResearchState() end)
    if not okr or rs == nil then return nil, "world=yes state=failed: " .. tostring(rs) end
    local oko, obj = pcall(StaticFindObject, path)
    if not oko or not valid(obj) then return nil, "world=yes state=yes obj=no (" .. (oko and "not valid" or tostring(obj)) .. ")" end
    local oku, r = pcall(function() return rs:IsBlockUnlocked(obj) end)
    if not oku then return nil, "world=yes state=yes obj=yes IsBlockUnlocked failed: " .. tostring(r) end
    r = unw(r)
    if type(r) ~= "boolean" then return nil, "world=yes state=yes obj=yes IsBlockUnlocked returned " .. type(r) end
    return r, "world=yes state=yes obj=yes"
end

-- block_info for one snapshot: static info (cached) + unlocked read once per class path per snapshot, traced
local function block_info_for(unl)
    return function(cls, path)
        local info = path and static_info(path)
        if not info then return nil end
        if unl[path] == nil then
            local v, detail = unlock_state(path)
            unl[path] = { v = v }
            TRACE(("block unlock %s (%s): %s -> unlocked=%s"):format(tostring(cls), tostring(path), detail, tostring(v)))
            local bb = info.bounds   -- probe: raw box in /65536 units, to settle units and the touching-edge rule
            if bb then TRACE(("block bounds %s: x %s..%s y %s..%s z %s..%s station=%s"):format(tostring(cls), bb.x0, bb.x1, bb.y0, bb.y1, bb.z0, bb.z1, tostring(info.station))) end
        end
        return { station = info.station, unlocked = unl[path].v, cost = info.cost, bounds = info.bounds }
    end
end

-- player + unit stock: {ITEM_X = n}
local function have_totals(U, player)
    local have = {}
    local function add(inv)
        if not inv then return end
        local r = L.read_inv(inv)
        if not (r and r.ok) then return end
        for _, s in ipairs(r.slots) do
            if s.item ~= "" and s.amount > 0 then have[s.item] = (have[s.item] or 0) + s.amount end
        end
    end
    add(U.unit_inv)
    add(rd(player, "Inventory"))
    return have
end

-- opts (Station Build only): { station_build = true, player = <player object> } adds block_info (lazy per class), have, creative.
function L.snapshot(U, F, opts)
    cache = nil
    local st = U.station_obj
    if opts and opts.station_build then
        local okc, why = L.station_build_capable()
        if not okc then error(why, 0) end
    end
    TRACE("snapshot start station=" .. tostring(U.station))
    local blocks = L.read_blocks(st)
    TRACE("snapshot blocks=" .. #blocks)
    local bl = {}
    for i, b in ipairs(blocks) do
        bl[i] = ("blk %d class=%s gx=%s gy=%s h=%s rot=%s"):format(i, tostring(b.class), tostring(b.gx), tostring(b.gy), tostring(b.h), tostring(b.rot))
    end
    TRACE_MANY(bl)
    local existing = L.overlay(L.read_machines(st))
    TRACE("snapshot machines=" .. #existing)
    -- containers: live contents (refund list, restore memory); a failed read leaves e.contents nil
    local cmap
    for _, e in ipairs(existing) do
        if tostring(e.bcls or ""):find("Container", 1, true) and e.id then
            cmap = cmap or L.container_invs()
            local inv = cmap[e.id]
            if inv then
                local r = L.read_inv(inv)
                if r.ok then e.contents = contents_list(r) end
            end
        end
    end
    local recipes = L.read_recipes()
    TRACE("snapshot recipes=" .. count(recipes))
    local buildables = L.read_buildables(F)
    TRACE("snapshot buildables=" .. count(buildables))
    local snap = { station = U.station, blocks = blocks, existing = existing, recipes = recipes, buildables = buildables,
                   items = L.item_names(), memory = L.memory() }
    if opts and opts.station_build then
        local player = opts.player or L.player()
        snap.block_info = block_info_for({})
        snap.have = have_totals(U, player)
        snap.creative = L.creative(player, nil)
        TRACE("snapshot station build: have items=" .. count(snap.have))
    end
    return snap
end

-- raw MaxStackSize of an Item UObject (cached per name; false when unreadable). nil = unknown.
local RAW = {}
local TRACED = {}
function L.item_raw(name)
    if RAW[name] == nil then
        local o = L.item_by_name(name)
        local v = (o and valid(o)) and unw(rd(o, "MaxStackSize")) or nil
        RAW[name] = (type(v) == "number" and v > 0) and v or false
    end
    return RAW[name] or nil
end

-- MSCore 0.7.3 native read: factory_native.read_inventory(id) -> slots {item="ITEM_X" | "", amount, max}, or nil, err.
-- ok=false when the inventory is invalid, MSCore is older than 0.7.3, or the native read fails (err says why).
-- Slot max = effective max in this inventory: raw MaxStackSize (native, or the Item UObject when native <= 1) * StackMultiplier.
-- mult = StackMultiplier (SM 2 = x2, SM 8 = x8, unit SM 202 = x202). SM unreadable -> 2 (x2, the game baseline).
function L.read_inv(inv)
    if not valid(inv) then return { ok = false, slots = {} } end
    local id = unw(rd(inv, "ID"))
    local FN = L.mscore and L.mscore.factory_native
    if not (FN and FN.read_inventory) then
        return { ok = false, id = id, slots = {}, err = "MSCore 0.7.3 or newer is needed (factory_native.read_inventory missing)" }
    end
    local s, err = FN.read_inventory(id)
    if not s then return { ok = false, id = id, slots = {}, err = err } end
    local sm = unw(rd(inv, "StackMultiplier"))
    if type(sm) ~= "number" or sm <= 0 then sm = 2 end
    for _, sl in ipairs(s) do
        if sl.item ~= "" then
            local raw, src = sl.max, "native"
            if not raw or raw <= 1 then
                raw, src = L.item_raw(sl.item), "item"
                if not raw then raw, src = (sl.max or 1), "native-fallback" end
            end
            sl.max = math.floor(raw * sm)
            local key = tostring(id) .. "|" .. sl.item
            if not TRACED[key] then
                TRACED[key] = true
                TRACE(("maxstack inv=%s item=%s raw=%s (%s) sm=%s effective=%s"):format(tostring(id), sl.item, tostring(raw), src, tostring(sm), tostring(sl.max)))
            end
        end
    end
    return { ok = true, id = id, slots = s, mult = sm, sm = sm }
end

-- machine ID -> Inventory UObject of every ContainerObject in the world (the unit's own container skipped).
-- Plain UObject reads, like find_unit. Used to size removal batches by container contents.
function L.container_invs()
    local map = {}
    local cc = mscls("container"); if not cc then return map end
    for _, c in ipairs(FindAllOf(cc) or {}) do
        if valid(c) and nm(c):find("^Default__") == nil and clsname(c) ~= "BP_BPUnitStoreObj_01" then
            local id = unw(rd(c, "ID"))
            local inv = rd(c, "Inventory")
            if id ~= nil and inv ~= nil then map[id] = inv end
        end
    end
    return map
end

-- PROBE (crate pickup step 1, 2026-12-06). Logs every ItemCrateObject + its inventory. do_move true: also one TRANSFER
-- (action 2) of the first non-empty slot into the unit inventory, re-read after 2 s. Never throws.
local function unit_cont_for(station)
    local cc = mscls("container"); if not cc then return nil end
    local any = {}
    for _, c in ipairs(FindAllOf(cc) or {}) do
        if valid(c) and clsname(c) == "BP_BPUnitStoreObj_01" and valid(rd(c, "Inventory")) then
            any[#any + 1] = c
            if unw(rd(c, "ParentID")) == station then return c end
        end
    end
    return #any == 1 and any[1] or nil
end

local function slot_txt(r)
    local t = {}
    for _, sl in ipairs(r.slots or {}) do
        if sl.item ~= "" then t[#t + 1] = sl.item .. ":" .. tostring(sl.amount) end
    end
    return #t > 0 and table.concat(t, " ") or "(empty)"
end

local crate_sig, crate_moved = nil, {}   -- sorted crate id signature; ids already moved once (never move the same crate twice)
function L.crate_probe(do_move)
    local okAll, errAll = pcall(function()
        local cc = mscls("item_crate_object")
        if not cc then TRACE("crate_probe: no item_crate_object class (MSCore too old)"); return end
        local cmap = L.container_invs()
        local crates = {}
        for _, c in ipairs(FindAllOf(cc) or {}) do
            if valid(c) and nm(c):find("^Default__") == nil then crates[#crates + 1] = c end
        end
        TRACE("crate_probe: " .. #crates .. " crate(s)")
        local first_move
        for _, c in ipairs(crates) do
            pcall(function()
                local inv = rd(c, "Inventory")
                local iv = valid(inv)
                local invid = iv and unw(rd(inv, "ID")) or nil
                local inmap = (invid ~= nil and cmap[invid] ~= nil) and "yes" or "no"
                TRACE(("crate_probe: cls=%s id=%s parent=%s inv valid=%s invid=%s in_container_invs=%s"):format(
                    clsname(c), tostring(unw(rd(c, "ID"))), tostring(unw(rd(c, "ParentID"))), iv and "yes" or "no",
                    tostring(invid), inmap))
                if iv then
                    local r = L.read_inv(inv)
                    TRACE("crate_probe:   slots " .. slot_txt(r))
                    if do_move and not first_move and r.ok and not crate_moved[invid] then
                        for i, sl in ipairs(r.slots) do
                            if sl.item ~= "" then
                                first_move = { inv = inv, cid = invid, parent = unw(rd(c, "ParentID")), slot0 = i - 1, item = sl.item, amount = sl.amount }
                                break
                            end
                        end
                    end
                end
            end)
        end
        for _, k in ipairs({ "BP_ItemCrateObject_C", "ItemCrateObject" }) do
            local n = 0
            pcall(function() n = #(FindAllOf(k) or {}) end)
            TRACE("crate_probe: FindAllOf(" .. k .. ") = " .. n)
        end
        if not do_move then return end
        if not first_move then TRACE("crate_probe move: no crate with a non-empty inventory, nothing sent"); return end
        local uc = unit_cont_for(first_move.parent)
        local uinv = uc and rd(uc, "Inventory")
        if not valid(uinv) then TRACE("crate_probe move: no unit inventory found, nothing sent"); return end
        local usec = unw(rd(uinv, "ID"))
        local ctl = FindFirstOf("DMSPlayerController")
        local okS, errS = pcall(function()
            if not valid(ctl) then error("no controller", 0) end
            ctl:AddInventoryInteraction({ PrimaryInventoryID = first_move.cid, SecondaryInventoryID = usec, SlotIndex = first_move.slot0, Action = 2 })
        end)
        crate_moved[first_move.cid] = true
        TRACE(("crate_probe move: TRANSFER action=2 primary=%s secondary=%s slot0=%d item=%s amount=%s -> ok=%s %s"):format(
            tostring(first_move.cid), tostring(usec), first_move.slot0, first_move.item, tostring(first_move.amount), tostring(okS), tostring(errS or "")))
        if ExecuteWithDelay then
            ExecuteWithDelay(2000, function()
                pcall(ExecuteInGameThread, function()
                    pcall(function()
                        if not valid(first_move.inv) then TRACE("crate_probe after move: crate inv gone"); return end
                        TRACE("crate_probe after move: slots " .. slot_txt(L.read_inv(first_move.inv)))
                    end)
                end)
            end)
        end
    end)
    if not okAll then TRACE("crate_probe ERROR " .. tostring(errAll)) end
end

-- Automatic trigger (called every 3 s on the game thread from main.lua). Runs the probe when the crate id set changes and is non-empty.
function L.crate_watch()
    pcall(function()
        local cc = mscls("item_crate_object"); if not cc then return end
        local ids = {}
        for _, c in ipairs(FindAllOf(cc) or {}) do
            if valid(c) and nm(c):find("^Default__") == nil then
                local id = unw(rd(c, "ID"))
                if id ~= nil then ids[#ids + 1] = tostring(id) end
            end
        end
        table.sort(ids)
        local sig = table.concat(ids, ",")
        if sig == "" then crate_sig = nil; return end
        if sig == crate_sig then return end
        crate_sig = sig
        L.crate_probe(true)
    end)
end

function L.creative(player, ctl)
    local v = unw(rd(player, "bCreative"))
    if v == nil then v = unw(rd(ctl, "bCreative")) end
    return v == true
end

local ITEMS
function L.item_by_name(name)
    if not ITEMS then
        ITEMS = {}
        for _, o in ipairs(FindAllOf("Item") or {}) do
            if valid(o) then
                local n = nm(o)
                if ITEMS[n] == nil then ITEMS[n] = o end
            end
        end
    end
    return ITEMS[name]
end

-- creative give: GiveCreativeItems({Item={Item=<Item UObject>,Amount=n}}). Returns ok, reason. Never passes a nil item.
function L.give_creative(ctl, item_name, amount)
    if type(item_name) ~= "string" or item_name == "" then return false, "no item name" end
    if type(amount) ~= "number" or amount < 1 then return false, "bad amount" end
    local item = L.item_by_name(item_name)
    if not valid(item) then return false, "item not found: " .. item_name end
    local c = ctl
    if not valid(c) then c = FindFirstOf("DMSPlayerController") end
    if not valid(c) then return false, "no controller" end
    local ok, err = pcall(function() c:GiveCreativeItems({ Item = { Item = item, Amount = math.floor(amount) } }) end)
    TRACE(("give_creative %s x%s -> ok=%s %s"):format(item_name, tostring(amount), tostring(ok), ok and "" or tostring(err)))
    if not ok then return false, tostring(err) end
    return true
end

-- PROBE (one-shot). Mods/BlueprintUnit/probe_on.txt present -> deleted, then L.probe_start returns a tick fn (true = finished); else nil.
local PROBE_ITEM, PROBE_AMTS = "ITEM_RepairKit", { 1, 100, 1000, 100000 }
local function inv_stat(inv, item)
    local r = L.read_inv(inv)
    if not (r and r.ok) then return nil end
    local s = { item = 0, all = 0, used = 0, free = 0, max = "?" }
    for _, sl in ipairs(r.slots) do
        if sl.item == "" then s.free = s.free + 1
        else
            s.used = s.used + 1; s.all = s.all + sl.amount
            if sl.item == item then s.item = s.item + sl.amount; s.max = sl.max end
        end
    end
    return s
end
local function stat_txt(s) return s and ("item=%d all=%d used=%d free=%d max=%s"):format(s.item, s.all, s.used, s.free, tostring(s.max)) or "unreadable" end
local function dlt(a, b, k) return (a and b) and (a[k] - b[k]) or "?" end
function L.probe_start(U, player, ctl)
    local flag = MOD_DIR .. "probe_on.txt"
    local f = _G.io.open(flag, "rb")
    if not f then return nil end
    f:close()
    pcall(os.remove, flag)
    local pinv = rd(player, "Inventory")
    local i, cur = 0, nil
    local function snap() return { p = inv_stat(pinv, PROBE_ITEM), u = inv_stat(U.unit_inv, PROBE_ITEM) } end
    local function sig(s) return stat_txt(s.p) .. " | " .. stat_txt(s.u) end
    TRACE("probe start item=" .. PROBE_ITEM .. " amounts=" .. table.concat(PROBE_AMTS, ","))
    return function()
        local ok, done = pcall(function()
            if not cur then
                i = i + 1
                local amt = PROBE_AMTS[i]
                if not amt then TRACE("probe done"); return true end
                cur = { amt = amt, before = snap(), last = nil, same = 0, ticks = 0 }
                TRACE(("probe BEFORE x%d player: %s | unit: %s"):format(amt, stat_txt(cur.before.p), stat_txt(cur.before.u)))
                local g, why = L.give_creative(ctl, PROBE_ITEM, amt)
                TRACE(("probe give x%d -> ok=%s %s"):format(amt, tostring(g), tostring(why or "")))
                return not g          -- stop on first failure
            end
            cur.ticks = cur.ticks + 1
            local now = snap()
            local sg = sig(now)
            if sg == cur.last then cur.same = cur.same + 1 else cur.same = 0; cur.last = sg end
            TRACE(("probe poll x%d tick=%d player: %s | unit: %s"):format(cur.amt, cur.ticks, stat_txt(now.p), stat_txt(now.u)))
            if (cur.same >= 3 and cur.ticks >= 4) or cur.ticks >= 12 then
                local gp, gu = dlt(now.p, cur.before.p, "item"), dlt(now.u, cur.before.u, "item")
                TRACE(("probe RESULT x%d gained player=%s unit=%s | requested=%d | player slots used delta=%s unit slots used delta=%s | stack max=%s"):format(
                    cur.amt, tostring(gp), tostring(gu), cur.amt, tostring(dlt(now.p, cur.before.p, "used")), tostring(dlt(now.u, cur.before.u, "used")),
                    tostring(now.p and now.p.max)))
                local total = (tonumber(gp) or 0) + (tonumber(gu) or 0)
                if total == 0 then TRACE("probe: nothing landed in player or unit, stop"); return true end
                cur = nil
            end
            return false
        end)
        if not ok then TRACE("probe ERROR " .. tostring(done)); return true end
        return done
    end
end

-- Dock child machine of a named live block, from FN.read_docks rows {machine_id, block_id, parent_id, class, name, raw_id}.
-- Candidates: class = rn.cls and parent_id = station. Matched by the block's child machine ids (rn.mids); when none match
-- and rn.id >= 0, by block_id = rn.id. Exactly one match -> the row. Otherwise nil + reason: L.DOCK_NOT_YET (no match yet,
-- or rows unreadable: the caller polls again), or a permanent reason (no MSCore support, no ids, two or more matches).
-- Never guesses among several docks.
L.DOCK_NOT_YET = "not found yet"
function L.dock_for(station, rn)
    local FN = L.mscore and L.mscore.factory_native
    if not (FN and FN.read_docks) then return nil, "dock names need MSCore >= 0.8.3" end
    local rows, err = FN.read_docks(station)
    if not rows then
        TRACE("read_docks failed: " .. tostring(err))
        return nil, L.DOCK_NOT_YET
    end
    local mset, has_mids = {}, false
    for _, m in ipairs(rn.mids or {}) do mset[m] = true; has_mids = true end
    local byid = type(rn.id) == "number" and rn.id >= 0
    if not has_mids and not byid then return nil, "block has no child machine ids (needs MSCore 0.8.3 build with mids)" end
    local function match(by_mids)
        local hit, n = nil, 0
        for _, r in ipairs(rows) do
            if short(r.class) == rn.cls and r.parent_id == station then
                local ok
                if by_mids then ok = mset[r.machine_id] == true
                else ok = type(r.block_id) == "number" and r.block_id >= 0 and r.block_id == rn.id end
                if ok then n = n + 1; hit = r end
            end
        end
        return hit, n
    end
    local hit, n = nil, 0
    if has_mids then hit, n = match(true) end
    if n == 0 and byid then hit, n = match(false) end
    if n == 0 then return nil, L.DOCK_NOT_YET end
    if n ~= 1 then return nil, n .. " dock matches for block" end
    return hit
end

-- rename a dock through MSCore's native rename (factory_native.rename_dock(machine_id, text) -> true | nil, reason).
-- No FText/SetTextInputCommand from Lua: a Lua-built command crashed the game. Returns ok, reason|nil.
function L.send_rename(ctl, mid, text)
    local FN = L.mscore and L.mscore.factory_native
    if not (FN and FN.rename_dock) then return false, "dock names need the MSCore build with native rename (rename_dock)" end
    local okc, a, b = pcall(FN.rename_dock, mid, text)
    TRACE(("rename_dock receiver=%s text=%s -> ok=%s ret=%s reason=%s"):format(tostring(mid), tostring(text), tostring(okc), tostring(a), tostring(b)))
    if not okc then return false, tostring(a) end
    if a then return true end
    return false, tostring(b or "rename_dock failed")
end

-- set one dock item filter through MSCore's native (factory_native.set_dock_filter(machine_id, index0, item, loading) -> true | nil, reason).
function L.send_filter(ctl, mid, index, item, loading)
    local FN = L.mscore and L.mscore.factory_native
    if not (FN and FN.set_dock_filter) then return false, "dock filters need the MSCore build with native set_dock_filter" end
    local okc, a, b = pcall(FN.set_dock_filter, mid, index, item, loading)
    TRACE(("set_dock_filter receiver=%s index=%s item=%s loading=%s -> ok=%s ret=%s reason=%s"):format(tostring(mid), tostring(index), tostring(item), tostring(loading), tostring(okc), tostring(a), tostring(b)))
    if not okc then return false, tostring(a) end
    if a then return true end
    return false, tostring(b or "set_dock_filter failed")
end

-- pin the modification cost in the game's own HUD: SetPinnedCostInput.CreateInputSetPinnedCost(ItemStack[]) -> ctl:AddInputCommand(player.ID, cmd).
-- stacks = { {name="ITEM_x", n=amount}, ... }; {} = unpin. Returns ok, err|ret. Every call is traced (UNKNOWNs settle from the trace).
function L.send_pin(ctl, player, stacks)
    if not valid(ctl) then ctl = FindFirstOf("DMSPlayerController") end
    if not valid(ctl) then return false, "no controller" end
    if not valid(player) then return false, "no player" end
    local arr = {}
    for _, s in ipairs(stacks) do
        local it = L.item_by_name(s.name)
        if it then arr[#arr + 1] = { Item = it, Amount = s.n } end
    end
    local okc, cmd = pcall(function()
        return StaticFindObject("/Script/MainSequence.Default__SetPinnedCostInput"):CreateInputSetPinnedCost(arr)
    end)
    TRACE(("pin create n=%d -> ok=%s cmd=%s"):format(#arr, tostring(okc), tostring(cmd)))
    if not okc or not valid(cmd) then return false, "CreateInputSetPinnedCost failed: " .. tostring(cmd) end
    local id = unw(rd(player, "ID"))
    local oks, r = pcall(function() ctl:AddInputCommand(id, cmd) return true end)
    TRACE(("pin send receiver=%s -> ok=%s ret=%s"):format(tostring(id), tostring(oks), tostring(r)))
    return oks, r
end

-- live item names (ITEM_X) from the Item objects; plan matches Contents names against them
function L.item_names()
    L.item_by_name("")   -- builds the name cache
    local out = {}
    for n in pairs(ITEMS or {}) do out[#out + 1] = n end
    table.sort(out)
    return out
end

function L.reset()
    cache = nil
    BUILDABLES = nil
    ITEMS = nil
    RAW, TRACED = {}, {}
    BINFO = {}
    L._recobj = {}
end

local function call(f, ...)
    local ok, a, b = pcall(f, ...)
    if not ok then return false, tostring(a) end
    return a and true or false, b
end

-- ctx = { unit=U, player=, ctl=, F=, native=, plan_mod=Plan, buildables= (optional, else read_buildables) }
function L.make_io(ctx)
    local U, player, native, Plan = ctx.unit, ctx.player, ctx.native, ctx.plan_mod
    local bld = ctx.buildables or L.read_buildables(ctx.F)
    local io = {}

    function io.scan(station)
        local st = find_by_id(station)
        if not st then return nil, "station not found" end
        local ok, res = pcall(function() return L.overlay(L.read_machines(st)) end)
        if not ok then return nil, tostring(res) end
        return res
    end
    -- raw station read (config check after a Build): fresh native read, no live overlay
    function io.scan_raw(station)
        local st = find_by_id(station)
        if not st then return nil, "station not found" end
        cache = nil
        return L.read_machines(st)
    end
    io.fingerprint = Plan.fingerprint
    function io.read_inv(which)
        if which == "player" then return L.read_inv(rd(player, "Inventory")) end
        return L.read_inv(U.unit_inv)
    end
    function io.item_max(name) return L.item_raw(name) end   -- raw MaxStackSize, nil when unknown; bpu_build applies the inventory multiplier
    function io.give_creative(item_name, amount) return L.give_creative(ctx.ctl, item_name, amount) end
    -- MSCore 0.7.5 refund/charge redirect status: string starting with 'on' = active. Anything else (missing native, error) = 'off ...'.
    function io.redirect_status()
        local N = L.mscore and L.mscore.native
        local fn = (N and N.redirect_status) or rawget(_G, "MSCoreNative_redirect_status")
        if type(fn) ~= "function" then return "off (redirect_status missing, MSCore older than 0.7.5)" end
        local okc, r = pcall(fn)
        if okc and type(r) == "string" then return r end
        return "off (redirect_status failed)"
    end
    -- MSCore redirect switch: on only while a Blueprint Unit build runs (bpu_build release_redirect turns it off). Returns the status.
    function io.redirect_enable(on)
        local N = L.mscore and L.mscore.native
        local fn = (N and N.redirect_enable) or rawget(_G, "MSCoreNative_redirect_enable")
        local st
        if type(fn) ~= "function" then
            st = "off (redirect_enable missing)"
        else
            local okc, r = pcall(fn, on and true or false)
            st = (okc and type(r) == "string") and r or "off (redirect_enable failed)"
        end
        TRACE(("redirect_enable(%s) -> %s"):format(tostring(on and true or false), st))
        return st
    end
    function io.unit_ids()
        return { unit_id = unw(rd(U.unit_inv, "ID")), player_id = unw(rd(rd(player, "Inventory"), "ID")) }
    end
    function io.creative() return L.creative(player, ctx.ctl) end
    function io.costs(place)
        local out = {}
        for i, m in ipairs(place) do
            local b = bld[m.bdat]
            out[i] = b and b.cost or {}
        end
        return out
    end
    -- one shift-click as the game sends it (the UI's own path; native inv_move sends receiver 0 which the game drops).
    function io.send_move(prim, sec, slot0)
        local c = ctx.ctl
        if not valid(c) then c = FindFirstOf("DMSPlayerController") end
        if not valid(c) then return false, "no controller" end
        local p, s0 = unw(prim), unw(sec)
        local function fire(pr, se, a)
            return call(function()
                c:AddInventoryInteraction({ PrimaryInventoryID = pr, SecondaryInventoryID = se, SlotIndex = slot0, Action = a })
                return true
            end)
        end
        local ok1, r1 = fire(p, s0, 2)
        TRACE(("inv_move A press(primary=%s, secondary=%s, slot0=%d, action=2) -> ok=%s ret=%s"):format(
            tostring(p), tostring(s0), slot0, tostring(ok1), tostring(r1)))
        if not ok1 then return false, r1 end
        local ok2, r2 = fire(p, 0, 3)
        TRACE(("inv_move A release(primary=%s, secondary=0, slot0=%d, action=3) -> ok=%s ret=%s"):format(
            tostring(p), slot0, tostring(ok2), tostring(r2)))
        return ok2, r2
    end
    -- contents of a machine's inventory: nil = not a container, ok=false = unreadable. Cached map, rebuilt once on a miss.
    local cmap
    function io.read_machine_inv(machine_id)
        local inv = cmap and cmap[machine_id]
        if inv == nil then
            cmap = L.container_invs()
            inv = cmap[machine_id]
        end
        if inv == nil then return nil end
        return L.read_inv(inv)
    end
    -- restore mode: "off" when Mods/BlueprintUnit/restore_off.txt exists, else "on". The Chk_Restore checkbox is applied by the builder (opts.restore).
    function io.restore_mode()
        local f = _G.io.open(MOD_DIR .. "restore_off.txt", "rb")
        if f then f:close() return "off" end
        return "on"
    end

    function io.send_inv(prim, sec, slot0, action)
        local c = ctx.ctl
        if not valid(c) then c = FindFirstOf("DMSPlayerController") end
        if not valid(c) then return false, "no controller" end
        local ok, r = call(function()
            c:AddInventoryInteraction({ PrimaryInventoryID = unw(prim), SecondaryInventoryID = unw(sec), SlotIndex = slot0, Action = action })
            return true
        end)
        TRACE(("inv_cmd action=%d primary=%s secondary=%s slot0=%d -> ok=%s ret=%s"):format(action, tostring(unw(prim)),
            tostring(unw(sec)), slot0, tostring(ok), tostring(r)))
        return ok, r
    end
    -- split route (MSCore 0.7.6 inv_split native): exact split inside one inventory, src0 -> dst0 (0-based). Local edit, not a
    -- game command. Only defined when the native exists (absent = the restore keeps the rounded whole-stack path).
    local function split_fn()
        local f = (native and native.inv_split) or rawget(_G, "MSCoreNative_inv_split")
        if type(f) == "function" then return f end
        return nil
    end
    if split_fn() then
        function io.split(inv, src0, amount, dst0)
            local fn = split_fn()
            if not fn then return false, "inv_split gone" end
            local ok, r = call(fn, unw(inv), src0, amount, dst0)
            TRACE(("inv_split inv=%s src0=%d amount=%d dst0=%d -> ok=%s ret=%s"):format(tostring(unw(inv)), src0, math.floor((tonumber(amount) or 0) + 0.5), dst0,
                tostring(ok), tostring(r)))
            return ok, r
        end
    end
    -- ids of every container in the world (sorted). Used to find the containers a Build just placed.
    function io.container_ids()
        local out = {}
        for id in pairs(L.container_invs()) do out[#out + 1] = id end
        table.sort(out)
        return out
    end
    function io.remember(key, list) L.remember(key, list) end
    function io.send_remove(id)
        if type(id) == "number" and id < 0 then return false, "machine not in the game view yet" end   -- overlay id
        return call(native.disassemble, id, 0)
    end
    function io.send_place(m)
        return call(native.place, U.station, m.bdat, m.x, m.y, m.h, m.rot, m.cfg)
    end
    -- Dock names (Blocks[].Name): per named block, the dock child is renamed once when its live name differs.
    -- Returns renamed, not applied (count), first reason. A dock that is not found is never renamed.
    function io.send_renames(list)
        local okn, failn, why = 0, 0, nil
        local sent = {}
        for _, rn in ipairs(list or {}) do
            local okd, d, err = true, nil, nil
            if rn.name then okd, d, err = pcall(L.dock_for, U.station, rn) end
            if not okd then d, err = nil, tostring(d) end
            if err == L.DOCK_NOT_YET then err = "dock not found" end
            local mid = d and d.machine_id
            if not rn.name then
                -- filters-only record: handled by io.send_filters
            elseif not d or mid == nil then
                failn = failn + 1; why = why or err or "dock machine id not readable"
            elseif sent[mid] or not Plan.rename_due(rn.name, d.name) then
                -- already has this name, or sent in this run: nothing to do
            else
                sent[mid] = true
                local oks, r = L.send_rename(ctx.ctl, mid, rn.name)
                if oks then okn = okn + 1 else failn = failn + 1; why = why or tostring(r) end
            end
        end
        print(("[BPUnit] dock names: %d renamed, %d not applied"):format(okn, failn))
        return okn, failn, why
    end
    -- Dock filters (Blocks[].Filters): every filter of every record that has any is set on its dock child, same lookup as the names.
    -- Returns set, not applied (counts), first reason. A dock that is not found counts one failure.
    function io.send_filters(list)
        local okn, failn, why = 0, 0, nil
        local sent = {}
        for _, rn in ipairs(list or {}) do
            if rn.filters and #rn.filters > 0 then
                local okd, d, err = pcall(L.dock_for, U.station, rn)
                if not okd then d, err = nil, tostring(d) end
                if err == L.DOCK_NOT_YET then err = "dock not found" end
                local mid = d and d.machine_id
                if not d or mid == nil then
                    failn = failn + 1; why = why or err or "dock machine id not readable"
                elseif not sent[mid] then
                    sent[mid] = true
                    for _, f in ipairs(rn.filters) do
                        local oks, r = L.send_filter(ctx.ctl, mid, f.index, f.item, f.loading)
                        if oks then okn = okn + 1 else failn = failn + 1; why = why or tostring(r) end
                    end
                end
            end
        end
        print(("[BPUnit] dock filters: %d set, %d not applied"):format(okn, failn))
        return okn, failn, why
    end
    -- Station Build dock names: true when the dock child for rn shows in the fresh read (no rename, no count).
    -- Not found: false + reason (L.DOCK_NOT_YET while it may still show, anything else is permanent).
    function io.dock_found(rn)
        local okd, d, err = pcall(L.dock_for, U.station, rn)
        if not okd then return false, tostring(d) end
        if d then return true, nil end
        return false, err
    end
    function io.send_changes(chg)
        local okc, failc = 0, 0
        for _, c in ipairs(chg) do
            local ok = true
            if c.recipe then
                local r, err = call(native.set_recipe, c.m.id, L._recobj[c.newRec], 0, "")
                if not r then
                    ok = false
                    print(("[BPUnit] set_recipe %s failed: %s"):format(tostring(c.m.id), tostring(err)))
                end
            end
            for _, p in ipairs(c.ports or {}) do
                local r, err = call(native.port, c.m.id, p.index)
                if not r then
                    ok = false
                    print(("[BPUnit] port %s on %s failed: %s"):format(tostring(p.index), tostring(c.m.id), tostring(err)))
                end
            end
            if ok then okc = okc + 1 else failc = failc + 1 end
        end
        print(("[BPUnit] config changes: %d ok, %d failed"):format(okc, failc))
        return okc, failc
    end
    -- Station Build (MSCore 0.8.0): one remove/add sequence through factory_native (bpu_blocks send), every native call traced
    function io.station_build_capable() return L.station_build_capable() end
    function io.send_blocks(station, blocks, ids, removes)
        local FN = native
        if not (FN and FN.add_block and FN.remove_block and FN.pending) then return false, "MSCore 0.8.0 natives missing" end
        local traced = {
            pending = function(st, apply, reset, p, pl, ed)
                local ok, err = FN.pending(st, apply, reset, p, pl, ed)
                TRACE(("station blocks: pending station=%s apply=%s reset=%s primary=%s player=%s editing=%s -> ok=%s err=%s"):format(
                    tostring(st), tostring(apply), tostring(reset), tostring(p), tostring(pl), tostring(ed), tostring(ok), tostring(err)))
                return ok, err
            end,
            remove_block = function(st, cls, x, y, h, rot)
                local ok, err = FN.remove_block(st, cls, x, y, h, rot)
                TRACE(("station blocks: remove_block %s at %s,%s,h%s rot%s -> ok=%s err=%s"):format(tostring(cls), tostring(x),
                    tostring(y), tostring(h), tostring(rot), tostring(ok), tostring(err)))
                return ok, err
            end,
            add_block = function(st, cls, x, y, h, rot)
                local ok, err = FN.add_block(st, cls, x, y, h, rot)
                TRACE(("station blocks: add_block %s at %s,%s,h%s rot%s -> ok=%s err=%s"):format(tostring(cls), tostring(x),
                    tostring(y), tostring(h), tostring(rot), tostring(ok), tostring(err)))
                return ok, err
            end,
        }
        removes = removes or {}
        local ok, err = Blk.send(traced, station, blocks, ids, removes)
        TRACE(("station blocks: send %d add(s), %d remove(s) -> ok=%s err=%s"):format(#blocks, #removes, tostring(ok), tostring(err)))
        return ok, err
    end
    -- live station blocks, fresh native read (no cache): the poll of a Station Build run
    function io.scan_blocks(station)
        local st = find_by_id(station)
        if not st then return nil, "station not found" end
        local ok, res = pcall(function() cache = nil; return L.read_blocks(st) end)
        if not ok then return nil, tostring(res) end
        return res
    end
    -- Station Build: ids of the machines attached to the live block (gx, gy, h, rot, class) on this station. Reflection only
    -- (AttachedMachines). Returns a list (empty = none); nil + reason when the block is not found or unreadable. pcall-guarded.
    function io.block_attached(station, gx, gy, h, rot, class)
        local okp, ids, why = pcall(function()
            local function r(x) return type(x) == "number" and math.floor(x + 0.5) or nil end
            for _, o in ipairs(FindAllOf("BuildingBlockObject") or {}) do
                if valid(o) and unw(rd(o, "ParentID")) == station and clsname(o) == class then
                    local gt = unw(rd(o, "GridTransform"))
                    local loc = unw(rd(gt, "GridLocation"))
                    -- Height and GridRotation live inside GridTransform (live check 2026-12-02)
                    if r(unw(rd(loc, "X"))) == r(gx) and r(unw(rd(loc, "Y"))) == r(gy)
                        and r(unw(rd(gt, "Height"))) == r(h) and r(unw(rd(gt, "GridRotation"))) == r(rot) then
                        local out = {}
                        each(rd(o, "AttachedMachines"), function(e) if type(e) == "number" then out[#out + 1] = e end end)
                        return out
                    end
                end
            end
            return nil, "no live block " .. tostring(class) .. " at " .. tostring(gx) .. "," .. tostring(gy)
        end)
        if not okp then return nil, tostring(ids) end
        return ids, why
    end
    function io.now() return L.now() end
    function io.note_build(placed, removed) L.note_build(placed, removed) end
    io.trace = TRACE
    return io
end

return L
