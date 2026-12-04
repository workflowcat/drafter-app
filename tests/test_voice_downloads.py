"""Round 2 tests: in-app voice model catalog & download status."""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "engine"))
import catalog


def test_voice_catalog_entries():
    ids = [m["id"] for m in catalog.VOICE_MODELS]
    assert "voice-parakeet" in ids and "voice-whisper" in ids
    assert catalog.voice_entry("voice-parakeet")["repo"] == "mlx-community/parakeet-tdt-0.6b-v3"
    assert catalog.voice_entry("voice-whisper")["repo"] == "mlx-community/whisper-large-v3-turbo"
    assert catalog.voice_entry("unknown") is None


def test_voice_view_empty_cache():
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        dl = catalog.Downloads(spawn=lambda m: None, cache=pathlib.Path(tmp))
        rows = catalog.voice_view(dl, cache=pathlib.Path(tmp))
        assert len(rows) == 2
        assert all(r["downloaded"] is False for r in rows)
        assert all(r["download"]["state"] == "none" for r in rows)


if __name__ == "__main__":
    test_voice_catalog_entries()
    test_voice_view_empty_cache()
    print("voice downloads: all checks passed")
