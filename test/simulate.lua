-- Simulates a turtle running the program in a mock world, with random
-- restarts, and checks that it never ends up in the wrong place and mines
-- every layer completely.
--
-- Usage (from the repository root, plain Lua 5.1):
--   lua test/simulate.lua [srcdir] [runs] [cleanProb] [crashProb] [seed]
--
--   srcdir     Source folder (default "src")
--   runs       Number of runs, each with its own random seed (default 300)
--   cleanProb  Chance per yield of a clean restart: world and files stay
--              consistent (default 0.005)
--   crashProb  Chance per yield of a crash: the world rolls back to the last
--              autosave, the computer's files do not (default 0.005)
--   seed       Run only this seed and print the turtle's output (debugging)
--
-- A run counts as "ok" if the turtle finishes MAXLAYERS layers and every
-- layer block mined in a run without restarts is mined here too. The mock
-- turtle fails the run if it digs a home chest, refuels or dumps its
-- inventory anywhere but home, or dumps the compass furnace.
--
-- Interruptions happen only at yields, both before a turtle command runs and
-- after it ran but before the program got the answer. Stops in the middle of
-- Lua code are covered by test/safe_write.lua.
--
-- Exits with status 1 if any run is not "ok".
srcdir = arg[1] or "src"
runs = tonumber(arg[2]) or 300
cleanProb = tonumber(arg[3]) or 0.005
crashProb = tonumber(arg[4]) or 0.005
local WIDTH, HEIGHT, MAXLAYERS, SLOTCAP = 8, 6, 4, 3
local hasCompass = io.open(srcdir .. "/compass.lua") ~= nil -- false for versions before the compass

local function serialize(v)
    local t = type(v)
    if t == "table" then
        local parts = {}
        for k, val in pairs(v) do
            local key = type(k) == "string" and ("[" .. string.format("%q", k) .. "]") or ("[" .. tostring(k) .. "]")
            table.insert(parts, key .. "=" .. serialize(val))
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "nil" then
        return "nil"
    else
        return tostring(v)
    end
end
local function unserialize(s)
    local f = loadstring("return " .. s)
    if not f then return nil end
    local ok, v = pcall(f)
    return ok and v or nil
end
local textutilsMock = { serialize = serialize, unserialize = unserialize }

local function deepcopy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = deepcopy(v) end
    return r
end

local function runOnce(seed)
    math.randomseed(seed)
    local files = {}
    local fsMock = {}
    function fsMock.exists(p) return files[p] ~= nil end
    function fsMock.delete(p) files[p] = nil end
    function fsMock.move(a, b)
        if files[a] == nil then error("move: no source " .. a) end
        if files[b] ~= nil then error("move: destination exists " .. b) end
        files[b] = files[a]; files[a] = nil
    end
    function fsMock.list()
        local r = {}
        for k in pairs(files) do table.insert(r, k) end
        table.sort(r)
        return r
    end
    function fsMock.open(p, mode)
        local h = {}
        if mode == "w" or mode == "a" then
            if mode == "w" or files[p] == nil then files[p] = "" end
            function h.write(s) files[p] = files[p] .. s end
            function h.writeLine(s) files[p] = files[p] .. s .. "\n" end
            function h.flush() end
            function h.close() end
        else
            if files[p] == nil then return nil end
            local content, pos = files[p], 1
            function h.readAll() return content end
            function h.readLine()
                if pos > #content then return nil end
                local nl = content:find("\n", pos, true)
                local line
                if nl then line = content:sub(pos, nl - 1); pos = nl + 1
                else line = content:sub(pos); pos = #content + 1 end
                return line
            end
            function h.close() end
        end
        return h
    end

    -- World. Facing: 0=+x (east), 1=+z (south), 2=-x (west), 3=-z (north)
    local facingNames = { [0] = "east", "south", "west", "north" }
    local W = { air = {}, placed = {}, T = nil }
    local function key(x, y, z) return x .. "," .. y .. "," .. z end
    local special = { [key(-1, 0, 0)] = "minecraft:chest", [key(0, -1, 0)] = "minecraft:chest" }
    local function blockAt(x, y, z)
        local k = key(x, y, z)
        if special[k] then return special[k], {} end
        if W.placed[k] then return W.placed[k].name, W.placed[k].state end
        if W.air[k] then return nil end
        return "minecraft:stone", {}
    end
    W.T = { x = -1, y = 1, z = 0, f = 0, fuel = 0, slots = {}, sel = 1, label = nil }
    for i = 1, 16 do W.T.slots[i] = { name = nil, count = 0 } end
    if hasCompass then W.T.slots[16] = { name = "minecraft:furnace", count = 1 } end
    local dirs = { [0] = { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
    local function T() return W.T end
    local function front() local d = dirs[T().f]; return T().x + d[1], T().y, T().z + d[2] end
    local function above() return T().x, T().y + 1, T().z end
    local function below() return T().x, T().y - 1, T().z end
    local failure = nil
    local function fail(msg) failure = failure or msg; error("SIMFAIL") end

    local function cmd(fn)
        return function(...)
            coroutine.yield("before")
            local a, b = fn(...)
            coroutine.yield("after")
            return a, b
        end
    end
    local function addItem(name)
        local maxCount = name == "minecraft:furnace" and 64 or SLOTCAP
        for o = 0, 15 do
            local s = T().slots[(T().sel - 1 + o) % 16 + 1]
            if s.name == name and s.count < maxCount then s.count = s.count + 1; return end
        end
        for o = 0, 15 do
            local s = T().slots[(T().sel - 1 + o) % 16 + 1]
            if s.count == 0 then s.name = name; s.count = 1; return end
        end
        -- dropped on the ground
    end
    local function digAt(x, y, z)
        local b = blockAt(x, y, z)
        if not b then return false end
        if b == "minecraft:chest" then fail("dug a home chest at " .. key(x, y, z)) end
        local k = key(x, y, z)
        W.placed[k] = nil
        W.air[k] = true
        addItem(b)
        return true
    end
    local function placeAt(x, y, z)
        local s = T().slots[T().sel]
        if s.count == 0 then return false end
        if blockAt(x, y, z) then return false end
        local k = key(x, y, z)
        -- Like a vanilla furnace placed by CC: faces opposite the turtle.
        W.placed[k] = { name = s.name, state = { facing = facingNames[(T().f + 2) % 4], lit = false } }
        s.count = s.count - 1
        if s.count == 0 then s.name = nil end
        return true
    end
    local function moveTo(x, y, z)
        if blockAt(x, y, z) then return false end
        if T().fuel <= 0 then return false end
        T().x, T().y, T().z = x, y, z
        T().fuel = T().fuel - 1
        return true
    end
    local function inspectAt(x, y, z)
        local b, state = blockAt(x, y, z)
        if not b then return false, "No block to inspect" end
        return true, { name = b, state = deepcopy(state), tags = {} }
    end
    local turtleMock = {
        forward = cmd(function() return moveTo(front()) end),
        up = cmd(function() return moveTo(above()) end),
        down = cmd(function() return moveTo(below()) end),
        turnLeft = cmd(function() T().f = (T().f + 3) % 4; return true end),
        turnRight = cmd(function() T().f = (T().f + 1) % 4; return true end),
        dig = cmd(function() return digAt(front()) end),
        digUp = cmd(function() return digAt(above()) end),
        digDown = cmd(function() return digAt(below()) end),
        place = cmd(function() return placeAt(front()) end),
        placeUp = cmd(function() return placeAt(above()) end),
        placeDown = cmd(function() return placeAt(below()) end),
        attack = cmd(function() return false end),
        attackUp = cmd(function() return false end),
        attackDown = cmd(function() return false end),
        inspect = cmd(function() return inspectAt(front()) end),
        inspectUp = cmd(function() return inspectAt(above()) end),
        inspectDown = cmd(function() return inspectAt(below()) end),
        getFuelLevel = function() return T().fuel end,
        select = function(i) T().sel = i; return true end,
        getItemCount = function(i) return T().slots[i or T().sel].count end,
        getItemDetail = function(i)
            local s = T().slots[i or T().sel]
            if s.count == 0 then return nil end
            return { name = s.name, count = s.count }
        end,
        refuel = cmd(function()
            local s = T().slots[T().sel]
            if s.count > 0 and s.name == "minecraft:coal" then
                T().fuel = T().fuel + 80 * s.count; s.count = 0; s.name = nil; return true
            end
            return false
        end),
        dropDown = cmd(function()
            local s = T().slots[T().sel]
            if s.count == 0 then return false end
            if T().x ~= 0 or T().y ~= 0 or T().z ~= 0 then
                fail(string.format("dumped inventory away from home at %d,%d,%d", T().x, T().y, T().z))
            end
            if s.name == "minecraft:furnace" then fail("dumped the compass furnace") end
            s.count = 0; s.name = nil; return true
        end),
    }
    local function suckFn()
        local s = T().slots[T().sel]
        if s.count == 0 then s.name = "minecraft:coal"; s.count = 1 end
        return true
    end
    turtleMock.suck = cmd(function()
        if not (T().x == 0 and T().y == 0 and T().z == 0 and T().f == 2) then
            fail(string.format("refueling away from home at %d,%d,%d facing %d", T().x, T().y, T().z, T().f))
        end
        return suckFn()
    end)
    turtleMock.suckDown = cmd(suckFn)

    -- Server, persistent across turtle reboots (its state is file-only).
    local serverEnv = setmetatable({ textutils = textutilsMock, fs = fsMock, print = function() end }, { __index = _G })
    for _, m in ipairs({ "constants", "persistence", "server" }) do
        local f = loadfile(srcdir .. "/" .. m .. ".lua")
        if f then setfenv(f, serverEnv); f() end
    end
    serverEnv.ServerState = {
        layers = {}, turtles = {},
        project = { serverAddress = 99, projectId = 12345, width = WIDTH, height = HEIGHT, workingSide = "right", filters = { "++" } }
    }
    local layersDone = 0

    local function newBoot()
        local env = setmetatable({}, { __index = _G })
        env.turtle = turtleMock
        env.fs = fsMock
        env.textutils = textutilsMock
        env.print = DEBUG and function(...) print("   [turtle]", ...) end or function() end
        env.sleep = function() coroutine.yield("sleep") end
        env.rednet = { broadcast = function() end }
        env.os = {
            getComputerID = function() return 1 end,
            setComputerLabel = function(l) T().label = l end,
            getComputerLabel = function() return T().label end,
            epoch = os.time
        }
        env.term = { clear = function() end }
        env.shell = { getRunningProgram = function() return "tt" end }
        local mods = { "constants", "core", "globalState", "misc", "movement", "persistence", "phases", "turtle" }
        if hasCompass then table.insert(mods, 1, "compass") end
        for _, m in ipairs(mods) do
            local f = assert(loadfile(srcdir .. "/" .. m .. ".lua")); setfenv(f, env); f()
        end
        env.SendRequest = function(id, msg)
            coroutine.yield("rednet")
            local payload = unserialize(msg)
            if payload.message == "requestLayer" and payload.previousLayer and payload.previousLayer == serverEnv.ServerState.turtles[1] then
                layersDone = layersDone + 1
                if layersDone >= MAXLAYERS then error("FINISHED") end
            end
            return serialize(serverEnv.MessageHandlers[payload.message](payload, 1))
        end
        env.BroadcastLost = function(reason) failure = failure or ("BroadcastLost(" .. reason .. ")"); error("SIMFAIL") end
        env.BroadcastFatalError = function(msg) failure = failure or ("fatal: " .. msg); error("SIMFAIL") end
        return env
    end

    local boots, yields, crashes = 0, 0, 0
    local firstArg = "99"
    local snapshot = nil
    local nextSave = math.random(100, 600)
    while true do
        local env = newBoot()
        boots = boots + 1
        local bootArg = firstArg
        local co = coroutine.create(function() env.RunTurtle(bootArg) end)
        firstArg = nil
        while true do
            local ok, err = coroutine.resume(co)
            if not ok then
                if tostring(err):find("FINISHED") then return "ok", boots, crashes, W.air end
                if tostring(err):find("SIMFAIL") then return failure, boots, crashes end
                return "lua error: " .. tostring(err), boots, crashes
            end
            if coroutine.status(co) == "dead" then return "program ended", boots, crashes end
            yields = yields + 1
            if yields > 400000 then return "timeout", boots, crashes end

            -- Autosave: snapshot the world (not the files).
            if yields >= nextSave and yields > 150 then
                -- only once the turtle has joined (state exists)
                snapshot = { air = deepcopy(W.air), placed = deepcopy(W.placed), T = deepcopy(W.T) }
                nextSave = yields + math.random(100, 600)
            end

            if yields > 50 then
                local r = math.random()
                if DEBUG and r < cleanProb + crashProb then print(string.format("-- restart at %d,%d,%d f=%d fuel=%d", W.T.x, W.T.y, W.T.z, W.T.f, W.T.fuel)) end
                if r < cleanProb then
                    break
                elseif r < cleanProb + crashProb and snapshot then
                    W.air = deepcopy(snapshot.air)
                    W.placed = deepcopy(snapshot.placed)
                    W.T = deepcopy(snapshot.T)
                    crashes = crashes + 1
                    break
                end
            end
        end
    end
end

local results = {}
local failed = false
local totalCrashes = 0
local savedClean, savedCrash = cleanProb, crashProb
cleanProb, crashProb = 0, 0
local _, _, _, refAir = runOnce(0) -- reference: no restarts
cleanProb, crashProb = savedClean, savedCrash
local firstSeed = 1
if arg[5] then firstSeed = tonumber(arg[5]); runs = firstSeed; DEBUG = true end
for seed = firstSeed, runs do
    local r, boots, crashes, air = runOnce(seed)
    if r == "ok" then
        local missing = 0
        local function inLayer(k) local x, y, z = k:match("(-?%d+),(-?%d+),(-?%d+)"); return tonumber(z) >= 1 end
        for k in pairs(refAir) do if inLayer(k) and not air[k] then missing = missing + 1 end end
        if DEBUG then for k in pairs(refAir) do if inLayer(k) and not air[k] then print("missing", k) end end end
        if missing > 0 then r = "ok but " .. (missing > 20 and ">20" or "<=20") .. " blocks left unmined" end
    end
    totalCrashes = totalCrashes + crashes
    if r ~= "ok" then failed = true end
    local k = r:gsub("at %-?%d+,%-?%d+,%-?%d+.*", "at <pos>")
    results[k] = (results[k] or 0) + 1
end
for k, v in pairs(results) do print(string.format("%5d  %s", v, k)) end
print(string.format("       (%d crashes with rollback in total)", totalCrashes))
if failed then os.exit(1) end
