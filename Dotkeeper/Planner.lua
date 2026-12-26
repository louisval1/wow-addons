--[[ Dotkeeper - planner. Pure Lua, no game calls, so it can be tested outside the game.

  The game does not let a key read a clock in combat. What the game does enforce is that
  every cast takes at least its global cooldown or cast time, and that a skill with a real
  cooldown can't go off sooner. A /castsequence only moves on after a cast succeeds, so a
  fixed order of casts has a guaranteed minimum duration, however fast the key is pressed.

  Plan() writes an order in which each skill's built-in cooldown must have passed before
  its turn comes round again, including from the end of the order back to its start.

  A skill: { name, cd = built-in cooldown, base = real cooldown, cast = cast time, gcd,
    channel = seconds it channels after it lands, finisher = true if it needs combo points }
  All times are in seconds. Skills are in priority order. No cooldown at all = filler.
]]

local _, DK = ...
DK = DK or {}

local Planner = {}
DK.Planner = Planner

Planner.MAX_STEPS = 60
Planner.MAX_TEXT = 700   -- room left in the macro for the other lines
Planner.MAX_PAD = 12     -- fillers that may be added to make the order loop
Planner.MAX_HOLD = 12    -- longest wait on a real cooldown when there is nothing else to cast
Planner.BUILDERS = 5     -- other casts before a finisher, to build combo points
local EPS = 0.001

function Planner.Cooldown(skill)
    return math.max(skill.cd or 0, skill.base or 0)
end

function Planner.IsFiller(skill)
    return Planner.Cooldown(skill) <= 0
end

local function Length(skill)
    return math.max(skill.gcd or 1.5, (skill.cast or 0) + (skill.channel or 0))
end

--[[ A clock runs from the start of the fight; a window runs from one cast of a skill. Both hold
  { t = earliest start of the next cast, last = {[skill index] = when it last landed} }.
  A window knows only the casts inside it. If the player stalls before it opens (out of range,
  out of mana), cooldowns from before may already be over, so they can't be counted on. ]]
local function Step(clock, skills, i)
    local s, start = skills[i], clock.t
    if clock.last[i] then start = math.max(start, clock.last[i] + (s.base or 0)) end
    local waited, landed = start - clock.t, start + (s.cast or 0)
    clock.last[i] = landed
    clock.t = start + Length(s)
    return landed, waited
end

local function Window(skills, i)
    return { t = Length(skills[i]) - (skills[i].cast or 0), last = { [i] = 0 } }
end

-- Shortest possible time between the cast that opened skill i's window and casting it now
local function Gap(window, skills, i)
    return math.max(window.t, skills[i].base or 0) + (skills[i].cast or 0)
end

-- What to cast next: the highest skill that is ready, else a filler, else wait on a real cooldown
local function Pick(skills, clock, windows, state)
    local held, holdUntil
    for i, s in ipairs(skills) do
        if not Planner.IsFiller(s) and (not s.finisher or state.built >= Planner.BUILDERS) then
            local free = clock.last[i] and clock.last[i] + (s.base or 0) or 0
            if not windows[i] or Gap(windows[i], skills, i) >= (s.cd or 0) - EPS then
                if free <= clock.t + EPS then return i end
                if not held or free < holdUntil then held, holdUntil = i, free end
            end
        end
    end
    local fillers = state.fillers
    if #fillers > 0 then
        state.turn = state.turn % #fillers + 1
        return fillers[state.turn]
    end
    if held and holdUntil - clock.t <= Planner.MAX_HOLD then return held end
end

-- Shortest gap for each skill that is cast, over every pair of casts including last to first
local function Gaps(skills, steps)
    local gaps, n = {}, #steps
    for from = 1, n do
        local i, at = steps[from], from
        local window = Window(skills, i)
        repeat
            at = at % n + 1
            local gap = steps[at] == i and Gap(window, skills, i)
            if gap then gaps[i] = math.min(gaps[i] or gap, gap) else Step(window, skills, steps[at]) end
        until gap
    end
    return gaps
end

-- Length of one loop once it is running, and its longest wait on a real cooldown
local function Play(skills, steps)
    local clock, before, wait = { t = 0, last = {} }, 0, 0
    for _ = 1, 3 do
        before, wait = clock.t, 0
        for _, i in ipairs(steps) do
            local _, waited = Step(clock, skills, i)
            wait = math.max(wait, waited)
        end
    end
    return clock.t - before, wait
end

-- When each step starts and lands within one running loop, for drawing the order
local function Times(skills, steps)
    local clock, starts = { t = 0, last = {} }, {}
    for loop = 1, 3 do
        local from = clock.t
        for n, i in ipairs(steps) do
            local landed = Step(clock, skills, i)
            if loop == 3 then starts[n] = landed - (skills[i].cast or 0) - from end
        end
    end
    return starts
end

-- The gaps, if every built-in cooldown is kept
local function CleanGaps(skills, steps)
    local gaps = Gaps(skills, steps)
    for i, gap in pairs(gaps) do
        if gap < (skills[i].cd or 0) - EPS then return nil end
    end
    return gaps
end

-- How much of the fight each skill is kept busy, the higher ones counting for more
local function Score(skills, steps)
    local time, wait = Play(skills, steps)
    if wait > Planner.MAX_HOLD then return nil end
    local count, score = {}, 0
    for _, i in ipairs(steps) do count[i] = (count[i] or 0) + 1 end
    for i, n in pairs(count) do
        local s = skills[i]
        local busy = Planner.IsFiller(s) and 0.01 or math.min(1, n * Planner.Cooldown(s) / time)
        score = score + busy / i
    end
    return score, time
end

local function TextLength(skills, steps)
    local length = 0
    for _, i in ipairs(steps) do length = length + #skills[i].name + 2 end
    return length
end

--[[ Returns a plan { steps = {skill index, ...}, time = shortest loop in seconds,
     starts = {start of each step in seconds, ...},
     gap = {[skill index] = shortest time between two casts}, missing = {skill index, ...} }
     or nil and the reason: "empty", "filler" (nothing to cast while waiting) or "long". ]]
function Planner.Plan(skills)
    if #skills == 0 then return nil, "empty" end
    local state = { fillers = {}, turn = 0, built = 0 }
    for i, s in ipairs(skills) do
        -- a filler that takes no time, such as Heroic Strike, can't fill any
        if Planner.IsFiller(s) and not s.finisher and Length(s) > 0 then state.fillers[#state.fillers + 1] = i end
    end

    local clock, windows, steps = { t = 0, last = {} }, {}, {}
    local text, best, stuck = 0, nil, false
    while #steps < Planner.MAX_STEPS do
        local i = Pick(skills, clock, windows, state)
        if not i then stuck = true break end
        text = text + #skills[i].name + 2
        if text > Planner.MAX_TEXT then break end
        steps[#steps + 1] = i
        state.built = skills[i].finisher and 0 or state.built + 1
        Step(clock, skills, i)
        for k, window in pairs(windows) do
            if k ~= i then Step(window, skills, i) end
        end
        windows[i] = Window(skills, i)

        -- would the order loop from here? If not, a few fillers at the end may be enough
        local try = {}
        for n, step in ipairs(steps) do try[n] = step end
        for pad = 0, #state.fillers > 0 and Planner.MAX_PAD or 0 do
            if pad > 0 then try[#try + 1] = state.fillers[(state.turn + pad - 1) % #state.fillers + 1] end
            local gaps = CleanGaps(skills, try)
            if gaps then
                local score, time = Score(skills, try)
                if score and #try <= Planner.MAX_STEPS and TextLength(skills, try) <= Planner.MAX_TEXT
                    and (not best or score > best.score + 0.002) then
                    best = { score = score, steps = try, time = time, gap = gaps }
                end
                break
            end
        end
    end
    if not best then return nil, stuck and "filler" or "long" end

    local plan = { steps = best.steps, time = best.time, gap = best.gap, missing = {},
        starts = Times(skills, best.steps) }
    for i in ipairs(skills) do
        if not plan.gap[i] then plan.missing[#plan.missing + 1] = i end
    end
    return plan
end

return Planner
