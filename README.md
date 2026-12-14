# RC-Sequenzer-EdgeTX

Sequenzer als Lua-Skript für EdgeTX, gedacht für RC-Schiffsmodelle und Funktionsmodellbau.

Ein Schalter startet einen Ablauf aus Schritten. Jeder Schritt schaltet Ausgänge an Multiswitch- und Soundmodulen, dimmt, bewegt Servos, löst Sounds aus und wartet danach eine Zeit oder auf eine Bedingung (Schalter, Gas, Telemetrie). Die Befehle gehen als WM-Schaltbefehle (Protokoll von Wilhelm Meier) über CRSF und ELRS direkt an die Module.

**Stand:** Konzept, noch kein Skript. Konzept und Vorschau: [docs/konzept.html](docs/konzept.html)

## Ziel-Sender

Radiomaster mit Farbdisplay, EdgeTX ab 2.11:

| Sender | Display |
|---|---|
| TX16S / TX16S MK2 | 480 × 272 |
| TX16S MK3 | 800 × 480 |
| TX15 | 480 × 320 |
| GX15 | 480 × 320 |

## Geplanter Aufbau

| Teil | Ort auf der SD-Karte | Aufgabe |
|---|---|---|
| Ablauf-Skript `seq.lua` | `/SCRIPTS/MIXES/` | Läuft als Mixer-Skript im Hintergrund, schickt WM-Befehle, gibt bis zu 6 Kanäle aus |
| Werkzeug `SEQ` | `/SCRIPTS/TOOLS/` | Übersicht, Start/Stopp, Geräteliste per CRSF-Ping |
| Abläufe | `/SCRIPTS/SEQ/` | Eine Datei pro Modell |
| Editor | `editor/` (GitHub Pages) | Abläufe im Browser bearbeiten, Sender per USB als Laufwerk |
| Prüfstand | `pruefstand/` | Echter Lua-Code im Browser mit simuliertem Sender und Modulen |

## Hintergrund

- EdgeTX hat keinen eingebauten Sequenzer. Wunsch dazu: [EdgeTX Issue #7455](https://github.com/EdgeTX/edgetx/issues/7455), dort wird ein Lua-Skript vorgeschlagen.
- Vorbilder: Sequencer-Mischer in FrSky Ethos 26.1, Sequenzer in Jeti DC/DS.

## Lizenz

GPL-3.0, siehe [LICENSE](LICENSE). Autor: PiperPilot
