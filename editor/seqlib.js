// RC-Sequenzer-EdgeTX: Hilfen fuer den Editor am PC (Browser und Node-Tests)
// SPDX-License-Identifier: GPL-3.0-or-later
// Autor: PiperPilot
(function (root) {
  'use strict';
  function luaStr(s) {
    return '"' + String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\r/g, '\\r') + '"';
  }
  // JavaScript-Wert -> Lua-Tabellentext (wird in Lua mit load() gelesen)
  function toLua(v) {
    if (v === null || v === undefined) return 'nil';
    if (typeof v === 'boolean') return v ? 'true' : 'false';
    if (typeof v === 'number') return isFinite(v) ? String(v) : '0';
    if (typeof v === 'string') return luaStr(v);
    if (Array.isArray(v)) return '{' + v.filter(x => x !== undefined && x !== null).map(toLua).join(', ') + '}';
    const parts = [];
    for (const k of Object.keys(v)) {
      if (v[k] === undefined || v[k] === null || !/^[A-Za-z_]\w*$/.test(k)) continue;
      parts.push(k + ' = ' + toLua(v[k]));
    }
    return '{' + parts.join(', ') + '}';
  }
  // Startet Fengari mit seqfile.lua und bridge.lua. F = {lua, lauxlib, lualib, to_luastring}
  function createBridge(F, seqfileSrc, bridgeSrc) {
    const {lua, lauxlib, lualib, to_luastring} = F;
    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);
    function chunk(src, name) {
      if (lauxlib.luaL_loadbuffer(L, to_luastring(src), null, to_luastring('=' + name)) !== lua.LUA_OK ||
          lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
        const m = lua.lua_tojsstring(L, -1); lua.lua_pop(L, 1); throw new Error(m);
      }
    }
    chunk('getmetatable("").__index = nil', 'edgetx');  // wie am Sender: keine String-Methoden
    lua.lua_pop(L, 1);
    chunk(seqfileSrc, 'seqfile.lua');
    lua.lua_setglobal(L, to_luastring('SEQFILE'));
    chunk(bridgeSrc, 'bridge.lua');
    lua.lua_pop(L, 1);
    function call(fn, ...args) {
      lua.lua_getglobal(L, to_luastring(fn));
      for (const a of args) lua.lua_pushstring(L, to_luastring(String(a ?? '')));
      if (lua.lua_pcall(L, args.length, 1, 0) !== lua.LUA_OK) {
        const m = lua.lua_tojsstring(L, -1); lua.lua_pop(L, 1); throw new Error(m);
      }
      const r = lua.lua_tojsstring(L, -1); lua.lua_pop(L, 1); return r;
    }
    return {
      parse: (text, name) => JSON.parse(call('BR_parse', text, name || 'Datei')),
      serialize: (cfg, title) => call('BR_serialize', toLua(cfg), title || ''),
      modules: list => call('BR_modules', toLua(list)),
      fileName: model => call('BR_fileName', model),
    };
  }
  // Schalter wie EdgeTX sie nennt: SA + Pfeil (U+0082 hoch, U+0083 runter) oder "-" (Mitte)
  const SW_UP = '\u0082', SW_DOWN = '\u0083';
  function swLabel(n) { return String(n || '').replace(/\u0082/g, '↑').replace(/\u0083/g, '↓'); }
  // Alte Schreibweise {src="sa", op=">", val=0} in einen Schalternamen umsetzen
  function legacySwitch(c) {
    if (!c || c.sw || typeof c.src !== 'string' || !/^s[a-h]$/i.test(c.src)) return null;
    const s = c.src.toUpperCase(), v = Number(c.val || 0);
    if (c.op === '>' && v >= 0) return s + SW_DOWN;
    if (c.op === '<' && v <= 0) return s + SW_UP;
    if (c.op === '=' && v === 0) return s + '-';
    return null;
  }
  // Modellname aus einer EdgeTX-Modelldatei (MODELS/modelXX.yml)
  function modelNameFromYaml(text) {
    const m = /^header:\s*\r?\n(?:[ \t]+.*\r?\n)*?[ \t]+name:\s*("?)(.*?)\1\s*$/m.exec(text);
    return m ? m[2] : null;
  }
  // Eintraege eines Abschnitts (logicalSw:, gvars:) einer Modelldatei: {Nummer: {feld: wert}}
  function yamlSection(text, key) {
    const r = {}, lines = String(text || '').split(/\r?\n/);
    let i = lines.findIndex(l => l.replace(/\s+$/, '') === key + ':');
    if (i < 0) return r;
    let cur = null, ind = -1;
    for (i++; i < lines.length; i++) {
      const l = lines[i];
      if (!l.trim()) continue;
      const lead = l.length - l.trimStart().length;
      if (lead === 0) break;
      const m = /^\s*(\d+):\s*$/.exec(l);
      if (m && (ind < 0 || lead <= ind)) { ind = lead; cur = r[+m[1]] = {}; continue; }
      const f = /^\s*([A-Za-z_]\w*):\s*"?(.*?)"?\s*$/.exec(l);
      if (f && cur) cur[f[1]] = f[2];
    }
    return r;
  }
  // Logikschalter des Modells: {1: 'STICKY', 5: 'VPOS', ...} (Nummer ab 1 = L01)
  function logicalSwitchesFromYaml(text) {
    const r = {}, sec = yamlSection(text, 'logicalSw');
    for (const k in sec) if (sec[k].func) r[+k + 1] = sec[k].func.replace(/^FUNC_/, '');
    return r;
  }
  // Namen der globalen Variablen: {1: 'Kran', ...}
  function gvarNamesFromYaml(text) {
    const r = {}, sec = yamlSection(text, 'gvars');
    for (const k in sec) if (sec[k].name) r[+k + 1] = sec[k].name;
    return r;
  }
  const api = {toLua, createBridge, swLabel, legacySwitch, modelNameFromYaml, logicalSwitchesFromYaml,
               gvarNamesFromYaml, SW_UP, SW_DOWN};
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.SeqLib = api;
})(typeof window !== 'undefined' ? window : globalThis);
