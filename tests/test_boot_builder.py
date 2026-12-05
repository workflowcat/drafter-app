"""After the non-blocking boot (round 1) `builders = {FMT: builder}` ran at import, while `builder` was still None, and
boot_model never put the loaded one in: builder_for(FMT) answered None and every model completion failed with the
engine saying "ready" (review, 6 December 2026). This runs the real boot_model with a stand-in model and asks
builder_for what the completion path asks.

    .venv/bin/python -B tests/test_boot_builder.py
"""
import sys, types, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from server_src import lift


class FakeModel:
    load_s = 0.0
    def __init__(self, *a, **k): pass
    def warm(self, ids): self.warmed = ids
    def pieces(self): pass


class FakeBuilder:
    def __init__(self, model, fmt): self.model, self.fmt, self.head_ids = model, fmt, [1, 2, 3]


def boot(**over):
    cat = types.SimpleNamespace(LIVE="live", adapter_for=lambda *a: None)
    ns = dict(Model=FakeModel, Builder=FakeBuilder, catalog=cat, _pick=None, _why="test", FMT="plain", REPO="made/up",
              ADAPTER=None, DATA=Path("/nonexistent"), CURRENT={"entry": None}, PORT=0, strength_setting=lambda: 1.0)
    ns.update(over)
    return lift("BOOT", "model", "builder", "BUILDERS_LOCK", "builders", "builder_for", "boot_model", **ns)


class BootBuilder(unittest.TestCase):
    def test_before_boot_there_is_no_builder(self):
        ns = boot()
        self.assertIsNone(ns["builder_for"]("plain"))

    def test_after_boot_builder_for_gives_the_live_builder(self):
        ns = boot()
        ns["boot_model"]()
        self.assertEqual(ns["BOOT"]["state"], "ready")
        self.assertIsNotNone(ns["builder"])
        self.assertIs(ns["builder_for"]("plain"), ns["builder"])

    def test_another_format_is_built_on_the_loaded_model(self):
        ns = boot()
        ns["boot_model"]()
        other = ns["builder_for"]("chat")
        self.assertEqual(other.fmt, "chat")
        self.assertIs(other.model, ns["model"])

    def test_a_failed_load_says_error(self):
        class Broken(FakeModel):
            def __init__(self, *a, **k): raise MemoryError("made up")
        ns = boot(Model=Broken)
        ns["boot_model"]()   # lifted code is not __main__: the process is not ended here
        self.assertEqual(ns["BOOT"]["state"], "error")
        self.assertIsNone(ns["builder_for"]("plain"))


if __name__ == "__main__":
    unittest.main()
