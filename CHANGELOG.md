# Changelog

## v0.5.1 (2026-12-28)

- Für EdgeTX 3.0 (PR #7611, `==` zwischen Kommazahl und Ganzzahl jetzt streng): Kommazahlen wie 1,5 s werden auf jeder Version richtig gespeichert (vorher konnte ein älteres EdgeTX daraus „1“ machen)
- Bedingungen „gleich“ und „ungleich“ vergleichen mit Toleranz 0,05 (halbe Editor-Auflösung), damit Telemetrie wie 7,4 V und Prozentwerte auf alten und neuen Versionen gleich wirken

## v0.5.0 (2026-12-27)

- Neue Aktionen für Modell-Elemente: Logikschalter (`{"ls", Nr, 0/1}`, Typ Sticky, über `setStickySwitch`), Globale Variable (`{"gv", Nr, Wert, "r"}`, auch als Rampe, in der gerade gültigen Flugphase) und Timer (`{"timer", Nr, "reset"/Sekunden}`)
- Logikschalter und GV werden nur bei Änderung geschrieben; ist der Puffer für Sticky-Schalter voll, versucht es der Sequenzer im nächsten Durchlauf
- Neue Ablauf-Einstellung „LS/GV bei Aus zurücksetzen“ (`restore`, ab Werk an): Bei Aus, Abbruch und rückwärts am Anfang bekommen Logikschalter und GV wieder den Wert vor dem Start
- Editor am Sender und am PC: neue Aktionen, Logikschalter mit Typ aus dem Modell, Warnung wenn nicht Sticky, GV-Namen aus der Modelldatei (PC); „Einrichtung prüfen“ meldet die verwendeten Logikschalter
- Gemeinsame Sender-Schnittstelle `seqfile.radioIO()` für Mixer-Skript und Werkzeug
- Beispiel „Kran laden“ (SD): Geber übernehmen mit L10 und SQ2, GV1 als Hydraulik
- Prüfstand zeigt Logikschalter L10/L11 und GV1–4; README-Abschnitt „Modell-Elemente steuern“

## v0.4.0 (2026-12-23)

- Editor am PC: `docs/editor/index.html` auf GitHub Pages (Chrome/Edge, Sender per USB als Laufwerk). Liest Modellnamen aus `MODELS/`, Abläufe und Modulnamen aus `SCRIPTS/SEQ/`, Ansagen aus `SOUNDS/`; Zeitleiste aller Schritte, Abläufe in andere Modelle kopieren, Speichern mit `.bak` und Kontrolllesen
- Der PC-Editor nutzt `seqfile.lua` über Fengari (`editor/bridge.lua`, `editor/seqlib.js`), schreibt also genau wie der Sender
- Tests für den PC-Editor (`tests/test_editor_pc.js`), CI prüft, ob die Seite aktuell ist
- Editor am Sender auf dem TX16S getestet
- Download: Jede neue Version erzeugt automatisch ein GitHub-Release mit `RC-Sequenzer-SD-Karte.zip` (nur entpacken auf die SD-Karte, LIESMICH.txt dabei)

## v0.3.0 (2026-12-23)

- Editor am Sender im Werkzeug „Sequenzer“ (LVGL-Menü, EdgeTX ab 2.11): Abläufe anlegen, kopieren, verschieben, löschen; Startschalter, Ausschaltverhalten, Wiederholen, Rückwärts/Pause/Abbruch; Schritte mit Zeit, Schalter oder Quellwert und Höchstwartezeit; Aktionen Schalten, Dimmen, Sound, Kanal, Ansage, Vibration, Ablauf starten/stoppen
- Speichern schreibt `/SCRIPTS/SEQ/<Modell>.lua` (vorige Fassung als `.bak`); Modul- und Ausgangsnamen in `/SCRIPTS/SEQ/module.lua`
- Neue Datei `SCRIPTS/SEQ/seqfile.lua`: Laden, Auflösen von Schalter- und Quellnamen, Schreiben der Ablaufdatei
- Bedingungen mit Schaltern (`sw = "SD↓"`) und Quellen per Name (`srcName`), Werte in Prozent (`pct`)
- `seq` lädt die Ablaufdatei nach dem Schließen des Werkzeugs neu, das Widget liest die Namen neu
- Prüfstand zeigt den Editor (vereinfachte LVGL-Darstellung), gespeicherte Datei erscheint im Textfeld
- Editor: Modul-Adresse ohne Namen zeigt nur die Zahl
- README mit Bildern von Widget und Editor
- Tests für den Editor mit nachgebauter LVGL-Schnittstelle (prüft auch Parameter und `lvgl.clear()` in Callbacks)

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
