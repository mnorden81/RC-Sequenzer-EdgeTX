-- RC-Sequenzer-EdgeTX: Mixer-Skript
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Liest die Ablaeufe des aktiven Modells aus /SCRIPTS/SEQ/<Modellname>.lua
-- (Sonderzeichen im Namen werden zu "_") und spielt sie ab. Gibt bis zu
-- 6 Kanaele aus (SQ1-SQ6, im Mischer als Quelle waehlbar) und schickt
-- WM-Schaltbefehle ueber CRSF an die Module.
-- Waehrend ein Werkzeug offen ist, haelt EdgeTX dieses Skript an. Danach
-- wird geprueft, ob die Ablaufdatei neu gespeichert wurde, und sie wird
-- dann neu geladen.

local DIR = "/SCRIPTS/SEQ/"
local core, file, eng, err, shmBase, stamp, lastRun

local output = {"SQ1", "SQ2", "SQ3", "SQ4", "SQ5", "SQ6"}

local function lib(name)
  local chunk = loadScript(DIR .. name)
  if not chunk then return nil end
  local ok, res = pcall(chunk)
  if ok then return res end
  return nil
end

local function makeEngine()
  local info = model.getInfo()
  local cfg = file.loadModel(info and info.name)
  if type(cfg) ~= "table" then err = "keine Ablaufdatei"; eng = nil; return end
  file.resolve(cfg, {getSwitchIndex = getSwitchIndex, getSourceIndex = getSourceIndex})
  stamp = cfg.stamp
  shmBase = cfg.shm or 7
  eng = core.new(cfg, {
    getValue = getValue,
    getSwitch = getSwitchValue,
    ready = function() return crossfireTelemetryPush() == true end,
    push = function(p) return crossfireTelemetryPush(0x32, p) end,
    play = function(f) playFile(f) end,
    tone = function(hz, ms) playTone(hz, ms, 0) end,
    haptic = function() playHaptic(15, 0) end,
  })
end

local function init()
  core = lib("seqcore.lua")
  file = lib("seqfile.lua")
  if not core or not file then err = "seqcore.lua/seqfile.lua fehlt"; return end
  makeEngine()
end

-- Nach einer Pause (Werkzeug war offen): neu laden, wenn die Datei neu gespeichert wurde
local function checkReload()
  local info = model.getInfo()
  local cfg = file.loadModel(info and info.name)
  if type(cfg) == "table" and cfg.stamp ~= stamp then makeEngine() end
end

local function run()
  local now = getTime()
  if file and lastRun and now - lastRun > 100 then checkReload() end
  lastRun = now
  if not eng then return 0, 0, 0, 0, 0, 0 end
  -- Widget "Sequenzer" (nur Farbsender): Zustand melden, Start/Stopp annehmen
  if setShmVar and shmBase > 0 then eng:shm(getShmVar, setShmVar, shmBase, now) end
  return eng:tick(now)
end

return {output = output, init = init, run = run}
