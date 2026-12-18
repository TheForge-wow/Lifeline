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
-- memory at the start of each timed piece of work, so each row also shows
-- how much memory (garbage) that work created
-- (a small stack, not a table keyed by time, so the measuring itself
-- creates no garbage inside the work it measures)
local stT, stM, depth = {}, {}, 0
local memAt = stT   -- (wiped on start)
function L.PerfT()
    if perf.on then
        local t = clock()
        depth = depth + 1
        stT[depth], stM[depth] = t, collectgarbage("count")
        return t
    end
end

function L.PerfAdd(key, t0)
    if not t0 then return end
    local dt = clock() - t0
    -- find this timer on the stack (normally the top one)
    local m0
    for d = depth, 1, -1 do
        if stT[d] == t0 then m0 = stM[d] depth = d - 1 break end
    end
    local e = perf.data[key]
    if not e then
        e = { calls = 0, total = 0, max = 0, kb = 0 }
        perf.data[key] = e
    end
    e.calls = e.calls + 1
    e.total = e.total + dt
    if dt > e.max then e.max = dt end
    -- this frame's share, for the hitch log: top-level rows, plus the buff
    -- update parts (their parent row isn't timed when a timer runs them)
    if key:sub(1, 2) ~= "  " or key:sub(1, 15) == "  buff update: " then perf.fMs = (perf.fMs or 0) + dt end
    if dt > (perf.fTopMs or 0) then perf.fTopMs, perf.fTopKey = dt, key end
    -- (a cleanup during the work can make this negative: those are skipped)
    if m0 then
        local dm = collectgarbage("count") - m0
        if dm > 0 then e.kb = e.kb + dm end
    end
end

------------------------------------------------------------------------
-- Hitch log: every frame that took 50 ms or more while recording, with how
-- much of it was Lifeline's own code (and which part), whether combat had
-- just started, and whether a big memory cleanup ran. Shows whether a
-- stutter is Lifeline's doing at all.
------------------------------------------------------------------------
local HITCH_MS, HITCH_KEEP = 50, 25
local hitchFrame = CreateFrame("Frame")
hitchFrame:Hide()
local lastMem, lastCombat
hitchFrame:SetScript("OnUpdate", function(_, elapsed)
    if not perf.on then hitchFrame:Hide() return end
    local ms = elapsed * 1000
    local mem = collectgarbage("count")
    local combat = InCombatLockdown() and true or false
    -- (timers run before this in a frame, so the check's slow frame shows up
    -- one frame later: match it by time, not by a flag)
    if ms >= HITCH_MS and perf.memCheckAt and GetTime() - perf.memCheckAt < 0.25 then
        -- /ll perf's own every-10-seconds memory check: not part of normal play
        perf.hitches.own = (perf.hitches.own or 0) + 1
    elseif ms >= HITCH_MS then
        local h = perf.hitches
        h.count = h.count + 1
        if (perf.fMs or 0) >= 5 then h.lifeline = h.lifeline + 1 end
        local freed = lastMem and (lastMem - mem) or 0
        local list = h.list
        list[#list + 1] = {
            when = date("%H:%M:%S"), ms = ms, combat = combat, started = combat and lastCombat == false,
            life = perf.fMs or 0, top = perf.fTopKey, topMs = perf.fTopMs or 0,
            freed = freed > 500 and freed or nil,
        }
        if #list > HITCH_KEEP then table.remove(list, 1) end
    end
    perf.fMs, perf.fTopMs, perf.fTopKey = 0, 0, nil
    lastMem, lastCombat = mem, combat
end)

function L:Perf_HitchLines(P)
    local h = perf.hitches
    if not h then return end
    P("")
    P(("hitches (frames that took %d ms or more): %d | with Lifeline's own code over 5 ms: %d"):format(HITCH_MS, h.count, h.lifeline))
    if (h.own or 0) > 0 then
        P(("  (%d more were this report's own memory check every 10 seconds, left out: they don't happen in normal play)"):format(h.own))
    end
    if h.count == 0 then
        P("  none while recording")
        return
    end
    for i = #h.list, 1, -1 do
        local x = h.list[i]
        P(("  %s | %.0f ms | %s | Lifeline %.1f ms%s%s"):format(x.when, x.ms,
            x.started and "combat just started" or (x.combat and "in combat" or "out of combat"), x.life,
            x.top and (" (most: " .. x.top:gsub("^%s+", "") .. (" %.1f ms)"):format(x.topMs)) or "",
            x.freed and (" | memory cleanup freed %.0f KB"):format(x.freed) or ""))
    end
    if h.lifeline == 0 then
        P("  Lifeline's own code was under 5 ms in every hitch: the time went to something else (the game drawing, other addons, or memory cleanup)")
    end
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
    wipe(stT) wipe(stM) depth = 0
    perf.started = GetTime()
    perf.fpsSum, perf.fpsN, perf.fpsMin = 0, 0, nil
    perf.inCombatSecs = 0
    perf.allGrowth, perf.lastAll = 0, nil
    perf.mineGrowth, perf.lastMine, perf.mineNow = 0, nil, nil
    memTick = 0
    SampleMemory()
    SampleAddonMemory()
    perf.hitches = { count = 0, lifeline = 0, list = {} }
    perf.fMs, perf.fTopMs, perf.fTopKey = 0, 0, nil
    lastMem, lastCombat = nil, nil
    perf.on = true
    hitchFrame:Show()
    if not fpsTicker then
        fpsTicker = C_Timer.NewTicker(1, function()
            if not perf.on then return end
            SampleFPS()
            SampleMemory()
            -- the per-addon number is costly to ask for, so only every 10 seconds
            memTick = memTick + 1
            if memTick % 10 == 0 then
                SampleAddonMemory()
                perf.memCheckAt = GetTime()   -- this check itself takes ~50 ms with many addons: the hitch log knows
            end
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
    for _, b in ipairs(L.buttons or {}) do if not b.fake and not b.isStress and b.unit and b:IsVisible() then visible = visible + 1 end end
    for _, b in ipairs((L.stress and L.stress.frames) or {}) do if b:IsVisible() then visible = visible + 1 end end
    P(("recorded %.0f s (%d s in combat) | group of %d | %s | %d frames showing"):format(secs, perf.inCombatSecs or 0,
        (rawget(_G, "GetNumGroupMembers") and GetNumGroupMembers()) or 0, (rawget(_G, "IsInRaid") and IsInRaid()) and "raid" or "party", visible))
    if L.Stress_Line and L:Stress_Line() then P(L:Stress_Line()) end
    if perf.fpsN > 0 then
        P(("frame rate: %.0f average, %.0f lowest"):format(perf.fpsSum / perf.fpsN, perf.fpsMin or 0))
    end
    if perf.mineNow then
        P(("memory: Lifeline %.0f KB now, created about %.1f KB per second | whole UI created about %.0f KB per second"):format(
            perf.mineNow, (perf.mineGrowth or 0) / secs, (perf.allGrowth or 0) / secs))
    else
        P(("memory: whole UI created about %.0f KB per second"):format((perf.allGrowth or 0) / secs))
    end
    local nInd, nSnd = #(L:IndList() or {}), #((cdb.auraSounds and cdb.auraSounds.list) or {})
    P(("settings: range by spell %s | cast bars %s | incoming cast warnings %s | pets %s | tank frames %s | buff indicators %d | aura sounds %d | cooldown sweep %s"):format(
        (db.rangeSpell and db.rangeSpell ~= "") and db.rangeSpell or "off",
        Yes(db.castBar and db.castBar.enabled), Yes(db.incoming and db.incoming.enabled),
        Yes(db.pets and db.pets.enabled), Yes(db.tanks and db.tanks.enabled), nInd, nSnd, Yes(db.auraSwipe ~= false)))

    local rows, total, totalKB = {}, 0, 0
    for k, e in pairs(perf.data) do
        rows[#rows + 1] = { k = k, e = e }
        -- indented rows are parts of another row: not counted twice
        if k:sub(1, 2) ~= "  " then
            total = total + e.total
            totalKB = totalKB + (e.kb or 0)
        end
    end
    table.sort(rows, function(a, b) return a.e.total > b.e.total end)
    P(("Lifeline total: %.1f ms over %.0f s = %.2f ms per second (%.2f%% of each second)"):format(
        total, secs, total / secs, total / secs / 10))
    P(("memory created by the work below: %.0f KB = %.1f KB per second"):format(totalKB, totalKB / secs))
    P("")
    P("work | times run | per second | total ms | average ms | slowest ms | share | KB created | KB per second")
    for i, r in ipairs(rows) do
        if i > 35 then P(("... and %d more"):format(#rows - 35)) break end
        local e = r.e
        P(("%s | %d | %.1f | %.1f | %.3f | %.2f | %.0f%% | %.0f | %.1f"):format(r.k, e.calls, e.calls / secs, e.total,
            e.total / e.calls, e.max, total > 0 and e.total / total * 100 or 0, e.kb or 0, (e.kb or 0) / secs))
    end
    if #rows == 0 then P("(nothing recorded)") end
    L:Perf_HitchLines(P)
    P("")
    P("(indented rows are parts of a bigger row: buff update parts are inside frames: UNIT_AURA, stress parts inside the simulated raid events)")

    local text = table.concat(lines, "\n")
    if L.DebugWindow_Show then L:DebugWindow_Show(text) else for _, l in ipairs(lines) do print(l) end end
    return text
end

function L:Perf_Toggle()
    if perf.on then L:Perf_Report() else L:Perf_Start() end
end
