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
               "atEnd", "restart", "adr", "out", "always", "never", "all", "any"}
local RANK = {}
for i, k in ipairs(ORDER) do RANK[k] = i end
local SKIP = {swIdx = true}

local function num(v)
  if math.type and math.type(v) == "integer" then return string.format("%d", v) end
  if v == math.floor(v) and v > -1e9 and v < 1e9 then return string.format("%d", math.floor(v)) end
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

-- Neue leere Ablaufdatei mit den ueblichen Grundeinstellungen
function M.empty()
  return {dest = 0, refresh = 100, failsafe = {src = "RQly", op = "=", val = 0}, shm = 7, seqs = {}}
end

return M
