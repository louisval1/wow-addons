-- Pocket Murloc: status book pages for the diary, the colour collection and help.
local ADDON, ns = ...
local Sim, Art = ns.Sim, ns.Art
local Sc = ns.Screens

---------------------------------------------------------------- diary
-- Codex's open scrapbook, newest entries first: four on each page. Click a
-- page to leaf back (right) or forward (left).
local PER_PAGE = 4
local function paintDiary(ov, p)
    ov.custom = ov.custom or {}
    local f = ov.custom.diary
    local ow, oh = ov:GetWidth(), ov:GetHeight()
    if not f then
        f = CreateFrame("Frame", nil, ov)
        f:SetAllPoints(ov)
        local h = oh - 40
        local w = math.min(ow - 8, h * 4 / 3)
        h = w * 3 / 4
        f.book = f:CreateTexture(nil, "ARTWORK")
        Art.Diary(f.book)
        f.book:SetSize(w, h)
        f.book:SetPoint("TOP", f, "TOP", 0, -34)
        f.lines = {}
        for side = 1, 2 do
            local x0 = (side == 1) and 0.09 or 0.55
            for i = 1, PER_PAGE do
                local d = Sc.Text(f, 8, "OVERLAY", 0.5, 0.33, 0.16)
                d:SetFont(STANDARD_TEXT_FONT, 8, "")
                d:SetShadowOffset(0, 0)
                d:SetPoint("TOPLEFT", f.book, "TOPLEFT", w * x0, -h * 0.1 - (i - 1) * h * 0.205)
                d:SetJustifyH("LEFT")
                local t = Sc.Text(f, 9, "OVERLAY", 0.24, 0.16, 0.08)
                t:SetFont(STANDARD_TEXT_FONT, 9, "")
                t:SetShadowOffset(0, 0)
                t:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -1)
                t:SetWidth(w * 0.37)
                t:SetJustifyH("LEFT")
                t:SetWordWrap(true)
                f.lines[#f.lines + 1] = {d, t}
            end
            local b = CreateFrame("Button", nil, f)
            b:SetSize(w / 2, h)
            b:SetPoint(side == 1 and "TOPLEFT" or "TOPRIGHT", f.book, side == 1 and "TOPLEFT" or "TOPRIGHT")
            b:SetScript("OnClick", function()
                local n = #(ns.db.pet.diary or {})
                local o = (ov.diaryOff or 0) + (side == 2 and 2 * PER_PAGE or -2 * PER_PAGE)
                if o >= 0 and o < n then ov.diaryOff = o; Sc.PaintStatus() end
            end)
        end
        f.foot = Sc.Text(f, 10, "OVERLAY", 0.75, 0.8, 0.9)
        f.foot:SetPoint("TOP", f.book, "BOTTOM", 0, -1)
        ov.custom.diary = f
    end
    f:Show()
    local list = p.diary or {}
    local off = ov.diaryOff or 0
    for i, pair in ipairs(f.lines) do
        local e = list[#list - off - (i - 1)]
        if e then
            pair[1]:SetText(date("%b %d", e.t) .. "  -  " .. ns.FormatAge(e.age))
            pair[2]:SetText(e.text)
        else
            pair[1]:SetText(i == 1 and off == 0 and "Nothing yet" or "")
            pair[2]:SetText(i == 1 and off == 0 and "The diary fills itself in as your murloc grows." or "")
        end
    end
    local pages = math.max(1, math.ceil(#list / (2 * PER_PAGE)))
    f.foot:SetText(#list > 2 * PER_PAGE and ("Pages " .. (off / (2 * PER_PAGE) + 1) .. " of " .. pages .. " (click a page to turn)") or "")
end
Sc.PAINTERS.Diary = paintDiary

---------------------------------------------------------------- collection
-- Every adult form in every colour: 6 rows of 11. A full row (one form in
-- every colour) or a full column (one colour in every form) pays shells.
local CELL = 21
local function paintCollection(ov)
    ov.custom = ov.custom or {}
    local f = ov.custom.collection
    local ow = ov:GetWidth()
    local cols, rows = Sim.VARIANT_ORDER, Sim.FORM_ORDER
    local x0 = ow - 14 - #cols * CELL
    if not f then
        f = CreateFrame("Frame", nil, ov)
        f:SetAllPoints(ov)
        f.cells, f.names, f.heads = {}, {}, {}
        for c, key in ipairs(cols) do
            local d = f:CreateTexture(nil, "ARTWORK")
            d:SetSize(12, 12)
            d:SetPoint("CENTER", f, "TOPLEFT", x0 + (c - 0.5) * CELL, -42)
            Art.Fx(d, "dot")
            local tint = Sim.VARIANTS[key].tint or {0.45, 0.85, 0.6}
            d:SetVertexColor(tint[1], tint[2], tint[3], 1)
            f.heads[c] = d
        end
        for r, form in ipairs(rows) do
            local n = Sc.Text(f, 9, "OVERLAY", 0.8, 0.85, 0.95)
            n:SetPoint("RIGHT", f, "TOPLEFT", x0 - 4, -60 - (r - 1) * (CELL + 4))
            f.names[r] = n
            f.cells[r] = {}
            for c in ipairs(cols) do
                local base = f:CreateTexture(nil, "ARTWORK", nil, 1)
                base:SetSize(CELL + 4, CELL + 4)
                base:SetPoint("CENTER", f, "TOPLEFT", x0 + (c - 0.5) * CELL, -60 - (r - 1) * (CELL + 4))
                local skin = f:CreateTexture(nil, "ARTWORK", nil, 2)
                skin:SetAllPoints(base)
                f.cells[r][c] = {base, skin}
            end
        end
        f.foot = Sc.Text(f, 10, "OVERLAY", 0.75, 0.8, 0.9)
        f.foot:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
        ov.custom.collection = f
    end
    f:Show()
    local db, got = ns.db, 0
    for r, form in ipairs(rows) do
        local n = 0
        for c, key in ipairs(cols) do
            local base, skin = f.cells[r][c][1], f.cells[r][c][2]
            local have = db.collection[form .. ":" .. key]
            Art.Pet(base, form, "idle")
            local tint = form ~= "secret" and Sim.Tint(key)
            if have then
                n, got = n + 1, got + 1
                base:SetVertexColor(1, 1, 1, 1)
                if tint then Art.PetSkin(skin, form, "idle"); skin:SetVertexColor(tint[1], tint[2], tint[3], 1); skin:Show()
                else skin:Hide() end
            else
                base:SetVertexColor(0.05, 0.07, 0.12, 0.8)
                skin:Hide()
            end
        end
        local seen = (db.album[form] or 0) > 0
        f.names[r]:SetText((seen and Sim.FORMS[form].name or "???") .. " " .. n)
    end
    f.foot:SetText("Raised " .. got .. " of " .. (#rows * #cols) .. ". A full row or column pays 50 shells.")
end
Sc.PAINTERS.Collection = paintCollection

-- Records an adult in the collection and pays for full rows and columns.
ns.On("EVOLVE", function(p, from, to)
    if to ~= "adult" or not ns.db then return end
    local db = ns.db
    local key = p.form .. ":" .. (p.variant or "reef")
    if db.collection[key] then return end
    db.collection[key] = true
    local rowFull, colFull = true, true
    for _, v in ipairs(Sim.VARIANT_ORDER) do if not db.collection[p.form .. ":" .. v] then rowFull = false end end
    for _, fm in ipairs(Sim.FORM_ORDER) do if not db.collection[fm .. ":" .. (p.variant or "reef")] then colFull = false end end
    if rowFull then ns.AddShells(50); ns.Print("Collection: every colour of " .. Sim.FORMS[p.form].name .. "! +50 shells") end
    if colFull then ns.AddShells(50); ns.Print("Collection: every form in " .. Sim.Variant(p).name .. "! +50 shells") end
end)

---------------------------------------------------------------- help
local TIPS = {
    {"Keep the hearts up", "Meals fill hunger, snacks fill happy (but add weight)."},
    {"Answer calls quickly", "A call ignored for 10 minutes is a care mistake."},
    {"Clean the mess", "Poop left lying around makes it sick."},
    {"Lights off at nap time", "It sleeps on its own; turn the lights off."},
    {"Scold only fake calls", "Calling for nothing, or refusing food? Scold it."},
    {"Care shapes the adult", "Few mistakes and good discipline: a Tidecaller."},
    {"Bond grows with care", "Friends wave hello, best friends bring hearts."},
    {"Find its favourite food", "Each murloc loves one food and hates another."},
    {"Real fish from your bags", "Drop a raw fish on the device to feed it."},
    {"Weekly quests and treasure", "New quests and a treasure map every Monday."},
    {"Pair up for colours", "Two different colours can lay a special egg."},
    {"Away from the game", "Time runs at a quarter speed, and it never dies."},
}
Sc.BUILDERS.Help = function()
    local rows = {}
    for _, t in ipairs(TIPS) do
        rows[#rows + 1] = {label = t[1], sub = t[2], icon = function(x) Art.Icon(x, "help") end, pick = function() end}
    end
    return rows
end
