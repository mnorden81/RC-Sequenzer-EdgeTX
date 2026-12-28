-- Tests der Ablauf-Engine (ohne Sender). node tests/run.js
local core = dofile("SCRIPTS/SEQ/seqcore.lua")
local fails, count = 0, 0
local function check(name, cond, info)
  count = count + 1
  if not cond then fails = fails + 1; print("FEHLER: " .. name .. (info and (" (" .. tostring(info) .. ")") or "")) end
end

local function rig(cfg)
  local io = {vals = {}, frames = {}, played = {}}
  io.getValue = function(s) return io.vals[s] or 0 end
  io.push = function(p) io.frames[#io.frames + 1] = p; return true end
  io.ready = function() return true end
  io.play = function(f) io.played[#io.played + 1] = f end
  local e = core.new(cfg, io)
  return e, io
end
local function runTo(e, from, to, step)
  local r
  for t = from, to, step or 5 do r = {e:tick(t)} end
  return r
end
local function lastFrame(io, sub)
  for i = #io.frames, 1, -1 do if io.frames[i][4] == sub then return io.frames[i] end end
end

-- 1) Beispieldatei laedt und alle Ablaeufe sind da
local cfg = dofile("SCRIPTS/SEQ/default.lua")
local e, io = rig(cfg)
check("Beispiel: 4 Ablaeufe", #e.seqs == 4)
check("Beispiel: Adressen 8 und 9", e.addrList[1] == 8 and e.addrList[2] == 9)

-- 2) Ablegen: Start mit SA, Licht an Adresse 8 Bit 1
io.vals.RQly = 100
e:tick(0)
io.vals.sa = 1024
runTo(e, 5, 50)
check("Ablegen laeuft", e.seqs[1].state == "run")
local m = e:mask(8)
check("Positionslichter an (Bit 1)", m & 1 == 1, m)
local f = lastFrame(io, 0x07) or lastFrame(io, 0x09)
check("WM-Frame gesendet", f ~= nil)
check("Frame-Kopf dest/origin/realm", f[1] == 0 and f[2] == 0xEA and f[3] == 0xA1)

-- 3) Rampe Pumpe: nach 1 s + 1.5 s ungefaehr 30 %
runTo(e, 55, 250)
local p = e.out["p:8:4"]
check("Pumpe Rampe halb", p >= 25 and p <= 35, p)
runTo(e, 255, 420)
check("Pumpe 60 % nach Schritt 2", e.out["p:8:4"] == 60, e.out["p:8:4"])
local pf = lastFrame(io, 0x02)
check("Prop-Frame Adresse 8 Ausgang 4 (0-basiert 3)", pf and pf[5] == 8 and pf[6] == 3, pf and pf[6])

-- 4) Sound-Impuls: Bit 1 an Adresse 9 an und nach 1.5 s wieder aus
check("Horn-Bit an", e.out["s:9:1"] == 1)
runTo(e, 425, 600)
check("Horn-Bit nach Impuls aus", e.out["s:9:1"] == 0)

-- 5) Warteschritt wartet auf ch1
runTo(e, 605, 1300)
check("wartet in Schritt 7", e.seqs[1].step == 7, e.seqs[1].step)
io.vals.ch1 = 200
runTo(e, 1305, 1310)
check("weiter nach Bedingung", e.seqs[1].step == 8, e.seqs[1].step)
check("Ansage abgespielt", io.played[1] == "/SOUNDS/de/leinen.wav")
runTo(e, 1315, 1500)
check("Ablegen fertig, Licht bleibt", e.seqs[1].state == "idle" and e.out["s:8:1"] == 1)

-- 6) Funkausfall haelt an, Wiederkehr sendet neu
local e2, io2 = rig(cfg)
io2.vals.RQly = 100
e2:tick(0); io2.vals.sa = 1024; runTo(e2, 5, 150)
local step = e2.seqs[1].step
io2.vals.RQly = 0
local n = #io2.frames
runTo(e2, 155, 1000)
check("Funk weg: kein Senden", #io2.frames == n)
check("Funk weg: Schritt bleibt", e2.seqs[1].step == step)
io2.vals.RQly = 100
runTo(e2, 1005, 1010)
check("Funk wieder da: sendet", #io2.frames > n)

-- 7) Feuerloeschboot: Schleife und Kanal 1, Loslassen = aus
local e3, io3 = rig(cfg)
io3.vals.RQly = 100
e3:tick(0); io3.vals.sb = 1024
local r = runTo(e3, 5, 350)
check("Werfer links unterwegs (Kanal negativ)", r[1] < 0, r[1])
runTo(e3, 355, 3000)
check("Schleife laeuft weiter", e3.seqs[2].state == "run")
io3.vals.sb = -1024
runTo(e3, 3005, 3010)
check("SB zurueck: aus", e3.seqs[2].state == "idle" and e3.out["s:8:3"] == 0 and e3.out["c:1"] == 0)

-- 8) Rueckwaerts: SA zurueck waehrend Ablegen laeuft
local e4, io4 = rig(cfg)
io4.vals.RQly = 100
e4:tick(0); io4.vals.sa = 1024; runTo(e4, 5, 450)
check("vor Rueckwaerts in Schritt 3", e4.seqs[1].step == 3, e4.seqs[1].step)
io4.vals.sa = -1024
runTo(e4, 455, 1200)
check("rueckwaerts am Anfang", e4.seqs[1].step == 0 and e4.seqs[1].state == "idle", e4.seqs[1].step)
check("rueckwaerts: Licht aus", e4.out["s:8:1"] == 0 and e4.out["s:8:2"] == 0)
check("rueckwaerts: Pumpe 0", e4.out["p:8:4"] == 0, e4.out["p:8:4"])

-- 9) Abbruch bei Akku leer
local e5, io5 = rig(cfg)
io5.vals.RQly = 100; io5.vals.RxBt = 7.4
e5:tick(0); io5.vals.sc = 1024; runTo(e5, 5, 200)
io5.vals.RxBt = 6.0
runTo(e5, 205, 210)
check("Anker: Abbruch bei Akku leer", e5.seqs[3].state == "idle")

-- 10) Mehrere Adressen in einem Frame (0x09)
local e6, io6 = rig({seqs = {{name = "x", start = {always = true}, steps = {{t = 1, act = {{"sw", 1, 1, 1}, {"sw", 2, 8, 1}}}}}}})
e6:tick(0); e6:tick(5)
local f9 = lastFrame(io6, 0x09)
check("0x09 mit 2 Adressen", f9 and f9[5] == 2 and f9[6] == 1 and f9[9] == 2, f9 and f9[5])
check("Ausgang 8 = Bit 14", f9 and f9[10] == 0x40 and f9[11] == 0, f9 and f9[10])

-- 11) Wiederholung alle 1 s
local before = #io6.frames
runTo(e6, 10, 210)
check("Stand wird wiederholt", #io6.frames > before)

-- 12) Ohne Empfaenger (RQly fehlt = 0): Ablaeufe starten trotzdem (Werkbank)
local e7, io7 = rig(cfg)
e7:tick(0); io7.vals.sa = 1024; runTo(e7, 5, 100)
check("ohne Telemetrie: Ablegen laeuft", e7.seqs[1].state == "run" and not e7.halted)
check("ohne Telemetrie: Ueberwachung nicht scharf", not e7:status().armed)
check("ohne Telemetrie: sendet", #io7.frames > 0)
io7.vals.RQly = 100; runTo(e7, 105, 110)
check("Telemetrie kommt: Ueberwachung scharf", e7:status().armed)
io7.vals.RQly = 0; runTo(e7, 115, 120)
check("danach Funk weg: haelt an", e7.halted)

-- 13) Von Hand starten/stoppen (Werkzeug)
local e8, io8 = rig(cfg)
e8:tick(0)
e8:toggle(2, 5); runTo(e8, 10, 100)
check("toggle startet Feuerloeschboot", e8.seqs[2].state == "run")
e8:toggle(2, 105); runTo(e8, 110, 115)
check("toggle stoppt und schaltet aus", e8.seqs[2].state == "idle" and e8.out["s:8:3"] == 0)
e8:toggle(99, 120)
check("toggle mit falscher Nummer schadet nicht", true)

-- 14) Logikschalter, GV, Timer (v0.5)
local function rigLocal(c)
  local e9, io9 = rig(c)
  io9.ls, io9.gv, io9.timers, io9.lsCalls = {}, {[3] = 25}, {}, 0
  io9.getLS = function(n) return io9.ls[n] == true end
  io9.setLS = function(n, on)
    io9.lsCalls = io9.lsCalls + 1
    if io9.full then return false end
    io9.ls[n] = on; return true
  end
  io9.getGV = function(n) return io9.gv[n] or 0 end
  io9.setGV = function(n, v) io9.gv[n] = v end
  io9.setTimer = function(n, v) io9.timers[n] = v end
  return e9, io9
end
local kran = {seqs = {{name = "Kran", start = {src = "sd", op = ">", val = 0}, onRelease = "off", steps = {
  {t = 1, act = {{"ls", 10, 1}, {"timer", 2, "reset"}}},
  {t = 2, act = {{"gv", 3, 100, "r"}}},
  {t = 5, act = {{"gv", 4, -50}}},
}}}}
local e9, io9 = rigLocal(kran)
e9:tick(0)
check("LS unberuehrt vor dem Start", io9.lsCalls == 0 and io9.gv[4] == nil)
io9.vals.sd = 1024; runTo(e9, 5, 10)
check("LS 10 gesetzt", io9.ls[10] == true)
check("Timer 2 zurueckgesetzt", io9.timers[2] == "reset")
runTo(e9, 15, 205)
check("GV3 Rampe ab Startwert 25", io9.gv[3] > 25 and io9.gv[3] < 100, io9.gv[3])
runTo(e9, 210, 320)
check("GV3 am Ende der Rampe 100", io9.gv[3] == 100, io9.gv[3])
check("GV4 = -50", io9.gv[4] == -50)
local calls = io9.lsCalls
runTo(e9, 325, 400)
check("LS nur bei Aenderung geschrieben", io9.lsCalls == calls)
io9.vals.sd = 0; runTo(e9, 405, 410)
check("Aus: LS zurueck auf vorher (aus)", io9.ls[10] == false)
check("Aus: GV3 zurueck auf 25", io9.gv[3] == 25, io9.gv[3])
check("Aus: GV4 zurueck auf 0", io9.gv[4] == 0, io9.gv[4])

-- 15) restore = false: Aus setzt auf 0 bzw. aus
kran.seqs[1].restore = false
local e10, io10 = rigLocal(kran)
e10:tick(0); io10.vals.sd = 1024; runTo(e10, 5, 400)
io10.vals.sd = 0; runTo(e10, 405, 410)
check("ohne Zuruecksetzen: GV3 = 0", io10.gv[3] == 0, io10.gv[3])
kran.seqs[1].restore = nil

-- 16) Rueckwaerts endet beim Wert vor dem Start, voller Puffer wird nachgeholt
kran.seqs[1].onRelease = "reverse"
local e11, io11 = rigLocal(kran)
io11.ls[10] = true
e11:tick(0); io11.full = true; io11.vals.sd = 1024; runTo(e11, 5, 20)
check("Puffer voll: LS noch nicht gesetzt", e11.sentL["l:10"] == nil)
io11.full = false; runTo(e11, 25, 400)
check("Puffer frei: LS gesetzt", io11.ls[10] == true and e11.sentL["l:10"] == 1)
io11.vals.sd = 0; runTo(e11, 405, 1400)
check("rueckwaerts: GV3 wieder 25", io11.gv[3] == 25, io11.gv[3])
check("rueckwaerts: LS wie vorher (an)", io11.ls[10] == true)

-- 17) Sender-Schnittstelle: GV in der gueltigen Flugphase, Sticky-Puffer
do
  local file = dofile("SCRIPTS/SEQ/seqfile.lua")
  local store = {[0] = {[2] = 10}, [1] = {[2] = 1025}, [2] = {[2] = 1027}, [3] = {[2] = 77}}
  local fm, written, sticky = 2, nil, nil
  model = {getGlobalVariable = function(i, f) return store[f][i] end,
           setGlobalVariable = function(i, f, v) written = {i, f, v} end}
  getFlightMode = function() return fm end
  setStickySwitch = function(i, on) sticky = {i, on}; return false end
  getLogicalSwitchValue = function(i) return i == 4 end
  local rio = file.radioIO()
  -- FM2 verweist (1027 -> Index 2, >= 2 also FM3) auf FM3 mit eigenem Wert
  check("GV liest gueltige Flugphase", rio.getGV(3) == 77, rio.getGV(3))
  rio.setGV(3, 40)
  check("GV schreibt in FM3", written and written[1] == 2 and written[2] == 3 and written[3] == 40)
  fm = 1
  check("FM1 verweist auf FM0", rio.getGV(3) == 10)
  check("setLS ok", rio.setLS(10, true) == true and sticky[1] == 9 and sticky[2] == true)
  setStickySwitch = function() return true end
  check("setLS Puffer voll", rio.setLS(10, true) == false)
  check("getLS L05", rio.getLS(5) == true and rio.getLS(6) == false)
  local used = file.usedLS(kran)
  check("usedLS", #used == 1 and used[1] == 10)
  model, getFlightMode, setStickySwitch, getLogicalSwitchValue = nil, nil, nil, nil
end

-- 18) Vergleiche wie auf jeder EdgeTX-Version (PR #7611)
check("= mit Toleranz: 7.4 ist nicht 7", not core.test({getValue = function() return 7.4 end}, {src = "x", op = "=", val = 7}))
check("= mit Toleranz: 7.4 = 7.4", core.test({getValue = function() return 7.4 end}, {src = "x", op = "=", val = 7.4}))
check("~= mit Toleranz: 7.4 ~= 7", core.test({getValue = function() return 7.4 end}, {src = "x", op = "~=", val = 7}))
check("= bei Prozent: 512 -> 50 %", core.test({getValue = function() return 512 end}, {src = "x", op = "=", val = 50, pct = true}))
check("= RQly 0", core.test({getValue = function() return 0 end}, {src = "x", op = "=", val = 0}))
do
  local file = dofile("SCRIPTS/SEQ/seqfile.lua")
  check("1,5 s bleibt 1.5", file.inline({t = 1.5}) == "{t = 1.5}" and file.inline({t = 2.0}) == "{t = 2}", file.inline({t = 1.5}))
end

print(string.format("%d Pruefungen, %d Fehler", count, fails))
if fails > 0 then error("Tests fehlgeschlagen") end
