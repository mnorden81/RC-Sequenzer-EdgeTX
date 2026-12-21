-- RC-Sequenzer-EdgeTX: Mixer-Skript
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Liest die Ablaeufe des aktiven Modells aus /SCRIPTS/SEQ/<Modellname>.lua
-- (Sonderzeichen im Namen werden zu "_") und spielt sie ab. Gibt bis zu
-- 6 Kanaele aus (SQ1-SQ6, im Mischer als Quelle waehlbar) und schickt
-- WM-Schaltbefehle ueber CRSF an die Module.

local DIR = "/SCRIPTS/SEQ/"
local core, eng, err, shmBase

local output = {"SQ1", "SQ2", "SQ3", "SQ4", "SQ5", "SQ6"}

local function fileName(name)
  name = string.gsub(name or "", "[^%w%-]", "_")
  if name == "" then name = "default" end
  return DIR .. name .. ".lua"
end

local function load(path)
  local chunk = loadScript(path)
  if not chunk then return nil end
  local ok, res = pcall(chunk)
  if ok then return res end
  return nil
end

local function init()
  core = load(DIR .. "seqcore.lua")
  if not core then err = "seqcore.lua fehlt"; return end
  local info = model.getInfo()
  local cfg = load(fileName(info and info.name))
  if type(cfg) ~= "table" then
    cfg = load(DIR .. "default.lua")
  end
  if type(cfg) ~= "table" then err = "keine Ablaufdatei"; return end
  shmBase = cfg.shm or 7
  eng = core.new(cfg, {
    getValue = getValue,
    ready = function() return crossfireTelemetryPush() == true end,
    push = function(p) return crossfireTelemetryPush(0x32, p) end,
    play = function(f) playFile(f) end,
    tone = function(hz, ms) playTone(hz, ms, 0) end,
    haptic = function() playHaptic(15, 0) end,
  })
end

local function run()
  if not eng then return 0, 0, 0, 0, 0, 0 end
  local now = getTime()
  -- Widget "Sequenzer" (nur Farbsender): Zustand melden, Start/Stopp annehmen
  if setShmVar and shmBase > 0 then eng:shm(getShmVar, setShmVar, shmBase, now) end
  return eng:tick(now)
end

return {output = output, init = init, run = run}
