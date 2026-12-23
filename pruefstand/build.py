#!/usr/bin/env python3
"""Erzeugt pruefstand/pruefstand.html aus template.html und den Lua-Dateien.

python3 pruefstand/build.py          -> schreibt pruefstand.html
python3 pruefstand/build.py --check  -> Fehler, wenn pruefstand.html nicht aktuell ist (CI)
"""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
HERE = ROOT / "pruefstand"
LUA = ["SCRIPTS/MIXES/seq.lua", "SCRIPTS/SEQ/seqcore.lua", "SCRIPTS/SEQ/default.lua", "SCRIPTS/TOOLS/Sequenzer.lua", "WIDGETS/Sequenzer/main.lua", "SCRIPTS/SEQ/seqfile.lua", "SCRIPTS/SEQ/seqedit.lua", "tests/lvgl_mock.lua"]


def build():
    tpl = (HERE / "template.html").read_text(encoding="utf-8")
    files = {"/" + p: (ROOT / p).read_text(encoding="utf-8") for p in LUA}
    core = files["/SCRIPTS/SEQ/seqcore.lua"]
    version = re.search(r'M\.VERSION = "([^"]+)"', core).group(1)
    fengari = (HERE / "vendor" / "fengari-web.js").read_text(encoding="utf-8")
    data = json.dumps(files, ensure_ascii=False).replace("</", "<\\/")
    out = tpl.replace("/*VERSION*/", version)
    out = out.replace("/*FILES*/", data)
    out = out.replace("/*FENGARI*/", fengari.replace("</script", "<\\/script").replace("\ufffd", "\\ufffd"))
    return out


def main():
    html = build()
    target = HERE / "pruefstand.html"
    if "--check" in sys.argv:
        if not target.exists() or target.read_text(encoding="utf-8") != html:
            print("pruefstand.html ist nicht aktuell: python3 pruefstand/build.py ausfuehren")
            return 1
        print("pruefstand.html ist aktuell")
        return 0
    target.write_text(html, encoding="utf-8")
    print("geschrieben:", target.relative_to(ROOT), len(html), "Bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
