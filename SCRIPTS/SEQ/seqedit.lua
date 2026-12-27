-- RC-Sequenzer-EdgeTX: Werkzeug mit Editor (EdgeTX-Menues, LVGL ab EdgeTX 2.11)
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Autor: PiperPilot
--
-- Ebenen: Ablaufliste > Ablauf > Schritt > Aktion, dazu Module und Einrichtung.
-- Gespeichert wird die Datei des aktiven Modells (/SCRIPTS/SEQ/<Modell>.lua).
-- Regeln aus der EdgeTX-Doku: lvgl.clear() nie in einem Callback aufrufen,
-- nur Zustand merken und in run() neu aufbauen. Keine String-Methoden.

local DIR = "/SCRIPTS/SEQ/"
local core, file, cfg, path, own, modelName, eng
local stack, rebuild, quit, dirty, engDirty = {}, true, false, false, true
local frames = 0
local W = LCD_W or 480
local CX = math.floor(W * 0.42)
local CW = W - CX - 24
local RW = W - 24

local RELEASE = {"finish", "stop", "off", "reverse"}
local RELEASE_T = {"zu Ende laufen", "anhalten", "sofort aus", "rueckwaerts"}
local ATEND = {"hold", "off"}
local ATEND_T = {"Ausgaenge halten", "Ausgaenge aus"}
local TYPES = {"sw", "prop", "snd", "ch", "ls", "gv", "timer", "say", "haptic", "start", "stop"}
local TYPES_T = {"Schalten", "Dimmen (Prozent)", "Sound", "Kanal SQ1-SQ6", "Logikschalter (Sticky)",
                 "Globale Variable", "Timer", "Ansage", "Vibration", "Ablauf starten", "Ablauf stoppen"}
local OPS = {">", "<", "="}
local OPS_T = {"groesser als", "kleiner als", "gleich"}

-- Hilfen -----------------------------------------------------------------
local function lib(name)
  local chunk, e = loadScript(DIR .. name)
  if not chunk then return nil, e end
  local ok, res = pcall(chunk)
  if not ok then return nil, res end
  return res
end

local function idx(list, v, def)
  for i, x in ipairs(list) do if x == v then return i end end
  return def or 1
end

local function fmt1(v)
  local s = string.format("%.1f", v)
  return (string.gsub(s, "%.", ","))
end

local function deepcopy(t)
  if type(t) ~= "table" then return t end
  local r = {}
  for k, x in pairs(t) do r[k] = deepcopy(x) end
  return r
end

local function top() return stack[#stack] end
local function go(v) stack[#stack + 1] = v; rebuild = true end
local function changed() dirty = true; engDirty = true end

local function seqAt(i) return cfg.seqs[i] end

-- Module und Ausgangsnamen (gelten fuer alle Modelle)
local mods
local function modOf(adr)
  for _, m in ipairs(mods) do if m.adr == adr then return m end end
end
local function outName(adr, o)
  local m = modOf(adr)
  if m and m.out and m.out[o] and m.out[o] ~= "" then return m.out[o] end
  return "A" .. adr .. "." .. o
end
local function modName(adr)
  local m = modOf(adr)
  return (m and m.name ~= "" and m.name) or ("Adresse " .. adr)
end

-- Bedingungen --------------------------------------------------------------
local SWDOWN, SWUP = "\194\131", "\194\130"
-- Schalterindex einer Bedingung (0 = keiner)
local function swIndex(c)
  if type(c) ~= "table" then return 0 end
  if c.sw then
    if c.sw == "" then return 0 end
    c.swIdx = c.swIdx or (getSwitchIndex and getSwitchIndex(c.sw)) or 0
    return c.swIdx
  end
  -- alte Schreibweise {src="sa", op=">", val=0} in Schalterstellung umsetzen
  if type(c.src) == "string" and string.match(c.src, "^s[a-z]$") and (c.val or 0) == 0 and getSwitchIndex then
    local n = string.upper(c.src) .. ((c.op == ">" and SWDOWN) or (c.op == "<" and SWUP) or "-")
    local i = getSwitchIndex(n)
    if i and i ~= 0 then return i end
  end
  return 0
end

local function swCond(i)
  if not i or i == 0 then return nil end
  return {sw = getSwitchName(i), swIdx = i}
end

local function condText(c)
  if type(c) ~= "table" then return "von Hand" end
  if c.always then return "immer" end
  if c.sw then return (c.sw ~= "" and c.sw) or "kein Schalter" end
  local i = swIndex(c)
  if i ~= 0 then return getSwitchName(i) end
  if c.all or c.any then return "mehrere" end
  local s = c.srcName or (type(c.src) == "string" and c.src) or "Quelle"
  return s .. " " .. (c.op or ">") .. " " .. tostring(c.val or 0) .. (c.pct and " %" or "")
end

-- Logikschalter: nur Typ "Sticky" laesst sich vom Skript setzen
local function lsInfo(n)
  if not (model and model.getLogicalSwitch) then return nil end
  local ls = model.getLogicalSwitch(n - 1)
  if not ls or not ls.func or ls.func == 0 then return "leer" end
  if LS_FUNC_STICKY and ls.func == LS_FUNC_STICKY then return "Sticky" end
  return "kein Sticky"
end

local function lsName(n) return string.format("L%02d", n) end

local function timeText(sec)
  sec = math.floor(sec or 0)
  return string.format("%d:%02d", sec // 60, sec % 60)
end

local function actText(a)
  local t = a[1]
  if t == "sw" then return outName(a[2], a[3]) .. ((a[4] or 1) ~= 0 and " an" or " aus")
  elseif t == "prop" then return outName(a[2], a[3]) .. " " .. (a[4] or 0) .. " %" .. (a[5] == "r" and " Rampe" or "")
  elseif t == "snd" then return "Sound " .. outName(a[2], a[3]) .. " " .. fmt1(a[4] or 0.5) .. " s"
  elseif t == "ch" then return "SQ" .. a[2] .. " " .. (a[3] or 0) .. " %" .. (a[4] == "r" and " Rampe" or "")
  elseif t == "ls" then return lsName(a[2] or 1) .. ((a[3] or 1) ~= 0 and " an" or " aus")
  elseif t == "gv" then return "GV" .. (a[2] or 1) .. " = " .. (a[3] or 0) .. (a[4] == "r" and " Rampe" or "")
  elseif t == "timer" then
    return "Timer " .. (a[2] or 1) .. ((a[3] == "reset" or a[3] == nil) and " zuruecksetzen" or (" = " .. timeText(a[3])))
  elseif t == "say" then return "Ansage " .. tostring(a[2])
  elseif t == "haptic" then return "Vibration"
  elseif t == "tone" then return "Ton"
  elseif t == "start" then return "Starte " .. tostring(a[2])
  elseif t == "stop" then return "Stoppe " .. tostring(a[2]) end
  return tostring(t)
end

local function stepText(st)
  if st.wait then return "warten: " .. condText(st.wait) end
  return fmt1(st.t or 1) .. " s"
end

local function actsText(st)
  local p = {}
  for _, a in ipairs(st.act or {}) do p[#p + 1] = actText(a) end
  if #p == 0 then return "keine Aktion" end
  return table.concat(p, ", ")
end

-- Testlauf im Werkzeug --------------------------------------------------------
local function engine()
  if eng and not engDirty then return eng end
  file.resolve(cfg, {getSwitchIndex = getSwitchIndex, getSourceIndex = getSourceIndex})
  eng = core.new(cfg, file.radioIO(function() frames = frames + 1 end))
  engDirty = false
  return eng
end

local function stateText(i)
  local S = eng and not engDirty and eng.seqs[i]
  if not S then return "" end
  if S.state == "run" then
    local st = S.def.steps[S.step]
    if st and st.wait and S.dir > 0 then return " (wartet)" end
    return S.dir > 0 and (" (laeuft " .. S.step .. "/" .. #S.def.steps .. ")") or " (zurueck)"
  elseif S.state == "stopped" then return " (angehalten)" end
  return ""
end

-- Speichern --------------------------------------------------------------------
local function save()
  local ok, e = file.save(path, cfg, modelName, nil, (getTime and getTime()) or 1)
  if ok then
    dirty = false; own = true
    file.writeText(DIR .. "module.lua", "return " .. file.inline({modules = mods}) .. "\n")
    if lvgl.message then lvgl.message({title = "Gespeichert", message = string.sub(path, #DIR + 1)}) end
  else
    if lvgl.message then lvgl.message({title = "Fehler", message = tostring(e)}) end
  end
end

local function back()
  if #stack > 1 then
    stack[#stack] = nil; rebuild = true
  elseif dirty then
    lvgl.confirm({title = "Aenderungen speichern?", message = "Sonst gehen die Aenderungen verloren.",
                  confirm = function() save(); quit = true end,
                  cancel = function() quit = true end})
  else
    quit = true
  end
end

-- Bausteine ----------------------------------------------------------------
local function setting(title, ctrl)
  ctrl.x = CX; ctrl.w = CW
  return {type = "setting", w = RW, title = title, children = {ctrl}}
end

local function button(text, press, active)
  return {type = "button", w = RW, text = text, press = press, active = active}
end

local function label(text)
  return {type = "label", w = RW, text = text, font = SMLSIZE}
end

local function page(title, rows)
  lvgl.build({{type = "page", title = title, subtitle = modelName .. (dirty and "  (nicht gespeichert)" or ""),
               back = back, flexFlow = lvgl.FLOW_COLUMN, flexPad = lvgl.PAD_SMALL, children = rows}})
end

local function numEdit(min, max, get, set, display)
  return {type = "numberEdit", min = min, max = max, get = get, set = set, display = display}
end

local function swPicker(get, set)
  return {type = "switch", get = get, set = set}
end

-- Seiten ----------------------------------------------------------------------
local views = {}

function views.list()
  local rows = {}
  if not own then rows[#rows + 1] = label("Noch keine eigene Datei: Beispiel default.lua geladen. Speichern legt " .. string.sub(path, #DIR + 1) .. " an.") end
  for i, s in ipairs(cfg.seqs) do
    rows[#rows + 1] = {type = "box", w = RW, flexFlow = lvgl.FLOW_ROW, flexPad = lvgl.PAD_SMALL, children = {
      {type = "button", w = RW - 96, text = function() return i .. " " .. (s.name or "") .. "  [" .. condText(s.start) .. "]" .. stateText(i) end,
       press = function() go({kind = "seq", i = i}) end},
      {type = "button", w = 88, text = function()
         local S = eng and not engDirty and eng.seqs[i]
         return (S and (S.state == "run" or S.state == "stopped")) and "Stopp" or "Test"
       end,
       press = function() engine():toggle(i, getTime()) end},
    }}
  end
  rows[#rows + 1] = button("+ Neuer Ablauf", function()
    cfg.seqs[#cfg.seqs + 1] = {name = "Ablauf " .. (#cfg.seqs + 1), onRelease = "finish", steps = {{t = 1, act = {}}}}
    changed(); go({kind = "seq", i = #cfg.seqs})
  end)
  rows[#rows + 1] = button("Speichern", function() save(); rebuild = true end, function() return dirty or not own end)
  rows[#rows + 1] = button("Module und Ausgangsnamen", function() go({kind = "mods"}) end)
  rows[#rows + 1] = button("Einrichtung pruefen", function() go({kind = "setup"}) end)
  page("Sequenzer v" .. (core.VERSION or "?"), rows)
end

function views.seq(v)
  local s = seqAt(v.i)
  if not s then stack[#stack] = nil; return views[top().kind](top()) end
  local rows = {
    setting("Name", {type = "textEdit", length = 16, value = s.name or "", set = function(t) s.name = t; changed() end}),
    setting("Start mit", swPicker(function() return swIndex(s.start) end,
      function(i) s.start = swCond(i); changed() end)),
    setting("Beim Ausschalten", {type = "choice", title = "Beim Ausschalten", values = RELEASE_T,
      get = function() return idx(RELEASE, s.onRelease or "finish") end,
      set = function(i) s.onRelease = RELEASE[i]; changed() end}),
    setting("Wiederholen", {type = "numberEdit", min = -1, max = 99, get = function() return s.loop or 0 end,
      set = function(n) s.loop = (n ~= 0) and n or nil; changed() end,
      -- Seite erst nach dem Bearbeiten neu aufbauen, sonst endet das Bearbeiten mitten im Drehen
      edited = function() rebuild = true end,
      display = function(n) if n < 0 then return "endlos" elseif n == 0 then return "nein" end return n .. "x" end}),
  }
  if (s.loop or 0) ~= 0 then
    rows[#rows + 1] = setting("Wiederholen ab Schritt", numEdit(1, math.max(1, #s.steps),
      function() return s.loopFrom or 1 end, function(n) s.loopFrom = (n > 1) and n or nil; changed() end))
  end
  rows[#rows + 1] = setting("Am Ende", {type = "choice", title = "Am Ende", values = ATEND_T,
    get = function() return idx(ATEND, s.atEnd or "hold") end,
    set = function(i) s.atEnd = (i > 1) and ATEND[i] or nil; changed() end})
  rows[#rows + 1] = setting("LS/GV bei Aus zuruecksetzen", {type = "toggle", get = function() return s.restore ~= false end,
    set = function(n) if n == 0 then s.restore = false else s.restore = nil end; changed() end})
  rows[#rows + 1] = setting("Rueckwaerts mit", swPicker(function() return swIndex(s.back) end,
    function(i) s.back = swCond(i); changed() end))
  rows[#rows + 1] = setting("Pause mit", swPicker(function() return swIndex(s.pause) end,
    function(i) s.pause = swCond(i); changed() end))
  rows[#rows + 1] = setting("Abbruch mit", swPicker(function() return swIndex(s.abort) end,
    function(i) s.abort = swCond(i); changed() end))
  rows[#rows + 1] = label("Schritte")
  for j, st in ipairs(s.steps) do
    rows[#rows + 1] = button(function() return j .. ". " .. stepText(st) .. ": " .. actsText(st) end,
      function() go({kind = "step", i = v.i, j = j}) end)
  end
  rows[#rows + 1] = button("+ Schritt hinzufuegen", function()
    s.steps[#s.steps + 1] = {t = 1, act = {}}; changed(); go({kind = "step", i = v.i, j = #s.steps})
  end)
  rows[#rows + 1] = button("Ablauf kopieren", function()
    local copy = deepcopy(s)
    copy.name = string.sub((s.name or "") .. " Kopie", 1, 16)
    table.insert(cfg.seqs, v.i + 1, copy); changed(); stack[#stack] = {kind = "seq", i = v.i + 1}; rebuild = true
  end)
  if v.i > 1 then
    rows[#rows + 1] = button("Nach oben schieben", function()
      cfg.seqs[v.i], cfg.seqs[v.i - 1] = cfg.seqs[v.i - 1], cfg.seqs[v.i]; v.i = v.i - 1; changed(); rebuild = true
    end)
  end
  rows[#rows + 1] = button("Ablauf loeschen", function()
    lvgl.confirm({title = "Ablauf loeschen?", message = s.name or "",
      confirm = function() table.remove(cfg.seqs, v.i); changed(); stack[#stack] = nil; rebuild = true end})
  end)
  page(s.name or "Ablauf", rows)
end

local MODE_T = {"Zeit", "Schalter", "Wert einer Quelle"}
local function stepMode(st)
  if not st.wait then return 1 end
  if st.wait.sw ~= nil or swIndex(st.wait) ~= 0 then return 2 end
  return 3
end

function views.step(v)
  local s = seqAt(v.i)
  local st = s and s.steps[v.j]
  if not st then stack[#stack] = nil; return views[top().kind](top()) end
  local rows = {
    setting("Weiter nach", {type = "choice", title = "Weiter nach", values = MODE_T,
      get = function() return stepMode(st) end,
      set = function(i)
        if i == 1 then st.wait = nil; st.tmax = nil; st.t = st.t or 1
        elseif i == 2 then st.wait = {sw = ""}; st.t = nil
        else st.wait = {srcName = "", op = ">", val = 0, pct = true}; st.t = nil end
        changed(); rebuild = true
      end}),
  }
  local mode = stepMode(st)
  if mode == 1 then
    rows[#rows + 1] = setting("Dauer", numEdit(1, 6000, function() return math.floor((st.t or 1) * 10 + 0.5) end,
      function(n) st.t = n / 10; changed() end, function(n) return fmt1(n / 10) .. " s" end))
  elseif mode == 2 then
    rows[#rows + 1] = setting("Warten auf", swPicker(function() return swIndex(st.wait) end,
      function(i) st.wait = swCond(i) or {sw = ""}; changed() end))
  else
    local w = st.wait
    rows[#rows + 1] = setting("Quelle", {type = "source",
      get = function()
        if type(w.src) == "number" then return w.src end
        if w.srcName and w.srcName ~= "" and getSourceIndex then w.src = getSourceIndex(w.srcName); return w.src or 0 end
        return 0
      end,
      set = function(i) w.src = i; w.srcName = getSourceName(i); changed() end})
    rows[#rows + 1] = setting("Vergleich", {type = "choice", title = "Vergleich", values = OPS_T,
      get = function() return idx(OPS, w.op or ">") end, set = function(i) w.op = OPS[i]; changed() end})
    rows[#rows + 1] = setting("Angabe in", {type = "choice", title = "Angabe in",
      values = {"Prozent (Knueppel, Geber, Kanal)", "Wert (Telemetrie)"},
      get = function() return w.pct and 1 or 2 end, set = function(i) w.pct = (i == 1) or nil; changed() end})
    rows[#rows + 1] = setting("Wert", numEdit(-10000, 10000, function() return math.floor((w.val or 0) * 10 + 0.5) end,
      function(n) w.val = n / 10; changed() end, function(n) return fmt1(n / 10) end))
  end
  if mode ~= 1 then
    rows[#rows + 1] = setting("Hoechstens warten", numEdit(0, 6000, function() return math.floor((st.tmax or 0) * 10 + 0.5) end,
      function(n) st.tmax = (n > 0) and n / 10 or nil; changed() end,
      function(n) if n == 0 then return "unbegrenzt" end return fmt1(n / 10) .. " s" end))
  end
  rows[#rows + 1] = setting("Bezeichnung", {type = "textEdit", length = 24, value = st.name or "",
    set = function(t) st.name = (t ~= "") and t or nil; changed() end})
  rows[#rows + 1] = label("Aktionen in diesem Schritt")
  st.act = st.act or {}
  for k, a in ipairs(st.act) do
    rows[#rows + 1] = button(function() return actText(a) end, function() go({kind = "act", i = v.i, j = v.j, k = k}) end)
  end
  rows[#rows + 1] = button("+ Aktion hinzufuegen", function()
    local adr = (mods[1] and mods[1].adr) or 8
    st.act[#st.act + 1] = {"sw", adr, 1, 1}; changed(); go({kind = "act", i = v.i, j = v.j, k = #st.act})
  end)
  rows[#rows + 1] = button("Schritt kopieren", function()
    table.insert(s.steps, v.j + 1, deepcopy(st)); changed()
    stack[#stack] = {kind = "step", i = v.i, j = v.j + 1}; rebuild = true
  end)
  if v.j > 1 then
    rows[#rows + 1] = button("Nach oben schieben", function()
      s.steps[v.j], s.steps[v.j - 1] = s.steps[v.j - 1], s.steps[v.j]; v.j = v.j - 1; changed(); rebuild = true
    end)
  end
  rows[#rows + 1] = button("Schritt loeschen", function()
    lvgl.confirm({title = "Schritt loeschen?", message = "Schritt " .. v.j,
      confirm = function() table.remove(s.steps, v.j); changed(); stack[#stack] = nil; rebuild = true end})
  end)
  page((s.name or "Ablauf") .. " > Schritt " .. v.j, rows)
end

-- Standardwerte je Aktionstyp
local function newAction(t, old)
  local adr = (old and (old[1] == "sw" or old[1] == "prop" or old[1] == "snd") and old[2]) or ((mods[1] and mods[1].adr) or 8)
  if t == "sw" then return {"sw", adr, 1, 1}
  elseif t == "prop" then return {"prop", adr, 1, 50, "r"}
  elseif t == "snd" then return {"snd", adr, 1, 1}
  elseif t == "ch" then return {"ch", 1, 0, "r"}
  elseif t == "ls" then return {"ls", 1, 1}
  elseif t == "gv" then return {"gv", 1, 0, "r"}
  elseif t == "timer" then return {"timer", 1, "reset"}
  elseif t == "say" then return {"say", "/SOUNDS/de/hallo.wav"}
  elseif t == "haptic" then return {"haptic"}
  elseif t == "start" then return {"start", 1}
  elseif t == "stop" then return {"stop", 1} end
end

local function outValues(adr)
  local v = {}
  for o = 1, 8 do v[o] = o .. " " .. outName(adr, o) end
  return v
end

local function seqValues()
  local v = {}
  for i, s in ipairs(cfg.seqs) do v[i] = i .. " " .. (s.name or "") end
  return v
end

function views.act(v)
  local s = seqAt(v.i)
  local st = s and s.steps[v.j]
  local a = st and st.act[v.k]
  if not a then stack[#stack] = nil; return views[top().kind](top()) end
  local t = a[1]
  local rows = {
    setting("Typ", {type = "choice", title = "Aktion", values = TYPES_T,
      get = function() return idx(TYPES, a[1]) end,
      set = function(i) st.act[v.k] = newAction(TYPES[i], a); changed(); rebuild = true end}),
  }
  if t == "sw" or t == "prop" or t == "snd" then
    rows[#rows + 1] = setting("Modul-Adresse", numEdit(0, 255, function() return a[2] end,
      function(n) a[2] = n; changed() end, function(n)
        local m = modOf(n)
        if m and m.name and m.name ~= "" then return n .. " " .. m.name end
        return tostring(n)
      end))
    rows[#rows + 1] = setting(t == "snd" and "Sound (Bit)" or "Ausgang", {type = "choice", title = "Ausgang",
      values = outValues(a[2]), get = function() return a[3] end, set = function(i) a[3] = i; changed() end})
  end
  if t == "sw" then
    rows[#rows + 1] = setting("Einschalten", {type = "toggle", get = function() return (a[4] or 1) ~= 0 end,
      set = function(n) a[4] = n; changed() end})
  elseif t == "prop" then
    rows[#rows + 1] = setting("Wert", numEdit(0, 100, function() return a[4] or 0 end,
      function(n) a[4] = n; changed() end, function(n) return n .. " %" end))
    rows[#rows + 1] = setting("Rampe ueber Schrittdauer", {type = "toggle", get = function() return a[5] == "r" end,
      set = function(n) a[5] = (n ~= 0) and "r" or nil; changed() end})
  elseif t == "snd" then
    rows[#rows + 1] = setting("Dauer", numEdit(1, 600, function() return math.floor((a[4] or 0.5) * 10 + 0.5) end,
      function(n) a[4] = n / 10; changed() end, function(n) return fmt1(n / 10) .. " s" end))
  elseif t == "ch" then
    rows[#rows + 1] = setting("Kanal", {type = "choice", title = "Kanal", values = {"SQ1", "SQ2", "SQ3", "SQ4", "SQ5", "SQ6"},
      get = function() return a[2] end, set = function(i) a[2] = i; changed() end})
    rows[#rows + 1] = setting("Wert", numEdit(-100, 100, function() return a[3] or 0 end,
      function(n) a[3] = n; changed() end, function(n) return n .. " %" end))
    rows[#rows + 1] = setting("Rampe ueber Schrittdauer", {type = "toggle", get = function() return a[4] == "r" end,
      set = function(n) a[4] = (n ~= 0) and "r" or nil; changed() end})
  elseif t == "ls" then
    local vals = {}
    for n = 1, 64 do
      local i = lsInfo(n)
      vals[n] = lsName(n) .. (i and ("  " .. i) or "")
    end
    rows[#rows + 1] = setting("Logikschalter", {type = "choice", title = "Logikschalter", values = vals,
      get = function() return a[2] or 1 end, set = function(i) a[2] = i; changed(); rebuild = true end})
    rows[#rows + 1] = setting("Einschalten", {type = "toggle", get = function() return (a[3] or 1) ~= 0 end,
      set = function(n) a[3] = n; changed() end})
    local info = lsInfo(a[2] or 1)
    if info and info ~= "Sticky" then
      rows[#rows + 1] = label("!! " .. lsName(a[2] or 1) .. " ist " .. info .. ". Im Modell unter Logikschalter den Typ \"Sticky\" waehlen, sonst wirkt die Aktion nicht.")
    end
  elseif t == "gv" then
    rows[#rows + 1] = setting("Variable", {type = "choice", title = "Globale Variable",
      values = {"GV1", "GV2", "GV3", "GV4", "GV5", "GV6", "GV7", "GV8", "GV9"},
      get = function() return a[2] or 1 end, set = function(i) a[2] = i; changed() end})
    rows[#rows + 1] = setting("Wert", numEdit(-1024, 1024, function() return a[3] or 0 end,
      function(n) a[3] = n; changed() end))
    rows[#rows + 1] = setting("Rampe ueber Schrittdauer", {type = "toggle", get = function() return a[4] == "r" end,
      set = function(n) a[4] = (n ~= 0) and "r" or nil; changed() end})
  elseif t == "timer" then
    rows[#rows + 1] = setting("Timer", {type = "choice", title = "Timer", values = {"Timer 1", "Timer 2", "Timer 3"},
      get = function() return a[2] or 1 end, set = function(i) a[2] = i; changed() end})
    rows[#rows + 1] = setting("Aktion", {type = "choice", title = "Timer", values = {"zuruecksetzen", "auf Zeit stellen"},
      get = function() return (type(a[3]) == "number") and 2 or 1 end,
      set = function(i) a[3] = (i == 2) and 60 or "reset"; changed(); rebuild = true end})
    if type(a[3]) == "number" then
      rows[#rows + 1] = setting("Zeit", numEdit(0, 5999, function() return a[3] end,
        function(n) a[3] = n; changed() end, timeText))
    end
  elseif t == "say" then
    local folder = string.match(a[2] or "", "^(.*)/[^/]*$") or "/SOUNDS/de"
    rows[#rows + 1] = setting("Datei", {type = "file", title = "Ansage", folder = folder, extension = ".wav",
      get = function() return string.match(a[2] or "", "([^/]*)$") end,
      set = function(f) a[2] = folder .. "/" .. f; changed() end})
  elseif t == "start" or t == "stop" then
    rows[#rows + 1] = setting("Ablauf", {type = "choice", title = "Ablauf", values = seqValues(),
      get = function() return a[2] or 1 end, set = function(i) a[2] = i; changed() end})
  end
  rows[#rows + 1] = button("Aktion loeschen", function()
    table.remove(st.act, v.k); changed(); stack[#stack] = nil; rebuild = true
  end)
  page("Aktion", rows)
end

function views.mods()
  local rows = {label("Namen gelten fuer alle Modelle. Adresse = Schalt- oder Sound-Adresse des Moduls.")}
  table.sort(mods, function(x, y) return x.adr < y.adr end)
  for m, md in ipairs(mods) do
    rows[#rows + 1] = button(function() return md.adr .. "  " .. (md.name or "") end, function() go({kind = "mod", m = m}) end)
  end
  rows[#rows + 1] = button("+ Modul hinzufuegen", function()
    local adr = 8
    while modOf(adr) do adr = adr + 1 end
    local out = {}
    for o = 1, 8 do out[o] = "" end
    mods[#mods + 1] = {adr = adr, name = "Modul " .. adr, out = out}
    changed(); go({kind = "mod", m = #mods})
  end)
  page("Module", rows)
end

function views.mod(v)
  local md = mods[v.m]
  if not md then stack[#stack] = nil; return views.mods() end
  md.out = md.out or {}
  local rows = {
    setting("Adresse", numEdit(0, 255, function() return md.adr end, function(n) md.adr = n; changed() end)),
    setting("Name", {type = "textEdit", length = 20, value = md.name or "", set = function(t) md.name = t; changed() end}),
  }
  for o = 1, 8 do
    rows[#rows + 1] = setting("Ausgang " .. o, {type = "textEdit", length = 16, value = md.out[o] or "",
      set = function(t) md.out[o] = t; changed() end})
  end
  rows[#rows + 1] = button("Modul loeschen", function()
    table.remove(mods, v.m); changed(); stack[#stack] = nil; rebuild = true
  end)
  page(md.name or "Modul", rows)
end

function views.setup()
  local crsf = crossfireTelemetryPush()
  local rq = math.floor(getValue("RQly") or 0)
  local rows = {
    label((core and "OK" or "FEHLT") .. "  seqcore.lua, seqfile.lua"),
    label("Datei: " .. path .. (own and "" or " (noch nicht gespeichert)")),
    label((crsf ~= nil and "OK  CRSF/ELRS-Modul aktiv") or "!!  Kein CRSF/ELRS-Modul aktiv"),
    label((rq > 0 and ("OK  Telemetrie RQly " .. rq)) or "!!  Keine Telemetrie (RQly), Empfaenger an?"),
    label("Im Betrieb: Modell > Benutzerdefinierte Skripte > Skript 'seq' eintragen."),
    label("Kanaele: im Mischer Quelle SQ1-SQ6. Solange das Werkzeug offen ist, pausiert 'seq'."),
    label(function() return "Testlauf: " .. frames .. " CRSF-Befehle gesendet" end),
  }
  for _, n in ipairs(file.usedLS(cfg)) do
    local i = lsInfo(n)
    if i then rows[#rows + 1] = label((i == "Sticky" and "OK  " or "!!  ") .. lsName(n) .. " " .. i .. (i == "Sticky" and "" or ": Typ Sticky noetig")) end
  end
  page("Einrichtung", rows)
end

-- EdgeTX-Schnittstelle -----------------------------------------------------------
local function init()
  local e1, e2
  core, e1 = lib("seqcore.lua")
  file, e2 = lib("seqfile.lua")
  if not core or not file then
    lvgl.build({{type = "page", title = "Sequenzer", children = {
      {type = "label", text = "Fehlt: /SCRIPTS/SEQ/seqcore.lua oder seqfile.lua", w = RW}}}})
    rebuild = false
    return
  end
  local info = model.getInfo()
  modelName = (info and info.name) or ""
  local err
  cfg, path, own, err = file.loadModel(modelName)
  if type(cfg) ~= "table" then cfg = file.empty() end
  cfg.seqs = cfg.seqs or {}
  local m = file.load(DIR .. "module.lua")
  mods = (m and m.modules) or cfg.modules or {}
  stack = {{kind = "list"}}
  rebuild = true
end

local function run(event)
  if not file then return 0 end
  if quit then return 1 end
  if eng and not engDirty then eng:tick(getTime()) end
  if event == EVT_VIRTUAL_NEXT_PAGE and top().kind == "list" then go({kind = "setup"}) end
  if rebuild then
    rebuild = false
    lvgl.clear()
    views[top().kind](top())
  end
  return 0
end

return {init = init, run = run, useLvgl = true}
