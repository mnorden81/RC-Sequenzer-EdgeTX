#!/usr/bin/env python3
"""Erzeugt docs/editor/index.html (Editor am PC, GitHub Pages) aus editor/template.html.

python3 editor/build.py          -> schreibt docs/editor/index.html
python3 editor/build.py --check  -> Fehler, wenn die Seite nicht aktuell ist (CI)
"""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
HERE = ROOT / "editor"
TARGET = ROOT / "docs" / "editor" / "index.html"
LUA = {"seqfile.lua": "SCRIPTS/SEQ/seqfile.lua", "default.lua": "SCRIPTS/SEQ/default.lua", "bridge.lua": "editor/bridge.lua"}


def build():
    tpl = (HERE / "template.html").read_text(encoding="utf-8")
    files = {k: (ROOT / p).read_text(encoding="utf-8") for k, p in LUA.items()}
    core = (ROOT / "SCRIPTS/SEQ/seqcore.lua").read_text(encoding="utf-8")
    version = re.search(r'M\.VERSION = "([^"]+)"', core).group(1)
    fengari = (ROOT / "pruefstand" / "vendor" / "fengari-web.js").read_text(encoding="utf-8")
    seqlib = (HERE / "seqlib.js").read_text(encoding="utf-8")
    data = json.dumps(files, ensure_ascii=False).replace("</", "<\\/")
    out = tpl.replace("/*VERSION*/", version)
    out = out.replace("/*FILES*/", data)
    out = out.replace("/*SEQLIB*/", seqlib.replace("</script", "<\\/script"))
    out = out.replace("/*FENGARI*/", fengari.replace("</script", "<\\/script").replace("\ufffd", "\\ufffd"))
    return out


def main():
    html = build()
    if "--check" in sys.argv:
        if not TARGET.exists() or TARGET.read_text(encoding="utf-8") != html:
            print("docs/editor/index.html ist nicht aktuell: python3 editor/build.py ausfuehren")
            return 1
        print("docs/editor/index.html ist aktuell")
        return 0
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(html, encoding="utf-8")
    print("geschrieben:", TARGET.relative_to(ROOT), len(html), "Bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
