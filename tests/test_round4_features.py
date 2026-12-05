"""Round 4 feature tests: Parakeet custom-vocabulary snapping, meeting templates, and training status."""
import pathlib
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "engine"))
sys.path.insert(0, str(ROOT / "tests"))
import voice_names
import notes
from server_src import lift


def test_voice_names_exact_and_fuzzy():
    terms = ["Drafter", "Parakeet", "Cloudflare", "PostgreSQL", "Kyivstar"]
    heard = {"draft her": "Drafter", "para keet": "Parakeet"}
    common = {"draft", "cloud", "water", "paper", "planet", "stream"}

    # Exact heard override (case-insensitive)
    assert voice_names.snap_text("Open draft her now", terms, heard, common) == "Open Drafter now"
    # Fuzzy 1-letter edit on 7-char term, preserving punctuation
    assert voice_names.snap_text("We use Draftor, and Parakeat!", terms, heard, common, fuzzy=True) == "We use Drafter, and Parakeet!"
    # Fuzzy 2-letter edit on >=8-char term
    assert voice_names.snap_text("Deployed to Cloudfare workers", terms, heard, common, fuzzy=True) == "Deployed to Cloudflare workers"
    # Common English word is never rewritten
    assert voice_names.snap_text("The draft is in the cloud", terms, heard, common, fuzzy=True) == "The draft is in the cloud"
    # Ambiguous tie is left untouched
    assert voice_names.snap_text("Ask Barto", ["Barta", "Barti"], {}, common, fuzzy=True) == "Ask Barto"



def test_voice_names_fuzzy_is_off_by_default():
    """Only the exact replacements and the term's own letter case, unless DRAFTER_VOICE_SNAP_FUZZY=1: the fuzzy pass
    rewrote correctly heard words one letter away from a term and Ukrainian case forms of names (review, 6 December 2026)."""
    terms = ["Drafter", "Stripe", "Notion", "Олена", "Пилипенко"]
    heard = {"draft her": "Drafter"}
    for said in ["I drafted it yesterday", "Two stripes and three notions", "Скажи Олені про це", "Лист від Пилипенка"]:
        assert voice_names.snap_text(said, terms, heard, set()) == said, said
    assert voice_names.snap_text("open draft her and drafter", terms, heard, set()) == "open Drafter and Drafter"
    # switched on, a Cyrillic word still never snaps: the word list that guards real words is English only
    assert voice_names.snap_text("Скажи Олені", terms, heard, set(), fuzzy=True) == "Скажи Олені"


def test_meeting_templates():
    assert notes.template_hint("auto") == ""
    assert notes.template_hint(None) == ""
    assert "blockers" in notes.template_hint("standup").lower()
    assert "pricing" in notes.template_hint("client").lower()
    assert "architecture" in notes.template_hint("technical").lower()
    assert "feedback" in notes.template_hint("one_on_one").lower()
    assert notes.template_hint("nonexistent") == ""


def test_training_status():
    ns = lift("training_status", ns={"Path": pathlib.Path})
    with tempfile.TemporaryDirectory() as tmp:
        d = pathlib.Path(tmp)
        st = ns["training_status"](d)
        assert st["total"] == 0 and st["ready"] is False and st["has_layer"] is False
        (d / "typed.jsonl").write_text('{"text":"a"}\n' * 300)
        (d / "takes.jsonl").write_text('{"text":"b"}\n' * 150)
        (d / "adapters").mkdir()
        (d / "adapters" / "adapters.safetensors").write_bytes(b"ok")
        st2 = ns["training_status"](d)
        assert st2["typed"] == 300 and st2["takes"] == 150 and st2["total"] == 450
        assert st2["ready"] is True and st2["has_layer"] is True and st2["trained_at"] > 0


if __name__ == "__main__":
    test_voice_names_exact_and_fuzzy()
    test_voice_names_fuzzy_is_off_by_default()
    test_meeting_templates()
    test_training_status()
    print("round4 features: all checks passed")
