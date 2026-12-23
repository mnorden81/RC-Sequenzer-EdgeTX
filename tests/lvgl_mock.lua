-- Nachbau der EdgeTX-LVGL-Lua-API (nur was das Werkzeug nutzt) fuer Tests und Pruefstand.
-- Prueft dabei typische Fehler: unbekannte Typen, falsche Parameter, lvgl.clear() im Callback.
local MOCK = {root = {}, errors = {}, nextId = 0, byId = {}, inCallback = false, dialog = nil, msg = nil}

local KNOWN = {page = true, setting = true, button = true, label = true, box = true, choice = true,
               numberEdit = true, textEdit = true, toggle = true, switch = true, source = true, file = true}

local function err(s) MOCK.errors[#MOCK.errors + 1] = s end

local function check(n)
  local t = n.type
  if not KNOWN[t] then err("unbekannter Typ " .. tostring(t)); return end
  local function fn(k, need)
    local v = n[k]
    if v == nil then if need then err(t .. ": " .. k .. " fehlt") end return end
    if type(v) ~= "function" then err(t .. ": " .. k .. " muss eine Funktion sein") end
  end
  local function strOrFn(k)
    local v = n[k]
    if v ~= nil and type(v) ~= "string" and type(v) ~= "function" then err(t .. ": " .. k .. " muss Text oder Funktion sein") end
  end
  if t == "page" then strOrFn("title"); strOrFn("subtitle"); fn("back")
  elseif t == "setting" then strOrFn("title")
  elseif t == "button" then strOrFn("text"); fn("press", true); fn("active")
  elseif t == "label" then strOrFn("text")
  elseif t == "choice" then
    if type(n.values) ~= "table" then err("choice: values fehlt") end
    fn("get", true); fn("set", true)
  elseif t == "numberEdit" then
    fn("get", true); fn("set"); fn("display"); fn("edited")
    if type(n.min) ~= "number" or type(n.max) ~= "number" or n.min > n.max then err("numberEdit: min/max") end
    if math.type and ((n.min and math.type(n.min) ~= "integer") or (n.max and math.type(n.max) ~= "integer")) then err("numberEdit: min/max ganzzahlig") end
  elseif t == "textEdit" then
    if n.value ~= nil and type(n.value) ~= "string" and type(n.value) ~= "function" then err("textEdit: value") end
    if n.length and (n.length < 1 or n.length > 128) then err("textEdit: length 1-128") end
    fn("set")
  elseif t == "toggle" then fn("get", true); fn("set", true)
  elseif t == "switch" or t == "source" then fn("get", true); fn("set", true)
  elseif t == "file" then fn("set", true)
  end
end

local function build(defs, parent)
  for _, d in ipairs(defs) do
    MOCK.nextId = MOCK.nextId + 1
    local n = {id = MOCK.nextId, children = {}}
    for k, v in pairs(d) do if k ~= "children" then n[k] = v end end
    MOCK.byId[n.id] = n
    check(n)
    parent[#parent + 1] = n
    if d.children then build(d.children, n.children) end
  end
end

lvgl = {
  FLOW_COLUMN = 1, FLOW_ROW = 0, PAD_TINY = 2, PAD_SMALL = 4, PAD_MEDIUM = 6, PAD_LARGE = 8,
  SW_ALL = 0xFFFF, SRC_ALL = 0xFFFFFFFF,
  build = function(defs) build(defs, MOCK.root); return {} end,
  clear = function()
    if MOCK.inCallback then err("lvgl.clear() in einem Callback (kann den Sender abstuerzen lassen)") end
    MOCK.root = {}; MOCK.byId = {}
  end,
  confirm = function(p) MOCK.dialog = p end,
  message = function(p) MOCK.msg = p end,
}

-- Hilfen fuer Tests ---------------------------------------------------------------
local function walk(list, f)
  for _, n in ipairs(list) do f(n); walk(n.children, f) end
end
MOCK.walk = function(f) walk(MOCK.root, f) end

local function call(f, ...)
  MOCK.inCallback = true
  local ok, r = pcall(f, ...)
  MOCK.inCallback = false
  if not ok then err("Fehler im Callback: " .. tostring(r)) end
  return r
end
MOCK.call = call

function MOCK.text(n, key)
  local v = n[key or "text"]
  if type(v) == "function" then return call(v) end
  return v
end

-- Alle Texte der aktuellen Seite (fuer Pruefungen)
function MOCK.screen()
  local t = {}
  MOCK.walk(function(n)
    for _, k in ipairs({"title", "subtitle", "text"}) do
      local v = MOCK.text(n, k)
      if type(v) == "string" then t[#t + 1] = v end
    end
    if n.type == "textEdit" then t[#t + 1] = MOCK.text(n, "value") or "" end
  end)
  return table.concat(t, " | ")
end

function MOCK.button(pattern)
  local found
  MOCK.walk(function(n)
    if not found and n.type == "button" then
      local s = MOCK.text(n) or ""
      if string.find(s, pattern, 1, true) then found = n end
    end
  end)
  return found
end

function MOCK.press(pattern)
  local b = MOCK.button(pattern)
  if not b then err("Knopf nicht gefunden: " .. pattern); return end
  if b.active and not call(b.active) then err("Knopf gesperrt: " .. pattern); return end
  call(b.press)
end

-- Bedienelement einer Einstellungszeile
function MOCK.control(title)
  local found
  MOCK.walk(function(n)
    if not found and n.type == "setting" and MOCK.text(n, "title") == title then found = n.children[1] end
  end)
  if not found then err("Einstellung nicht gefunden: " .. title) end
  return found
end

function MOCK.set(title, v)
  local c = MOCK.control(title)
  if c and c.set then call(c.set, v) end
  if c and c.edited then call(c.edited, v) end
end

function MOCK.get(title)
  local c = MOCK.control(title)
  if not c then return nil end
  if c.type == "textEdit" then return MOCK.text(c, "value") end
  return c.get and call(c.get)
end

-- Anzeige eines numberEdit/choice wie am Sender
function MOCK.shown(title)
  local c = MOCK.control(title)
  if not c then return nil end
  local v = c.get and call(c.get)
  if c.type == "numberEdit" and c.display then return call(c.display, v) end
  if c.type == "choice" then return c.values[v] end
  return v
end

function MOCK.back()
  local p = MOCK.root[1]
  if p and p.back then call(p.back) end
end

return MOCK
