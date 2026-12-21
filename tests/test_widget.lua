-- Widget "Sequenzer" zusammen mit dem Mixer-Skript ueber ShmVar
local fails, count = 0, 0
local function check(name, cond, info)
  count = count + 1
  if not cond then fails = fails + 1; print("FEHLER Widget: " .. name .. (info and (" (" .. tostring(info) .. ")") or "")) end
end
local now, vals, texts, shm = 0, {}, {}, {}
LCD_W, LCD_H = 480, 272
SMLSIZE, BOLD, RIGHT = 0x200, 0x100, 0x400
EVT_VIRTUAL_EXIT, EVT_VIRTUAL_ENTER, EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV, EVT_TOUCH_TAP = 1, 2, 3, 4, 7
lcd = {RGB = function() return 0x8000 end, drawText = function(x, y, s) texts[#texts + 1] = tostring(s) end,
       drawFilledRectangle = function() end, clear = function() end}
model = {getInfo = function() return {name = "Testschiff"} end}
getTime = function() return now end
getValue = function(s) return vals[s] or 0 end
crossfireTelemetryPush = function(cmd) return true end
playFile, playTone, playHaptic = function() end, function() end, function() end
setShmVar = function(i, v) shm[i] = v end
getShmVar = function(i) return shm[i] or 0 end
loadScript = function(path) return loadfile("." .. path) end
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
