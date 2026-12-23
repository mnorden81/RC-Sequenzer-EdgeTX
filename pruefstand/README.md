# Prüfstand

`pruefstand.html` ist eine einzelne Datei: im Browser öffnen (Doppelklick), keine Installation nötig.

Darin läuft der echte Code aus `SCRIPTS/MIXES/seq.lua`, `SCRIPTS/SEQ/seqcore.lua` und dem Werkzeug `SCRIPTS/TOOLS/Sequenzer.lua` mit Fengari (Lua 5.3 wie EdgeTX). Nachgebaut sind:

- Sender: Schalter SA bis SD, Gas auf CH1, ELRS-Telemetrie RQly und RxBt, Anzeige der Abläufe
- Multiswitch auf Adresse 8 (Schalten und Prozent), Soundmodul mit Sound-Adresse 9
- Kanäle SQ1 bis SQ6, CRSF-Monitor mit allen gesendeten WM-Befehlen
- Ablaufdatei zum Bearbeiten (wird im Browser gemerkt)

Nach jeder Änderung an den Lua-Dateien oder an `template.html`:

```
python3 pruefstand/build.py
```

Die Prüfung auf GitHub (`build.py --check`) schlägt fehl, wenn `pruefstand.html` nicht neu erzeugt wurde.
