"""Round 1 speed foundation tests: RAM-aware voice retention and non-blocking engine boot state."""
import ast
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tests"))
from server_src import lift


def lift_voice(name):
    src = (ROOT / "engine" / "voice.py").read_text()
    tree = ast.parse(src)
    ns = {"os": __import__("os")}
    for node in tree.body:
        if isinstance(node, ast.FunctionDef) and node.name == name:
            exec(compile(ast.Module(body=[node], type_ignores=[]), "voice.py", "exec"), ns)
            return ns[name]
    raise KeyError(name)


def test_keep_fast_for_careful():
    fn = lift_voice("keep_fast_for_careful")
    assert fn(24, 6.0, env_flag="1") is True, "24 GB Mac with 6 GB free keeps Parakeet warm"
    assert fn(32, 4.0, env_flag="1") is True, "32 GB Mac at 4 GB free keeps Parakeet warm"
    assert fn(16, 8.0, env_flag="1") is False, "16 GB Mac drops Parakeet during careful pass"
    assert fn(24, 3.5, env_flag="1") is False, "low free RAM drops Parakeet"
    assert fn(64, 20.0, env_flag="0") is False, "env_flag=0 forces drop"
    assert fn(None, 10.0, env_flag="1") is False, "unknown RAM stays safe and drops"


def test_complete_while_booting():
    ns = lift("complete", ns={
        "model": None,
        "builder": None,
        "BOOT": {"state": "loading", "step": "loading model", "pct": 20, "error": ""},
    })
    res = ns["complete"]({"before": "hello"})
    assert res == {"text": "", "why": "loading", "ms": 0}, f"unexpected boot response: {res}"


def test_boot_model_defined():
    src = (ROOT / "engine" / "server.py").read_text()
    tree = ast.parse(src)
    fn_names = {n.name for n in tree.body if isinstance(n, ast.FunctionDef)}
    assert "boot_model" in fn_names, "engine/server.py must define boot_model for non-blocking startup"


if __name__ == "__main__":
    test_keep_fast_for_careful()
    test_complete_while_booting()
    test_boot_model_defined()
    print("round1 speed: all checks passed")
