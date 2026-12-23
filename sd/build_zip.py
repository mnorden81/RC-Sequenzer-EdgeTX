#!/usr/bin/env python3
"""Baut die SD-Karten-ZIP: python3 sd/build_zip.py [ziel.zip]

Enthaelt nur die Programmdateien (SCRIPTS, WIDGETS) und LIESMICH.txt. Eigene
Ablaufdateien und module.lua des Nutzers werden beim Entpacken nicht ueberschrieben.
"""
import pathlib, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILES = [
    "SCRIPTS/MIXES/seq.lua",
    "SCRIPTS/SEQ/seqcore.lua",
    "SCRIPTS/SEQ/seqfile.lua",
    "SCRIPTS/SEQ/seqedit.lua",
    "SCRIPTS/SEQ/default.lua",
    "SCRIPTS/TOOLS/Sequenzer.lua",
    "WIDGETS/Sequenzer/main.lua",
]


def main():
    target = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "RC-Sequenzer-SD-Karte.zip")
    missing = [f for f in FILES if not (ROOT / f).exists()]
    if missing:
        print("fehlt:", ", ".join(missing))
        return 1
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for f in FILES:
            z.write(ROOT / f, f)
        text = (ROOT / "sd" / "LIESMICH.txt").read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        z.writestr("LIESMICH.txt", text)
    print("geschrieben:", target, target.stat().st_size, "Bytes,", len(FILES) + 1, "Dateien")
    return 0


if __name__ == "__main__":
    sys.exit(main())
