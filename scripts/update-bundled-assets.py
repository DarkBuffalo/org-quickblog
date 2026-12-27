"""Refresh the Lisp-embedded copies of the website assets."""
from pathlib import Path
import json

root = Path(__file__).resolve().parent.parent
names = ("quickblog-features.css", "quickblog-features.js")
entries = []
for name in names:
    content = (root / "assets" / name).read_text(encoding="utf-8")
    entries.append(f"    ({json.dumps(name)} . {json.dumps(content, ensure_ascii=True)})")
output = (
    ";;; org-quickblog-assets.el --- Bundled website assets -*- lexical-binding: t; -*-\n"
    ";;; Code:\n"
    "(defconst org-quickblog--bundled-assets\n  '(" + "\n".join(entries).lstrip() + "))\n"
    "(provide 'org-quickblog-assets)\n"
    ";;; org-quickblog-assets.el ends here\n"
)
(root / "org-quickblog-assets.el").write_text(output, encoding="utf-8")
