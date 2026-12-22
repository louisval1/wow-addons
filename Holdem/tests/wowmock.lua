bit = require("bit")
local T = 0
function GetTime() return T end
function time() return os.time() end
function debugprofilestop() return os.clock()*1000 end
SOUNDS_PLAYED = {}
function PlaySoundFile(p) SOUNDS_PLAYED[#SOUNDS_PLAYED+1] = p:match("([%w_]+)%.ogg$") return true end
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers+1] = {t=T+s, fn=fn} end }
function advance(dt) T = T + dt
  local due = {}
  for i=#timers,1,-1 do if timers[i].t <= T then table.insert(due, table.remove(timers,i)) end end
  table.sort(due, function(a,b) return a.t<b.t end)
  for _, t in ipairs(due) do t.fn() end
  for _, f in ipairs(allFrames or {}) do local u = f._scripts.OnUpdate; if u and f._shown then u(f, dt) end end
end
sent = {}
C_ChatInfo = { SendAddonMessage = function(p, text, ch, target) sent[#sent+1] = {text=text, ch=ch, target=target} return 0 end,
  RegisterAddonMessagePrefix = function() return true end }
function UnitName(u) if u == "party1" then return "Bob" end return "Alice" end
function IsInRaid() return false end
function IsInGroup() return true end
function IsInInstance() return false end
function UnitInParty(n) return n == "Bob" or n == "Alice" end
function UnitInRaid() return nil end
function Ambiguate(n) return n end
STANDARD_TEXT_FONT = "font"
UIParent = {}
UISpecialFrames = {}
tinsert = table.insert
BackdropTemplateMixin = {}
SOUNDKIT = { IG_PLAYER_INVITE = 1 }
function PlaySound() end
SlashCmdList = {}
function geterrorhandler() return function(e) error(e) end end
GameFontHighlightSmall = {}
local frames = {}
local function newObj(kind)
  local o = { _shown = true, _scripts = {}, _text = "" , _kind = kind}
  return setmetatable(o, { __index = function(t, k)
    local f
    if k == "Show" then f = function(self) self._shown = true end
    elseif k == "Hide" then f = function(self) self._shown = false end
    elseif k == "SetShown" then f = function(self, v) self._shown = not not v end
    elseif k == "IsShown" then f = function(self) return self._shown end
    elseif k == "SetScript" then f = function(self, n, fn) self._scripts[n] = fn end
    elseif k == "GetScript" then f = function(self, n) return self._scripts[n] end
    elseif k == "Click" then f = function(self, b) local s = self._scripts.OnClick if s then s(self, b or "LeftButton") end end
    elseif k == "SetText" then f = function(self, v) self._text = v end
    elseif k == "GetText" then f = function(self) return self._text end
    elseif k == "GetFrameLevel" then f = function() return 1 end
    elseif k == "GetPoint" then f = function() return "CENTER", nil, "CENTER", 0, 0 end
    elseif k:match("^Create") and k ~= "CreateFontString" and k ~= "CreateTexture" then f = function() return newObj() end
    elseif k == "CreateFontString" or k == "CreateTexture" then f = function() return newObj() end
    else f = function() end end
    rawset(t, k, f); return f
  end })
end
function CreateFrame(kind, name, parent, template)
  local o = newObj(kind)
  frames[#frames+1] = o
  if name then _G[name] = o end
  return o
end
allFrames = frames
function UnitExists(u) return u == "player" or u == "party1" end
function UnitFactionGroup() return "Horde" end
function SetPortraitTexture() end
SOUNDKIT.IG_BACKPACK_OPEN = 2

-- the addon's version, as the game reads it from the TOC
C_AddOns = C_AddOns or {}
function C_AddOns.GetAddOnMetadata(_, key) if key == "Version" then return "9.9.9" end end
GetAddOnMetadata = C_AddOns.GetAddOnMetadata
