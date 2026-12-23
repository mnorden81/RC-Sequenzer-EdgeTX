-- Rauchtest des Werkzeugs SCRIPTS/TOOLS/Sequenzer.lua mit nachgebauter EdgeTX-API
local fails, count = 0, 0
local function check(name, cond, info)
  count = count + 1
  if not cond then fails = fails + 1; print("FEHLER Werkzeug: " .. name .. (info and (" (" .. tostring(info) .. ")") or "")) end
end

local now, vals, pushed, texts = 0, {}, {}, {}
LCD_W, LCD_H = 480, 272
SMLSIZE, BOLD, RIGHT, MIDSIZE = 0x300, 0x100, 0x4, 0x400  -- Werte wie EdgeTX Farbsender
EVT_VIRTUAL_EXIT, EVT_VIRTUAL_ENTER, EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV = 1, 2, 3, 4
EVT_VIRTUAL_NEXT_PAGE, EVT_VIRTUAL_PREV_PAGE, EVT_TOUCH_TAP = 5, 6, 7
lcd = {
  RGB = function(r, g, b) return 0x10000 end,
  clear = function() texts = {} end,
  drawText = function(x, y, s, f) texts[#texts + 1] = tostring(s); DRAWN[#DRAWN + 1] = {x = x, y = y, f = (f or 0) & 0xF00, s = tostring(s)} end,
  drawFilledRectangle = function() end,
}
model = {getInfo = function() return {name = "Testschiff"} end}
getTime = function() return now end
getValue = function(s) return vals[s] or 0 end
crossfireTelemetryPush = function(cmd, p)
  if cmd == nil then return true end
  pushed[#pushed + 1] = p; return true
end
playFile, playTone, playHaptic = function() end, function() end, function() end
loadScript = function(path)
  return loadfile("." .. path)
end
DRAWN = {}
-- Zeilenhoehe der Schriften am 480x272-Sender (STD 16 px, BOLD 16 px, XS 13 px, L 24 px)
local FONT_H = {[0x000] = 19, [0x100] = 19, [0x300] = 16, [0x400] = 28}
local function checkLayout(name)
  local bad
  for _, d in ipairs(DRAWN) do
    if d.f ~= 0 and d.f ~= 0x100 and d.f ~= 0x300 then bad = "Schrift " .. d.f .. " bei '" .. d.s .. "'" end
  end
  check(name .. ": nur STD/BOLD/SMLSIZE", bad == nil, bad)
  -- linke Spalte: Texte duerfen sich nicht ueberlappen
  local left = {}
  for _, d in ipairs(DRAWN) do if d.x < 200 then left[#left + 1] = d end end
  table.sort(left, function(a, b) return a.y < b.y end)
  for i = 2, #left do
    local a, b = left[i - 1], left[i]
    if b.y ~= a.y and b.y - a.y < (FONT_H[a.f] or 19) then bad = "'" .. a.s .. "' und '" .. b.s .. "' (" .. a.y .. "/" .. b.y .. ")" end
  end
  check(name .. ": Zeilen ueberlappen nicht", bad == nil, bad)
end
local function screen() return table.concat(texts, "|") end

local tool = dofile("SCRIPTS/TOOLS/Sequenzer.lua")
check("Werkzeug hat init und run", type(tool.init) == "function" and type(tool.run) == "function")
tool.init()
check("run liefert 0", tool.run(0) == 0)
check("Liste zeigt Ablegen", string.find(screen(), "Ablegen", 1, true), screen())
check("Liste zeigt Version", string.find(screen(), "Sequenzer v0.4.0", 1, true), screen())
-- Ablauf 1 von Hand starten
tool.run(EVT_VIRTUAL_ENTER)
for t = 5, 100, 5 do now = t; tool.run(0) end
DRAWN = {}; tool.run(0); checkLayout("Liste")
check("Testlauf startet", string.find(screen(), "laeuft", 1, true), screen())
check("Testlauf sendet CRSF", #pushed > 0, #pushed)
-- zweiter Eintrag waehlen, Seite wechseln
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_NEXT_PAGE)
DRAWN = {}; tool.run(0); checkLayout("Einrichtung")
check("Einrichtungsseite", string.find(screen(), "Einrichtung", 1, true), screen())
check("Hinweis Mixer-Skript", string.find(screen(), "seq", 1, true))
tool.run(EVT_VIRTUAL_PREV_PAGE)
check("zurueck zur Liste", string.find(screen(), "Ablegen", 1, true))
check("EXIT beendet", tool.run(EVT_VIRTUAL_EXIT) == 1)

print(string.format("Werkzeug: %d Pruefungen, %d Fehler", count, fails))
if fails > 0 then error("Werkzeug-Tests fehlgeschlagen") end
