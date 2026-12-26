--[[ Dotkeeper - the How to use page, opened by the info button.
  Each topic is a title and a list of parts: a string is a paragraph, { "x" } is a small heading,
  { "x", "y" } is a term with its explanation. ]]

local _, DK = ...

local W = DK.W
local C = W.COLORS

local TOPICS = {
    { "Quick start", {
        "Dotkeeper puts your rotation on one key. It knows how long your DoTs last and won't cast them again on the same enemy before they have run their full length.",
        { "1. Get some skills", "On your rotation's page, click Starter rotations and pick your spec. Or click Add skill to choose your own." },
        { "2. Check the seconds", "Each skill shows a built-in cooldown. For a DoT it should be how long the DoT lasts, such as 15 for Serpent Sting." },
        { "3. Choose a key", "Click Choose a key, then press the key you want." },
        { "4. Fight", "Target an enemy and tap the key. Every press tries one cast, so keep tapping." },
    } },
    { "Skills and cooldowns", {
        "The list runs from most to least important. When several skills are ready, the higher one goes first. The arrows move a skill up or down.",
        { "Built-in cooldown", "The seconds a skill must wait before your key casts it again. It is filled in from the tooltip when the tooltip gives a length." },
        { "Fillers", "A skill set to 0 seconds. It is cast while the others wait. Most rotations need one, such as Shadow Bolt or Sinister Strike. If you have more than one, they take turns." },
        { "Real cooldowns", "These are always respected. Arcane Shot can stay at 0 seconds, because the game already gives it 6." },
        { "Finishing moves", "They wait until five other casts have built combo points." },
        { "Ways to cast", "The button next to the seconds sets how a skill is used." },
        { "In rotation", DK.MODE_HELP.loop },
        { "Once per target", DK.MODE_HELP.once .. " It is not renewed if it runs out during a long fight." },
        { "Whenever ready", DK.MODE_HELP.any },
    } },
    { "Cast order", {
        "The strip under your skills shows the order your key works through. When it reaches the end, it starts again.",
        "The coloured bars show how long each DoT runs. The next cast of a DoT never starts before its bar ends.",
        { "Why an order?", "The game doesn't let a key look at a clock during a fight. Every cast takes time, though, so Dotkeeper plans an order that can't be finished before your cooldowns have passed. It only moves on when a skill really casts, so tapping faster never brings a DoT back early." },
        { "When it starts over", "On a new target, when combat ends, and when you use Start over." },
        { "If it stops", "The next skill can't be cast right now. You may be out of range, out of mana or moving. The Moving modifier gets you past it." },
    } },
    { "Hold Alt, Ctrl or Shift", {
        "Hold one of these together with your key to change what it does. Set them under Keys and options.",
        { "Skip DoTs (Alt)", "Casts everything except the skills you gave a longer cooldown than their own. Use it when an enemy is about to die, or when you go back to one that still has your DoTs." },
        { "Moving (Ctrl)", "Tries your instant skills in turn, without DoTs. Nothing can hold it up." },
        { "Start over (off at first)", "Goes back to the top of the order. Press it once when a DoT was resisted, then let go." },
        "While a modifier is on, Dotkeeper takes over that combination too. With the key 1 and Skip DoTs on Alt, it also uses Alt-1.",
    } },
    { "Bar and warnings", {
        "The bar shows the next skill, then a countdown for every skill with a built-in cooldown. It remembers the enemies you fought in the last minute and a half, so you can see whether one still has your DoTs.",
        { "Resist warning", "When a DoT doesn't land, its icon turns red and flashes for a few seconds. The key does not react by itself: the DoT waits for its next turn unless you use Start over." },
        { "How sure is it?", "In a fight the game hides which debuffs are on an enemy, so Dotkeeper counts yours and watches for misses. It can be wrong now and then, for example in a group." },
        "Drag the bar to move it. You can lock, resize or hide it under Keys and options.",
    } },
    { "Stances and forms", {
        "Warriors, druids, rogues and priests see a tab for each stance or form. A tab has its own list, which your key uses while you are in that form.",
        "A form without a list uses General. For a rogue, put your opener in Stealth and everything else in General.",
        "Each list keeps its own place in its order. If two lists share a DoT, switching form can cast it early.",
    } },
    { "Trinkets and items", {
        "Add skill shows the trinkets you are wearing at the top. The key uses the slot, so a new trinket works right away.",
        "Drag potions and other items from your bags onto the list. They are used in combat whenever they are ready, whether you need them or not, so think twice about expensive ones.",
    } },
    { "More rotations", {
        "Click New rotation in the side menu for a second key, such as one for groups of enemies. Click its name at the top of the page to rename it. Up to seven are saved for each character.",
        "Starter rotations fill the page you are on if it is empty, and otherwise make a new one. They cover damage and tank specs. Healing needs you to choose who to heal, so there are none for healers.",
    } },
    { "What it can't do", {
        { "Remember enemies for the key", "Going back to an enemy starts the order over, so it gets your DoTs again. Hold Skip DoTs to avoid that." },
        { "See your casts speed up", "The order is planned with your cast times from before the fight. An effect that makes you cast faster, or a channel you cut short by moving, can bring a DoT back early." },
        { "React", "It can't look at health, mana, procs or debuffs. Put reactive skills such as Overpower on Whenever ready." },
        { "Change in combat", "Changes you make during a fight start when it ends." },
    } },
    { "Commands and rules", {
        { "/dot", "Opens and closes this window." },
        { "/dot bar", "Shows or hides the bar." },
        { "/dot check", "Prints the shortest real time between two casts of each skill on one enemy. Use it to see your cooldowns being kept." },
        { "/dot macro", "Prints the macro behind your key." },
        { "/dot guide", "Opens this guide." },
        { "Blizzard's rules", "Each press runs the game's own macro commands once, and nothing is cast without a press. Blizzard has not said anything about this addon. Never use a program, mouse or keyboard that repeats the key for you, because that can get you banned." },
    } },
}

local LEFT, GAP = 178, 24
local f
local topic, offset = 1, 0

local function Show()
    local width = DK.INNER - LEFT - GAP - 14
    local y, n = 0, 0
    local function Line(text, size, color, bold, space)
        n = n + 1
        local t = f.lines[n]
        if not t then t = f.body:CreateFontString(nil, "OVERLAY"); f.lines[n] = t end
        W.SetFont(t, size, bold)
        t:SetTextColor(unpack(color))
        t:SetJustifyH("LEFT")
        t:SetSpacing(4)
        t:SetWidth(width)
        t:SetText(text)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 0, -y)
        t:Show()
        y = y + math.ceil(t:GetStringHeight()) + space
    end
    Line(TOPICS[topic][1], 18, C.text, true, 14)
    for _, part in ipairs(TOPICS[topic][2]) do
        if type(part) == "string" then
            Line(part, 13, C.text, false, 14)
        else
            Line(part[1], 13, C.accent, true, 3)
            Line(part[2], 13, C.text, false, 14)
        end
    end
    for i = n + 1, #f.lines do f.lines[i]:Hide() end
    f.body:SetSize(width, y)
    local room = f.view:GetHeight()
    local max = math.max(0, math.ceil((y - room) / 20))
    offset = math.max(0, math.min(offset, max))
    f.scroll:Set(offset, math.floor(room / 20), max + math.floor(room / 20))
    f.view:SetVerticalScroll(offset * 20)
    for i, b in ipairs(f.topics) do
        b.kind = i == topic and "plain" or "quiet"
        b:Paint()
    end
end

local function Create(frame)
    f = frame
    f.lines, f.topics = {}, {}
    for i, item in ipairs(TOPICS) do
        local b = W.Button(f, item[1], LEFT, "quiet", function() topic, offset = i, 0; Show() end)
        b:SetPoint("TOPLEFT", -8, -(i - 1) * 34)
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", 10, 0)
        f.topics[i] = b
    end
    local height = DK.PAGE_HEIGHT - 20
    f.view = CreateFrame("ScrollFrame", nil, f)
    f.view:SetPoint("TOPLEFT", LEFT + GAP - 8, -4)
    f.view:SetSize(DK.INNER - LEFT - GAP + 2, height)
    f.body = CreateFrame("Frame", nil, f.view)
    f.body:SetSize(10, 10)
    f.view:SetScrollChild(f.body)
    f.view:EnableMouseWheel(true)
    f.view:SetScript("OnMouseWheel", function(_, delta) offset = offset - delta * 2; Show() end)
    f.scroll = W.ScrollBar(f, height, function(to) offset = to; Show() end)
    f.scroll:SetPoint("TOPRIGHT", 13, -4)
end

DK.pages.guide = { title = "How to use", create = Create, refresh = Show }
DK.GUIDE_TOPICS = TOPICS
function DK.ShowTopic(i) topic, offset = i, 0; DK.ShowPage("guide") end
