# Changelog

## v0.1.0 (2026-12-14)

- Ablauf-Engine `SCRIPTS/SEQ/seqcore.lua` und Mixer-Skript `SCRIPTS/MIXES/seq.lua`: Schritte nach Zeit oder Bedingung, Rampen, Sound-Impulse, Schleifen, Rückwärts, Pause, Abbruch, Halt bei Funkausfall mit Neusenden
- WM-Befehle wie Wilhelms Widget: 0xA1/0x07 (eine Adresse), 0x09 (bis 7 Adressen), 0x02 (Prozent), Stand alle 1 s wiederholt
- Beispiel `SCRIPTS/SEQ/default.lua` (Ablegen, Feuerlöschboot, Anker werfen) mit eigenen Adressen 8 und 9
- Prüfstand `pruefstand/pruefstand.html` mit dem echten Lua-Code im Browser
- Tests `tests/test_core.lua` (Fengari, Lua 5.3), Prüfung auf GitHub

## v0.01 (2026-12-14)

- Repo angelegt: README, Lizenz GPL-3.0, Konzept mit Vorschau unter docs/konzept.html
