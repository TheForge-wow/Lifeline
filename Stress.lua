--[[
    Lifeline - Stress test (/ll stress)

    Recreates the load of a big raid while solo, to compare settings and
    builds without waiting for raid reset:
      - up to 40 extra Lifeline frames, all showing YOU, each with the full
        set of the game's aura containers (so every buff or debuff change on
        you hits all of them, like a 40-man)
      - an optional simulated raid event stream (health, power and buff
        updates at 40-man rates, based on real raid reports)
    A small panel shows the frame rate and switches each part on or off, plus
    the old (1.2.8) container handling to compare against.

    Test-only: nothing happens unless you type the command, and the extra
    frames are gone after a reload.
]]

local _, L = ...
local C = L.C

local stress = {
    on = false, count = 40, frames = {},
    containers = true, events = true,
}
L.stress = stress

-- rates per second for a 40-man, from two 20-man reports (doubled)
local RATES = { Button_UpdateHealth = 42, Button_UpdatePower = 42, Button_UpdateAuras = 24 }
local LABEL = { Button_UpdateHealth = "  stress: health update (one frame)", Button_UpdatePower = "  stress: power update (one frame)",
                Button_UpdateAuras = "  stress: buff update (one frame)" }

local holder, panel, ticker, fpsTicker
local fpsHist = {}

local function Cfg()
    return (L.RaidCfg and L:RaidCfg(40)) or (L.db and L.db.raid) or { width = 72, height = 34, spacing = 2 }
end

-- one extra frame showing you (made out of combat, reused all session)
local function GetFrame(i)
    local b = stress.frames[i]
    if b then return b end
    b = CreateFrame("Button", "LifelineStressButton" .. i, holder, "LifelineUnitButtonTemplate")
    b.isStress = true
    L:Button_Init(b)
    b:SetAttribute("unit", "player")
    stress.frames[i] = b
    return b
end

local function Layout()
    local cfg = Cfg()
    local w, h, gap = cfg.width or 72, cfg.height or 34, cfg.spacing or 2
    holder:SetSize(8 * (w + gap), 5 * (h + gap))
    for i = 1, 40 do
        local b = stress.frames[i]
        if i <= stress.count then
            b = GetFrame(i)
            b:SetSize(w, h)
            L:Button_ApplyStyle(b)
            local col, row = (i - 1) % 8, math.floor((i - 1) / 8)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (w + gap), -row * (h + gap))
            b:Show()
        elseif b then
            b:Hide()
        end
    end
end

-- containers on/off for the stress frames only (they sleep when off)
local function ApplyContainers()
    for i = 1, #stress.frames do
        local b = stress.frames[i]
        b.__stressNoAC = not stress.containers
        if b.ac then L:AC_SetUnit(b, true) end
    end
end

-- simulated raid events, spread over 10 ticks a second
local acc = {}
local cursor = 1
local function Tick()
    if not (stress.on and stress.events) then return end
    local t0 = L.PerfT()
    local n = stress.count
    for m, perSec in pairs(RATES) do
        acc[m] = (acc[m] or 0) + perSec / 10
        local fn = L[m]
        while acc[m] >= 1 do
            acc[m] = acc[m] - 1
            local b = stress.frames[cursor]
            cursor = cursor % n + 1
            if b and b:IsVisible() then
                local t1 = L.PerfT()
                fn(L, b)
                if t1 then L.PerfAdd(LABEL[m], t1) end
                -- a buff change also makes the game recheck that frame's containers
                if m == "Button_UpdateAuras" and b.ac and stress.containers then
                    t1 = L.PerfT()
                    L:AC_SetUnit(b, true)
                    if t1 then L.PerfAdd("  stress: game rechecks a frame's aura icons", t1) end
                end
            end
        end
    end
    if t0 then L.PerfAdd("stress test: simulated raid events", t0) end
end

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------
local function BuildPanel()
    panel = CreateFrame("Frame", "LifelineStressPanel", UIParent)
    panel:SetSize(270, 274)
    panel:SetPoint("TOPRIGHT", -40, -200)
    panel:SetFrameStrata("DIALOG")
    L.Skin(panel, C.bg)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)

    local title = L.Text(panel, 13, C.accent)
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetText("Lifeline stress test")
    local fps = L.Text(panel, 12, C.text)
    fps:SetPoint("TOPLEFT", 10, -30)
    panel.fps = fps
    local info = L.Text(panel, 11, C.muted)
    info:SetPoint("TOPLEFT", 10, -48)
    info:SetText("Frames show YOU. Put a few buffs on yourself\nor fight a dummy to make them work.")
    info:SetJustifyH("LEFT")

    local y = -82
    local function check(label, get, set, tip)
        local c = L.Check(panel, label, get, set, tip)
        c:SetPoint("TOPLEFT", 10, y)
        c:SetWidth(250)
        y = y - 24
        return c
    end
    panel.checks = {
        check("Aura containers", function() return stress.containers end,
            function(v) stress.containers = v ApplyContainers() end,
            "The game's own buff and debuff icons on the extra frames. Off = they sleep."),
        check("Simulated raid events", function() return stress.events end,
            function(v) stress.events = v end,
            "Health, power and buff updates at 40-man rates, on top of what really happens to you."),
        check("Pretend combat", function() return L.pretendCombat == true end,
            function(v) L.pretendCombat = v or nil end,
            "Lifeline behaves as in combat: it stops reading auras itself (missing reminders, learning buff IDs, CC check), like in a real fight."),
        check("Cooldown sweep on icons", function() return L.db.auraSwipe ~= false end,
            function(v) L.db.auraSwipe = v L:Refresh() end),
        check("Old container handling (1.2.8)", function() return L.acLegacy == true end,
            function(v) L.acLegacy = v or nil for _, b in ipairs(L.buttons) do if b.ac then L:AC_SetUnit(b, true) end end end,
            "Handle the aura containers the way 1.2.8 did, to compare frame rates."),
    }

    local sizes = { 10, 20, 40 }
    for i, n in ipairs(sizes) do
        local btn = L.Button(panel, n .. " frames", 74, 22, function()
            if InCombatLockdown() then L:Print("Change the frame count out of combat.") return end
            stress.count = n
            Layout()
            ApplyContainers()
        end)
        btn:SetPoint("TOPLEFT", 10 + (i - 1) * 84, y - 6)
    end
    local stop = L.Button(panel, "Stop stress test", 160, 22, function() L:Stress_Toggle() end, true)
    stop:SetPoint("BOTTOMLEFT", 10, 10)
end

local function UpdateFPS()
    if not panel or not panel:IsShown() then return end
    local gf = rawget(_G, "GetFramerate")
    local now = gf and gf() or 0
    fpsHist[#fpsHist + 1] = now
    if #fpsHist > 5 then table.remove(fpsHist, 1) end
    local sum = 0
    for _, v in ipairs(fpsHist) do sum = sum + v end
    panel.fps:SetText(("fps %.0f now, %.0f over 5 s  |  %d frames"):format(now, sum / #fpsHist, stress.count))
end

------------------------------------------------------------------------
-- On / off
------------------------------------------------------------------------
function L:Stress_Toggle(arg)
    if stress.on then
        stress.on = false
        L.pretendCombat = nil
        if holder then holder:Hide() end
        if panel then panel:Hide() end
        L:Print("Stress test stopped. The extra frames are asleep; a reload removes them.")
        return
    end
    if InCombatLockdown() then L:Print("Start the stress test out of combat.") return end
    local n = tonumber(arg)
    if n then stress.count = math.max(1, math.min(40, math.floor(n))) end
    if not holder then
        holder = CreateFrame("Frame", "LifelineStressHolder", UIParent)
        holder:SetPoint("CENTER", 0, -120)
    end
    holder:Show()
    stress.on = true
    Layout()
    ApplyContainers()
    if not panel then BuildPanel() end
    panel:Show()
    for _, c in ipairs(panel.checks) do if c.Refresh then c.Refresh() end end
    if not ticker then ticker = C_Timer.NewTicker(0.1, Tick) end
    if not fpsTicker then fpsTicker = C_Timer.NewTicker(1, UpdateFPS) end
    wipe(fpsHist)
    L:Print(("Stress test on: %d extra frames showing you. Type |cffffffff/ll perf|r to record, |cffffffff/ll stress|r to stop."):format(stress.count))
end

-- for the /ll perf report
function L:Stress_Line()
    if not stress.on then return nil end
    return ("stress test: on, %d frames | pretend combat %s | containers %s | simulated events %s | old container handling %s"):format(
        stress.count, L.pretendCombat and "on" or "off", stress.containers and "on" or "off", stress.events and "on" or "off", L.acLegacy and "on" or "off")
end
