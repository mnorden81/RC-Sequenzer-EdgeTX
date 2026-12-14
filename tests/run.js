// Startet tests/test_core.lua mit Fengari (Lua 5.3 wie EdgeTX). Aufruf: node tests/run.js
const path = require('path');
const {lua, lauxlib, lualib, to_luastring} = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const root = path.resolve(__dirname, '..');
process.chdir(root);
for (const f of ['tests/test_core.lua', 'tests/test_tool.lua', 'tests/test_widget.lua']) {
  const st = lauxlib.luaL_dofile(L, to_luastring(f));
  if (st !== lua.LUA_OK) {
    console.error(lua.lua_tojsstring(L, -1));
    process.exit(1);
  }
}
