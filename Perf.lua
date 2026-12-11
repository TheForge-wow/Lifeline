--[[
    Lifeline - Performance report (/ll perf)

    Type /ll perf to start recording, play (a pull, a whole fight), then type
    /ll perf again to stop and open a copyable report: how long Lifeline spent
    on each kind of work and how often it ran, next to your frame rate.

    Recording is off unless asked for: then every timing point costs one
    "is it on?" check and nothing else.
]]

local _, L = ...

local perf = { on = false, data = {}, started = 0, fpsSum = 0, fpsN = 0, fpsMin = nil }

-- memory: how much new memory Lifeline (and the whole UI) creates while
-- recording. Growth between samples is counted; the game's cleanups in
-- between make this a lower bound, but it's enough to compare.
local UpdateMem = rawget(_G, "UpdateAddOnMemoryUsage")
local GetMem = rawget(_G, "GetAddOnMemoryUsage")
if C_AddOns then
    UpdateMem = UpdateMem or C_AddOns.UpdateAddOnMemoryUsage
    GetMem = GetMem or C_AddOns.GetAddOnMemoryUsage
end
local function SampleMemory()
    local all = collectgarbage("count")
    if perf.lastAll and all > perf.lastAll then perf.allGrowth = perf.allGrowth + (all - perf.lastAll) end
    perf.lastAll = all
end
local memTick = 0
local function SampleAddonMemory()
    if not (UpdateMem and GetMem) then return end
    local ok = pcall(UpdateMem)
    if not ok then return end
    local ok2, kb = pcall(GetMem, "Lifeline")
    if not ok2 or type(kb) ~= "number" then return end
    if perf.lastMine and kb > perf.lastMine then perf.mineGrowth = perf.mineGrowth + (kb - perf.lastMine) end
    perf.lastMine = kb
    perf.mineNow = kb
end
L.perf = perf

local clock = rawget(_G, "debugprofilestop")
if type(clock) ~= "function" then
    local precise = rawget(_G, "GetTimePreciseSec")
    clock = function() return (precise and precise() or GetTime()) * 1000 end
end

-- t0 = L.PerfT() ... L.PerfAdd("name", t0): time one piece of work (no-op when off)
function L.PerfT()
    if perf.on then return clock() end
end

function L.PerfAdd(key, t0)
    if not t0 then return end
    local dt = clock() - t0
    local e = perf.data[key]
    if not e then
        e = { calls = 0, total = 0, max = 0 }
        perf.data[key] = e
    end
    e.calls = e.calls + 1
    e.total = e.total + dt
    if dt > e.max then e.max = dt end
end

local fpsTicker
local function SampleFPS()
    local gf = rawget(_G, "GetFramerate")
    local fps = gf and gf()
    if fps and fps > 0 then
        perf.fpsSum = perf.fpsSum + fps
        perf.fpsN = perf.fpsN + 1
        if not perf.fpsMin or fps < perf.fpsMin then perf.fpsMin = fps end
    end
end

function L:Perf_Start()
    wipe(perf.data)
    perf.started = GetTime()
    perf.fpsSum, perf.fpsN, perf.fpsMin = 0, 0, nil
    perf.inCombatSecs = 0
    perf.allGrowth, perf.lastAll = 0, nil
    perf.mineGrowth, perf.lastMine, perf.mineNow = 0, nil, nil
    memTick = 0
    SampleMemory()
    SampleAddonMemory()
    perf.on = true
    if not fpsTicker then
        fpsTicker = C_Timer.NewTicker(1, function()
            if not perf.on then return end
            SampleFPS()
            SampleMemory()
            -- the per-addon number is costly to ask for, so only every 10 seconds
            memTick = memTick + 1
            if memTick % 10 == 0 then SampleAddonMemory() end
            if InCombatLockdown() then perf.inCombatSecs = perf.inCombatSecs + 1 end
        end)
    end
    L:Print("Recording performance. Play as usual (a pull or a whole fight), then type |cffffffff/ll perf|r again for the report.")
end

local function Yes(v) return v and "on" or "off" end

function L:Perf_Report()
    SampleMemory()
    SampleAddonMemory()
    perf.on = false
    local secs = math.max(GetTime() - perf.started, 0.001)
    local lines = {}
    local function P(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        lines[#lines + 1] = table.concat(parts, " ")
    end
    local db, cdb = L.db or {}, L.cdb or {}

    P(("Lifeline %s performance report"):format(tostring(L.version)))
    local visible = 0
    for _, b in ipairs(L.buttons or {}) do if not b.fake and b.unit and b:IsVisible() then visible = visible + 1 end end
    P(("recorded %.0f s (%d s in combat) | group of %d | %s | %d frames showing"):format(secs, perf.inCombatSecs or 0,
        (rawget(_G, "GetNumGroupMembers") and GetNumGroupMembers()) or 0, (rawget(_G, "IsInRaid") and IsInRaid()) and "raid" or "party", visible))
    if perf.fpsN > 0 then
        P(("frame rate: %.0f average, %.0f lowest"):format(perf.fpsSum / perf.fpsN, perf.fpsMin or 0))
    end
    if perf.mineNow then
        P(("memory: Lifeline %.0f KB now, created about %.1f KB per second | whole UI created about %.0f KB per second"):format(
            perf.mineNow, (perf.mineGrowth or 0) / secs, (perf.allGrowth or 0) / secs))
    else
        P(("memory: whole UI created about %.0f KB per second"):format((perf.allGrowth or 0) / secs))
    end
    local nInd, nSnd = #(cdb.indicators or {}), #((cdb.auraSounds and cdb.auraSounds.list) or {})
    P(("settings: range by spell %s | cast bars %s | incoming cast warnings %s | pets %s | tank frames %s | buff indicators %d | aura sounds %d | cooldown sweep %s"):format(
        (db.rangeSpell and db.rangeSpell ~= "") and db.rangeSpell or "off",
        Yes(db.castBar and db.castBar.enabled), Yes(db.incoming and db.incoming.enabled),
        Yes(db.pets and db.pets.enabled), Yes(db.tanks and db.tanks.enabled), nInd, nSnd, Yes(db.auraSwipe ~= false)))

    local rows, total = {}, 0
    for k, e in pairs(perf.data) do
        rows[#rows + 1] = { k = k, e = e }
        total = total + e.total
    end
    table.sort(rows, function(a, b) return a.e.total > b.e.total end)
    P(("Lifeline total: %.1f ms over %.0f s = %.2f ms per second (%.2f%% of each second)"):format(
        total, secs, total / secs, total / secs / 10))
    P("")
    P("work | times run | per second | total ms | average ms | slowest ms | share")
    for i, r in ipairs(rows) do
        if i > 25 then P(("... and %d more"):format(#rows - 25)) break end
        local e = r.e
        P(("%s | %d | %.1f | %.1f | %.3f | %.2f | %.0f%%"):format(r.k, e.calls, e.calls / secs, e.total,
            e.total / e.calls, e.max, total > 0 and e.total / total * 100 or 0))
    end
    if #rows == 0 then P("(nothing recorded)") end

    local text = table.concat(lines, "\n")
    if L.DebugWindow_Show then L:DebugWindow_Show(text) else for _, l in ipairs(lines) do print(l) end end
    return text
end

function L:Perf_Toggle()
    if perf.on then L:Perf_Report() else L:Perf_Start() end
end
