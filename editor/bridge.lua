-- RC-Sequenzer-EdgeTX: Bruecke fuer den Editor am PC (laeuft im Browser in Fengari)
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Der PC-Editor liest und schreibt die Ablaufdateien mit demselben Code wie der
-- Sender (seqfile.lua). Daten gehen als JSON nach JavaScript und als Lua-Tabelle zurueck.
local SF = SEQFILE

local function str(s)
  return '"' .. string.gsub(s, '[%c"\\]', function(c)
    return string.format("\\u%04x", string.byte(c))
  end) .. '"'
end

local function isArray(t)
  if next(t) == nil then return true end
  for k in pairs(t) do
    if math.type(k) ~= "integer" or k < 1 or k > #t then return false end
  end
  return true
end

local toJSON
toJSON = function(v)
  local t = type(v)
  if t == "string" then return str(v)
  elseif t == "number" then
    if math.type(v) == "integer" then return string.format("%d", v) end
    if v ~= v or v == math.huge or v == -math.huge then return "0" end
    return string.format("%.10g", v)
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "table" then
    local parts = {}
    if isArray(v) then
      for _, x in ipairs(v) do parts[#parts + 1] = toJSON(x) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    for k, x in pairs(v) do
      if type(k) == "string" and type(x) ~= "function" then parts[#parts + 1] = str(k) .. ":" .. toJSON(x) end
    end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "null"
end

local function loadTable(text, name)
  local f, err = load(text, "=" .. (name or "Datei"), "t", {})
  if not f then error(err, 0) end
  local ok, res = pcall(f)
  if not ok then error(res, 0) end
  if type(res) ~= "table" then error("Die Datei liefert keine Tabelle", 0) end
  return res
end

-- Text einer Ablaufdatei -> JSON
function BR_parse(text, name) return toJSON(loadTable(text, name)) end
-- Lua-Tabelle (als Text aus JavaScript) -> Ablaufdatei wie vom Sender geschrieben
function BR_serialize(lit, title) return SF.serialize(loadTable("return " .. lit, "Editor"), title ~= "" and title or nil) end
-- Modulnamen -> module.lua wie vom Werkzeug geschrieben
function BR_modules(lit) return "return " .. SF.inline({modules = loadTable("return " .. lit, "Editor")}) .. "\n" end
-- Dateiname zum Modellnamen (gleiche Regel wie am Sender)
function BR_fileName(model) return SF.fileName(model) end
