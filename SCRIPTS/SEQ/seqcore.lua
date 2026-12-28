-- RC-Sequenzer-EdgeTX: Ablauf-Engine
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Reine Logik ohne EdgeTX-Aufrufe. Alles, was den Sender betrifft, kommt
-- ueber die Tabelle "io" herein (siehe M.new). So laeuft derselbe Code im
-- Mixer-Skript auf dem Sender, im Prüfstand im Browser und in den Tests.
--
-- Zeit: in 10-ms-Ticks wie getTime(). Werte:
--   Schalter  "sw"   Adresse, Ausgang 1-8, 0/1         -> WM-Befehl 0xA1/0x07 bzw. 0x09
--   Sound     "snd"  Adresse, Sound-Bit 1-8, Dauer s    -> Impuls auf dem Schalter-Bit
--   Prop      "prop" Adresse, Ausgang 1-8, 0-100 %      -> WM-Befehl 0xA1/0x02
--   Kanal     "ch"   Ausgang 1-6 des Skripts, -100..100 -> Mischer-Quelle
--   Logik     "ls"   Logikschalter 1-64 (Typ Sticky), 0/1 -> setStickySwitch
--   GV        "gv"   Globale Variable 1-9, -1024..1024 -> model.setGlobalVariable
--   "timer" Timer 1-3, "reset" oder Sekunden
--   "say" Datei, "tone" Hz ms, "haptic", "start"/"stop" Ablauf-Nr
--
-- Logikschalter und GV gehoeren dem Modell. Beim Start eines Ablaufs merkt
-- sich die Engine ihren Wert und stellt ihn bei Aus/Abbruch wieder her
-- (Ablauf-Einstellung restore, ab Werk an). Rueckwaerts endet auch dort.

local M = {}
M.VERSION = "0.5.1"

local WM_REALM, WM_SET4, WM_SET4M, WM_PROP = 0xA1, 0x07, 0x09, 0x02
local ORIGIN = 0xEA            -- Absender: Sender (wie Wilhelms Widget)
local MAX_ADDR_PER_FRAME = 7   -- mehr nimmt die Modul-Firmware in 0x09 nicht an

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

local function round(v)
  if v >= 0 then return math.floor(v + 0.5) end
  return -math.floor(-v + 0.5)
end

-- Bedingungen -----------------------------------------------------------
-- {src="sa", op=">", val=0}   {all={...}}   {any={...}}   {never=true}
local function test(io, c)
  if c == nil then return false end
  if c.all then
    for _, x in ipairs(c.all) do if not test(io, x) then return false end end
    return true
  end
  if c.any then
    for _, x in ipairs(c.any) do if test(io, x) then return true end end
    return false
  end
  if c.never then return false end
  if c.always then return true end
  -- Schalterstellung aus dem Editor ({sw = "SA↓"}, Index von seqfile.resolve)
  if c.sw then
    if c.swIdx and io.getSwitch then return io.getSwitch(c.swIdx) == true end
    return false
  end
  if c.src == nil then return false end
  local v = io.getValue(c.src) or 0
  if c.pct then v = v * 100 / 1024 end
  local op, val = c.op or ">", c.val or 0
  if op == ">" then return v > val
  elseif op == "<" then return v < val
  elseif op == ">=" then return v >= val
  elseif op == "<=" then return v <= val
  -- Gleich mit Toleranz (halbe Editor-Aufloesung 0,1): Vor EdgeTX 3.0 war
  -- Float == Integer abgerundet (7.4 == 7 wahr), ab 3.0 streng (PR #7611).
  elseif op == "=" or op == "==" then return math.abs(v - val) < 0.05
  elseif op == "~=" or op == "!=" then return math.abs(v - val) >= 0.05 end
  return false
end
M.test = test

-- Alle Quellen einer Bedingung (fuer die Funkueberwachung)
local function sources(c, r)
  r = r or {}
  if c == nil then return r end
  for _, x in ipairs(c.all or c.any or {}) do sources(x, r) end
  if c.src then r[#r + 1] = c.src end
  return r
end

-- Schluessel der Ausgaenge
local function key(a)
  local t = a[1]
  if t == "sw" or t == "snd" then return "s:" .. a[2] .. ":" .. a[3]
  elseif t == "prop" then return "p:" .. a[2] .. ":" .. a[3]
  elseif t == "ch" then return "c:" .. a[2]
  elseif t == "ls" then return "l:" .. a[2]
  elseif t == "gv" then return "g:" .. a[2] end
end
M.key = key

-- Logikschalter/GV: Schluessel "l:5" bzw. "g:3"
local function isLocal(k) local c = string.sub(k, 1, 1); return c == "l" or c == "g" end

local function target(a)
  local t = a[1]
  if t == "sw" then return (a[4] or 1) ~= 0 and 1 or 0
  elseif t == "snd" then return 1
  elseif t == "prop" then return clamp(a[4] or 0, 0, 100)
  elseif t == "ch" then return clamp(a[3] or 0, -100, 100)
  elseif t == "ls" then return (a[3] or 1) ~= 0 and 1 or 0
  elseif t == "gv" then return clamp(a[3] or 0, -1024, 1024) end
end

local function isRamp(a)
  return (a[1] == "prop" and a[5] == "r") or ((a[1] == "ch" or a[1] == "gv") and a[4] == "r")
end

local function stepTicks(step)
  if step.t then return math.max(1, round(step.t * 100)) end
  if step.tmax then return math.max(1, round(step.tmax * 100)) end
  return 100 -- Warteschritt: Rampen laufen 1 s, rueckwaerts dauert er 1 s
end

-- Zustaende nach jedem Schritt vorausberechnen (fuer Rueckwaerts und Prüfstand)
local function snapshots(seq)
  local snap, cur = {}, {}
  snap[0] = {}
  for i, step in ipairs(seq.steps) do
    for _, a in ipairs(step.act or {}) do
      local k = key(a)
      if k and a[1] ~= "snd" then cur[k] = target(a) end
    end
    local s = {}
    for k, v in pairs(cur) do s[k] = v end
    snap[i] = s
  end
  return snap
end

-- Engine -----------------------------------------------------------------
-- cfg: Inhalt der Ablaufdatei. io: getValue(src), push(payload) -> true/false/nil,
--      ready() -> true wenn Platz im CRSF-Puffer, play(file), tone(hz, ms), haptic()
function M.new(cfg, io)
  local E = {cfg = cfg, io = io, seqs = {}, out = {}, used = {}, addrs = {}, props = {},
             sentS = {}, sentP = {}, lastS = {}, lastP = {}, pulses = {}, log = {},
             halted = false, frames = 0, propCursor = 1, locals = {}, sentL = {}}
  E.dest = cfg.dest or 0
  E.refresh = cfg.refresh or 100            -- Stand alle 1 s wiederholen
  E.minGap = cfg.propGap or 5               -- Prop-Werte hoechstens alle 50 ms
  for i, s in ipairs(cfg.seqs or {}) do
    E.seqs[i] = {def = s, idx = i, state = "idle", step = 0, t0 = 0, dir = 1,
                 snap = snapshots(s), lastStart = false, lastBack = false, rep = 0,
                 from = {}, waitSince = 0, locals = {}}
    for _, step in ipairs(s.steps or {}) do
      for _, a in ipairs(step.act or {}) do
        local k = key(a)
        if k then
          E.used[k] = true
          if isLocal(k) then E.locals[k] = true; E.seqs[i].locals[k] = true end
          if a[1] == "sw" or a[1] == "snd" then E.addrs[a[2]] = true end
          if a[1] == "prop" then
            if not E.props[k] then E.props[k] = {addr = a[2], o = a[3]}; table.insert(E.props, k) end
          end
        end
      end
    end
  end
  -- Logikschalter/GV bleiben unberuehrt, bis ein Ablauf sie setzt
  for k in pairs(E.used) do if not isLocal(k) then E.out[k] = 0 end end
  E.addrList = {}
  for a in pairs(E.addrs) do table.insert(E.addrList, a) end
  table.sort(E.addrList)
  return setmetatable(E, {__index = M})
end

function M:note(msg)
  local l = self.log
  l[#l + 1] = msg
  if #l > 30 then table.remove(l, 1) end
end

-- Aktueller Wert eines Logikschalters (0/1) oder einer GV am Sender
function M:readLocal(k)
  local n, io = tonumber(string.sub(k, 3)), self.io
  if string.sub(k, 1, 1) == "l" then
    if io.getLS then return io.getLS(n) and 1 or 0 end
  elseif io.getGV then
    return io.getGV(n) or 0
  end
  return 0
end

-- Wert vor dem Start (fuer Rueckwaerts und Zuruecksetzen)
local function base(S, k)
  return (S.init and S.init[k]) or 0
end

-- Logikschalter und GV schreiben, nur bei Aenderung
function M:applyLocal()
  local io = self.io
  for k in pairs(self.locals) do
    local v = self.out[k]
    if v ~= nil and v ~= self.sentL[k] then
      local n = tonumber(string.sub(k, 3))
      if string.sub(k, 1, 1) == "l" then
        -- false = Puffer voll, im naechsten Durchlauf noch einmal
        if io.setLS and io.setLS(n, v ~= 0) ~= false then self.sentL[k] = v end
      elseif io.setGV then
        io.setGV(n, v); self.sentL[k] = v
      end
    end
  end
end

-- Aktionen eines Schritts beim Eintritt (vorwaerts)
function M:enter(S, i, now)
  local step = S.def.steps[i]
  S.step, S.t0, S.from = i, now, {}
  S.len = stepTicks(step)
  for _, a in ipairs(step.act or {}) do
    local t = a[1]
    local k = key(a)
    if t == "snd" then
      self.out[k] = 1
      self.pulses[k] = now + round((a[4] or 0.5) * 100)
    elseif k then
      if isRamp(a) then
        local cur = self.out[k]
        if cur == nil then cur = isLocal(k) and self:readLocal(k) or 0 end
        S.from[k] = {cur, target(a)}
      else self.out[k] = target(a) end
    elseif t == "timer" then if self.io.setTimer then self.io.setTimer(a[2] or 1, a[3] or "reset") end
    elseif t == "say" then if self.io.play then self.io.play(a[2]) end
    elseif t == "tone" then if self.io.tone then self.io.tone(a[2] or 1000, a[3] or 200) end
    elseif t == "haptic" then if self.io.haptic then self.io.haptic() end
    elseif t == "start" then local o = self.seqs[a[2]]; if o then self:start(o, now) end
    elseif t == "stop" then local o = self.seqs[a[2]]; if o then self:finish(o, "off") end
    end
  end
  self:note(S.def.name .. ": Schritt " .. i .. (step.name and (" " .. step.name) or ""))
end

-- Rueckwaerts in Schritt i: von snap[i] nach snap[i-1]
function M:enterBack(S, i, now)
  local step = S.def.steps[i]
  S.step, S.t0, S.from = i, now, {}
  S.len = stepTicks(step)
  local a0, a1 = S.snap[i - 1], S.snap[i]
  local ramped = {}
  for _, a in ipairs(step.act or {}) do if isRamp(a) then ramped[key(a)] = true end end
  for k, v in pairs(a1) do
    if ramped[k] then
      local to = a0[k]
      if to == nil then to = isLocal(k) and base(S, k) or 0 end
      S.from[k] = {self.out[k] or v, to}
    end
  end
  self:note(S.def.name .. ": zurueck Schritt " .. i)
end

function M:start(S, now)
  if #(S.def.steps or {}) == 0 then return end
  S.state, S.dir, S.rep = "run", 1, 0
  S.init = {}
  for k in pairs(S.locals) do
    local v = self.out[k]
    if v == nil then v = self:readLocal(k) end
    S.init[k] = v
  end
  self:enter(S, 1, now)
end

function M:back(S, now)
  if S.step < 1 then return end
  S.state, S.dir = "run", -1
  self:enterBack(S, S.step, now)
end

-- Ablauf von Hand starten oder beenden (Werkzeug, Pruefstand)
function M:toggle(i, now)
  local S = self.seqs[i]
  if not S then return end
  if S.state == "run" or S.state == "stopped" then
    self:finish(S, "off")
  else
    self:note(S.def.name .. ": von Hand gestartet")
    self:start(S, now)
  end
end

-- Ablauf beenden. mode: "hold" (Ausgaenge bleiben), "off" (eigene Ausgaenge aus), "stop" (anhalten)
function M:finish(S, mode)
  if mode == "stop" then S.state = "stopped"; self:note(S.def.name .. ": angehalten"); return end
  S.state = "idle"
  if mode == "off" then
    for _, step in ipairs(S.def.steps) do
      for _, a in ipairs(step.act or {}) do
        local k = key(a)
        if k and isLocal(k) then
          self.out[k] = (S.def.restore ~= false) and base(S, k) or 0
        elseif k then
          self.out[k] = 0
        end
      end
    end
    S.step = 0
    self:note(S.def.name .. ": aus")
  else
    self:note(S.def.name .. ": fertig")
  end
end

function M:applyRamps(S, now)
  local f = clamp((now - S.t0) / S.len, 0, 1)
  for k, r in pairs(S.from) do
    local v = r[1] + (r[2] - r[1]) * f
    self.out[k] = round(v)
  end
end

function M:advance(S, now)
  local def = S.def
  local step = def.steps[S.step]
  local elapsed = now - S.t0
  if S.dir > 0 then
    local done
    if step.wait then
      done = test(self.io, step.wait) or (step.tmax ~= nil and elapsed >= S.len)
    else
      done = elapsed >= S.len
    end
    if not done then return end
    for k, r in pairs(S.from) do self.out[k] = r[2] end
    if S.step < #def.steps then
      self:enter(S, S.step + 1, now)
    else
      S.rep = S.rep + 1
      local loop = def.loop or 0
      if loop < 0 or S.rep <= loop then
        self:enter(S, def.loopFrom or 1, now)
      else
        self:finish(S, def.atEnd or "hold")
      end
    end
  else
    if elapsed < S.len then return end
    for k, v in pairs(S.snap[S.step - 1]) do self.out[k] = v end
    for k in pairs(S.snap[S.step]) do
      if S.snap[S.step - 1][k] == nil then self.out[k] = isLocal(k) and base(S, k) or 0 end
    end
    if S.step > 1 then
      self:enterBack(S, S.step - 1, now)
    else
      S.step = 0
      S.state = "idle"
      self:note(def.name .. ": zurueck am Anfang")
    end
  end
end

-- Ein Durchlauf, aufgerufen vom Mixer-Skript (etwa alle 50 ms)
function M:tick(now)
  local io = self.io
  -- Funkausfall: Zeit anhalten, nichts senden, danach alles neu senden
  -- Die Ueberwachung wird erst scharf, wenn ihre Quellen einmal einen Wert
  -- geliefert haben. Ohne Empfaenger/Telemetrie (Werkbank) gilt kein Funkausfall.
  local fs = self.cfg.failsafe
  if fs and not self.fsArmed then
    local srcs, seen = sources(fs), true
    for _, src in ipairs(srcs) do
      if (io.getValue(src) or 0) == 0 then seen = false end
    end
    if seen and #srcs > 0 then
      self.fsArmed = true
      self:note("Funkueberwachung aktiv")
    end
  end
  local lost = self.fsArmed and test(io, fs) or false
  if lost then
    if not self.halted then
      self.halted, self.haltAt = true, now
      self:note("Funk weg: Ablaeufe halten an")
      if self.cfg.failsafeOff then
        for _, S in ipairs(self.seqs) do if S.state == "run" then self:finish(S, "off") end end
        self:applyLocal()
      end
    end
    return self:channels()
  elseif self.halted then
    local d = now - self.haltAt
    for _, S in ipairs(self.seqs) do S.t0 = S.t0 + d end
    for k, t in pairs(self.pulses) do self.pulses[k] = t + d end
    self.halted = false
    self.sentS, self.sentP = {}, {}
    self:note("Funk wieder da: Stand wird neu gesendet")
  end

  for _, S in ipairs(self.seqs) do
    local def = S.def
    local st = test(io, def.start)
    local bk = def.back and test(io, def.back) or false
    if def.abort and test(io, def.abort) and S.state ~= "idle" then
      self:finish(S, def.abortMode or "off")
    end
    if st and not S.lastStart then
      if S.state == "stopped" then S.state = "run"; S.t0 = now - (S.pausedAt or 0)
      elseif S.state ~= "run" or S.dir < 0 or def.restart then self:start(S, now) end
    elseif not st and S.lastStart and S.state == "run" and S.dir > 0 then
      local r = def.onRelease or "finish"
      if r == "reverse" then self:back(S, now)
      elseif r == "stop" then S.pausedAt = now - S.t0; self:finish(S, "stop")
      elseif r == "off" then self:finish(S, "off") end
    end
    if bk and not S.lastBack and S.step > 0 then self:back(S, now) end
    S.lastStart, S.lastBack = st, bk
    if def.pause and test(io, def.pause) and S.state == "run" then
      S.t0 = S.t0 + (now - (S.lastTick or now))
    end
    if S.state == "run" then
      self:applyRamps(S, now)
      self:advance(S, now)
      if S.state == "run" then self:applyRamps(S, now) end
    end
    S.lastTick = now
  end

  for k, t in pairs(self.pulses) do
    if now >= t then self.out[k] = 0; self.pulses[k] = nil end
  end

  self:applyLocal()
  self:send(now)
  return self:channels()
end

-- 16-Bit-Wert fuer eine Adresse (2 Bit je Ausgang, wie im WM-Protokoll)
function M:mask(addr)
  local v = 0
  for o = 1, 8 do
    if (self.out["s:" .. addr .. ":" .. o] or 0) ~= 0 then v = v + (1 << (2 * (o - 1))) end
  end
  return v
end

function M:send(now)
  local io = self.io
  if io.ready and not io.ready() then return end
  -- Schalter: alle faelligen Adressen in einem Frame
  local due = {}
  for _, a in ipairs(self.addrList) do
    local m = self:mask(a)
    if self.sentS[a] ~= m or now - (self.lastS[a] or -100000) >= self.refresh then
      due[#due + 1] = {a, m}
      if #due == MAX_ADDR_PER_FRAME then break end
    end
  end
  if #due > 0 then
    local p
    if #due == 1 then
      p = {self.dest, ORIGIN, WM_REALM, WM_SET4, due[1][1], due[1][2] >> 8, due[1][2] & 0xFF}
    else
      p = {self.dest, ORIGIN, WM_REALM, WM_SET4M, #due}
      for _, d in ipairs(due) do
        p[#p + 1] = d[1]; p[#p + 1] = d[2] >> 8; p[#p + 1] = d[2] & 0xFF
      end
    end
    if io.push(p) then
      for _, d in ipairs(due) do self.sentS[d[1]], self.lastS[d[1]] = d[2], now end
      self.frames = self.frames + 1
    end
    return  -- ein Frame pro Durchlauf
  end
  -- Prop: reihum ein Ausgang pro Durchlauf
  local n = #self.props
  for i = 0, n - 1 do
    local idx = (self.propCursor + i - 1) % n + 1
    local k = self.props[idx]
    local pr = self.props[k]
    local v = self.out[k] or 0
    local last = self.lastP[k] or -100000
    if (self.sentP[k] ~= v and now - last >= self.minGap) or now - last >= self.refresh then
      if io.push({self.dest, ORIGIN, WM_REALM, WM_PROP, pr.addr, pr.o - 1, v}) then
        self.sentP[k], self.lastP[k] = v, now
        self.frames = self.frames + 1
        self.propCursor = idx % n + 1
      end
      return
    end
  end
end

-- Kanal-Ausgaenge fuer den Mischer (-1024..1024)
function M:channels()
  local o = self.out
  local function c(i) return round((o["c:" .. i] or 0) * 1024 / 100) end
  return c(1), c(2), c(3), c(4), c(5), c(6)
end

-- Austausch mit dem Widget ueber ShmVar (nur Farbsender, 16 Ganzzahlen)
-- base:     (Anzahl << 24) | (Funk weg << 23) | (Ueberwachung scharf << 22) | Lebenszeichen
-- base + 1: Befehl vom Widget: (Ablauf-Nr << 8) | laufende Nummer
-- base + 2 ...: je 15 Bit pro Ablauf, zwei Ablaeufe pro Variable
--               Zustand (3 Bit) | Schritt (5 Bit) << 3 | Fortschritt 0-100 << 8
M.SHM_STATE = {"bereit", "laeuft", "zurueck", "angehalten", "wartet", "fertig"}
function M:packState(i, now)
  local S = self.seqs[i]
  if not S then return 0 end
  local code
  if S.state == "run" then
    local st = S.def.steps[S.step]
    if st and st.wait and S.dir > 0 then code = 4 elseif S.dir > 0 then code = 1 else code = 2 end
  elseif S.state == "stopped" then code = 3
  elseif S.step > 0 then code = 5
  else code = 0 end
  local prog = 0
  if S.state == "run" and S.len and S.len > 0 then prog = round(clamp((now - S.t0) / S.len, 0, 1) * 100) end
  return code | (math.min(S.step, 31) << 3) | (prog << 8)
end

function M:shm(get, set, base, now)
  base = base or 7
  self.hb = ((self.hb or 0) + 1) & 0xFFFF
  local n = math.min(#self.seqs, 16)
  set(base, (n << 24) | ((self.halted and 1 or 0) << 23) | ((self.fsArmed and 1 or 0) << 22) | self.hb)
  local cmd = get(base + 1) or 0
  if self.lastCmd == nil then
    self.lastCmd = cmd
  elseif cmd ~= self.lastCmd then
    self.lastCmd = cmd
    self:toggle(cmd >> 8, now)
  end
  for i = 1, n, 2 do
    set(base + 2 + (i - 1) // 2, self:packState(i, now) | (self:packState(i + 1, now) << 16))
  end
end

-- Kurzstatus fuer Anzeige/Prüfstand
function M:status()
  local r = {}
  for i, S in ipairs(self.seqs) do
    r[i] = {name = S.def.name, state = S.state, step = S.step, steps = #S.def.steps, dir = S.dir}
  end
  r.halted, r.armed = self.halted, self.fsArmed or false
  return r
end

return M
