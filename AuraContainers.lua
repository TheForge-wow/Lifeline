--[[
    Lifeline - Game-managed aura containers

    On WoW Forever the game hides aura details from addons during combat, so a
    Lua scan of a unit's buffs comes back empty and icons disappear. The client
    offers its own AuraContainer frames instead: we describe *what* to show
    (a filter string plus optional spell IDs) and *where*, and the game fills
    the icons itself - in or out of combat.

    Used for, on every real (non-sample) unit button:
      - "Your buffs" row      (Auras tab)          -> one flow-layout group
      - Debuff row            (Auras tab)          -> one flow-layout group
      - Active buff indicators (Buff Indicators tab) -> one fixed slot each
    Missing-buff reminders stay in Lua (they only show out of combat anyway).

    If the client doesn't offer AuraContainer, everything here switches off and
    the Lua code in UnitButton.lua / Indicators.lua handles auras as before.
]]

local _, L = ...

local TEMPLATE_CONTAINER = "LifelineAuraContainerTemplate"
local TEMPLATE_BUTTON = "LifelineAuraButtonTemplate"
local TEMPLATE_BUTTON_NOSWIPE = "LifelineAuraButtonNoSwipeTemplate"
-- Auras > "Cooldown sweep": the animated sweep over each icon. Off is cheaper
-- to draw with many frames (40-man raids, Linux/Wine).
local function SwipeOn() return not (L.db and L.db.auraSwipe == false) end
local function ButtonTemplate() return SwipeOn() and TEMPLATE_BUTTON or TEMPLATE_BUTTON_NOSWIPE end

------------------------------------------------------------------------
-- Is the AuraContainer frame type available on this client?
------------------------------------------------------------------------
local available
function L:AC_Available()
    if available ~= nil then return available end
    available = false
    local ok, f = pcall(CreateFrame, "AuraContainer", nil, UIParent, TEMPLATE_CONTAINER)
    if ok and f and f.AddAuraGroup and f.AddAuraSlot and f.SetUnit then
        available = true
        pcall(f.Hide, f)
    end
    return available
end

local function SortMethod() return AuraContainerSortMethod and AuraContainerSortMethod.Default end
local function SortDir() return AuraContainerSortDirection and AuraContainerSortDirection.Normal end
local FLOW = AnchorUtil and AnchorUtil.FlowDirection or {}
local AXIS = AnchorUtil and AnchorUtil.FlowLayoutAxis or {}

-- aura buttons can be "forbidden" to addon code in some contexts (e.g. combat)
local function Accessible(f)
    return f and (not f.CanBeAccessedInContext or f:CanBeAccessedInContext())
end

------------------------------------------------------------------------
-- Spell IDs for an indicator / exclusion (spell info is static, never secret)
------------------------------------------------------------------------
local function SpellID(spell)
    local id = tonumber(spell)
    if id then return id end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spell)
        if info and info.spellID then return info.spellID end
    end
    if C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
        local ok, sid = pcall(C_Spell.GetSpellIDForSpellIdentifier, spell)
        if ok and sid then return sid end
    end
    return nil
end

-- every ID for a spell and its buff family (e.g. Fortitude + Prayer of Fortitude)
-- Every rank has its own spell ID, and a buff carries the ID of the rank
-- that was cast, so we collect every rank the game knows for each name in
-- the family (Inner Fire(Rank 1) ... (Rank 16)). Results are kept until your
-- spells change (training a new rank).
local idCache = {}
L:On("SPELLS_CHANGED", function() wipe(idCache) end)

local function AddRanks(ids, name)
    if not (C_Spell and C_Spell.GetSpellInfo) then return end
    for rank = 1, 16 do
        local info = C_Spell.GetSpellInfo(("%s(Rank %d)"):format(name, rank))
        local id = info and L.Readable(info.spellID)
        if id then ids[id] = true end
    end
end

-- Buffs whose aura on the player has a different spell ID from the spell you
-- cast (or that come from a talent and aren't in your spellbook). The game
-- matches indicators by ID, so these IDs are added by name.
L.AC_EXTRA_AURA_IDS = {
    ["Prayer of Mending"] = { 41635, 41637, 48110, 48111, 1240848 }, -- the buff that jumps (1240848 on WoW Forever)
    ["Inspiration"] = { 14893, 15357, 15359 },           -- priest talent proc
    ["Ancestral Fortitude"] = { 16177, 16236, 16237 },   -- shaman talent proc
    ["Divine Aegis"] = { 47753 },
    ["Grace"] = { 47930 },
}

-- IDs learned in play: when Lifeline sees a buff whose name matches an
-- indicator but whose ID it didn't know (out of combat, where names can be
-- read), it remembers the ID for every character and rebuilds the icons.
local function Learned()
    local db = rawget(_G, "LifelineDB")
    if type(db) ~= "table" then return {} end
    db.learnedAuraIDs = db.learnedAuraIDs or {}
    return db.learnedAuraIDs
end

function L:AC_SpellIDs(spell)
    local key = tostring(spell)
    local cached = idCache[key]
    if cached ~= nil then return cached or nil end
    local ids, any = {}, false
    local name = L:Ind_SpellName(spell)
    local direct = tonumber(spell)
    if direct then ids[direct] = true end
    for _, n in ipairs(L:Ind_Family(name)) do
        local id = SpellID(n)
        if id then ids[id] = true end
        AddRanks(ids, n)
        for _, extra in ipairs(L.AC_EXTRA_AURA_IDS[n] or {}) do ids[extra] = true end
        for extra in pairs(Learned()[n] or {}) do ids[extra] = true end
    end
    for _ in pairs(ids) do any = true break end
    idCache[key] = any and ids or false
    return any and ids or nil
end

------------------------------------------------------------------------
-- Every aura button the game creates has to be told which of its pieces
-- show the icon, the duration swipe and the stack count - otherwise the
-- game has nowhere to draw them and the button stays a plain black square.
------------------------------------------------------------------------
local NO_OPTIONS = {}
local function BindButton(btn)
    if btn.IconTexture and btn.SetIcon then pcall(btn.SetIcon, btn, btn.IconTexture) end
    if btn.DurationCooldown and btn.SetDurationCooldown then
        if btn.DurationCooldown.SetHideCountdownNumbers then btn.DurationCooldown:SetHideCountdownNumbers(true) end
        pcall(btn.SetDurationCooldown, btn, btn.DurationCooldown)
    end
    if btn.CountText and btn.SetApplicationCount then
        btn.CountText:SetFont(L.FONT, 9, "OUTLINE")
        pcall(btn.SetApplicationCount, btn, btn.CountText, NO_OPTIONS)
    end
    -- purely visual: clicks go through to the unit frame underneath
    if btn.SetMouseClickEnabled then pcall(btn.SetMouseClickEnabled, btn, false) end
    if btn.SetMouseMotionEnabled then pcall(btn.SetMouseMotionEnabled, btn, false) end
end

------------------------------------------------------------------------
-- HoT timers on buff indicator icons. Lifeline can't read an aura's time in
-- combat on WoW Forever, but the game's own aura icons can show it: we hand
-- each icon a text spot plus a color rule, and a flashing layer for the
-- last 30% (the game's "pandemic" window). The game updates both, in combat
-- too. Same method VuhDo uses.
------------------------------------------------------------------------
local hotTextOptions, hotTextRed
local function HotTextOptions()
    local red = L.db.hotTimerRed or 3
    if hotTextOptions and hotTextRed == red then return hotTextOptions end
    local ok, opts = pcall(function()
        local make = (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) or CreateNumericRuleFormatter
        local fmt = make()
        fmt:SetBreakpoints({
            { threshold = 60, format = "%dm", components = { { div = 60, step = 1, rounding = Enum.NumericRuleFormatRounding.Down } } },
            { threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Down, format = "%d" },
        })
        local curve = C_CurveUtil.CreateColorCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, CreateColor(1, 0.25, 0.25, 1))     -- red under the threshold
        curve:AddPoint(red, CreateColor(1, 1, 1, 1))         -- white above it
        return {
            textFormatter = fmt,
            textColor = { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration },
        }
    end)
    hotTextOptions, hotTextRed = ok and opts or nil, red
    L.hotStatus = L.hotStatus or {}
    L.hotStatus.options = ok and "made" or ("failed: " .. tostring(opts))
    return hotTextOptions
end

local function BindHotTimer(btn, size)
    local db = L.db
    local st = L.hotStatus or {}
    L.hotStatus = st
    st.calls = (st.calls or 0) + 1
    st.hasTimerText = btn.TimerText and "yes" or "no"
    st.hasSetDurationText = btn.SetDurationText and "yes" or "no"
    st.hasAddPandemic = btn.AddPandemicRegion and "yes" or "no"
    -- countdown
    if btn.TimerText then
        local opts = db.hotTimer and btn.SetDurationText and HotTextOptions()
        if opts then
            btn.TimerText:SetFont(L.FONT, math.max(8, math.floor((size or 14) * 0.6)), "OUTLINE")
            local ok, err = pcall(btn.SetDurationText, btn, btn.TimerText, opts)
            st.setDurationText = ok and "ok" or ("error: " .. tostring(err))
        else
            if btn.ClearDurationText then pcall(btn.ClearDurationText, btn) end
            btn.TimerText:SetText("")
        end
    end
    -- flash in the last 30%: a red edge just outside the icon, pulsing
    if btn.ClearPandemicRegions then pcall(btn.ClearPandemicRegions, btn) end
    if btn.llFlash then btn.llFlash:Hide() end
    if db.hotFlash and btn.AddPandemicRegion then
        local f = btn.llFlash
        if not f then
            f = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
            f:SetTexture(L.WHITE)
            f:SetPoint("TOPLEFT", -2, 2)
            f:SetPoint("BOTTOMRIGHT", 2, -2)
            f:SetVertexColor(1, 0.25, 0.25, 1)
            local ag = f:CreateAnimationGroup()
            ag:SetLooping("BOUNCE")
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(0.15)
            a:SetToAlpha(1)
            a:SetDuration(0.4)
            btn.llFlash, btn.llFlashAnim = f, ag
        end
        f:Show()
        btn.llFlashAnim:Play()
        local ok, err = pcall(btn.AddPandemicRegion, btn, f)
        st.addPandemic = ok and "ok" or ("error: " .. tostring(err))
    end
end

------------------------------------------------------------------------
-- Building
------------------------------------------------------------------------
local function NewContainer(b)
    local c = CreateFrame("AuraContainer", nil, b.overlay, TEMPLATE_CONTAINER)
    c:SetFrameLevel(b.overlay:GetFrameLevel() + 1)
    if c.SetMouseClickEnabled then c:SetMouseClickEnabled(false) end
    c:EnableMouse(false)
    if c.SetMouseMotionEnabled then c:SetMouseMotionEnabled(false) end
    c:SetAllPoints(b.health)
    return c
end

-- a flowing row of icons (buffs or debuffs) starting from a corner
local function NewRow(b, key, filter, corner, hDir, vDir, sizeFn, maxFn)
    local c = NewContainer(b)
    c:SetFlowLayoutAnchorPoint(corner)
    c:SetFlowLayoutAxis(AXIS.Horizontal)
    c:SetFlowLayoutGrowthDirection(hDir, vDir)
    c:SetFlowLayoutPadding(1, 1, 1, 1)
    c:SetFlowLayoutMaximumLineSize(nil)
    c.llKey = key
    -- a filter the client doesn't understand falls back to plain HARMFUL/HELPFUL
    local base = filter:match("^[A-Z]+")
    local function add(f) return pcall(c.AddAuraGroup, c, key, f, {
        maxFrameCount = maxFn(),
        sortMethod = SortMethod(),
        sortDirection = SortDir(),
        templateNames = { ButtonTemplate() },
        initializeFrame = function(btn)
            local s = sizeFn()
            btn:SetSize(s, s)
            BindButton(btn)
        end,
    }) end
    c.llFilter = filter
    if not add(filter) then
        c.llFilter = base
        local ok, err = add(base)
        if not ok then error(err) end
    end
    c.llWanted = filter
    c:SetEnabled(false)
    c:Hide()
    return c
end

-- the debuff row leaves crowd control out while it shows big in the middle
local function DebuffRowFilter()
    local f = "HARMFUL"
    if L.db.debuffRaidOnly then f = f .. "|RAID" end            -- the game's own "debuffs that matter"
    if L.db.bigCC then f = f .. "|!CROWD_CONTROL" end          -- shown big in the middle instead
    return f
end
local function NewDebuffRow(b)
    return NewRow(b, "debuffs", DebuffRowFilter(), "BOTTOMLEFT", FLOW.Right, FLOW.Up,
        function() return L.db.debuffSize end, function() return L.db.maxDebuffs end)
end

-- one fixed slot per active buff indicator
-- The spell IDs are part of it: a new rank (or a learned ID) means the game
-- has to be told what to look for again, so the icons get rebuilt.
local function IndicatorSignature()
    local db = L.db or {}
    local parts = { tostring(db.indicatorFill), tostring(db.hotTimer), tostring(db.hotTimerRed), tostring(db.hotFlash) }
    for i, ind in ipairs(L:IndList() or {}) do
        local ids = {}
        local found = ind.spell and ind.spell ~= "" and L:AC_SpellIDs(ind.spell)
        for id in pairs(found or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        parts[#parts + 1] = table.concat({ i, ind.spell or "", ind.anchor or "", ind.mode or "", ind.size or "", ind.debuff and "D" or "B",
            table.concat(ids, ",") }, ":")
    end
    return table.concat(parts, "|")
end


-- what the game should look for: buffs by spell ID; the debuff indicator by
-- "cast by me" (the game ignores IDs on debuffs)
local function GameSpec(ind)
    if ind.debuff then return true, nil end
    local active = ind.mode == "MINE" or ind.mode == "ANY"
    local ids = active and ind.spell and ind.spell ~= "" and L:AC_SpellIDs(ind.spell)
    if not ids then return nil end
    return ids, { includeSpellIDs = ids }
end

-- "Fill from the corner": one flowing container per spot, holding every
-- active indicator there, so whichever buffs are up start at the corner and
-- line up without gaps. The game decides their order.
local FILL_DIR = { TOPLEFT = "Right", LEFT = "Right", BOTTOMLEFT = "Right", TOPRIGHT = "Left",
    RIGHT = "Left", BOTTOMRIGHT = "Left", TOP = "Right", CENTER = "Right", BOTTOM = "Right" }

local function BuildFillContainers(b, c)
    local perSpot = {}
    for i, ind in ipairs(L:IndList() or {}) do
        local ids = GameSpec(ind)
        if ids then
            local a = ind.anchor or "TOPRIGHT"
            local filter = L.IndFilter(ind)
            perSpot[a] = perSpot[a] or {}
            local sp = perSpot[a]
            sp[filter] = sp[filter] or { ids = {}, n = 0, size = 0, members = {}, any = ind.debuff }
            local g = sp[filter]
            if type(ids) == "table" then for id in pairs(ids) do g.ids[id] = true end end
            g.n = g.n + 1
            g.size = math.max(g.size, ind.size or 14)
            g.members[#g.members + 1] = i
        end
    end
    c.subs = {}
    for anchor, groups in pairs(perSpot) do
        local sub = NewContainer(b)
        sub:SetFlowLayoutAnchorPoint(anchor)
        sub:SetFlowLayoutAxis(AXIS.Horizontal)
        local v = anchor:find("BOTTOM") and FLOW.Up or FLOW.Down
        sub:SetFlowLayoutGrowthDirection(FLOW[FILL_DIR[anchor] or "Right"], v)
        sub:SetFlowLayoutPadding(1, 1, 1, 1)
        local key = 0
        for filter, g in pairs(groups) do
            key = key + 1
            local size = g.size
            local ok = pcall(sub.AddAuraGroup, sub, "fill" .. anchor .. key, filter, {
                maxFrameCount = g.n,
                sortMethod = SortMethod(),
                sortDirection = SortDir(),
                templateNames = { ButtonTemplate() },
                candidateFilters = (not g.any) and { includeSpellIDs = g.ids } or nil,
                initializeFrame = function(btn)
                    btn:SetSize(size, size)
                    BindButton(btn)
                    if not g.any then
                        local ok, err = pcall(BindHotTimer, btn, size)   -- buffs only, not the debuff indicator
                        if not ok then L.hotStatus = L.hotStatus or {} L.hotStatus.stopped = tostring(err) end
                    end
                end,
            })
            if ok then for _, i in ipairs(g.members) do c.handled[i] = true end end
        end
        sub:SetEnabled(false)
        sub:Hide()
        c.subs[#c.subs + 1] = sub
    end
end

local function BuildIndicatorContainer(b)
    local c = NewContainer(b)
    c.handled = {}
    if L.db.indicatorFill then
        BuildFillContainers(b, c)
        c:SetEnabled(false)
        c:Hide()
        c.signature = IndicatorSignature()
        return c
    end
    -- every indicator keeps its fixed spot (shared with Lifeline's own icons,
    -- see L:Ind_Positions); only buffs that are up get a game icon
    local positions = L:Ind_Positions()
    for i, ind in ipairs(L:IndList() or {}) do
        local ids, cand = GameSpec(ind)
        local p = positions[i]
        if ids and p then
            local filter = L.IndFilter(ind)
            local ok = pcall(c.AddAuraSlot, c, "ind" .. i, filter, {
                templateNames = { ButtonTemplate() },
                candidateFilters = cand,
                initializeFrame = function(btn)
                    BindButton(btn)
                    btn:ClearAllPoints()
                    btn:SetSize(p[5], p[5])
                    btn:SetPoint(p[1], c, p[2], p[3], p[4])
                    if not ind.debuff then
                        local ok, err = pcall(BindHotTimer, btn, p[5])
                        if not ok then L.hotStatus = L.hotStatus or {} L.hotStatus.stopped = tostring(err) end
                    end
                end,
            })
            if ok then c.handled[i] = true end
        end
    end
    c:SetEnabled(false)
    c:Hide()
    c.signature = IndicatorSignature()
    return c
end

-- one bigger icon in the middle: boss debuffs, then crowd control
local function BigSignature()
    return tostring(L.db.bigBossDebuffs) .. "|" .. tostring(L.db.bigCC) .. "|" .. tostring(L.db.bigDebuffSize)
end

local function BuildBigContainer(b)
    local c = NewContainer(b)
    local size = L.db.bigDebuffSize or 22
    c:ClearAllPoints()
    c:SetSize(size * 2 + 1, size)
    c:SetPoint("CENTER", b.health, "CENTER")
    c:SetFlowLayoutAnchorPoint("LEFT")
    c:SetFlowLayoutAxis(AXIS.Horizontal)
    c:SetFlowLayoutGrowthDirection(FLOW.Right, FLOW.Down)
    c:SetFlowLayoutPadding(1, 1, 1, 1)
    local function init(btn)
        btn:SetSize(size, size)
        BindButton(btn)
    end
    local any = false
    if L.db.bigBossDebuffs then
        any = pcall(c.AddAuraGroup, c, "boss", "HARMFUL", { maxFrameCount = 1, sortMethod = SortMethod(),
            sortDirection = SortDir(), templateNames = { ButtonTemplate() }, initializeFrame = init,
            candidateFilters = { isBossAura = true } }) or any
    end
    if L.db.bigCC then
        -- the game's own crowd-control check (same as the CC'D banner), no spell IDs
        any = pcall(c.AddAuraGroup, c, "cc", "HARMFUL|CROWD_CONTROL", { maxFrameCount = 1, sortMethod = SortMethod(),
            sortDirection = SortDir(), templateNames = { ButtonTemplate() }, initializeFrame = init }) or any
    end
    c.empty = not any
    c.signature = BigSignature()
    c:SetEnabled(false)
    c:Hide()
    return c
end

------------------------------------------------------------------------
-- Dispel highlight drawn by the game (works in combat)
-- One hidden slot per debuff type, each only accepting debuffs of that type
-- that you can remove. When the game shows a slot, the colored border/tint
-- or health bar layer attached to it shows with it, so Lifeline never has
-- to read the debuff itself.
------------------------------------------------------------------------
-- a game slot used only as a show/hide switch: its own icon stays invisible
-- and it ignores the mouse. Our visuals hang on it (dispel highlight,
-- status banners). Note: the game blocks scripts (OnShow etc.) on anything
-- hung on these slots, so they can't report when they appear.
local function HideSlot(btn)
    btn:SetSize(1, 1)
    if btn.Backdrop then btn.Backdrop:Hide() end
    if btn.CountText then btn.CountText:Hide() end
    if btn.DurationCooldown then btn.DurationCooldown:Hide() end
    if btn.IconTexture then
        btn.IconTexture:SetAlpha(0)
        if btn.SetIcon then pcall(btn.SetIcon, btn, btn.IconTexture) end
    end
    if btn.SetMouseClickEnabled then pcall(btn.SetMouseClickEnabled, btn, false) end
    if btn.SetMouseMotionEnabled then pcall(btn.SetMouseMotionEnabled, btn, false) end
end

local DISPEL_TYPES = { "Magic", "Curse", "Disease", "Poison" }
local DISPEL_FILTERS = { "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|RAID" }

local function DispelExclude() return nil end   -- the "don't highlight" list was removed in 1.2.5

local function DispelSignature(b)
    local db = L.db
    local cc = {}
    if db.dispelColors == "CUSTOM" then
        for _, k in ipairs({ "Magic", "Curse", "Disease", "Poison" }) do
            local c = (db.dispelCustom or {})[k]
            cc[#cc + 1] = c and ("%.3f,%.3f,%.3f"):format(c.r, c.g, c.b) or "-"
        end
    end
    local ids = {}
    for id in pairs(DispelExclude() or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    return table.concat(ids, ",") .. "|" .. table.concat({ tostring(db.dispelHighlight), db.dispelStyle or "BORDER", db.dispelColors or "DEFAULT",
        tostring(db.barTexture), tostring(db.barAlpha), table.concat(cc, ";"),
        tostring(db.dispelGlowAlpha), tostring(db.dispelGlowHeight), tostring(db.dispelGlowDir),
        tostring(db.dispelBorderSize), tostring(db.dispelBarFill), tostring(db.dispelBarGradient),
        tostring(db.fillDirection), tostring(b and math.floor((b.health:GetHeight() or 0) + 0.5)) }, "|")
end

-- the visuals hung on one game-shown slot
local function DecorateDispel(b, btn, col)
    if btn.__llDispel then return end
    btn.__llDispel = true
    HideSlot(btn)

    local style = L.db.dispelStyle or "BORDER"
    local base = b.content:GetFrameLevel()
    local r, g, bl = col[1], col[2], col[3]
    if style == "BAR" or style == "BOTH" then
        -- a colored copy of the health fill, under the name text
        local f = CreateFrame("Frame", nil, btn)
        f:SetAllPoints(b.health)
        f:SetFrameLevel(base + 2)
        local t = f:CreateTexture(nil, "ARTWORK")
        local fill = b.health:GetStatusBarTexture()
        t:SetAllPoints(fill)
        local file = fill and fill:GetTexture()
        if file then t:SetTexture(file) else t:SetTexture(L.WHITE) end
        L:Dispel_ApplyBar(t, r, g, bl)
    end
    if style ~= "BAR" then
        -- glow over the health bar, below the text
        local tf = CreateFrame("Frame", nil, btn)
        tf:SetAllPoints(b.health)
        tf:SetFrameLevel(base + 3)
        local t1 = tf:CreateTexture(nil, "ARTWORK")
        local t2 = tf:CreateTexture(nil, "ARTWORK")
        L:Dispel_ApplyTint(t1, t2, b.health, r, g, bl)
        -- border around the whole frame
        local bf = CreateFrame("Frame", nil, btn)
        bf:SetAllPoints(b.content)
        bf:SetFrameLevel(base + 6)
        L.AddBorder(bf, { r, g, bl, 1 }, L.db.dispelBorderSize or 2)
    end
end

local function BuildDispelContainer(b)
    local c = NewContainer(b)
    c:SetFlowLayoutAnchorPoint("CENTER")
    c:SetFlowLayoutAxis(AXIS.Horizontal)
    c:SetFlowLayoutGrowthDirection(FLOW.Right, FLOW.Down)
    local colors = L.DispelColors()
    local exclude = DispelExclude()
    local any = false
    if L.db.dispelHighlight then
        for _, filter in ipairs(DISPEL_FILTERS) do
            for _, kind in ipairs(DISPEL_TYPES) do
                local col = colors[kind]
                local ok = pcall(c.AddAuraGroup, c, "dispel" .. kind, filter, {
                    maxFrameCount = 1, sortMethod = SortMethod(), sortDirection = SortDir(),
                    templateNames = { ButtonTemplate() },
                    initializeFrame = function(btn) DecorateDispel(b, btn, col) end,
                    candidateFilters = { includeDispelTypes = { [kind] = true }, excludeSpellIDs = exclude },
                })
                any = ok or any
            end
            if any then break end
        end
    end
    c.empty = not any
    c.signature = DispelSignature(b)
    c:SetEnabled(false)
    c:Hide()
    return c
end

------------------------------------------------------------------------
-- Status effect banners drawn by the game (StatusEffects.lua): one hidden
-- slot per kind, accepting only the listed spell IDs; the banner hangs on it
------------------------------------------------------------------------
local function StatusSignature(b)
    local parts = {}
    for _, kind in ipairs(L.STATUS_KINDS or {}) do
        local ids = {}
        for id in pairs(L:Status_IDs(kind) or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        parts[#parts + 1] = kind .. ":" .. (L:Status_IDs(kind) and "on" or "off") .. ":" .. table.concat(ids, ",")
    end
    parts[#parts + 1] = tostring(b and math.floor((b.health:GetHeight() or 0) + 0.5))
    parts[#parts + 1] = table.concat({ L:Status_TagPoint() }, ",")
    return table.concat(parts, "|")
end

local function DecorateStatus(b, btn, kind)
    if btn.__llStatus then return end
    btn.__llStatus = true
    HideSlot(btn)
    L:Status_MakeBanner(btn, b, kind, b.overlay:GetFrameLevel() + L.STATUS_LEVEL[kind])
end

local function BuildStatusContainer(b)
    local c = NewContainer(b)
    c:SetFlowLayoutAnchorPoint("CENTER")
    c:SetFlowLayoutAxis(AXIS.Horizontal)
    c:SetFlowLayoutGrowthDirection(FLOW.Right, FLOW.Down)
    local any = false
    for _, kind in ipairs(L.STATUS_KINDS or {}) do
        local ids = L:Status_IDs(kind)
        if ids then
            local ok = pcall(c.AddAuraGroup, c, "status" .. kind, L.STATUS_FILTER[kind], {
                maxFrameCount = 1, sortMethod = SortMethod(), sortDirection = SortDir(),
                templateNames = { ButtonTemplate() },
                initializeFrame = function(btn) DecorateStatus(b, btn, kind) end,
                -- CC'D: the game's crowd-control filter picks the debuffs itself
                candidateFilters = (not L.STATUS_BYFILTER[kind]) and { includeSpellIDs = ids } or nil,
            })
            any = ok or any
        end
    end
    c.empty = not any
    c.signature = StatusSignature(b)
    c:SetEnabled(false)
    c:Hide()
    return c
end

function L:AC_DrawsStatus(b)
    return (b.ac and b.ac.status and not b.ac.status.empty) and true or false
end

-- does the game draw this button's dispel highlight?
function L:AC_DrawsDispel(b)
    return (L.db.dispelHighlight and b.ac and b.ac.dispel and not b.ac.dispel.empty) and true or false
end

-- Unhook a container the way VuhDo does: only change what differs, then put
-- it in "run once" mode so the game stops doing ongoing work for it.
local RUN_ONCE = Enum and Enum.OnUpdateMode and Enum.OnUpdateMode.RunOnce
local function Sleep(x)
    if L.acLegacy then   -- stress test: the 1.2.8 way, for comparison
        pcall(x.SetUnit, x, "none") pcall(x.SetEnabled, x, false) pcall(x.SetShown, x, false)
        return
    end
    local okE, en = pcall(x.IsEnabled, x)
    if not okE or en then pcall(x.SetEnabled, x, false) end
    if x:IsShown() then pcall(x.Hide, x) end
    local okU, cur = pcall(x.GetUnit, x)
    if not okU or cur ~= "none" then pcall(x.SetUnit, x, "none") end
    if RUN_ONCE and x.SetOnUpdateMode then pcall(x.SetOnUpdateMode, x, RUN_ONCE) end
end

-- hook a container to a player; returns true if anything changed
local function Wake(x, unit)
    local changed = false
    local okU, cur = pcall(x.GetUnit, x)
    if not okU or cur ~= unit then pcall(x.SetUnit, x, unit) changed = true end
    local okE, en = pcall(x.IsEnabled, x)
    if not okE or not en then pcall(x.SetEnabled, x, true) changed = true end
    if not x:IsShown() then pcall(x.Show, x) changed = true end
    return changed
end

-- a replaced container: put to sleep and detach from the frame for good
local function Retire(c)
    if not c then return end
    Sleep(c)
    pcall(c.SetParent, c, nil)
    for _, sub in ipairs(c.subs or {}) do Retire(sub) end
end

-- set up the containers for one real unit button (out of combat)
function L:AC_Setup(b)
    if b.fake or b.ac or not L:AC_Available() then return end
    if InCombatLockdown() then
        L:RunAfterCombat("acsetup", function()
            for _, btn in ipairs(L.buttons) do L:AC_Setup(btn) end
            L:AC_RefreshAll()
        end)
        return
    end
    local ok, err = pcall(function()
        b.ac = {}
        b.ac.buffs = NewRow(b, "mybuffs", "HELPFUL|PLAYER", "TOPRIGHT", FLOW.Left, FLOW.Down,
            function() return L.db.buffSize end, function() return L.db.maxBuffs end)
        b.ac.debuffs = NewDebuffRow(b)
        b.ac.inds = BuildIndicatorContainer(b)
        b.ac.big = BuildBigContainer(b)
        b.ac.dispel = BuildDispelContainer(b)
        b.ac.status = BuildStatusContainer(b)
    end)
    if not ok then
        -- something about the container API differs: fall back to Lua scanning
        b.ac = nil
        available = false
        if geterrorhandler then geterrorhandler()(err) end
        return
    end
    L:AC_Apply(b)
end

------------------------------------------------------------------------
-- Settings -> containers (out of combat)
------------------------------------------------------------------------
function L:AC_Apply(b)
    local ac = b.ac
    if not ac or InCombatLockdown() then return end
    local db = L.db

    -- cooldown sweep switched: every container with icons is made again
    if ac.swipe == nil then ac.swipe = SwipeOn() end
    if ac.swipe ~= SwipeOn() then
        ac.swipe = SwipeOn()
        Retire(ac.buffs)
        local ok, c = pcall(NewRow, b, "mybuffs", "HELPFUL|PLAYER", "TOPRIGHT", FLOW.Left, FLOW.Down,
            function() return L.db.buffSize end, function() return L.db.maxBuffs end)
        ac.buffs = ok and c or nil
        Retire(ac.debuffs)
        ok, c = pcall(NewDebuffRow, b)
        ac.debuffs = ok and c or nil
        if ac.inds then ac.inds.signature = nil end
        if ac.big then ac.big.signature = nil end
    end

    -- rebuild the indicator slots when the indicator list changed
    if not ac.inds or ac.inds.signature ~= IndicatorSignature() then
        Retire(ac.inds)
        local ok, c = pcall(BuildIndicatorContainer, b)
        ac.inds = ok and c or nil
    end

    -- the row's filter depends on "crowd control big in the middle"
    if ac.debuffs and ac.debuffs.llWanted ~= DebuffRowFilter() then
        Retire(ac.debuffs)
        local ok, c = pcall(NewDebuffRow, b)
        ac.debuffs = ok and c or nil
    end

    if not ac.big or ac.big.signature ~= BigSignature() then
        Retire(ac.big)
        local ok, c = pcall(BuildBigContainer, b)
        ac.big = ok and c or nil
    end
    if not ac.dispel or ac.dispel.signature ~= DispelSignature(b) then
        Retire(ac.dispel)
        local ok, c = pcall(BuildDispelContainer, b)
        ac.dispel = ok and c or nil
    end
    if ac.dispel then ac.dispel.wanted = not ac.dispel.empty end
    if not ac.status or ac.status.signature ~= StatusSignature(b) then
        Retire(ac.status)
        local ok, c = pcall(BuildStatusContainer, b)
        ac.status = ok and c or nil
    end
    if ac.status then ac.status.wanted = not ac.status.empty end

    if ac.big then
        local bx, by = L.ElementOffset("bigDebuff")
        ac.big:ClearAllPoints()
        ac.big:SetPoint("CENTER", b.health, "CENTER", bx, by)
        -- the middle icon has its own switches, so it shows even with the debuff row off
        ac.big.wanted = not ac.big.empty
    end

    -- rows: position (Element positions nudges), size, count, exclusions
    local reserve = L:Ind_Positions().reserve
    local function row(c, key, show, size, max, offKey, shiftX)
        if not c then return end
        local ox, oy = L.ElementOffset(offKey)
        ox = ox + (shiftX or 0)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", b.health, "TOPLEFT", ox, oy)
        c:SetPoint("BOTTOMRIGHT", b.health, "BOTTOMRIGHT", ox, oy)
        pcall(c.SetAuraGroupMaxFrameCount, c, key, max)
        local n = c.GetAuraGroupFrameCount and c:GetAuraGroupFrameCount(key) or 0
        for i = 1, n do
            local f = c:GetAuraGroupFrame(key, i)
            if Accessible(f) then f:SetSize(size, size) end
        end
        c.wanted = show
    end
    -- your buffs start left of any indicators in the top-right corner,
    -- debuffs right of any in the bottom-left corner
    row(ac.buffs, "mybuffs", db.showBuffs, db.buffSize, db.maxBuffs, "buffs", -(reserve.TOPRIGHT or 0))
    row(ac.debuffs, "debuffs", db.showDebuffs, db.debuffSize, db.maxDebuffs, "debuffs", reserve.BOTTOMLEFT or 0)

    -- spells placed as indicators stay out of the "your buffs" row
    local exclude
    for _, ind in ipairs(L:IndList() or {}) do
        local ids = ind.spell and ind.spell ~= "" and L:AC_SpellIDs(ind.spell)
        if ids then
            exclude = exclude or {}
            for id in pairs(ids) do exclude[id] = true end
        end
    end
    pcall(ac.buffs.SetAuraGroupCandidateFilters, ac.buffs, "mybuffs", exclude and { excludeSpellIDs = exclude } or nil)

    -- debuff row: boss debuffs show big in the middle instead
    local dfilter = db.bigBossDebuffs and { isBossAura = false } or nil
    if ac.debuffs then pcall(ac.debuffs.SetAuraGroupCandidateFilters, ac.debuffs, "debuffs", dfilter) end

    L:AC_SetUnit(b)
end

-- point the containers at the button's current unit (safe in combat)
local AC_KEYS = { "buffs", "debuffs", "inds", "big", "dispel", "status" }
local function BindOne(x, show, unit, force)
    if not show then Sleep(x) return end
    if L.acLegacy then   -- stress test: the 1.2.8 way, for comparison
        pcall(x.SetUnit, x, unit) pcall(x.SetEnabled, x, true) pcall(x.SetShown, x, true)
        if x.UpdateAllAuras then pcall(x.UpdateAllAuras, x) end
        return
    end
    -- only recheck the player's auras when something changed (or asked to)
    if (Wake(x, unit) or force) and x.UpdateAllAuras then pcall(x.UpdateAllAuras, x) end
end

-- point a frame's containers at its player. Only what differs is changed;
-- force = also recheck all auras (after a loading screen)
function L:AC_SetUnit(b, force)
    local ac = b.ac
    if not ac then return end
    local unit = b.unit
    if b.__stressNoAC then unit = nil end   -- stress test: containers switched off
    for k = 1, #AC_KEYS do
        local c = ac[AC_KEYS[k]]
        if c then
            local show = unit ~= nil and (c.wanted ~= false)
            BindOne(c, show, unit, force)
            local subs = c.subs
            if subs then
                for i = 1, #subs do BindOne(subs[i], show, unit, force) end
            end
        end
    end
end

-- Re-point every frame's buff icons. Done a few frames at a time: in a
-- 20-40 player raid, doing them all at once (right after combat, together
-- with the other saved-up work) could take long enough that the game stopped
-- it with "script ran too long".
local AC_BATCH = 6
local acPos, acRunning, acStepAt = 1, false, 0
local function ACStep()
    acStepAt = GetTime()
    if InCombatLockdown() then
        acRunning = false
        L:RunAfterCombat("acrefresh", function() L:AC_RefreshAll() end)
        return
    end
    local list, done = L.buttons, 0
    while acPos <= #list and done < AC_BATCH do
        local b = list[acPos]
        acPos = acPos + 1
        if not b.fake then
            if not b.ac then L:AC_Setup(b) else L:AC_Apply(b) end
            done = done + 1
        end
    end
    if acPos <= #list then
        C_Timer.After(0, ACStep)   -- the rest on the next frame
    else
        acRunning = false
    end
end

function L:AC_RefreshAll()
    if InCombatLockdown() then
        L:RunAfterCombat("acrefresh", function() L:AC_RefreshAll() end)
        return
    end
    acPos = 1                      -- (re)start from the first frame
    -- a pass is already going: it picks up the restart (unless it stalled)
    if acRunning and GetTime() - acStepAt < 1 then return end
    acRunning = true
    ACStep()
end

-- is this indicator drawn by a container on this button?
function L:AC_HandlesIndicator(b, idx)
    return b.ac and b.ac.inds and b.ac.inds.handled and b.ac.inds.handled[idx] or false
end

------------------------------------------------------------------------
-- Learning buff IDs by name
------------------------------------------------------------------------
local GetAuraByName = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
local learnSeen = {}   -- "name:id" already checked (cleared when settings or spells change)
local want = {}
local function WantedNames()
    wipe(want)
    for _, ind in ipairs(L:IndList() or {}) do
        -- only buffs-that-are-up indicators use IDs ("missing" ones go by name;
        -- the debuff indicator uses none)
        if not ind.debuff and ind.spell and ind.spell ~= "" and (ind.mode == "MINE" or ind.mode == "ANY") then
            for _, n in ipairs(L:Ind_Family(L:Ind_SpellName(ind.spell))) do want[n] = ind.spell end
        end
    end
    return want
end

-- Asks for each indicator spell by name instead of reading every buff the
-- player has: every aura the game hands back is a new table, and reading
-- all of them was most of Lifeline's throwaway memory in a long session.
function L:AC_LearnFrom(unit)
    if L.AurasHidden() or not GetAuraByName or not L:AC_Available() then return end
    local w = WantedNames()
    if not next(w) then return end
    local changed
    for name, spell in pairs(w) do
        local ok, a = pcall(GetAuraByName, unit, name, "HELPFUL")
        if ok and a then
            local id = tonumber(L.Readable(a.spellId))
            local key = id and (name .. ":" .. id)
            if key and not learnSeen[key] then
                learnSeen[key] = true
                local ids = L:AC_SpellIDs(spell)
                if not (ids and ids[id]) then
                    local learned = Learned()
                    learned[name] = learned[name] or {}
                    learned[name][id] = true
                    wipe(idCache)
                    changed = true
                end
            end
        end
    end
    -- the indicator slots are rebuilt with the new ID
    if changed then L:Debounce("aclearn", 0.5, function() L:AC_RebuildIndicators() end) end
end

function L:AC_LearnedLines()
    local out = {}
    for name, ids in pairs(Learned()) do
        local list = {}
        for id in pairs(ids) do list[#list + 1] = tostring(id) end
        table.sort(list)
        out[#out + 1] = name .. " " .. table.concat(list, ", ")
    end
    table.sort(out)
    return out
end

-- rebuild every frame's indicator icons (new IDs; out of combat)
function L:AC_RebuildIndicators()
    if InCombatLockdown() then
        L:RunAfterCombat("acrebuild", function() L:AC_RebuildIndicators() end)
        return
    end
    for _, b in ipairs(L.buttons) do
        if b.ac and b.ac.inds then b.ac.inds.signature = nil end
    end
    L:AC_RefreshAll()
end

local learnQueue, nextLearn = {}, {}
L:On("UNIT_AURA", function(_, unit)
    if L.AurasHidden() or type(unit) ~= "string" or learnQueue[unit] then return end
    -- each player at most every 15 seconds: once IDs are learned there's little left to find
    if nextLearn[unit] and GetTime() < nextLearn[unit] then return end
    -- only your group (not nameplates, target, pets)
    if not (unit == "player" or unit:match("^party%d") or unit:match("^raid%d")) then return end
    learnQueue[unit] = true
    C_Timer.After(1, function()
        learnQueue[unit] = nil
        nextLearn[unit] = GetTime() + 15
        local t0 = L.PerfT()
        L:AC_LearnFrom(unit)
        if t0 then L.PerfAdd("learning buff IDs by name", t0) end
    end)
end)

------------------------------------------------------------------------
-- Hooks
------------------------------------------------------------------------
hooksecurefunc(L, "Button_Init", function(_, b) if not b.fake then L:AC_Setup(b) end end)
hooksecurefunc(L, "Button_SetUnit", function(_, b) if b.ac then L:AC_SetUnit(b) end end)
hooksecurefunc(L, "Buttons_RefreshAll", function() wipe(learnSeen) L:AC_RefreshAll() end)

-- New spell ranks (a level-up, the trainer): rebuild any indicator icons
-- still looking for the old ranks. Only frames whose IDs changed are rebuilt.
L:On("SPELLS_CHANGED", function()
    wipe(learnSeen)
    if not L.db or not L:AC_Available() then return end
    L:Debounce("acspells", 1, function() L:AC_RefreshAll() end)
end)

-- After a loading screen, a group change or a fight, point every frame's
-- aura icons at its player again, in case the game lost track of them
-- (or a change during combat didn't go through).
local repointForce = false
local function Repoint()
    if InCombatLockdown() then
        L:RunAfterCombat("acrepoint", Repoint)
        return
    end
    local force = repointForce
    repointForce = false
    local t0 = L.PerfT()
    for _, b in ipairs(L.buttons) do
        if b.ac and not b.fake then L:AC_SetUnit(b, force) end
    end
    if t0 then L.PerfAdd(force and "re-pointing buff icons (loading screen)" or "re-pointing buff icons", t0) end
end
-- (group changes call this from the frames' own refresh, once per burst)
function L:AC_RepointAll() Repoint() end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
    L:On(e, function()
        if not L.db then return end
        -- a loading screen can reset the game's side: recheck everything then
        if e == "PLAYER_ENTERING_WORLD" then repointForce = true end
        L:Debounce("acrepoint", 0.5, Repoint)
    end)
end
