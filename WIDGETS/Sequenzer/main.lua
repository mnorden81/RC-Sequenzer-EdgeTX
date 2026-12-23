-- RC-Sequenzer-EdgeTX: Widget "Sequenzer" fuer den Hauptbildschirm
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Zeigt die Ablaeufe mit Zustand und Fortschritt. Im Vollbild (Widget antippen
-- bzw. auswaehlen und ENTER lang) startet/stoppt ENTER oder Antippen einen Ablauf.
-- Das Widget spielt selbst nichts ab: es redet ueber ShmVar mit dem
-- Mixer-Skript "seq", das die Ablaeufe im Hintergrund ausfuehrt.

local DIR = "/SCRIPTS/SEQ/"
local STATE = {"bereit", "laeuft", "zurueck", "angehalten", "wartet", "fertig"}

local file
local function lib()
  if file then return file end
  local chunk = loadScript(DIR .. "seqfile.lua")
  if chunk then
    local ok, res = pcall(chunk)
    if ok then file = res end
  end
  return file
end

local function col(r, g, b) if lcd.RGB then return lcd.RGB(r, g, b) end return 0 end

local function loadNames(w)
  local info = model.getInfo()
  local cfg = lib() and file.loadModel(info and info.name)
  w.names, w.base = {}, 7
  if type(cfg) == "table" then
    w.base = cfg.shm or 7
    for i, s in ipairs(cfg.seqs or {}) do w.names[i] = s.name or ("Ablauf " .. i) end
  end
end

local function create(zone, options)
  local w = {zone = zone, options = options, sel = 1, top = 1, hb = -1, hbAt = 0, serial = 0}
  w.C = {bg = col(16, 28, 40), ink = col(235, 240, 245), mut = col(150, 170, 190), sea = col(10, 94, 168),
         ok = col(110, 220, 140), warn = col(255, 210, 80), red = col(230, 57, 70), selbg = col(30, 60, 95),
         bar = col(44, 62, 80)}
  loadNames(w)
  return w
end

local function update(w, options) w.options = options; loadNames(w) end

-- Zustand aus ShmVar lesen
local function read(w)
  local v = getShmVar and getShmVar(w.base) or 0
  local hb = v & 0xFFFF
  local now = getTime()
  if hb ~= w.hb then w.hb, w.hbAt = hb, now end
  local alive = w.base > 0 and (now - w.hbAt) < 100 and v ~= 0
  local count = (v >> 24) & 0xFF
  -- Ablaufdatei kann neu sein (Werkzeug hat gespeichert): Namen neu lesen, wenn
  -- seq wieder laeuft, das Widget eine Weile nicht gezeichnet wurde (Werkzeug offen)
  -- oder seq eine andere Anzahl Ablaeufe meldet
  local gap = w.readAt and (now - w.readAt) > 100
  w.readAt = now
  if gap or (alive and not w.alive and w.wasAlive) or (alive and w.count and count ~= w.count) then loadNames(w) end
  if alive then w.wasAlive = true end
  w.alive = alive
  w.count = count
  w.halted = (v >> 23) & 1 == 1
  w.seq = {}
  for i = 1, math.min(#w.names, 16) do
    local x = getShmVar and getShmVar(w.base + 2 + (i - 1) // 2) or 0
    if (i - 1) % 2 == 1 then x = x >> 16 end
    x = x & 0x7FFF
    w.seq[i] = {code = x & 7, step = (x >> 3) & 31, prog = (x >> 8) & 127}
  end
end

local function send(w, i)
  if not setShmVar then return end
  w.serial = (w.serial + 1) & 0xFF
  setShmVar(w.base + 1, (i << 8) | w.serial)
end

local function stateColor(w, code)
  if code == 1 or code == 2 then return w.C.ok end
  if code == 3 or code == 4 then return w.C.warn end
  return w.C.mut
end

local function draw(w, full)
  local z, C = w.zone, w.C
  -- Schriftgroessen nie addieren: BOLD + SMLSIZE ergibt in EdgeTX MIDSIZE!
  local sc = (LCD_H or 272) >= 400 and 1.4 or 1
  local function px(v) return math.floor(v * sc + 0.5) end
  local small = (z.h < px(150) or z.w < px(240)) and SMLSIZE or 0
  local line = small ~= 0 and px(18) or px(24)
  local subH = px(18)
  lcd.drawFilledRectangle(z.x, z.y, z.w, z.h, C.bg)
  lcd.drawFilledRectangle(z.x, z.y, z.w, line + px(4), C.sea)
  lcd.drawText(z.x + 4, z.y + px(2), "Sequenzer", (small ~= 0 and SMLSIZE or BOLD) + col(255, 255, 255))
  local head = w.halted and "FUNK WEG" or (w.alive and "" or "seq laeuft nicht")
  lcd.drawText(z.x + z.w - 4, z.y + px(4), head, RIGHT + SMLSIZE + (w.halted and C.red or C.warn))
  local y = z.y + line + px(8)
  if #w.names == 0 then
    lcd.drawText(z.x + 4, y, "Keine Ablaufdatei", small + C.red)
    return
  end
  if not w.alive then
    lcd.drawText(z.x + 4, y, "Mixer-Skript 'seq' im Modell eintragen", SMLSIZE + C.mut)
    y = y + subH + px(4)
  end
  local rowH = full and (line + subH + px(6)) or (line + px(4))
  local rows = math.max(1, math.floor((z.y + z.h - y - (full and (subH + px(4)) or 0)) / rowH))
  if w.sel < w.top then w.top = w.sel elseif w.sel >= w.top + rows then w.top = w.sel - rows + 1 end
  w.listY, w.rowH = y, rowH
  for i = w.top, math.min(#w.names, w.top + rows - 1) do
    local s = w.seq[i] or {code = 0, step = 0, prog = 0}
    if full and i == w.sel then lcd.drawFilledRectangle(z.x, y - px(2), z.w, rowH - px(2), C.selbg) end
    lcd.drawText(z.x + 4, y, i .. " " .. w.names[i], (full and BOLD or small) + C.ink)
    local st = w.alive and STATE[s.code + 1] or "-"
    lcd.drawText(z.x + z.w - 4, y, st, RIGHT + small + stateColor(w, s.code))
    if w.alive and (s.code == 1 or s.code == 2 or s.code == 4) then
      local bw = math.min(100, math.floor(z.w / 4))
      local bx, by = z.x + z.w - 4 - bw, y + line + px(6)
      if not full then bx, by = z.x + math.floor(z.w / 2), y + math.floor(line / 2) - 2 end
      lcd.drawFilledRectangle(bx, by, bw, 4, C.bar)
      lcd.drawFilledRectangle(bx, by, math.floor(bw * s.prog / 100), 4, C.ok)
      if full then lcd.drawText(z.x + px(24), y + line, "Schritt " .. s.step, SMLSIZE + C.mut) end
    end
    y = y + rowH
  end
  if full then
    lcd.drawText(z.x + 4, z.y + z.h - subH - px(4), "ENTER oder Antippen: Start/Stopp", SMLSIZE + C.mut)
  end
end

local function refresh(w, event, touch)
  read(w)
  -- event ist nur im Vollbild gesetzt
  local full = event ~= nil
  if full and w.alive then
    local n = #w.names
    if event == EVT_VIRTUAL_NEXT and n > 0 then w.sel = w.sel % n + 1
    elseif event == EVT_VIRTUAL_PREV and n > 0 then w.sel = (w.sel - 2) % n + 1
    elseif event == EVT_VIRTUAL_ENTER and n > 0 then send(w, w.sel)
    elseif event == EVT_TOUCH_TAP and touch and w.listY and touch.y >= w.listY then
      local i = w.top + math.floor((touch.y - w.listY) / w.rowH)
      if i >= 1 and i <= n then
        if i == w.sel then send(w, i) else w.sel = i end
      end
    end
  end
  draw(w, full)
end

return {name = "Sequenzer", options = {}, create = create, update = update, refresh = refresh}
