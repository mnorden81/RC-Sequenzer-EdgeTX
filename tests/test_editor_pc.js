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
check('Beispiel hat 4 Ablaeufe', cfg.seqs.length === 4);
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
// v0.5: Logikschalter, GV, Timer aus der Modelldatei und im Rundweg
const yml = 'semver: 2.11.2\nheader:\n  name: "Kranschiff"\ngvars:\n   2:\n      name: "Kran"\n      min: 0\nlogicalSw:\n   0:\n      func: FUNC_VPOS\n      def: "I0,0"\n   9:\n      func: FUNC_STICKY\n      def: "SA0,SB0"\n      andsw: "NONE"\nflightModeData:\n   0:\n      name: ""\n';
const lsm = S.logicalSwitchesFromYaml(yml);
check('LS aus YAML: L10 Sticky, L01 VPOS', lsm[10] === 'STICKY' && lsm[1] === 'VPOS' && !lsm[2], JSON.stringify(lsm));
check('GV-Namen aus YAML', S.gvarNamesFromYaml(yml)[3] === 'Kran', JSON.stringify(S.gvarNamesFromYaml(yml)));
const k = {seqs: [{name: 'Kran', restore: false, steps: [{t: 2, act: [['ls', 10, 1], ['gv', 3, -40, 'r'], ['timer', 2, 'reset'], ['timer', 1, 90]]}]}]};
const kt = br.serialize(k, 'Kranschiff');
const kb = br.parse(kt);
check('Rundweg LS/GV/Timer', JSON.stringify(kb.seqs[0].steps[0].act) === '[["ls",10,1],["gv",3,-40,"r"],["timer",2,"reset"],["timer",1,90]]', JSON.stringify(kb.seqs[0].steps[0].act));
check('Rundweg restore = false', kb.seqs[0].restore === false && kt.includes('restore = false'), kt);
const page = rd('docs/editor/index.html');
check('Seite kennt Logikschalter/GV/Timer', page.includes("['ls','Logikschalter (Sticky)']") && page.includes('sRestore'));

// Altes EdgeTX verglich Float == Integer abgerundet (vor PR #7611). Fengari rechnet
// streng, darum prueft der Test den Quelltext auf die anfaelligen Vergleiche.
check('seqfile num(): kein v == math.floor(v)', !rd('SCRIPTS/SEQ/seqfile.lua').includes('if v == math.floor(v)'));
check('seqcore test(): kein v == val', !/return v [=~]= val/.test(rd('SCRIPTS/SEQ/seqcore.lua')));
check('Kommazahl 1.5 im Rundweg', br.serialize({seqs: [{name: 'x', steps: [{t: 1.5, act: []}]}]}, '').includes('{t = 1.5'));

let err = '';
try { br.parse('return {seqs = {'); } catch (e) { err = e.message; }
check('Kaputte Datei meldet Fehler', err.length > 0);
try { br.parse('os.remove("x") return {}'); err = ''; } catch (e) { err = e.message; }
check('Datei laeuft ohne Zugriff auf os/io', err.length > 0);

console.log(`Editor am PC: ${n} Pruefungen, ${bad} Fehler`);
if (bad) process.exit(1);
