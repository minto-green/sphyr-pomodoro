import importlib.machinery
import importlib.util
import json
import os

reader_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "pomo-state-read"))
loader = importlib.machinery.SourceFileLoader("pomo_state_read", reader_path)
spec = importlib.util.spec_from_loader(loader.name, loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)

valid = json.dumps({
    "version": 1,
    "mode": "freedom",
    "phase": "freedom_focus",
    "running": True,
    "startedAt": 1796620000000,
    "elapsedMs": 120000,
    "history": {
        "2026-12-07": {"f": 7200, "b": 1200, "s": 3},
        "bad-key": {"f": 100, "b": 0, "s": 1},
        "2026-12-06": {"f": -5, "b": 99999999, "s": 2},
    },
}).encode("utf-8")

out = mod.sanitize(valid)
assert out["phase"] == "freedom_focus"
assert out["mode"] == "freedom"
assert "2026-12-07" in out["history"]
assert out["history"]["2026-12-07"] == {"f": 7200, "b": 1200, "s": 3}
assert "bad-key" not in out["history"]
assert out["history"]["2026-12-06"] == {"f": 0, "b": 0, "s": 2}

assert mod.sanitize(b'{"version": 2}') is None
assert mod.sanitize(b"not-json") is None
print("pomo-state-read tests passed!")
