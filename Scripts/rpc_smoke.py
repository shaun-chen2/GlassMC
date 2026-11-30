#!/usr/bin/env python3
"""JSON-RPC 冒烟：协议纯净、并发、基本读写、退出。三平台 CI 共用。"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import shutil
try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

ROOT = pathlib.Path(__file__).resolve().parents[1]
BIN = ROOT / "src-tauri" / "target" / "debug" / ("glassmc.exe" if os.name == "nt" else "glassmc")
if len(sys.argv) > 1:
    BIN = pathlib.Path(sys.argv[1])


def main() -> int:
    if not BIN.is_file():
        print(f"missing rpc binary: {BIN}", file=sys.stderr)
        return 1
    tmp = tempfile.mkdtemp(prefix="glassmc-rpc-")
    env = dict(os.environ, GLASSMC_DATA=tmp)
    proc = subprocess.Popen(
        [str(BIN), "--rpc"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace", bufsize=1, env=env,
    )
    assert proc.stdin and proc.stdout
    next_id = 0
    bad = []

    def read_json():
        line = proc.stdout.readline()
        if not line:
            raise RuntimeError("core exited early")
        try:
            return json.loads(line)
        except Exception:
            bad.append(line.rstrip())
            raise

    def request(method, params=None):
        nonlocal next_id
        next_id += 1
        rid = next_id
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": rid, "method": method, "params": params or {}}) + "\n")
        proc.stdin.flush()
        while True:
            obj = read_json()
            if obj.get("id") == rid:
                if "error" in obj:
                    raise RuntimeError(f"{method}: {obj['error']}")
                return obj.get("result")

    try:
        # 并发 ping：id 必须全部回来，且 stdout 每一行都是 JSON
        ids = []
        for _ in range(50):
            next_id += 1
            ids.append(next_id)
            proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": next_id, "method": "ping", "params": {}}) + "\n")
        proc.stdin.flush()
        got = set()
        while len(got) < 50:
            got.add(read_json().get("id"))
        assert got == set(ids), (len(got), len(ids))

        boot = request("bootstrap")
        assert boot["version"], boot
        methods = request("rpc_methods")
        assert "ping" in methods and "bootstrap" in methods, methods
        theme = {"schema": 1, "id": "smoke", "name": "smoke", "mode": "dark"}
        saved = request("theme_save", {"theme": theme})
        assert saved.get("id") == "smoke", saved
        assert request("theme_get")["id"] == "smoke"
        cfg = request("save_config", {"patch": {"language": "zh-CN"}})
        assert cfg["language"] == "zh-CN"
        acc = request("add_offline_account", {"name": "Smoke"})
        assert acc["account"]["username"] == "Smoke"
        assert request("tasks_list") == []
        assert request("tasks_cancel", {"taskId": "nope"})["ok"] is False
        request("shutdown")
        proc.wait(timeout=3)
        assert proc.returncode == 0, proc.returncode
        assert not bad, bad[:3]
        print("RPC smoke OK")
        return 0
    except Exception as e:
        import traceback
        traceback.print_exc()
        print(f"RPC smoke FAILED: {e}", file=sys.stderr)
        try:
            if proc.poll() is not None:
                err = proc.stderr.read() if proc.stderr else ""
                print(f"core exit={proc.returncode}\n{err[-2000:]}", file=sys.stderr)
            proc.kill()
        except Exception:
            pass
        return 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
