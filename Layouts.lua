--[[
    Lifeline - Layouts (1.3.0)
    A layout is a complete frame setup: where the frames sit, their scale,
    size, arrangement, which raid groups show, icon sizes and (optionally)
    their own buff indicators. Lifeline switches layouts by group type
    (solo, party, raid sizes, battlegrounds), like Cell does.

    Stored in the profile (L.db):
      layouts       = { [id] = { name =, data = { <layout settings> }, ownIndicators = bool } }
      layoutOrder   = { id, id, ... }       order shown in the settings
      layoutLoaded  = id                    whose settings are in L.db right now
      layoutAuto    = { enabled =, solo =, party =, raid10 =, raid20 =, raid40 =, bg = }
    Per character (L.cdb):
      layoutIndicators = { [id] = { ...buff indicators... } }   for layouts with their own

    The settings of the layout in use live in L.db itself (so every settings
    page keeps working unchanged); they're copied back into the layout
    before switching, renaming, copying, exporting and logging out.
]]

local _, L = ...

-- the settings that belong to a layout (everything else is shared)
L.LAYOUT_KEYS = {
    "position", "scale", "party", "raid", "raid20", "raid40", "raidBySize", "sortBy",
    "showPlayerInParty", "pets", "tanks", "groupLabels", "groupsShown", "offsets",
    "showDebuffs", "maxDebuffs", "debuffSize", "showBuffs", "maxBuffs", "buffSize", "bigDebuffSize",
    "nameSize", "healthTextSize", "manaTextSize", "showPower", "powerHeight",
}

L.LAYOUT_SLOTS = {
    { key = "solo",   text = "Solo" },
    { key = "party",  text = "Party" },
    { key = "raid10", text = "Raid 6-10" },
    { key = "raid20", text = "Raid 11-20" },
    { key = "raid40", text = "Raid 21-40" },
    { key = "bg",     text = "Battleground" },
}

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = DeepCopy(v) end
    return c
end

local manual        -- id picked by hand (/ll layout, minimap); kept until the group type changes
local manualSlot    -- the group type when it was picked
local editing       -- id picked in the settings window; dropped when the window closes

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------
local function Snapshot()
    local data = {}
    for _, k in ipairs(L.LAYOUT_KEYS) do data[k] = DeepCopy(L.db[k]) end
    return data
end

function L:Layouts_Get(id) return L.db and L.db.layouts and L.db.layouts[id] end
function L:Layouts_Loaded() return L.db and L.db.layoutLoaded end
function L:Layouts_Name(id)
    local lay = L:Layouts_Get(id or L:Layouts_Loaded())
    return lay and lay.name or "?"
end

-- copy what's in L.db back into the layout it belongs to
function L:Layouts_SyncOut()
    local lay = L:Layouts_Get(L:Layouts_Loaded())
    if lay then lay.data = Snapshot() end
end

local function NewId()
    local db = L.db
    db.layoutNextId = (db.layoutNextId or 0) + 1
    return "L" .. db.layoutNextId
end

-- set up layouts for this profile (first run: one "Default" layout that
-- holds today's settings, used for every group type - nothing changes)
function L:Layouts_Init()
    local db = L.db
    if type(db.layouts) ~= "table" or next(db.layouts) == nil then
        local id = NewId()
        db.layouts = { [id] = { name = "Default", data = Snapshot() } }
        db.layoutOrder = { id }
        db.layoutLoaded = id
    end
    -- order: keep known ids, add any missing
    local seen, order = {}, {}
    for _, id in ipairs(type(db.layoutOrder) == "table" and db.layoutOrder or {}) do
        if db.layouts[id] and not seen[id] then seen[id] = true order[#order + 1] = id end
    end
    for id in pairs(db.layouts) do if not seen[id] then order[#order + 1] = id end end
    db.layoutOrder = order
    if not db.layouts[db.layoutLoaded] then
        db.layoutLoaded = order[1]
        L:Layouts_LoadInto(order[1])
    end
    db.layoutAuto = type(db.layoutAuto) == "table" and db.layoutAuto or {}
    if db.layoutAuto.enabled == nil then db.layoutAuto.enabled = true end
    for _, s in ipairs(L.LAYOUT_SLOTS) do
        if not db.layouts[db.layoutAuto[s.key]] then db.layoutAuto[s.key] = order[1] end
    end
    -- whatever is in L.db right now is the loaded layout's (newest) settings
    L:Layouts_SyncOut()
    L.cdb.layoutIndicators = type(L.cdb.layoutIndicators) == "table" and L.cdb.layoutIndicators or {}
    manual, editing = nil, nil
end

-- copy a layout's settings into L.db (no refresh)
function L:Layouts_LoadInto(id)
    local lay = L:Layouts_Get(id)
    if not lay then return end
    local data = lay.data or {}
    for _, k in ipairs(L.LAYOUT_KEYS) do
        local v = data[k]
        if v == nil then v = L.defaults[k] end
        L.db[k] = DeepCopy(v)
        if type(L.defaults[k]) == "table" then L.CopyDefaults(L.defaults[k], L.db[k]) end
    end
    L.db.layoutLoaded = id
end

------------------------------------------------------------------------
-- Buff indicators: the layout's own list, or the character's
------------------------------------------------------------------------
function L:IndList()
    local cdb = L.cdb
    if not cdb then return nil end
    local id = L.db and L.db.layoutLoaded
    local lay = id and L.db.layouts and L.db.layouts[id]
    if lay and lay.ownIndicators then
        local t = cdb.layoutIndicators
        if not t then t = {} cdb.layoutIndicators = t end
        if not t[id] then t[id] = DeepCopy(cdb.indicators or {}) end
        return t[id]
    end
    return cdb.indicators
end

function L:Layouts_SetOwnIndicators(id, own)
    local lay = L:Layouts_Get(id)
    if not lay then return end
    lay.ownIndicators = own and true or nil
    if own and not L.cdb.layoutIndicators[id] then
        L.cdb.layoutIndicators[id] = DeepCopy(L.cdb.indicators or {})
    end
    L:Layouts_IndicatorsChanged()
end

function L:Layouts_IndicatorsChanged()
    L:Refresh(false)
    if L.AC_RefreshAll then L:AC_RefreshAll() end
end

------------------------------------------------------------------------
-- Which layout should show
------------------------------------------------------------------------
function L:Layouts_Slot()
    local _, instanceType = IsInInstance()
    if instanceType == "pvp" then return "bg" end
    if IsInRaid() then
        local n = GetNumGroupMembers() or 0
        if n > 20 then return "raid40" elseif n > 10 then return "raid20" end
        return "raid10"
    end
    if IsInGroup() then return "party" end
    return "solo"
end

function L:Layouts_Wanted()
    if editing and L:Layouts_Get(editing) then return editing end
    local slot = L:Layouts_Slot()
    if manual and manualSlot == slot and L:Layouts_Get(manual) then return manual end
    manual = nil
    local auto = L.db.layoutAuto
    if auto and auto.enabled and L:Layouts_Get(auto[slot]) then return auto[slot] end
    return L:Layouts_Loaded()
end

-- show layout `id` now (or after combat)
function L:Layouts_Apply(id)
    if not id or not L:Layouts_Get(id) then return end
    L:RunAfterCombat("layoutSwitch", function()
        if id == L:Layouts_Loaded() then return end
        L:Layouts_SyncOut()
        L:Layouts_LoadInto(id)
        L:Refresh(true)
        if L.Anchor_Update then L:Anchor_Update() end
        if L.AC_RefreshAll then L:AC_RefreshAll() end
        if L.Options_RefreshControls then L:Options_RefreshControls() end
    end)
end

function L:Layouts_Update()
    if not L.db or not L.db.layouts then return end
    L:Layouts_Apply(L:Layouts_Wanted())
end

-- picked by hand: /ll layout <name>, the minimap menu
function L:Layouts_Use(id)
    if not L:Layouts_Get(id) then return end
    manual, manualSlot = id, L:Layouts_Slot()
    L:Layouts_Apply(id)
    if InCombatLockdown() then L:Print("Switching to layout \"" .. L:Layouts_Name(id) .. "\" when combat ends.") end
end

-- picked in the settings window (to edit it); undone when the window closes
function L:Layouts_Edit(id)
    if not L:Layouts_Get(id) then return end
    editing = id
    L:Layouts_Apply(id)
end
function L:Layouts_StopEditing()
    if not editing then return end
    editing = nil
    L:Layouts_Update()
end
function L:Layouts_Editing() return editing end

function L:Layouts_Find(name)
    name = (name or ""):lower()
    for _, id in ipairs(L.db.layoutOrder or {}) do
        if L.db.layouts[id].name:lower() == name then return id end
    end
end

------------------------------------------------------------------------
-- New / copy / rename / delete
------------------------------------------------------------------------
local function UniqueName(base)
    local name, n = base, 2
    while L:Layouts_Find(name) do name = base .. " " .. n n = n + 1 end
    return name
end

-- new layout: starts as a copy of the one in use (so it's a sensible start)
function L:Layouts_New(name, fromId)
    L:Layouts_SyncOut()
    local src = L:Layouts_Get(fromId or L:Layouts_Loaded())
    local id = NewId()
    L.db.layouts[id] = { name = UniqueName(name or "New layout"), data = DeepCopy(src and src.data or Snapshot()),
                         ownIndicators = src and src.ownIndicators or nil }
    table.insert(L.db.layoutOrder, id)
    if src and src.ownIndicators and L.cdb.layoutIndicators[fromId or L:Layouts_Loaded()] then
        L.cdb.layoutIndicators[id] = DeepCopy(L.cdb.layoutIndicators[fromId or L:Layouts_Loaded()])
    end
    return id
end

function L:Layouts_Copy(id)
    local src = L:Layouts_Get(id)
    if not src then return end
    return L:Layouts_New(src.name .. " copy", id)
end

function L:Layouts_Rename(id, name)
    local lay = L:Layouts_Get(id)
    name = (name or ""):match("^%s*(.-)%s*$"):sub(1, 30)
    if not lay or name == "" then return false end
    local other = L:Layouts_Find(name)
    if other and other ~= id then return false, "There's already a layout called \"" .. name .. "\"." end
    lay.name = name
    return true
end

function L:Layouts_Delete(id)
    local db = L.db
    if not db.layouts[id] then return false end
    if #db.layoutOrder <= 1 then return false, "You need at least one layout." end
    db.layouts[id] = nil
    for i, v in ipairs(db.layoutOrder) do if v == id then table.remove(db.layoutOrder, i) break end end
    L.cdb.layoutIndicators[id] = nil
    local first = db.layoutOrder[1]
    for _, s in ipairs(L.LAYOUT_SLOTS) do
        if db.layoutAuto[s.key] == id then db.layoutAuto[s.key] = first end
    end
    if manual == id then manual = nil end
    if editing == id then editing = nil end
    if db.layoutLoaded == id then
        -- its settings are still in L.db: load what should show instead
        db.layoutLoaded = nil
        local want = L:Layouts_Wanted() or first
        L:RunAfterCombat("layoutSwitch", function()
            L:Layouts_LoadInto(want)
            L:Refresh(true)
            if L.Anchor_Update then L:Anchor_Update() end
            if L.AC_RefreshAll then L:AC_RefreshAll() end
            if L.Options_RefreshControls then L:Options_RefreshControls() end
        end)
    end
    return true
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local function Check() L:Debounce("layoutsCheck", 0.5, function() L:Layouts_Update() end) end
L:On("GROUP_ROSTER_UPDATE", Check)
L:On("PLAYER_ENTERING_WORLD", Check)
L:On("ZONE_CHANGED_NEW_AREA", Check)
L:On("PLAYER_LOGOUT", function()
    if L.db and L.db.layouts then
        -- a layout picked only to edit it: keep the edits, but log back in on the right one
        L:Layouts_SyncOut()
    end
end)

------------------------------------------------------------------------
-- Import: layouts inside a shared code are added (never replace yours).
-- sanitize(src, defaults) keeps only known keys with the right types.
------------------------------------------------------------------------
function L:Layouts_ImportList(list, order, sanitize)
    if type(list) ~= "table" then return 0 end
    local defs = {}
    for _, k in ipairs(L.LAYOUT_KEYS) do defs[k] = L.defaults[k] end
    local ids = {}
    if type(order) == "table" then for _, id in ipairs(order) do ids[#ids + 1] = id end end
    for id in pairs(list) do
        local dup
        for _, v in ipairs(ids) do if v == id then dup = true break end end
        if not dup then ids[#ids + 1] = id end
    end
    local added = 0
    for _, srcId in ipairs(ids) do
        local src = list[srcId]
        if added < 20 and type(src) == "table" and type(src.name) == "string" and type(src.data) == "table" then
            local id = NewId()
            local name = src.name:gsub("[%c|]", ""):sub(1, 30)
            if name == "" then name = "Imported" end
            L.db.layouts[id] = { name = UniqueName(name), data = sanitize(src.data, defs) }
            table.insert(L.db.layoutOrder, id)
            added = added + 1
        end
    end
    return added
end
