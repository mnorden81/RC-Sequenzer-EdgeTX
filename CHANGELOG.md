# Changelog

## v0.2.0 (2026-12-14)

- Neues Werkzeug `SCRIPTS/TOOLS/Sequenzer.lua` (Sender: SYS > Werkzeuge > Sequenzer): Liste der Abläufe mit Zustand und Fortschritt, Testlauf mit ENTER oder Antippen, Seite „Einrichtung“ prüft seqcore, Ablaufdatei, CRSF-Modul und Telemetrie
- Neues Widget `WIDGETS/Sequenzer/main.lua`: Kachel mit Zustand und Fortschritt der Abläufe, im Vollbild Start/Stopp mit ENTER oder Antippen; Austausch mit `seq` über ShmVar 7–16 (Einstellung `shm`)
- Fehler behoben: `text:gsub(...)` gibt es in EdgeTX nicht (keine String-Methoden), Werkzeug und Mixer-Skript brachen beim Start ab. Jetzt `string.gsub(...)`; Tests und Prüfstand schalten String-Methoden wie am Sender ab
- Fehler behoben: Schrift zu groß und Zeilen übereinander (Rückmeldung TX16S). In EdgeTX ergibt BOLD + SMLSIZE die große Schrift MIDSIZE; Schriftgrößen werden nicht mehr addiert, Abstände passen zu den Schrifthöhen. Tests prüfen Schriftart und Zeilenabstand, Prüfstand nutzt die Schriftgrößen des Senders
- Hinweis bei fehlender Modell-Ablaufdatei verständlicher
- Fehler behoben: Ohne Empfänger (keine RQly-Telemetrie) galt sofort „Funk weg“ und kein Ablauf startete. Die Überwachung wird jetzt erst scharf, wenn Telemetrie einmal da war
- seqcore: `toggle()` zum Starten/Stoppen von Hand, Status meldet `armed`
- Prüfstand zeigt das Werkzeug auf dem nachgebauten Senderbildschirm (Mixer-Skript pausiert dabei wie am Sender)
- Tests für Werkzeug, Überwachung und Handstart

## v0.1.0 (2026-12-14)

- Ablauf-Engine `SCRIPTS/SEQ/seqcore.lua` und Mixer-Skript `SCRIPTS/MIXES/seq.lua`: Schritte nach Zeit oder Bedingung, Rampen, Sound-Impulse, Schleifen, Rückwärts, Pause, Abbruch, Halt bei Funkausfall mit Neusenden
- WM-Befehle wie Wilhelms Widget: 0xA1/0x07 (eine Adresse), 0x09 (bis 7 Adressen), 0x02 (Prozent), Stand alle 1 s wiederholt
- Beispiel `SCRIPTS/SEQ/default.lua` (Ablegen, Feuerlöschboot, Anker werfen) mit eigenen Adressen 8 und 9
- Prüfstand `pruefstand/pruefstand.html` mit dem echten Lua-Code im Browser
- Tests `tests/test_core.lua` (Fengari, Lua 5.3), Prüfung auf GitHub

## v0.01 (2026-12-14)

- Repo angelegt: README, Lizenz GPL-3.0, Konzept mit Vorschau unter docs/konzept.html
