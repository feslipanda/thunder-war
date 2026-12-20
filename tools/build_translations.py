"""Generate Godot gettext resources from localization/ui.csv."""
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCALE = ROOT / "localization"
with (LOCALE / "ui.csv").open(encoding="utf-8", newline="") as source:
    rows = list(csv.DictReader(source))

keys = [row["keys"] for row in rows]
if len(keys) != len(set(keys)):
    raise ValueError("Duplicate translation key")

def quoted(value: str) -> str:
    return json.dumps(value.replace("\\n", "\n"), ensure_ascii=False)

for language in ("en", "tr"):
    header = (
        'Content-Type: text/plain; charset=UTF-8\n'
        f'Language: {language}\n'
    )
    entries = ['msgid ""\nmsgstr ' + quoted(header)]
    for row in rows:
        entries.append("msgid " + quoted(row["keys"]) + "\nmsgstr " + quoted(row[language]))
    (LOCALE / f"{language}.po").write_text("\n\n".join(entries) + "\n", encoding="utf-8")
