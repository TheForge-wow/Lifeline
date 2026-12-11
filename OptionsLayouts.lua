--[[
    Lifeline - Settings page: Layout > Layouts (Layouts.lua does the work)
]]

local _, L = ...
local C = L.C
local O = L.Opt
local Track, Note = O.Track, O.Note

local function BuildLayouts()
    local p = O.NewPage("Layouts")

    -- the list of layouts, rebuilt in place (dropdowns read it when opened)
    local layoutOpts = {}
    local function RefreshOpts()
        for i = #layoutOpts, 1, -1 do layoutOpts[i] = nil end
        for _, id in ipairs((L.db and L.db.layoutOrder) or {}) do
            layoutOpts[#layoutOpts + 1] = { value = id, text = L:Layouts_Name(id) }
        end
    end
    local function Editing() return L:Layouts_Editing() or L:Layouts_Loaded() end
    local function Changed()
        RefreshOpts()
        L:Options_RefreshControls()
        if L.Example_Refresh then L:Example_Refresh() end
    end

    -- left: the layouts ------------------------------------------------
    p:Head("Layouts", 1)
    Note(p, 1, "A layout is a full frame setup: position, scale, size, arrangement, groups shown and icon sizes. Colors, textures, status options and click-casting are shared. The layout you pick here shows while this window is open, so you can move and size it.")

    local pick = L.Dropdown(p, "Layout you're editing", layoutOpts,
        function() RefreshOpts() return Editing() end,
        function(v) L:Layouts_Edit(v) Changed() end, 260)
    p:Add(Track(pick), 1, 10)

    -- name: type a new one and press Enter to rename
    do
        local box = CreateFrame("Frame", nil, p)
        box:SetSize(260, 44)
        local lbl = L.Text(box, 12)
        lbl:SetPoint("TOPLEFT")
        lbl:SetText("Name (press Enter to rename)")
        local e = L.EditBox(box, 260, 22)
        e:SetPoint("BOTTOMLEFT")
        e:SetMaxLetters(30)
        e:SetScript("OnEnterPressed", function(s)
            local ok, why = L:Layouts_Rename(Editing(), s:GetText())
            if why then L:Print(why) end
            s:ClearFocus()
            Changed()
        end)
        e:SetScript("OnEscapePressed", function(s) s:ClearFocus() box.Refresh() end)
        box.Refresh = function() if not e:HasFocus() then e:SetText(L:Layouts_Name(Editing())) end end
        p:Add(Track(box), 1, 10)
    end

    do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(260, 24)
        local new = L.Button(row, "New", 80, 24, function()
            local id = L:Layouts_New("New layout", Editing())
            L:Layouts_Edit(id)
            Changed()
            L:Print("Made layout \"" .. L:Layouts_Name(id) .. "\" (a copy of the one you were editing). Rename it, then move and size it.")
        end, true)
        new:SetPoint("LEFT")
        local copy = L.Button(row, "Copy", 80, 24, function()
            local id = L:Layouts_Copy(Editing())
            if id then L:Layouts_Edit(id) Changed() end
        end)
        copy:SetPoint("LEFT", new, "RIGHT", 10, 0)
        local del
        local armed = false
        local function disarm()
            armed = false
            del.text:SetText("Delete")
            del.text:SetTextColor(C.text[1], C.text[2], C.text[3])
        end
        del = L.Button(row, "Delete", 80, 24, function()
            if #(L.db.layoutOrder or {}) <= 1 then L:Print("You need at least one layout.") return end
            if not armed then
                armed = true
                del.text:SetText("Sure?")
                del.text:SetTextColor(C.danger[1], C.danger[2], C.danger[3])
                C_Timer.After(3, disarm)
                return
            end
            disarm()
            local name = L:Layouts_Name(Editing())
            local ok, why = L:Layouts_Delete(Editing())
            if ok then L:Print("Deleted layout \"" .. name .. "\".") elseif why then L:Print(why) end
            Changed()
        end)
        del:SetPoint("LEFT", copy, "RIGHT", 10, 0)
        p:Add(row, 1, 14)
    end

    local own = L.Check(p, "This layout has its own buff indicators",
        function() local lay = L:Layouts_Get(Editing()) return lay and lay.ownIndicators and true or false end,
        function(v) L:Layouts_SetOwnIndicators(Editing(), v) Changed() end,
        "Off: this layout uses your character's buff indicators. On: it keeps its own list (it starts as a copy), so it can show different buffs, like no Divine Spirit reminders in raids. Set them up on Auras > Buff Indicators while this layout is picked here.")
    own:SetWidth(270)
    p:Add(Track(own), 1, 12)

    p:Head("Raid groups shown", 1)
    do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(260, 26)
        local btns = {}
        local function shown() return L.db.groupsShown end
        for i = 1, 8 do
            local b = L.Button(row, tostring(i), 28, 24, function()
                local g = shown()
                local n = 0
                for k = 1, 8 do if g[k] ~= false then n = n + 1 end end
                if g[i] ~= false and n <= 1 then L:Print("At least one group has to show.") return end
                g[i] = (g[i] == false)
                L:Refresh(true)
            end)
            b:SetPoint("LEFT", (i - 1) * 32, 0)
            btns[i] = b
        end
        row.Refresh = function()
            local g = shown() or {}
            for i, b in ipairs(btns) do
                local on = g[i] ~= false
                local c = on and C.accent or C.muted
                b.text:SetTextColor(c[1], c[2], c[3])
                local bc = on and C.accent or C.border
                L.SetBorderColor(b, bc[1], bc[2], bc[3])
            end
        end
        p:Add(Track(row), 1, 6)
        Note(p, 1, "Untick groups you don't want to see, like the bench in groups 6-8. Party frames always show everyone.")
    end

    -- right: switching -------------------------------------------------
    p:Head("Switch automatically", 2)
    local auto = L.Check(p, "Switch layouts by group type",
        function() return L.db.layoutAuto and L.db.layoutAuto.enabled end,
        function(v) L.db.layoutAuto.enabled = v L:Layouts_Update() Changed() end,
        "Lifeline picks the layout below for your group. If you join a group in combat, it switches as soon as combat ends.")
    auto:SetWidth(270)
    p:Add(Track(auto), 2, 8)
    for _, s in ipairs(L.LAYOUT_SLOTS) do
        local dd = L.Dropdown(p, s.text, layoutOpts,
            function() RefreshOpts() return L.db.layoutAuto[s.key] end,
            function(v) L.db.layoutAuto[s.key] = v L:Layouts_Update() Changed() end, 260)
        local old = dd.Refresh
        dd.Refresh = function() old() dd:SetAlpha(L.db.layoutAuto.enabled and 1 or 0.4) end
        p:Add(Track(dd), 2, 6)
    end
    Note(p, 2, "Switch by hand with /ll layout <name> (it stays until your group type changes).")
end

O.PAGE_BUILDERS["Layouts"] = BuildLayouts
