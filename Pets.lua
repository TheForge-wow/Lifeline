--[[
    Lifeline - Pet frames
    A row/column of smaller pet frames placed just past the party or raid
    frames, following the same orientation and growth direction. Uses the
    game's secure pet headers, so pets get the same click-casting, heals,
    dispel highlights and range fading as players.
]]

local _, L = ...

local partyPets, raidPets, petAnchor
local PET_COLOR = { 0.42, 0.72, 0.34 }   -- pets get one soft green, not their owner's class color
L.PET_COLOR = PET_COLOR

function L.IsPetUnit(unit)
    return type(unit) == "string" and unit:find("pet") ~= nil
end

local function NewPetHeader(name, isRaid)
    local h = CreateFrame("Frame", name, L.anchor, "SecureGroupPetHeaderTemplate")
    h.initButton = L.Headers_InitButtonMethod
    h.isRaid = isRaid
    h.isPet = true
    h:SetAttribute("template", "LifelineUnitButtonTemplate")
    h:SetAttribute("useOwnerUnit", false)
    h:SetAttribute("filterOnPet", true)
    h.llWidth, h.llHeight = 70, 26
    h:SetAttribute("initialConfigFunction", L:Headers_InitSnippet(h))
    table.insert(L.headers, h)
    return h
end

------------------------------------------------------------------------
-- Own movable frame (General > Pets > Where pets go), like Tank Frames
------------------------------------------------------------------------
local FLOW = {   -- orientation + growth for the pet frame's own layout
    DOWN  = { "VERTICAL",   "DOWN_RIGHT" },
    UP    = { "VERTICAL",   "UP_RIGHT" },
    RIGHT = { "HORIZONTAL", "DOWN_RIGHT" },
    LEFT  = { "HORIZONTAL", "DOWN_LEFT" },
}
local function CreatePetAnchor()
    local a = CreateFrame("Frame", "LifelinePetAnchor", UIParent)
    a:SetSize(150, 18)
    a:SetMovable(true)
    a:SetClampedToScreen(true)
    a:EnableMouse(false)
    a:RegisterForDrag("LeftButton")
    local handle = CreateFrame("Frame", nil, a)
    handle:SetAllPoints()
    L.Skin(handle, L.C.accentDim, L.C.accent)
    local t = L.Text(handle, 11, L.C.accent)
    t:SetPoint("CENTER")
    t:SetJustifyH("CENTER")
    t:SetText("Lifeline pets  -  drag")
    a.handle = handle
    a:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    a:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint(1)
        local pos = L.db.pets.position
        pos.point, pos.x, pos.y = point, x, y
    end)
    a.handle:Hide()
    petAnchor = a
end

-- place the "Lifeline pets" bar and show it while frames are unlocked
function L:Pets_UpdateMover()
    if not petAnchor or not L.db then return end
    if InCombatLockdown() then
        L:RunAfterCombat("petMover", function() L:Pets_UpdateMover() end)
        return
    end
    local db, pets = L.db, L.db.pets
    local pos = pets.position or {}
    petAnchor:ClearAllPoints()
    petAnchor:SetPoint(pos.point or "CENTER", UIParent, pos.point or "CENTER", pos.x or 0, pos.y or 0)
    petAnchor:SetScale(db.scale)
    local moving = pets.enabled and pets.detached and not db.locked
    petAnchor.handle:SetShown(moving and true or false)
    petAnchor:EnableMouse(moving and true or false)
end
-- locking / unlocking (L:SetLocked) only runs Anchor_Update, like the tank mover
hooksecurefunc(L, "Anchor_Update", function() L:Pets_UpdateMover() end)

local function Create()
    if partyPets or not L.anchor then return end
    CreatePetAnchor()
    partyPets = NewPetHeader("LifelinePartyPetHeader", false)
    partyPets:SetAttribute("showParty", true)
    raidPets = NewPetHeader("LifelineRaidPetHeader", true)
    raidPets:SetAttribute("showRaid", true)
    raidPets:SetAttribute("groupFilter", "1,2,3,4,5,6,7,8")
end

-- how many columns (vertical) / rows (horizontal) the player frames use right now
local function PlayerBlocks(isRaid)
    if not isRaid then return 1 end
    local raid = L:RaidCfg()
    if raid.groupBy == "GROUP" then
        local maxGroup = 1
        for i = 1, (GetNumGroupMembers() or 0) do
            local _, _, sub = GetRaidRosterInfo(i)
            if sub and sub > maxGroup then maxGroup = sub end
        end
        return maxGroup
    end
    local n = GetNumGroupMembers() or 0
    return math.max(1, math.min(raid.maxColumns or 8, math.ceil(n / math.max(1, raid.unitsPerColumn or 5))))
end

-- where the pet block starts, measured from the player block's starting corner
local function PetOffset(cfg, blocks, isRaid)
    local growth = cfg.growth or "DOWN_RIGHT"
    local right = growth:find("RIGHT$") ~= nil
    local down = growth:find("^DOWN") ~= nil
    local gap = (isRaid and cfg.groupSpacing or cfg.spacing) + 4
    if cfg.orientation == "HORIZONTAL" then
        local dy = blocks * (cfg.height + (isRaid and cfg.groupSpacing or cfg.spacing)) - (isRaid and cfg.groupSpacing or cfg.spacing) + gap
        return 0, down and -dy or dy
    else
        local dx = blocks * (cfg.width + (isRaid and cfg.groupSpacing or cfg.spacing)) - (isRaid and cfg.groupSpacing or cfg.spacing) + gap
        return right and dx or -dx, 0
    end
end
L.Pets_Offset = PetOffset

local function Place(h, cfg, isRaid)
    local pets = L.db.pets
    if pets.detached and petAnchor then
        -- own frame: start just below the mover (or above it when growing up)
        local f = FLOW[pets.flow] or FLOW.DOWN
        local side = f[2]:find("RIGHT$") and "LEFT" or "RIGHT"
        h:ClearAllPoints()
        if pets.flow == "UP" then
            h:SetPoint("BOTTOM" .. side, petAnchor, "TOP" .. side, 0, 2)
        else
            h:SetPoint("TOP" .. side, petAnchor, "BOTTOM" .. side, 0, -2)
        end
        return
    end
    local _, _, _, _, headerCorner, anchorCorner = L.GrowthInfo(cfg.orientation, cfg.growth or "DOWN_RIGHT", 0)
    local dx, dy = PetOffset(cfg, PlayerBlocks(isRaid), isRaid)
    h:ClearAllPoints()
    h:SetPoint(headerCorner, L.anchor, anchorCorner, dx, dy)
end

function L:Pets_ApplyLayout()
    if InCombatLockdown() then
        L:RunAfterCombat("pets", function() L:Pets_ApplyLayout() end)
        return
    end
    Create()
    if not partyPets then return end
    local db, pets = L.db, L.db.pets

    UnregisterAttributeDriver(partyPets, "state-visibility")
    UnregisterAttributeDriver(raidPets, "state-visibility")
    L:Pets_UpdateMover()
    if not pets.enabled then
        partyPets:Hide()
        raidPets:Hide()
        return
    end

    for _, entry in ipairs({ { partyPets, db.party, false }, { raidPets, L:RaidCfg(), true } }) do
        local h, cfg, isRaid = entry[1], entry[2], entry[3]
        -- same layout as the players, but at pet size
        local petCfg = {
            width = pets.width, height = pets.height, spacing = cfg.spacing,
            orientation = cfg.orientation, growth = cfg.growth,
            groupSpacing = cfg.groupSpacing,
        }
        local perLine, cols = 5, isRaid and 8 or 1
        if pets.detached then
            -- own frame: its own direction and how many per column/row
            local f = FLOW[pets.flow] or FLOW.DOWN
            petCfg.orientation, petCfg.growth = f[1], f[2]
            petCfg.groupSpacing = cfg.spacing
            perLine = math.max(1, math.min(10, pets.perLine or 5))
            cols = 8
        end
        L.Headers_SetCommon(h, petCfg, "INDEX")
        h:SetAttribute("unitsPerColumn", perLine)
        h:SetAttribute("maxColumns", cols)
        Place(h, cfg, isRaid)
    end
    partyPets:SetAttribute("showPlayer", db.showPlayerInParty)
    partyPets:SetAttribute("showSolo", db.showSolo)
    RegisterAttributeDriver(partyPets, "state-visibility",
        db.showSolo and "[group:raid] hide; show" or "[group:raid] hide; [group:party] show; hide")
    RegisterAttributeDriver(raidPets, "state-visibility", "[group:raid] show; hide")
end

-- the player block grows/shrinks as people join, so move the pets with it
L:On("GROUP_ROSTER_UPDATE", function()
    if L.db and L.db.pets and L.db.pets.enabled and partyPets then
        L:RunAfterCombat("petsPlace", function()
            Place(partyPets, L.db.party, false)
            Place(raidPets, L:RaidCfg(), true)
        end)
    end
end)

------------------------------------------------------------------------
-- Preview: a few fake pets next to the fake players
------------------------------------------------------------------------
local fakePets = {}
local PET_NAMES = { "Wolf", "Voidwalker", "Cat", "Imp", "Boar", "Felhunter", "Raptor", "Succubus" }

hooksecurefunc(L, "Preview_Refresh", function()
    local preview = L.previewFrame
    local mode = L.Preview_IsShown and L:Preview_IsShown()
    local pets = L.db.pets
    local count = 0
    if preview and mode and pets.enabled then
        local isRaid = mode ~= "party"
        -- the raid size being previewed (with "Separate layouts by raid size"
        -- the 40-player preview uses the 40-player layout, so must the pets)
        local n = ({ raid10 = 10, raid20 = 20, raid40 = 40 })[mode] or 20
        local cfg = isRaid and L:RaidCfg(n) or L.db.party
        count = isRaid and 4 or 2
        local blocks = isRaid and (({ raid10 = 2, raid20 = 4, raid40 = 8 })[mode] or 4) or 1
        if isRaid and cfg.groupBy ~= "GROUP" then
            blocks = math.max(1, math.min(cfg.maxColumns or 8, math.ceil(n / math.max(1, cfg.unitsPerColumn))))
        end
        local growth = cfg.growth or "DOWN_RIGHT"
        local right = growth:find("RIGHT$") ~= nil
        local down = growth:find("^DOWN") ~= nil
        local _, _, _, _, corner = L.GrowthInfo(cfg.orientation, growth, 0)
        local ox, oy = PetOffset(cfg, blocks, isRaid)
        for i = 1, count do
            local b = fakePets[i]
            if not b then
                b = L:CreateFakeButton(preview, { index = 100 + i, name = PET_NAMES[i],
                    r = PET_COLOR[1], g = PET_COLOR[2], b = PET_COLOR[3],
                    hp = ({ 100, 64, 100, 38 })[i], power = "FOCUS", pp = 70, isPet = true })
                fakePets[i] = b
            end
            b:SetParent(preview)
            b:SetSize(pets.width, pets.height)
            L:Button_ApplyStyle(b)
            local step = i - 1
            b:ClearAllPoints()
            if pets.detached and petAnchor then
                -- own frame: under its mover, its own direction
                local per = math.max(1, math.min(10, pets.perLine or 5))
                local line, pos = math.floor(step / per), step % per
                local sp = cfg.spacing
                local f = pets.flow or "DOWN"
                local x, y
                if f == "RIGHT" or f == "LEFT" then
                    x = pos * (pets.width + sp) * (f == "LEFT" and -1 or 1)
                    y = -(line * (pets.height + sp)) - 2
                else
                    x = line * (pets.width + sp)
                    y = (pos * (pets.height + sp) + 2) * (f == "UP" and 1 or -1)
                end
                local side = (f == "LEFT") and "RIGHT" or "LEFT"
                if f == "UP" then b:SetPoint("BOTTOM" .. side, petAnchor, "TOP" .. side, x, y)
                else b:SetPoint("TOP" .. side, petAnchor, "BOTTOM" .. side, x, y) end
            else
                local dx, dy = ox, oy
                if cfg.orientation == "HORIZONTAL" then dx = dx + step * (pets.width + cfg.spacing) * (right and 1 or -1)
                else dy = dy + step * (pets.height + cfg.spacing) * (down and -1 or 1) end
                b:SetPoint(corner, preview, corner, dx, dy)
            end
            b:Show()
            L:Button_UpdateAll(b)
        end
    end
    for i = count + 1, #fakePets do fakePets[i]:Hide() end
end)
