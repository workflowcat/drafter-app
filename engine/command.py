"""The command line (2026-10-21; ⌘K in Drafter's window): a line that is a snippet's key (";sig") becomes one option
that inserts it. Actions were cut (owner, 7 December 2026, Soft 2 step 17): no Claude Haiku reading, no calendar,
reminder or free-slot options, no action files; nothing here calls a model. Snippets live in data/snippets.json
({";key": "text"})."""
import json, time
from data_dir import data_dir

SNIPPETS = data_dir() / "snippets.json"


def snippets():
    try: return json.loads(SNIPPETS.read_text())
    except Exception: return {}


def save_snippet(key, text):
    d = snippets(); d[key if key.startswith(";") else ";" + key] = text
    SNIPPETS.write_text(json.dumps(d, ensure_ascii=False, indent=1))
    return f"Snippet {key} saved"


def plan(line):
    line = (line or "").strip()
    if not line: return {"options": []}
    snip = snippets()
    if line in snip:
        return {"options": [{"chip": f"Insert {line} → «{snip[line][:60]}»", "run": {"kind": "insert", "text": snip[line]}}], "by": "snippet", "ms": 0}
    return {"options": [], "by": "snippet", "ms": 0}
