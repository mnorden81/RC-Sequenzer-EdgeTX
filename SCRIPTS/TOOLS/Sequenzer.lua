-- TNS|Sequenzer|TNE
-- RC-Sequenzer-EdgeTX: Werkzeug am Sender
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Zeigt die Ablaeufe des aktiven Modells, prueft die Einrichtung und erlaubt
-- einen Testlauf direkt im Werkzeug. Wichtig: Solange ein Werkzeug offen ist,
-- haelt EdgeTX alle Mixer-Skripte an. Im Betrieb laeuft der Sequenzer deshalb
-- als Mixer-Skript "seq" (Modell > Benutzerdefinierte Skripte).

local DIR = "/SCRIPTS/SEQ/"
local core, cfg, eng, cfgFile, cfgErr, coreErr
local sel, top, page = 1, 1, 1      -- page 1 = Ablaeufe, 2 = Einrichtung
local frames, lastFrame = 0, ""
local W, H = LCD_W or 480, LCD_H or 272
local small = H < 300 and SMLSIZE or 0
local LINE = H < 300 and 22 or 30

local C = {}
local function col(r, g, b) if lcd.RGB then return lcd.RGB(r, g, b) end return 0 end

local function fileName(name)
  name = string.gsub(name or "", "[^%w%-]", "_")
  if name == "" then name = "default" end
  return DIR .. name .. ".lua"
end

local function loadTable(path)
  local chunk, e = loadScript(path)
  if not chunk then return nil, e end
  local ok, res = pcall(chunk)
  if not ok then return nil, res end
  return res
end

local function hex(p)
  local t = {}
  for i, b in ipairs(p) do t[i] = string.format("%02X", b & 0xFF) end
  return table.concat(t, " ")
end

local function init()
  C.bg, C.ink, C.mut = col(16, 28, 40), col(235, 240, 245), col(150, 170, 190)
  C.sea, C.red, C.ok, C.warn = col(10, 94, 168), col(230, 57, 70), col(110, 220, 140), col(255, 210, 80)
  core, coreErr = loadTable(DIR .. "seqcore.lua")
  if type(core) ~= "table" then core = nil; coreErr = coreErr or "seqcore.lua fehlt"; return end
  local info = model.getInfo()
  cfgFile = fileName(info and info.name)
  local e1
  cfg, e1 = loadTable(cfgFile)
  if type(cfg) ~= "table" then
    local e2
    cfg, e2 = loadTable(DIR .. "default.lua")
    if type(cfg) == "table" then
      cfgErr = "Nutze default.lua (" .. string.sub(cfgFile, #DIR + 1) .. " fehlt oder hat Fehler)"
      cfgFile = DIR .. "default.lua"
    else
      cfg, cfgErr = nil, "Keine Ablaufdatei: " .. tostring(e1 or e2)
      return
    end
  end
  eng = core.new(cfg, {
    getValue = getValue,
    ready = function() return crossfireTelemetryPush() == true end,
    push = function(p)
      local ok = crossfireTelemetryPush(0x32, p)
      if ok then frames = frames + 1; lastFrame = hex(p) end
      return ok
    end,
    play = function(f) playFile(f) end,
    tone = function(hz, ms) playTone(hz, ms, 0) end,
    haptic = function() playHaptic(15, 0) end,
  })
end

local function txt(x, y, s, f, c) lcd.drawText(x, y, s, (f or 0) + small + (c or C.ink)) end

local function stateText(S)
  if S.state == "run" then
    local st = S.def.steps[S.step]
    if st and st.wait and S.dir > 0 then return "wartet", C.warn end
    return S.dir > 0 and "laeuft" or "zurueck", C.ok
  elseif S.state == "stopped" then return "angehalten", C.warn end
  if S.step > 0 then return "fertig", C.mut end
  return "bereit", C.mut
end

local function condText(c)
  if not c then return "-" end
  if c.always then return "immer" end
  if c.all or c.any then return c.all and "mehrere (und)" or "mehrere (oder)" end
  return string.upper(c.src or "?") .. " " .. (c.op or ">") .. " " .. tostring(c.val or 0)
end

local function drawHeader(title)
  lcd.drawFilledRectangle(0, 0, W, LINE + 4, C.sea)
  txt(6, 3, title, BOLD, col(255, 255, 255))
  local info = model.getInfo()
  local m = info and info.name or ""
  lcd.drawText(W - 6, 3, m, RIGHT + small + col(255, 255, 255))
end

local function drawList()
  drawHeader("Sequenzer v" .. (core and core.VERSION or "?"))
  local y = LINE + 10
  if not eng then
    txt(6, y, coreErr or cfgErr or "Fehler", 0, C.red)
    return
  end
  if cfgErr then txt(6, y, cfgErr, 0, C.warn); y = y + LINE end
  local rows = math.floor((H - y - LINE - 6) / (LINE * 2))
  if sel < top then top = sel elseif sel >= top + rows then top = sel - rows + 1 end
  for i = top, math.min(#eng.seqs, top + rows - 1) do
    local S = eng.seqs[i]
    if i == sel then lcd.drawFilledRectangle(0, y - 2, W, LINE * 2, col(30, 60, 95)) end
    local st, sc = stateText(S)
    txt(6, y, i .. " " .. (S.def.name or ("Ablauf " .. i)), BOLD)
    lcd.drawText(W - 6, y, st, RIGHT + small + sc)
    local step = S.def.steps[S.step]
    local sub = "Start: " .. condText(S.def.start) .. "   " .. #S.def.steps .. " Schritte"
    if S.state == "run" and step then sub = S.step .. "/" .. #S.def.steps .. " " .. (step.name or "") end
    txt(22, y + LINE - 4, sub, 0, C.mut)
    if S.state == "run" and S.len then
      local f = math.min(1, (getTime() - S.t0) / S.len)
      lcd.drawFilledRectangle(W - 106, y + LINE + 2, 100, 5, col(44, 62, 80))
      lcd.drawFilledRectangle(W - 106, y + LINE + 2, math.floor(100 * f), 5, C.ok)
    end
    y = y + LINE * 2
  end
  txt(6, H - LINE, "ENTER Test starten/stoppen  PAGE Einrichtung", 0, C.mut)
end

local function drawSetup()
  drawHeader("Sequenzer: Einrichtung")
  local y = LINE + 10
  local function line(ok, s)
    txt(6, y, ok and "OK" or "!!", BOLD, ok and C.ok or C.red)
    txt(40, y, s); y = y + LINE
  end
  line(core ~= nil, "seqcore.lua in /SCRIPTS/SEQ/")
  line(cfg ~= nil, "Ablaufdatei: " .. (cfgFile or "-"))
  local crsf = crossfireTelemetryPush()
  line(crsf ~= nil, crsf ~= nil and "CRSF/ELRS-Modul aktiv" or "Kein CRSF/ELRS-Modul aktiv")
  local rq = math.floor(getValue("RQly") or 0)
  line(rq > 0, rq > 0 and ("Telemetrie RQly " .. rq) or "Keine Telemetrie (RQly), Empfaenger an?")
  y = y + 4
  txt(6, y, "Im Betrieb: Modell > Benutzerdefinierte Skripte >", 0, C.mut); y = y + LINE
  txt(6, y, "Skript 'seq' eintragen. Kanaele: Quelle SQ1-SQ6.", 0, C.mut); y = y + LINE
  txt(6, y, "Solange dieses Werkzeug offen ist, pausiert 'seq'.", 0, C.warn); y = y + LINE
  txt(6, y, "Gesendet: " .. frames .. "  " .. lastFrame, 0, C.mut)
end

local function run(event, touch)
  lcd.clear(C.bg)
  if eng then eng:tick(getTime()) end
  if event == EVT_VIRTUAL_EXIT then return 1 end
  if event == EVT_VIRTUAL_NEXT_PAGE or event == EVT_VIRTUAL_PREV_PAGE then page = 3 - page end
  if eng and page == 1 then
    local n = #eng.seqs
    if event == EVT_VIRTUAL_NEXT and n > 0 then sel = sel % n + 1
    elseif event == EVT_VIRTUAL_PREV and n > 0 then sel = (sel - 2) % n + 1
    elseif event == EVT_VIRTUAL_ENTER and n > 0 then eng:toggle(sel, getTime())
    elseif event == EVT_TOUCH_TAP and touch and touch.y > LINE + 6 and touch.y < H - LINE then
      local i = top + math.floor((touch.y - LINE - 8) / (LINE * 2))
      if i >= 1 and i <= n then
        if i == sel then eng:toggle(sel, getTime()) else sel = i end
      end
    end
  end
  if page == 1 then drawList() else drawSetup() end
  return 0
end

return {init = init, run = run}
