-- Editor im Werkzeug (LVGL) mit nachgebauter EdgeTX-API: bedienen, speichern, neu laden, abspielen
local fails, count = 0, 0
local function check(name, cond, info)
  count = count + 1
  if not cond then fails = fails + 1; print("FEHLER Editor: " .. name .. (info and (" (" .. tostring(info) .. ")") or "")) end
end

local MOCK = dofile("tests/lvgl_mock.lua")
local DOWN, UP = "\194\131", "\194\130"

-- Sender: Schalter, Quellen, Dateien im Speicher ----------------------------------
local SWN = {}
for _, s in ipairs({"SA", "SB", "SC", "SD"}) do
  SWN[#SWN + 1] = s .. UP; SWN[#SWN + 1] = s .. "-"; SWN[#SWN + 1] = s .. DOWN
end
local swOn = {}
function getSwitchIndex(n) for i, x in ipairs(SWN) do if x == n then return i end end return nil end
function getSwitchName(i) return SWN[i] or "---" end
function getSwitchValue(i) return swOn[i] == true end
local SRC = {"Thr", "Ail", "RQly", "RxBt"}
local srcVal = {0, 0, 100, 7.4}
function getSourceIndex(n) for i, x in ipairs(SRC) do if x == n then return i end end return nil end
function getSourceName(i) return SRC[i] or "---" end
local now = 0
function getTime() return now end
function getValue(s)
  if type(s) == "number" then return srcVal[s] or 0 end
  if s == "RQly" then return 100 end
  return 0
end
function crossfireTelemetryPush(cmd) return true end
function playFile() end
function playTone() end
function playHaptic() end
LS_FUNC_STICKY = 21
model = {getInfo = function() return {name = "Sea Commader"} end,
         getLogicalSwitch = function(i)
           if i == 9 then return {func = LS_FUNC_STICKY} elseif i == 4 then return {func = 3} end
           return {func = 0}
         end,
         getGlobalVariable = function(i, fm) return 0 end,
         setGlobalVariable = function() end,
         resetTimer = function() end, setTimer = function() end}
LCD_W, LCD_H = 480, 272
SMLSIZE, BOLD = 0x300, 0x100
EVT_VIRTUAL_NEXT_PAGE = 99

local FS = {}
io = {
  open = function(p, m)
    if m == "r" then if FS[p] == nil then return nil end return {p = p, pos = 1} end
    FS[p] = ""; return {p = p, w = true}
  end,
  write = function(h, s) FS[h.p] = FS[h.p] .. s end,
  read = function(h, n) local s = string.sub(FS[h.p], h.pos, h.pos + n - 1); h.pos = h.pos + n; return s end,
  close = function() end,
}
function loadScript(p, mode)
  if FS[p] then return load(FS[p], "@" .. p) end
  return loadfile("." .. p)
end

-- Werkzeug starten ----------------------------------------------------------------
local tool = dofile("SCRIPTS/TOOLS/Sequenzer.lua")
check("Werkzeug nutzt LVGL", tool.useLvgl == true)
tool.init()
tool.run(0)
local scr = MOCK.screen()
check("Liste: Beispiel-Hinweis", string.find(scr, "Noch keine eigene Datei", 1, true), scr)
check("Liste: Ablegen mit Schalter SA unten", string.find(scr, "Ablegen  [SA" .. DOWN .. "]", 1, true), scr)

-- jede Seite einmal aufbauen (Parameterpruefung im Nachbau)
local function visit(pattern) MOCK.press(pattern); tool.run(0) end
visit("1 Ablegen")
check("Ablauf-Seite: Name", MOCK.get("Name") == "Ablegen")
check("Ablauf-Seite: Beim Ausschalten rueckwaerts", MOCK.shown("Beim Ausschalten") == "rueckwaerts", MOCK.shown("Beim Ausschalten"))
check("Ablauf-Seite: Start = SA unten", MOCK.get("Start mit") == getSwitchIndex("SA" .. DOWN), MOCK.get("Start mit"))
visit("7. warten")
check("Schritt 7: Wert einer Quelle", MOCK.shown("Weiter nach") == "Wert einer Quelle", MOCK.shown("Weiter nach"))
MOCK.back(); tool.run(0)
visit("2. 3,0 s")
check("Schritt 2: Dauer 3,0 s", MOCK.shown("Dauer") == "3,0 s", MOCK.shown("Dauer"))
visit("A8.2 an")
check("Aktion: Schalten", MOCK.shown("Typ") == "Schalten", MOCK.shown("Typ"))
for t = 1, 11 do MOCK.set("Typ", t); tool.run(0) end   -- alle Aktionstypen einmal
MOCK.back(); tool.run(0); MOCK.back(); tool.run(0); MOCK.back(); tool.run(0)
visit("Module und Ausgangsnamen"); visit("+ Modul hinzufuegen")
MOCK.set("Name", "Schaltmodul Bug"); MOCK.set("Ausgang 1", "Positionslichter")
MOCK.back(); tool.run(0); MOCK.back(); tool.run(0)
visit("Einrichtung pruefen")
check("Einrichtung: CRSF", string.find(MOCK.screen(), "CRSF/ELRS-Modul aktiv", 1, true))
MOCK.back(); tool.run(0)

-- Neuen Ablauf anlegen -------------------------------------------------------------
visit("+ Neuer Ablauf")
MOCK.set("Name", "Hafenrunde"); tool.run(0)
MOCK.set("Start mit", getSwitchIndex("SD" .. DOWN)); tool.run(0)
MOCK.set("Wiederholen", 2); tool.run(0)
check("Wiederholen-ab erscheint", MOCK.control("Wiederholen ab Schritt") ~= nil)
visit("1. 1,0 s")
MOCK.set("Dauer", 25); tool.run(0)
visit("+ Aktion hinzufuegen")
check("neue Aktion zeigt Modulnamen", string.find(MOCK.shown("Modul-Adresse") or "", "Schaltmodul Bug", 1, true), MOCK.shown("Modul-Adresse"))
MOCK.set("Typ", 3); tool.run(0)          -- Sound
MOCK.set("Sound (Bit)", 2); MOCK.set("Dauer", 15); tool.run(0)
MOCK.back(); tool.run(0)
visit("+ Aktion hinzufuegen")
MOCK.set("Typ", 5); tool.run(0)          -- Logikschalter
check("LS-Liste zeigt Sticky", MOCK.shown("Logikschalter") == "L01  leer", MOCK.shown("Logikschalter"))
MOCK.set("Logikschalter", 5); tool.run(0)
check("Warnung bei L05 ohne Sticky", string.find(MOCK.screen(), "L05 ist kein Sticky", 1, true), MOCK.screen())
MOCK.set("Logikschalter", 10); tool.run(0)
check("L10 Sticky ohne Warnung", not string.find(MOCK.screen(), "!!", 1, true) and MOCK.shown("Logikschalter") == "L10  Sticky", MOCK.shown("Logikschalter"))
MOCK.back(); tool.run(0)
visit("+ Aktion hinzufuegen")
MOCK.set("Typ", 6); tool.run(0)          -- GV
MOCK.set("Variable", 3); MOCK.set("Wert", 40); tool.run(0)
MOCK.back(); tool.run(0)
visit("+ Aktion hinzufuegen")
MOCK.set("Typ", 7); tool.run(0)          -- Timer
MOCK.set("Aktion", 2); tool.run(0); MOCK.set("Zeit", 90); tool.run(0)
check("Timer-Zeit 1:30", MOCK.shown("Zeit") == "1:30", MOCK.shown("Zeit"))
MOCK.back(); tool.run(0)
check("Schritt zeigt neue Aktionen", string.find(MOCK.screen(), "L10 an", 1, true) and string.find(MOCK.screen(), "GV3 = 40 Rampe", 1, true)
  and string.find(MOCK.screen(), "Timer 1 = 1:30", 1, true), MOCK.screen())
MOCK.back(); tool.run(0)
MOCK.set("LS/GV bei Aus zuruecksetzen", 0); tool.run(0)
visit("+ Schritt hinzufuegen")
MOCK.set("Weiter nach", 2); tool.run(0)   -- Schalter
MOCK.set("Warten auf", getSwitchIndex("SC" .. DOWN)); tool.run(0)
MOCK.set("Hoechstens warten", 100); tool.run(0)
MOCK.back(); tool.run(0); MOCK.back(); tool.run(0)
check("Liste zeigt Hafenrunde", string.find(MOCK.screen(), "5 Hafenrunde  [SD" .. DOWN .. "]", 1, true), MOCK.screen())

-- Speichern und neu laden ------------------------------------------------------------
MOCK.press("Speichern"); tool.run(0)
local path = "/SCRIPTS/SEQ/Sea_Commader.lua"
check("Datei geschrieben", FS[path] ~= nil)
check("Moduldatei geschrieben", FS["/SCRIPTS/SEQ/module.lua"] ~= nil and string.find(FS["/SCRIPTS/SEQ/module.lua"], "Positionslichter", 1, true))
check("Hinweis Gespeichert", MOCK.msg and MOCK.msg.title == "Gespeichert")
local file = dofile("SCRIPTS/SEQ/seqfile.lua")
local cfg = file.load(path)
check("Datei laedt wieder", type(cfg) == "table", FS[path])
local h = cfg and cfg.seqs[5]
check("Hafenrunde gespeichert", h and h.name == "Hafenrunde" and h.start.sw == "SD" .. DOWN and h.loop == 2)
check("Schritt 1: 2,5 s, Sound 2 1,5 s", h and h.steps[1].t == 2.5 and h.steps[1].act[1][1] == "snd" and h.steps[1].act[1][3] == 2 and h.steps[1].act[1][4] == 1.5)
check("Schritt 2: warten auf SC unten, max 10 s", h and h.steps[2].wait.sw == "SC" .. DOWN and h.steps[2].tmax == 10)
local acts = h and h.steps[1].act or {}
check("LS/GV/Timer gespeichert", acts[2] and acts[2][1] == "ls" and acts[2][2] == 10 and acts[2][3] == 1
  and acts[3][1] == "gv" and acts[3][2] == 3 and acts[3][3] == 40 and acts[3][4] == "r"
  and acts[4][1] == "timer" and acts[4][3] == 90, FS[path])
check("Zuruecksetzen aus gespeichert", h and h.restore == false)
check("swIdx wird nicht gespeichert", not string.find(FS[path], "swIdx", 1, true))
check("Stempel gesetzt", cfg and cfg.stamp ~= nil)

-- gespeicherte Datei laeuft in der Engine (Schalter SD unten startet)
local core = dofile("SCRIPTS/SEQ/seqcore.lua")
file.resolve(cfg, {getSwitchIndex = getSwitchIndex, getSourceIndex = getSourceIndex})
local frames = 0
local e = core.new(cfg, {getValue = getValue, getSwitch = getSwitchValue, ready = function() return true end,
  push = function() frames = frames + 1; return true end})
e:tick(0)
swOn[getSwitchIndex("SD" .. DOWN)] = true
for t = 5, 300, 5 do e:tick(t) end
check("Hafenrunde startet mit SD unten", e.seqs[5].state == "run" and e.seqs[5].step == 2, e.seqs[5].step)
check("wartet auf SC", e.seqs[5].step == 2)
swOn[getSwitchIndex("SC" .. DOWN)] = true
for t = 305, 320, 5 do e:tick(t) end
check("SC unten: naechste Runde", e.seqs[5].step == 1, e.seqs[5].step)

-- Mixer-Skript laedt nach der Werkzeug-Pause neu, wenn gespeichert wurde
local mix = dofile("SCRIPTS/MIXES/seq.lua")
mix.init()
now = 1000; mix.run(); now = 1005; mix.run()
local before = FS[path]
cfg.seqs[1].name = "Ablegen neu"
file.save(path, cfg, "Sea Commader", nil, 4242)
now = 2000; mix.run()   -- grosse Luecke = Werkzeug war offen
check("seq hat neu geladen", FS[path] ~= before)

-- Einrichtung meldet verwendete Logikschalter
tool.init(); tool.run(0)
visit("Einrichtung pruefen")
check("Einrichtung: L10 Sticky OK", string.find(MOCK.screen(), "OK  L10 Sticky", 1, true), MOCK.screen())
MOCK.back(); tool.run(0)

-- Werkzeug: Testlauf aus der Liste
tool.init(); tool.run(0)
MOCK.press("Test"); now = 2100; tool.run(0)
check("Testlauf zeigt laeuft", string.find(MOCK.screen(), "(laeuft", 1, true), MOCK.screen())

-- Beenden mit ungespeicherten Aenderungen fragt nach
visit("+ Neuer Ablauf"); MOCK.back(); tool.run(0)
MOCK.dialog = nil
MOCK.back()
check("Frage beim Beenden", MOCK.dialog and MOCK.dialog.title == "Aenderungen speichern?")
MOCK.call(MOCK.dialog.cancel)
check("Werkzeug endet", tool.run(0) == 1)

check("keine Fehler im LVGL-Nachbau", #MOCK.errors == 0, table.concat(MOCK.errors, "; "))
lvgl = nil

print(string.format("Editor: %d Pruefungen, %d Fehler", count, fails))
if fails > 0 then error("Editor-Tests fehlgeschlagen") end
