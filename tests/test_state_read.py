import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile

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
        "2026-12-05": {"f": 0, "b": 0, "s": 0, "z": True},
    },
    "tasks": {
        "2026-12-07": [
            {"id": "t1", "title": "  Finish   chapter 3 ", "tag": "Study", "done": True, "createdAt": 1796620000000, "doneAt": 1796620300000},
            {"id": "bad id with spaces", "title": "Skip", "tag": "Code", "done": False},
            {"id": "t2", "title": "   ", "tag": "Code", "done": False},
            {"id": "t3", "title": "Draft PR", "tag": "", "done": False, "createdAt": 1796620100000, "doneAt": 123},
        ],
        "not-a-date": [{"id": "t4", "title": "X", "tag": "Work", "done": False}],
    },
    "tags": ["Study", "  Code ", "study", "", "Custom Tag"],
}).encode("utf-8")

out = mod.sanitize(valid)
assert out["phase"] == "freedom_focus"
assert out["mode"] == "freedom"
assert "2026-12-07" in out["history"]
assert out["history"]["2026-12-07"] == {"f": 7200, "b": 1200, "s": 3}
assert "bad-key" not in out["history"]
assert out["history"]["2026-12-06"] == {"f": 0, "b": 0, "s": 2}
assert out["history"]["2026-12-05"] == {"f": 0, "b": 0, "s": 0, "z": True}
assert "not-a-date" not in out["tasks"]
assert len(out["tasks"]["2026-12-07"]) == 2
assert out["tasks"]["2026-12-07"][0]["title"] == "Finish chapter 3"
assert out["tasks"]["2026-12-07"][1]["tag"] == ""
assert out["tasks"]["2026-12-07"][1]["doneAt"] == 0
assert out["tags"] == ["Study", "Code", "Custom Tag"]

assert mod.sanitize(b'{"version": 2}') is None
assert mod.sanitize(b"not-json") is None

# End-to-end symlink and directory verification tests using isolated HOME
tmp = tempfile.mkdtemp(prefix="sphyr_pomo_sec_")
try:
    # 1. Clean HOME: missing state dir returns 0 on read, creates safely on write
    home_ok = os.path.join(tmp, "home_ok")
    os.makedirs(home_ok)
    env_ok = dict(os.environ, HOME=home_ok)
    r = subprocess.run(["python3", reader_path], env=env_ok, capture_output=True)
    assert r.returncode == 0 and r.stdout == b""

    w = subprocess.run(["python3", reader_path, "--write"], input=valid, env=env_ok, capture_output=True)
    assert w.returncode == 0, w.stderr.decode()

    r2 = subprocess.run(["python3", reader_path], env=env_ok, capture_output=True)
    assert r2.returncode == 0
    loaded = json.loads(r2.stdout.decode())
    assert loaded["phase"] == "freedom_focus"
    assert loaded["history"]["2026-12-07"]["f"] == 7200

    # 2. Symlinked sphyr-pomo directory must be rejected on both read and write
    home_symdir = os.path.join(tmp, "home_symdir")
    victim = os.path.join(tmp, "victim")
    os.makedirs(os.path.join(home_symdir, ".local", "state"))
    os.makedirs(victim)
    sentinel = os.path.join(victim, "state.json")
    with open(sentinel, "w") as f:
        f.write("UNTOUCHED")
    os.symlink(victim, os.path.join(home_symdir, ".local", "state", "sphyr-pomo"))

    env_sym = dict(os.environ, HOME=home_symdir)
    rs = subprocess.run(["python3", reader_path], env=env_sym, capture_output=True)
    assert rs.returncode == 2
    ws = subprocess.run(["python3", reader_path, "--write"], input=valid, env=env_sym, capture_output=True)
    assert ws.returncode == 2
    with open(sentinel) as f:
        assert f.read() == "UNTOUCHED"

    # 3. Symlinked parent directory (.local/state) must be rejected on both read and write
    home_symparent = os.path.join(tmp, "home_symparent")
    os.makedirs(os.path.join(home_symparent, ".local"))
    os.symlink(victim, os.path.join(home_symparent, ".local", "state"))
    env_symp = dict(os.environ, HOME=home_symparent)
    assert subprocess.run(["python3", reader_path], env=env_symp, capture_output=True).returncode == 2
    assert subprocess.run(["python3", reader_path, "--write"], input=valid, env=env_symp, capture_output=True).returncode == 2

    # 4. Symlinked state.json inside real dir is rejected on read and safely replaced (target untouched) on write
    home_symfile = os.path.join(tmp, "home_symfile")
    sdir = os.path.join(home_symfile, ".local", "state", "sphyr-pomo")
    os.makedirs(sdir)
    os.symlink(sentinel, os.path.join(sdir, "state.json"))
    env_symf = dict(os.environ, HOME=home_symfile)
    assert subprocess.run(["python3", reader_path], env=env_symf, capture_output=True).returncode == 2
    assert subprocess.run(["python3", reader_path, "--write"], input=valid, env=env_symf, capture_output=True).returncode == 0
    with open(sentinel) as f:
        assert f.read() == "UNTOUCHED"
    assert not os.path.islink(os.path.join(sdir, "state.json"))

    # 5. Multilingual UTF-8 roundtrip preserves unescaped bytes without silent pruning
    cjk_tasks = {
        "2026-12-08": [
            {"id": "cjk1", "title": "勉強する 🎯 Café", "tag": "学習", "done": True, "createdAt": 1, "doneAt": 2}
        ]
    }
    cjk_payload = json.dumps({"version": 1, "phase": "idle", "tasks": cjk_tasks}, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    w_cjk = subprocess.run(["python3", reader_path, "--write"], input=cjk_payload, env=env_ok, capture_output=True)
    assert w_cjk.returncode == 0, w_cjk.stderr.decode()
    with open(os.path.join(home_ok, ".local", "state", "sphyr-pomo", "state.json"), "rb") as f:
        disk_raw = f.read()
    assert len(disk_raw) == len(cjk_payload) + 1  # unescaped UTF-8 + trailing newline
    r_cjk = subprocess.run(["python3", reader_path], env=env_ok, capture_output=True)
    assert r_cjk.returncode == 0
    assert json.loads(r_cjk.stdout.decode("utf-8"))["tasks"]["2026-12-08"][0]["title"] == "勉強する 🎯 Café"

    # 6. Tasks over MAX_TASKS_BYTES (200 KiB) must be rejected without pruning saved state.json
    over_tasks = {
        f"2026-01-{d:02d}": [
            {"id": f"t{i}", "title": "A" * 140, "tag": "Study", "done": False}
            for i in range(45)
        ]
        for d in range(1, 27)
    }
    over_tasks_bytes = json.dumps({"version": 1, "tasks": over_tasks}, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    assert len(over_tasks_bytes) <= mod.MAX_BYTES
    w_over = subprocess.run(["python3", reader_path, "--write"], input=over_tasks_bytes, env=env_ok, capture_output=True)
    assert w_over.returncode == 2
    # Previously saved cjk task on disk must remain untouched
    r_after = subprocess.run(["python3", reader_path], env=env_ok, capture_output=True)
    assert r_after.returncode == 0
    assert json.loads(r_after.stdout.decode("utf-8"))["tasks"]["2026-12-08"][0]["id"] == "cjk1"

    # 7. Oversized full payload (> MAX_BYTES) is rejected cleanly without touching state
    big_days = {
        f"2026-{(m):02d}-{(d):02d}": [
            {"id": f"t{i}", "title": "A" * 140, "tag": "Study", "done": False}
            for i in range(25)
        ]
        for m in range(1, 3) for d in range(1, 28)
    }
    oversized_bytes = json.dumps({"version": 1, "tasks": big_days}).encode("utf-8")
    assert len(oversized_bytes) > mod.MAX_BYTES
    w_big = subprocess.run(["python3", reader_path, "--write"], input=oversized_bytes, env=env_ok, capture_output=True)
    assert w_big.returncode == 2
finally:
    shutil.rmtree(tmp, ignore_errors=True)

print("pomo-state-read tests passed!")
