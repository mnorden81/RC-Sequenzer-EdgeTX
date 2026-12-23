-- Widget "Sequenzer" zusammen mit dem Mixer-Skript ueber ShmVar
local fails, count = 0, 0
local function check(name, cond, info)
  count = count + 1
  if not cond then fails = fails + 1; print("FEHLER Widget: " .. name .. (info and (" (" .. tostring(info) .. ")") or "")) end
end
local now, vals, texts, shm = 0, {}, {}, {}
LCD_W, LCD_H = 480, 272
SMLSIZE, BOLD, RIGHT, MIDSIZE = 0x300, 0x100, 0x4, 0x400  -- Werte wie EdgeTX Farbsender
EVT_VIRTUAL_EXIT, EVT_VIRTUAL_ENTER, EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV, EVT_TOUCH_TAP = 1, 2, 3, 4, 7
lcd = {RGB = function() return 0x10000 end, drawText = function(x, y, s, f) texts[#texts + 1] = tostring(s); DRAWN[#DRAWN + 1] = {x = x, y = y, f = (f or 0) & 0xF00, s = tostring(s)} end,
       drawFilledRectangle = function() end, clear = function() end}
model = {getInfo = function() return {name = "Testschiff"} end}
getTime = function() return now end
getValue = function(s) return vals[s] or 0 end
crossfireTelemetryPush = function(cmd) return true end
playFile, playTone, playHaptic = function() end, function() end, function() end
setShmVar = function(i, v) shm[i] = v end
getShmVar = function(i) return shm[i] or 0 end
loadScript = function(path) return loadfile("." .. path) end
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

local mix = dofile("SCRIPTS/MIXES/seq.lua"); mix.init()
local wid = dofile("WIDGETS/Sequenzer/main.lua")
check("Widget-Name", wid.name == "Sequenzer")
local w = wid.create({x = 0, y = 0, w = 480, h = 230}, {})
texts = {}; wid.refresh(w, nil)
check("ohne seq: Hinweis", string.find(screen(), "seq", 1, true), screen())
for t = 5, 50, 5 do now = t; mix.run() end
texts = {}; wid.refresh(w, nil)
check("mit seq: drei Ablaeufe", string.find(screen(), "Ablegen", 1, true) and string.find(screen(), "Anker werfen", 1, true), screen())
check("mit seq: bereit", string.find(screen(), "bereit", 1, true), screen())
-- Vollbild: Ablauf 2 waehlen und starten
wid.refresh(w, EVT_VIRTUAL_NEXT)
wid.refresh(w, EVT_VIRTUAL_ENTER)
for t = 55, 150, 5 do now = t; mix.run() end
texts = {}; wid.refresh(w, 0)
DRAWN = {}; wid.refresh(w, 0); checkLayout("Widget Vollbild")
DRAWN = {}; wid.refresh(w, nil); checkLayout("Widget Kachel")
check("Feuerloeschboot laeuft ueber Widget", string.find(screen(), "laeuft", 1, true), screen())
-- nochmal ENTER stoppt
wid.refresh(w, EVT_VIRTUAL_ENTER)
for t = 155, 200, 5 do now = t; mix.run() end
texts = {}; wid.refresh(w, 0)
check("Feuerloeschboot gestoppt", not string.find(screen(), "laeuft", 1, true), screen())
-- Mixer haelt an (Werkzeug offen): nach 1 s meldet das Widget das
now = 400; texts = {}; wid.refresh(w, nil)
check("seq steht: Hinweis", string.find(screen(), "seq laeuft nicht", 1, true), screen())

print(string.format("Widget: %d Pruefungen, %d Fehler", count, fails))
if fails > 0 then error("Widget-Tests fehlgeschlagen") end
