--[[
    Lifeline - Settings pages: Auras: Buffs & Debuffs (+ Debuff Filters), Buff Indicators
    Shared helpers come from OptionsCore.lua (L.Opt); the sidebar order is
    in OptionsSections.lua.
]]

local _, L = ...
local C = L.C
local O = L.Opt
local Bind, Track = O.Bind, O.Track
local DB, PARTY, RAID, PETS = O.DB, O.PARTY, O.RAID, O.PETS
local NewPage, Check, Slider, Drop, Note = O.NewPage, O.Check, O.Slider, O.Drop, O.Note
local GrowthOptions, ORIENT, pct = O.GrowthOptions, O.ORIENT, O.pct


-- a small list of debuff names / spell IDs with Add and x buttons
function O.ListEditor(p, col, key, title, hint)
    local box = CreateFrame("Frame", nil, p)
    box:SetSize(270, 160)
    local t = L.Text(box, 12)
    t:SetPoint("TOPLEFT")
    t:SetText(title)
    local e = L.EditBox(box, 200, 22)
    e:SetPoint("TOPLEFT", 0, -18)
    local h = L.Text(e, 11, C.muted)
    h:SetPoint("LEFT", 6, 0)
    h:SetText(hint)
    e:HookScript("OnTextChanged", function(s2) h:SetShown(s2:GetText() == "") end)
    local rows = {}
    local scroll = L.ScrollFrame(box)
    scroll:SetPoint("TOPLEFT", 0, -46)
    scroll:SetPoint("BOTTOMRIGHT", -14, 0)
    local holder = CreateFrame("Frame", nil, scroll)
    holder:SetSize(254, 10)
    scroll:SetScrollChild(holder)
    local function refresh()
        local list = L.db[key]
        for i = 1, math.max(#list, #rows) do
            local r = rows[i]
            if not r and list[i] then
                r = CreateFrame("Frame", nil, holder)
                r:SetSize(246, 22)
                r:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
                r.icon = r:CreateTexture(nil, "ARTWORK")
                r.icon:SetSize(18, 18)
                r.icon:SetPoint("LEFT")
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                r.text = L.Text(r, 12)
                r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
                r.text:SetWidth(190)
                r.del = L.Button(r, "x", 20, 20, function()
                    table.remove(L.db[key], i)
                    L.CloseMenu()
                    L:Refresh(false)
                    if L.AC_RefreshAll then L:AC_RefreshAll() end
                    box.Refresh()
                end)
                r.del:SetPoint("RIGHT")
                r.del.text:SetTextColor(C.danger[1], C.danger[2], C.danger[3])
                rows[i] = r
            end
            if r then
                local v = list[i]
                r:SetShown(v ~= nil)
                if v then
                    r.icon:SetTexture(L:Ind_SpellIcon(v))
                    local name = L:Ind_SpellName(v)
                    if tonumber(v) and name == v then
                        -- the game doesn't know this spell ID
                        r.text:SetText("|cffe65757Unknown spell|r  |cff949ca8" .. v .. "|r")
                    else
                        r.text:SetText(tonumber(v) and (name .. "  |cff949ca8" .. v .. "|r") or name)
                    end
                end
            end
        end
        holder:SetHeight(math.max(10, #list * 24))
    end
    local function add()
        local v = (e:GetText() or ""):match("^%s*(.-)%s*$")
        if v == "" then return end
        local list = L.db[key]
        if #list >= 40 then L:Print("That list is full (40).") return end
        for _, x in ipairs(list) do if x:lower() == v:lower() then e:SetText("") return end end
        list[#list + 1] = v
        e:SetText("") e:ClearFocus()
        refresh()
        L:Refresh(false)
        if L.AC_RefreshAll then L:AC_RefreshAll() end
    end
    e:SetScript("OnEnterPressed", add)
    L.AcceptLinks(e, "replace")
    local b = L.Button(box, "Add", 60, 22, add, true)
    b:SetPoint("LEFT", e, "RIGHT", 6, 0)
    box.Refresh = refresh
    p:Add(Track(box), col, 8)
end

local function BuildAuras()
    local p = NewPage("Auras")
    p:Head("Debuffs", 1)
    Check(p, 1, "Show debuffs", DB, "showDebuffs", false)
    Slider(p, 1, "Max debuffs", 1, 5, 1, DB, "maxDebuffs", false)
    Slider(p, 1, "Debuff size", 8, 30, 1, DB, "debuffSize", false)

    p:Head("Your buffs & HoTs", 2)
    Check(p, 2, "Show buffs you cast", DB, "showBuffs", false,
        "A row of every buff you cast on the player. Leave it off to see only the buffs you set up as buff indicators.")
    Slider(p, 2, "Max buffs", 1, 5, 1, DB, "maxBuffs", false)
    Slider(p, 2, "Buff size", 8, 30, 1, DB, "buffSize", false)
    p:Sync()
    Note(p, 1, "Your buffs, debuffs and active buff indicators are drawn by the game's own aura containers, so they keep showing in combat.", 560)

    p:Head("Look", 1)
    Check(p, 1, "Cooldown sweep on icons", DB, "auraSwipe", false,
        "The dark sweep that shows how long a buff or debuff has left. Turning it off makes the frames cheaper to draw, which helps in 40-man raids and on Linux (Wine / Proton) if you see stutter.")

    p:Head("HoT timers", 2)
    Check(p, 2, "Countdown on my HoT icons", DB, "hotTimer", false,
        "Seconds left, on your buff indicator icons (Renew, Rejuvenation, Prayer of Mending...). The game counts it down, so it works in combat.")
    Slider(p, 2, "Countdown turns red at (seconds)", 1, 10, 1, DB, "hotTimerRed", false)
    Check(p, 2, "Flash my HoTs when they're about to run out", DB, "hotFlash", false,
        "A pulsing red edge around the icon in the HoT's last 30% (the game's refresh window: the last 4.5 seconds of a 15-second Renew). Works in combat.")
    p:Sync()

    -- debuff filters get their own sub-page (Auras > Debuff Filters)
    p = NewPage("Debuff Filters")
    p:Head("Debuff filters", nil)
    Note(p, 1, "Keep the debuff row clean, and make the debuffs that matter stand out. Everything here uses the game's own checks, so it works in combat.", 560)
    Check(p, 1, "Hide minor debuffs", DB, "debuffRaidOnly", false,
        "The debuff row uses the game's own raid filter. It hides clutter like Recently Bandaged, but also Weakened Soul. Mob debuffs (poisons, curses, slows) still show.")
    Check(p, 1, "Show boss debuffs big in the middle", DB, "bigBossDebuffs", false,
        "Debuffs cast by bosses skip the row and show as a bigger icon in the middle of the frame.")
    Check(p, 1, "Show crowd control big in the middle", DB, "bigCC", false,
        "Stuns, fears, polymorphs and the like show as a bigger icon in the middle of the frame, so you can see which one it is. Uses the game's own crowd-control check, so it works in combat.")
    Slider(p, 2, "Big debuff size", 14, 36, 1, DB, "bigDebuffSize", false)
    p:Sync()
    Note(p, 1, "Why no spell lists? WoW Forever ignores spell IDs for debuffs, so lists of debuffs to hide or show big never worked in a real fight. The dispel highlight already only shows debuffs you can remove.", 560)
end

-- Buff Indicators and Debuff Indicators share one list (an entry with
-- debuff = true is a debuff); each page shows and edits its own kind.
local function BuildIndicatorPage(debuffPage)
    local p = NewPage(debuffPage and "Debuff Indicators" or "Buff Indicators")
    local function list() return L:IndList() end
    local function mine(ind) return (ind.debuff and true or false) == debuffPage end
    -- the real list positions of this page's entries
    local view = {}
    local function rebuildView()
        for k = #view, 1, -1 do view[k] = nil end
        for idx, ind in ipairs(list() or {}) do if mine(ind) then view[#view + 1] = idx end end
    end
    local MAX = debuffPage and L.IND_DEBUFF_MAX or L.IND_MAX
    local MODES = debuffPage and L.IND_DEBUFF_MODES or L.IND_MODES
    if debuffPage then
        p:Head("Debuff indicators (this character)", nil)
        Note(p, 1, "Track a debuff your own spells leave behind, without turning on the whole debuff row. For example |cffffffffWeakened Soul|r after Power Word: Shield, or |cffffffffForbearance|r. The game draws them, so they work in combat. Works for debuffs that come from players' spells; enemy debuffs can't be tracked this way on WoW Forever.", 560)
    else
        p:Head("Buff indicators (this character)", nil)
        Note(p, 1, "Pick a spell and where its icon sits. |cffffffffMissing|r shows an icon only when the buff isn't there (grayed out, hidden in combat) - great for Fortitude reminders.", 560)
        Drop(p, 1, "Icons at the same spot", {
            { value = true,  text = "Fill from the corner" },
            { value = false, text = "Keep fixed spots (list order)" },
        }, DB, "indicatorFill", false)
    end

    -- add row
    local add = CreateFrame("Frame", nil, p)
    add:SetSize(560, 26)
    local edit = L.EditBox(add, 230, 24)
    edit:SetPoint("LEFT")
    local hint = L.Text(edit, 12, C.muted)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(debuffPage and "Debuff name or ID, like Weakened Soul" or "Spell name or ID - or shift-click a spell")
    edit:HookScript("OnTextChanged", function(s) hint:SetShown(s:GetText() == "") end)

    local rows = {}
    local function refreshRows()
        rebuildView()
        local l = list()
        for i, row in ipairs(rows) do row.Refresh(view[i] and l[view[i]]) end
    end
    local newMode = debuffPage and "ANY" or "MISSING"
    local function doAdd()
        local text = (edit:GetText() or ""):match("^%s*(.-)%s*$")
        if text == "" then return end
        rebuildView()
        if #view >= MAX then
            L:Print("You can have up to " .. MAX .. (debuffPage and " debuff" or " buff") .. " indicators.") return
        end
        table.insert(list(), { spell = text, anchor = debuffPage and "BOTTOMRIGHT" or "TOPRIGHT", mode = newMode, size = 14,
                               debuff = debuffPage or nil })
        edit:SetText("")
        edit:ClearFocus()
        refreshRows()
        L:Refresh(false)
        if L.AC_RefreshAll then L:AC_RefreshAll() end
    end
    edit:SetScript("OnEnterPressed", doAdd)
    L.AcceptLinks(edit, "replace")
    -- choose "show when" up front so a missing-buff reminder is one step
    local modeDD = L.Dropdown(add, "", MODES, function() return newMode end,
        function(v) newMode = v end, 190)
    modeDD:SetHeight(24)
    modeDD.label:Hide()
    modeDD:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    local addBtn = L.Button(add, "Add", 70, 24, doAdd, true)
    addBtn:SetPoint("LEFT", modeDD, "RIGHT", 8, 0)
    p:Add(add, 1, 12)
    p:Sync()

    -- column titles
    local cols = CreateFrame("Frame", nil, p)
    cols:SetSize(560, 14)
    local function colText(text, x)
        local t = L.Text(cols, 11, C.muted)
        t:SetPoint("LEFT", x, 0)
        t:SetText(text)
    end
    colText(debuffPage and "Debuff" or "Spell", 26) colText("Position", 172) colText("Show when", 308) colText("Size", 484)
    p:Add(cols, 1, 4)
    p:Sync()

    for i = 1, MAX do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(570, 26)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("LEFT")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = L.Text(row, 12)
        name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        name:SetWidth(138)

        local function cur() return view[i] and list()[view[i]] end
        local function dd(opts, key, x, w)
            local d = L.Dropdown(row, "", opts,
                function() local c = cur() return c and c[key] end,
                function(v) local c = cur() if c then c[key] = v L:Refresh(false) if L.AC_RefreshAll then L:AC_RefreshAll() end end end, w)
            d:SetHeight(22)
            d.label:Hide()
            d:SetPoint("LEFT", x, 0)
            return d
        end
        local pos  = dd(L.IND_ANCHORS, "anchor", 172, 128)
        local mode = dd(MODES,         "mode",   308, 168)
        local size = dd(L.IND_SIZES,   "size",   484, 62)

        local del = L.Button(row, "x", 22, 22, function()
            if view[i] then table.remove(list(), view[i]) end
            L.CloseMenu()
            refreshRows()
            L:Refresh(false)
            if L.AC_RefreshAll then L:AC_RefreshAll() end
        end)
        del:SetPoint("LEFT", 552, 0)
        del.text:SetTextColor(C.danger[1], C.danger[2], C.danger[3])

        row.Refresh = function(ind)
            row:SetShown(ind ~= nil)
            if not ind then return end
            icon:SetTexture(L:Ind_SpellIcon(ind.spell))
            name:SetText(L:Ind_SpellName(ind.spell))
            pos.Refresh() mode.Refresh() size.Refresh()
        end
        rows[i] = row
        p:Add(row, 1, 4)
    end
    p:Sync()
    p:SetScript("OnShow", refreshRows)
    refreshRows()
end
local function BuildBuffIndicators() BuildIndicatorPage(false) end
-- Debuff Indicators: one switch ("debuffs I cast on them") with a spot and
-- a size. WoW Forever ignores names and IDs on debuffs, so the game can't
-- be asked for one debuff, only for the ones you cast (see Indicators.lua).
local function BuildDebuffIndicators()
    local p = NewPage("Debuff Indicators")
    local function entry() return L:Ind_DebuffEntry() end
    local function changed()
        L:Refresh(false)
        if L.AC_RefreshAll then L:AC_RefreshAll() end
        L:Options_RefreshControls()
    end
    p:Head("Debuff indicator (this character)", nil)
    Note(p, 1, "Shows the debuffs |cffffffffyou|r put on a player, without turning on the whole debuff row. For a priest that's |cffffffffWeakened Soul|r from your own Power Word: Shield; for a paladin, |cffffffffForbearance|r on players you protected. The game draws it, so it works in combat.", 560)
    local on = L.Check(p, "Show debuffs I cast on them",
        function() return entry() ~= nil end,
        function(v)
            local list = L:IndList()
            if v and not entry() then
                table.insert(list, { spell = L.IND_DEBUFF_NAME, anchor = "BOTTOMRIGHT", mode = "MINE", size = 14, debuff = true })
            elseif not v then
                for i = #list, 1, -1 do if list[i].debuff then table.remove(list, i) end end
            end
            changed()
        end,
        "Uses your character's indicator list (or the layout's own, if it has one).")
    on:SetWidth(300)
    p:Add(Track(on), 1, 10)
    local function dd(label, opts, key)
        local d = L.Dropdown(p, label, opts,
            function() local e = entry() return e and e[key] end,
            function(v) local e = entry() if e then e[key] = v changed() end end, 200)
        local old = d.Refresh
        d.Refresh = function() old() d:SetAlpha(entry() and 1 or 0.4) end
        p:Add(Track(d), 1, 8)
    end
    dd("Position", L.IND_ANCHORS, "anchor")
    dd("Size", L.IND_SIZES, "size")
    Note(p, 1, "|cffffd100Good to know:|r WoW Forever doesn't let addons pick a debuff by name or spell ID, so this shows any debuff you cast on the player. Someone else's debuff, like another priest's Weakened Soul, can't be shown this way.", 560)
end

-- register the pages (OptionsSections.lua puts them in order)
O.PAGE_BUILDERS["Auras"] = BuildAuras
O.PAGE_BUILDERS["Buff Indicators"] = BuildBuffIndicators
O.PAGE_BUILDERS["Debuff Indicators"] = BuildDebuffIndicators
