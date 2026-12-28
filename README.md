# RC-Sequenzer-EdgeTX

Sequenzer als Lua-Skript für EdgeTX, gedacht für RC-Schiffsmodelle und Funktionsmodellbau.

Ein Schalter startet einen Ablauf aus Schritten. Jeder Schritt schaltet Ausgänge an Multiswitch- und Soundmodulen, dimmt, bewegt Servos, löst Sounds aus, setzt Logikschalter, globale Variablen und Timer im Modell und wartet danach eine Zeit oder auf eine Bedingung (Schalter, Gas, Telemetrie). Die Befehle gehen als WM-Schaltbefehle (Protokoll von Wilhelm Meier) über CRSF und ELRS direkt an die Module.

**Stand:** v0.5.0, Ablauf-Skript mit Logikschaltern, GV und Timern, Editor am Sender, Editor am PC, Widget „Sequenzer“ und Prüfstand. Werkzeug, Widget und Editor am Sender laufen auf dem TX16S.

**[Editor am PC öffnen](https://mnorden81.github.io/RC-Sequenzer-EdgeTX/editor/)** (Chrome oder Edge, Sender per USB)

## Download und Installation

**[RC-Sequenzer-SD-Karte.zip herunterladen](https://github.com/mnorden81/RC-Sequenzer-EdgeTX/releases/latest/download/RC-Sequenzer-SD-Karte.zip)** (neueste Version, [alle Versionen](https://github.com/mnorden81/RC-Sequenzer-EdgeTX/releases))

1. Sender per USB anstecken und am Sender „USB-Speicher (SD)“ wählen, oder die SD-Karte in den PC stecken.
2. Die ZIP in das **Hauptverzeichnis der SD-Karte** entpacken. Die Ordner `SCRIPTS` und `WIDGETS` gibt es dort schon, die Dateien kommen dazu. Beim Update „Dateien ersetzen“ wählen: Eigene Abläufe und Modulnamen sind nicht in der ZIP und bleiben erhalten.
3. Am Sender: Werkzeug unter SYS > Werkzeuge > Sequenzer, Mixer-Skript `seq` im Modell eintragen, Widget „Sequenzer“ optional auf den Hauptbildschirm.

Die Ordner im Repo sind genauso aufgebaut wie auf der SD-Karte (`SCRIPTS/…`, `WIDGETS/…`). Wer mag, kopiert sie auch direkt von hier. Konzept: [docs/konzept.html](docs/konzept.html)

## Bilder

| Widget auf dem Hauptbildschirm | Widget im Vollbild |
|---|---|
| ![Widget](docs/bilder/1-widget.jpg) | ![Widget Vollbild](docs/bilder/2-widget-vollbild.jpg) |

| Editor: Liste | Ablauf | Schritt | Aktion |
|---|---|---|---|
| ![Liste](docs/bilder/3-editor-liste.jpg) | ![Ablauf](docs/bilder/4-editor-ablauf.jpg) | ![Schritt](docs/bilder/5-editor-schritt.jpg) | ![Aktion](docs/bilder/6-editor-aktion.jpg) |

Aufgenommen im Prüfstand. Der Editor ist dort vereinfacht dargestellt, am Sender sieht er im EdgeTX-Stil aus.

## Prüfstand (im Browser)

[pruefstand/pruefstand.html](pruefstand/pruefstand.html) im Browser öffnen (im lokalen Ordner per Doppelklick). Darin läuft der echte Lua-Code mit nachgebautem Sender, Multiswitch, Soundmodul und CRSF-Monitor. Siehe [pruefstand/README.md](pruefstand/README.md).

## Einrichtung am Sender

1. Die SD-Karten-ZIP wie oben entpacken. Danach liegen dort `/SCRIPTS/MIXES/seq.lua`, `/SCRIPTS/SEQ/seqcore.lua`, `seqfile.lua`, `seqedit.lua`, `default.lua`, `/SCRIPTS/TOOLS/Sequenzer.lua` und `/WIDGETS/Sequenzer/main.lua`. Eigene Abläufe stehen in `/SCRIPTS/SEQ/<Modellname>.lua` (Sonderzeichen im Namen werden zu `_`); der Editor legt die Datei selbst an.
2. **Werkzeug mit Editor:** Am Sender SYS-Taste, Seite „Werkzeuge“, „Sequenzer“ öffnen. Siehe „Abläufe am Sender bearbeiten“ unten. Ohne LVGL (EdgeTX vor 2.11, Schwarz-Weiß-Sender) zeigt das Werkzeug nur die Liste mit Testlauf.
3. **Betrieb:** Im Modell unter „Benutzerdefinierte Skripte“ (Mixer-Skripte) `seq` eintragen. Erst dann laufen die Abläufe im Hintergrund über die Schalter.
4. **Widget (optional):** Hauptbildschirm einrichten, Widget „Sequenzer“ in eine Kachel legen. Es zeigt die Abläufe mit Zustand und Fortschritt. Antippen öffnet das Vollbild, dort startet und stoppt ENTER oder Antippen einen Ablauf. Das Widget spielt nichts selbst ab, dafür muss `seq` eingetragen sein. Es nutzt die ShmVar 7 bis 16 (`shm` in der Ablaufdatei, `0` = aus).
5. Kanäle: im Mischer als Quelle `SQ1` bis `SQ6` wählen.
6. Am Multiswitch die Ausgänge über eine MKan-Gruppe auf die Sequenzer-Adresse legen (im Beispiel 8), am Soundmodul die Sound-Adresse (im Beispiel 9).

Wichtig: Solange ein Werkzeug offen ist, hält EdgeTX alle Mixer-Skripte an. Das Werkzeug spielt die Abläufe dann selbst ab. Nach dem Schließen übernimmt wieder `seq`.

Die Funkausfall-Überwachung (`failsafe`, im Beispiel RQly = 0) wird erst scharf, wenn der Empfänger einmal Telemetrie geliefert hat. Ohne Empfänger laufen die Abläufe also auch auf dem Basteltisch.

Nicht für Ruder oder Fahrmotor verwenden: Bricht das Skript ab, kommen von ihm keine Befehle mehr.

## Abläufe am Sender bearbeiten

Das Werkzeug „Sequenzer“ ist ein Menü wie bei Jeti oder Ethos, für das gerade gewählte Modell:

- **Liste:** alle Abläufe mit Startschalter. „Test“ spielt einen Ablauf ab, „+ Neuer Ablauf“ legt einen an, „Speichern“ schreibt die Datei.
- **Ablauf:** Name, Startschalter, was beim Ausschalten passiert (zu Ende laufen, stoppen, aus, rückwärts), Wiederholen, Schalter für Rückwärts, Pause und Abbruch, Liste der Schritte.
- **Schritt:** weiter nach Zeit, nach Schalter oder nach dem Wert einer Quelle (z. B. Gas oder Telemetrie), mit Höchstwartezeit. Darunter die Aktionen des Schritts.
- **Aktion:** Schalten, Dimmen, Sound, Kanal SQ1–6, Logikschalter, Globale Variable, Timer, Ansage, Vibration, anderen Ablauf starten oder stoppen.
- **Module und Ausgangsnamen:** Adressen und Ausgänge benennen (z. B. „8 Licht“, „Radar“). Gespeichert in `/SCRIPTS/SEQ/module.lua`, gilt für alle Modelle.

Beim Speichern bleibt die vorige Datei als `.bak` erhalten. Nach dem Schließen des Werkzeugs lädt `seq` die neue Datei von selbst, das Widget zeigt die neuen Namen.

## Modell-Elemente steuern (Logikschalter, GV, Timer)

Ein Lua-Skript darf in EdgeTX drei Dinge im Modell setzen: **Sticky-Logikschalter**, **globale Variablen** und die eigenen Kanäle **SQ1–6**. Alles andere hängt man im Modell an diese drei. Mischer, Kurven oder Geber direkt umschreiben geht nicht, das wäre eine dauerhafte Änderung am Modell.

| Was im Modell | So geht es |
|---|---|
| Sonderfunktion (Ton, Ansage, Kanal übersteuern, Timer, Logging, Flugphase) | Schalter der Sonderfunktion = Logikschalter, den der Ablauf setzt |
| Mischerzeile ein/aus | Schalter der Mischerzeile = Logikschalter |
| Gewicht, Offset oder Kurve eines Mischers | GV im Mischer eintragen, der Ablauf setzt die GV (auch als Rampe) |
| Geber übernehmen (z. B. Kran, Radar, Wasserwerfer) | Neue Mischerzeile im Kanal: Quelle SQ1, Modus „Ersetzen“, Schalter = Logikschalter. Der Ablauf setzt den Logikschalter, fährt SQ1 und gibt den Knüppel am Ende wieder frei |
| Fahrzeit, Ankerzeit | Aktion Timer |

**Einrichten:** Im Modell unter „Logikschalter“ einen freien Schalter anlegen, Funktion **Sticky** (die beiden Bedingungen dürfen `---` bleiben). Nur Sticky-Logikschalter lassen sich vom Skript setzen. Beide Editoren zeigen bei jedem Logikschalter den Typ und warnen, wenn er nicht Sticky ist, die Seite „Einrichtung prüfen“ im Werkzeug ebenso. Die GV schreibt der Sequenzer in die Flugphase, deren Wert gerade gilt.

**Zurücksetzen:** Beim Start merkt sich ein Ablauf den Wert seiner Logikschalter und GV. Bei Aus, Abbruch, Funkausfall mit `failsafeOff` und rückwärts am Anfang stellt er sie wieder so ein (Einstellung „LS/GV bei Aus zurücksetzen“, ab Werk an). Läuft ein Ablauf normal zu Ende, bleibt der Stand des letzten Schritts.

Warten auf einen Logikschalter oder eine GV geht im Schritt mit „Weiter nach Schalter“ (L01…) bzw. „Wert einer Quelle“.

Beispiel „Kran laden“ in [default.lua](SCRIPTS/SEQ/default.lua) (Start mit SD): L10 übernimmt den Kran-Kanal, SQ2 fährt aus und ein, GV1 regelt die Hydraulik, am Ende ist der Knüppel wieder frei. Im [Prüfstand](pruefstand/pruefstand.html) zu sehen unter „Im Modell“.

## Abläufe am PC bearbeiten

[Editor am PC](https://mnorden81.github.io/RC-Sequenzer-EdgeTX/editor/) im Browser öffnen:

1. Sender per USB anstecken, am Sender „USB-Speicher (SD)“ wählen.
2. In Chrome oder Edge „Sender verbinden“ klicken und das Laufwerk des Senders wählen.
3. Modell wählen, Abläufe, Schritte, Aktionen und Modulnamen bearbeiten. Alle Schritte stehen als Zeitleiste auf einen Blick, Abläufe lassen sich in andere Modelle kopieren.
4. „Auf Sender speichern“: Die vorige Datei bleibt als `.bak` erhalten, die neue wird zur Kontrolle wieder eingelesen.

Die Seite liest und schreibt mit demselben Lua-Code wie der Sender (`seqfile.lua`, im Browser über Fengari). Beide Editoren lassen sich also mischen. Ohne Chrome oder Edge gehen „Datei öffnen“ und „Herunterladen“. Die Seite schickt nichts ins Internet.

## Ablaufdatei

Beispiel mit drei Abläufen: [SCRIPTS/SEQ/default.lua](SCRIPTS/SEQ/default.lua). Aktionen pro Schritt:

| Aktion | Bedeutung |
|---|---|
| `{"sw", Adr, Ausgang, 0/1}` | Ausgang 1–8 an einer Adresse aus/an (WM-Befehl 0xA1/0x07) |
| `{"snd", Adr, Sound, Sekunden}` | Sound-Bit für die angegebene Zeit an (Soundmodul, Sound-Adresse) |
| `{"prop", Adr, Ausgang, Prozent, "r"}` | Ausgang 0–100 % (0xA1/0x02), mit `"r"` als Rampe über die Schrittdauer |
| `{"ch", SQ-Nr, -100..100, "r"}` | Kanal-Ausgang des Skripts, mit `"r"` als Rampe |
| `{"ls", LS-Nr, 0/1}` | Logikschalter L01–L64 an/aus. Er muss im Modell vom Typ „Sticky“ sein |
| `{"gv", GV-Nr, Wert, "r"}` | Globale Variable GV1–9 auf -1024..1024, mit `"r"` als Rampe |
| `{"timer", Nr, "reset"}`, `{"timer", Nr, Sekunden}` | Timer 1–3 zurücksetzen oder auf eine Zeit stellen |
| `{"say", Datei}`, `{"haptic"}` | Ansage bzw. Vibration am Sender |
| `{"start", Nr}`, `{"stop", Nr}` | Anderen Ablauf starten oder ausschalten |

Schritt: `t = Sekunden` oder `wait = Bedingung` (optional `tmax`). Ablauf: `start`, `onRelease` (`finish`, `stop`, `off`, `reverse`), `back`, `pause`, `abort`, `loop` (`-1` = endlos), `loopFrom`, `atEnd` (`hold`, `off`), `restore = false` (Logikschalter und GV bei Aus nicht zurücksetzen). Global: `dest`, `refresh`, `failsafe`.

## Tests

```
npm install
npm test
```

## Ziel-Sender

Radiomaster mit Farbdisplay, EdgeTX ab 2.11:

| Sender | Display |
|---|---|
| TX16S / TX16S MK2 | 480 × 272 |
| TX16S MK3 | 800 × 480 |
| TX15 | 480 × 320 |
| GX15 | 480 × 320 |

## Aufbau

| Teil | Ort auf der SD-Karte | Aufgabe |
|---|---|---|
| Ablauf-Skript `seq.lua` + `seqcore.lua` | `/SCRIPTS/MIXES/`, `/SCRIPTS/SEQ/` | Läuft als Mixer-Skript im Hintergrund, schickt WM-Befehle, gibt bis zu 6 Kanäle aus (fertig, v0.1.0) |
| Werkzeug `Sequenzer.lua` + `seqedit.lua` | `/SCRIPTS/TOOLS/`, `/SCRIPTS/SEQ/` | Editor am Sender, Testlauf, Einrichtungsprüfung (v0.3.0); später Geräteliste per CRSF-Ping |
| `seqfile.lua` | `/SCRIPTS/SEQ/` | Ablaufdatei laden und speichern (Werkzeug, Mixer-Skript, Widget) |
| Widget `Sequenzer` | `/WIDGETS/Sequenzer/` | Kachel auf dem Hauptbildschirm, Start/Stopp im Vollbild (fertig, v0.2.0) |
| Abläufe | `/SCRIPTS/SEQ/` | Eine Datei pro Modell |
| Editor am PC | `editor/` → `docs/editor/` (GitHub Pages) | Abläufe im Browser bearbeiten, Sender per USB als Laufwerk (v0.4.0) |
| Prüfstand | `pruefstand/` | Echter Lua-Code im Browser mit simuliertem Sender und Modulen |

## Hintergrund

- EdgeTX hat keinen eingebauten Sequenzer. Wunsch dazu: [EdgeTX Issue #7455](https://github.com/EdgeTX/edgetx/issues/7455), dort wird ein Lua-Skript vorgeschlagen.
- Vorbilder: Sequencer-Mischer in FrSky Ethos 26.1, Sequenzer in Jeti DC/DS.

## Lizenz

GPL-3.0, siehe [LICENSE](LICENSE). Autor: PiperPilot
