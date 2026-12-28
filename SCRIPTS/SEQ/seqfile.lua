-- RC-Sequenzer-EdgeTX: Ablaufdateien laden, aufloesen und speichern
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Wird vom Mixer-Skript, vom Werkzeug und vom Widget benutzt.
-- EdgeTX-Besonderheiten: keine String-Methoden (string.x(s) statt s:x()),
-- Dateien mit io.open/io.write(f, ...)/io.read(f, n)/io.close(f),
-- Ablaufdateien immer als Text laden (loadScript mode "tx"), sonst nimmt
-- EdgeTX eventuell eine alte .luac-Datei.

local M = {}
M.DIR = "/SCRIPTS/SEQ/"

function M.fileName(model)
  local name = string.gsub(model or "", "[^%w%-]", "_")
  if name == "" then name = "default" end
  return M.DIR .. name .. ".lua"
end

-- Laedt eine Lua-Datei, die eine Tabelle zurueckgibt. Rueckgabe: tabelle oder nil, fehler
function M.load(path)
  local chunk, err = loadScript(path, "tx")
  if not chunk then return nil, err end
  local ok, res = pcall(chunk)
  if not ok then return nil, res end
  if type(res) ~= "table" then return nil, "keine Tabelle" end
  return res
end

-- Ablaufdatei des Modells, sonst default.lua. Rueckgabe: cfg, pfad, eigene (true wenn Modelldatei)
function M.loadModel(model)
  local path = M.fileName(model)
  local cfg, err = M.load(path)
  if cfg then return cfg, path, true end
  local def = M.load(M.DIR .. "default.lua")
  return def, path, false, err
end

-- Schalter- und Quellennamen in Indizes umsetzen (einmal beim Laden)
local function resolveCond(c, api)
  if type(c) ~= "table" then return end
  for _, x in ipairs(c.all or c.any or {}) do resolveCond(x, api) end
  if c.sw and api.getSwitchIndex then c.swIdx = api.getSwitchIndex(c.sw) end
  if c.srcName and api.getSourceIndex then c.src = api.getSourceIndex(c.srcName) end
end

function M.resolve(cfg, api)
  if type(cfg) ~= "table" then return cfg end
  resolveCond(cfg.failsafe, api)
  for _, s in ipairs(cfg.seqs or {}) do
    resolveCond(s.start, api); resolveCond(s.back, api)
    resolveCond(s.pause, api); resolveCond(s.abort, api)
    for _, st in ipairs(s.steps or {}) do resolveCond(st.wait, api) end
  end
  return cfg
end

-- Text erzeugen ---------------------------------------------------------
local ORDER = {"name", "sw", "srcName", "src", "op", "val", "pct", "t", "wait", "tmax", "act",
               "start", "onRelease", "back", "pause", "abort", "abortMode", "loop", "loopFrom",
               "atEnd", "restart", "restore", "adr", "out", "always", "never", "all", "any"}
local RANK = {}
for i, k in ipairs(ORDER) do RANK[k] = i end
local SKIP = {swIdx = true}

local function num(v)
  if math.type and math.type(v) == "integer" then return string.format("%d", v) end
  -- Ganzzahl? floor und ceil sind beide Integer, darum gilt das auf allen
  -- EdgeTX-Versionen. "v == math.floor(v)" waere vor EdgeTX 3.0 bei 1.5 wahr
  -- (Float gegen Integer wurde abgerundet verglichen, EdgeTX PR #7611).
  if math.floor(v) == math.ceil(v) and v > -1e9 and v < 1e9 then return string.format("%d", math.floor(v)) end
  local s = string.format("%.3f", v)
  s = string.gsub(s, "0+$", "")
  s = string.gsub(s, "%.$", "")
  return s
end

local inline
local function value(v)
  local t = type(v)
  if t == "string" then return string.format("%q", v)
  elseif t == "number" then return num(v)
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "table" then return inline(v) end
  return "nil"
end

local function keys(tbl)
  local ks = {}
  for k in pairs(tbl) do
    if type(k) == "string" and not SKIP[k] and not (k == "src" and tbl.srcName) then ks[#ks + 1] = k end
  end
  table.sort(ks, function(a, b)
    local ra, rb = RANK[a] or 99, RANK[b] or 99
    if ra ~= rb then return ra < rb end
    return a < b
  end)
  return ks
end

inline = function(tbl)
  local parts = {}
  for _, v in ipairs(tbl) do parts[#parts + 1] = value(v) end
  for _, k in ipairs(keys(tbl)) do parts[#parts + 1] = k .. " = " .. value(tbl[k]) end
  return "{" .. table.concat(parts, ", ") .. "}"
end
M.inline = inline

function M.serialize(cfg, title)
  local o = {}
  local function w(s) o[#o + 1] = s end
  w("-- RC-Sequenzer-EdgeTX: Ablaeufe" .. (title and (" fuer Modell \"" .. title .. "\"") or ""))
  w("-- Gespeichert vom Werkzeug Sequenzer. Am Sender bearbeiten: SYS > Werkzeuge > Sequenzer")
  w("return {")
  for _, k in ipairs(keys(cfg)) do
    if k ~= "seqs" and k ~= "modules" then w("  " .. k .. " = " .. value(cfg[k]) .. ",") end
  end
  if cfg.modules then
    w("  modules = {")
    for _, m in ipairs(cfg.modules) do w("    " .. inline(m) .. ",") end
    w("  },")
  end
  w("  seqs = {")
  for _, s in ipairs(cfg.seqs or {}) do
    w("    {")
    for _, k in ipairs(keys(s)) do
      if k ~= "steps" then w("      " .. k .. " = " .. value(s[k]) .. ",") end
    end
    w("      steps = {")
    for _, st in ipairs(s.steps or {}) do w("        " .. inline(st) .. ",") end
    w("      },")
    w("    },")
  end
  w("  },")
  w("}")
  return table.concat(o, "\n") .. "\n"
end

-- Datei schreiben, vorher Sicherung als .bak. fs = io (EdgeTX) oder Ersatz im Test
local function copy(fs, from, to)
  local f = fs.open(from, "r")
  if not f then return end
  local g = fs.open(to, "w")
  if not g then fs.close(f); return end
  while true do
    local s = fs.read(f, 512)
    if not s or s == "" then break end
    fs.write(g, s)
  end
  fs.close(f); fs.close(g)
end

function M.writeText(path, text, fs)
  fs = fs or io
  copy(fs, path, string.gsub(path, "%.lua$", ".bak"))
  local f = fs.open(path, "w")
  if not f then return false, "kann " .. path .. " nicht schreiben" end
  -- in Stuecken schreiben, grosse Strings sind auf dem Sender teuer
  for i = 1, #text, 512 do fs.write(f, string.sub(text, i, i + 511)) end
  fs.close(f)
  return true
end

function M.save(path, cfg, title, fs, stamp)
  cfg.stamp = stamp or ((cfg.stamp or 0) + 1)
  return M.writeText(path, M.serialize(cfg, title), fs)
end

-- Schnittstelle zum Sender fuer die Engine (Mixer-Skript und Werkzeug) --------
-- GV: in die Flugphase schreiben, deren Wert gerade gilt. Ein gespeicherter
-- Wert ueber 1024 heisst "wie Flugphase x" (wie getGVarFlightMode in EdgeTX).
local function gvPhase(i)
  local fm = (getFlightMode and getFlightMode()) or 0
  for _ = 1, 9 do
    if fm == 0 then return 0 end
    local v = model.getGlobalVariable(i, fm)
    if v == nil or v <= 1024 then return fm end
    local r = v - 1025
    if r >= fm then r = r + 1 end
    fm = r
  end
  return 0
end

function M.radioIO(onPush)
  return {
    getValue = getValue,
    getSwitch = getSwitchValue,
    ready = function() return crossfireTelemetryPush() == true end,
    push = function(p)
      local ok = crossfireTelemetryPush(0x32, p)
      if ok and onPush then onPush(p) end
      return ok
    end,
    play = function(f) playFile(f) end,
    tone = function(hz, ms) playTone(hz, ms, 0) end,
    haptic = function() playHaptic(15, 0) end,
    -- Logikschalter n (1-64): nur Typ "Sticky" laesst sich setzen
    getLS = function(n) return getLogicalSwitchValue and getLogicalSwitchValue(n - 1) == true end,
    setLS = function(n, on)
      if not setStickySwitch then return true end
      return setStickySwitch(n - 1, on) ~= true   -- true = Puffer voll
    end,
    getGV = function(n) local i = n - 1; return model.getGlobalVariable(i, gvPhase(i)) end,
    setGV = function(n, v) local i = n - 1; model.setGlobalVariable(i, gvPhase(i), v) end,
    setTimer = function(n, v)
      if v == "reset" then model.resetTimer(n - 1)
      elseif type(v) == "number" then model.setTimer(n - 1, {value = v}) end
    end,
  }
end

-- Logikschalter (1-64), die in Aktionen vorkommen; fuer die Einrichtungspruefung
function M.usedLS(cfg)
  local r, seen = {}, {}
  for _, s in ipairs((cfg and cfg.seqs) or {}) do
    for _, st in ipairs(s.steps or {}) do
      for _, a in ipairs(st.act or {}) do
        if a[1] == "ls" and a[2] and not seen[a[2]] then seen[a[2]] = true; r[#r + 1] = a[2] end
      end
    end
  end
  table.sort(r)
  return r
end

-- Neue leere Ablaufdatei mit den ueblichen Grundeinstellungen
function M.empty()
  return {dest = 0, refresh = 100, failsafe = {src = "RQly", op = "=", val = 0}, shm = 7, seqs = {}}
end

return M
