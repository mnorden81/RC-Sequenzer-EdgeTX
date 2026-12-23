// Prueft die Bruecke des Editors am PC (editor/seqlib.js + bridge.lua) mit Fengari
const fs = require('fs');
const path = require('path');
const F = require('fengari');
const S = require('../editor/seqlib.js');
const root = path.resolve(__dirname, '..');
const rd = p => fs.readFileSync(path.join(root, p), 'utf8');
let n = 0, bad = 0;
function check(name, ok, info) { n++; if (!ok) { bad++; console.error('FEHLER: ' + name + (info ? ' -> ' + info : '')); } }

const br = S.createBridge(F, rd('SCRIPTS/SEQ/seqfile.lua'), rd('editor/bridge.lua'));
const cfg = br.parse(rd('SCRIPTS/SEQ/default.lua'), 'default.lua');
check('Beispiel hat 3 Ablaeufe', cfg.seqs.length === 3);
check('Aktion bleibt Liste', JSON.stringify(cfg.seqs[0].steps[1].act[1]) === '["prop",8,4,60,"r"]', JSON.stringify(cfg.seqs[0].steps[1].act));
check('Kommazahl bleibt', cfg.seqs[0].steps[2].act[0][3] === 1.5);

cfg.seqs[0].start = {sw: 'SA' + S.SW_DOWN};
cfg.seqs[0].steps.push({name: 'Neu "x"', wait: {srcName: 'Thr', op: '>', val: 50, pct: true}, tmax: 10, act: [['say', '/SOUNDS/de/ä.wav']]});
const text = br.serialize(cfg, 'Sea Commader');
check('Kopfzeile mit Modellname', text.includes('fuer Modell "Sea Commader"'));
check('Schalter mit Pfeil (UTF-8 wie EdgeTX)', Buffer.from(text, 'utf8').includes(Buffer.from('"SA\xc2\x83"', 'latin1')));
const back = br.parse(text);
check('Rundweg: Schalter', back.seqs[0].start.sw === 'SA' + S.SW_DOWN, JSON.stringify(back.seqs[0].start));
check('Rundweg: Anfuehrungszeichen im Namen', back.seqs[0].steps[8].name === 'Neu "x"');
check('Rundweg: Prozent und Umlaut', back.seqs[0].steps[8].wait.pct === true && back.seqs[0].steps[8].act[0][1] === '/SOUNDS/de/ä.wav');
check('Rundweg: gleicher Text', br.serialize(back, 'Sea Commader') === text);

// Datei, wie sie der Editor am Sender schreibt, wird gleich gelesen
const mods = br.modules([{adr: 8, name: 'Licht', out: ['Positionslichter', 'Radar', '', '', '', '', '', '']}]);
check('module.lua lesbar', br.parse(mods).modules[0].out[1] === 'Radar', mods);
check('Dateiname wie am Sender', br.fileName('Sea Commader') === '/SCRIPTS/SEQ/Sea_Commader.lua' && br.fileName('Feuerlöschboot') === '/SCRIPTS/SEQ/Feuerl__schboot.lua', br.fileName('Feuerlöschboot'));
check('Alte Schalterbedingung', S.legacySwitch({src: 'sa', op: '>', val: 0}) === 'SA' + S.SW_DOWN && S.swLabel('SA' + S.SW_UP) === 'SA↑');
check('Modellname aus YAML', S.modelNameFromYaml('semver: 2.11\nheader:\n  name: "Sea Commader"\n  bitmap: ""\n') === 'Sea Commader' &&
      S.modelNameFromYaml('header:\r\n  name: Schlepper Hans\r\n') === 'Schlepper Hans');
let err = '';
try { br.parse('return {seqs = {'); } catch (e) { err = e.message; }
check('Kaputte Datei meldet Fehler', err.length > 0);
try { br.parse('os.remove("x") return {}'); err = ''; } catch (e) { err = e.message; }
check('Datei laeuft ohne Zugriff auf os/io', err.length > 0);

console.log(`Editor am PC: ${n} Pruefungen, ${bad} Fehler`);
if (bad) process.exit(1);
