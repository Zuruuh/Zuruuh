import importlib.util
import json
import subprocess
import sys
from pathlib import Path
from unittest.mock import patch

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    "open_session", Path(__file__).parents[1] / "home/.config/rex/open-session.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

for host in ("", "Artoria (zuruh)", "Artoria (root)"):
    calls = []
    selections = 0

    def run(command, **options):
        global selections
        calls.append(command)
        assert "REX_SERVER" not in options["env"]
        assert options["creationflags"] == getattr(subprocess, "CREATE_NO_WINDOW", 0)
        if command == ["create-once"]:
            return subprocess.CompletedProcess(command, 0, json.dumps({"session_id": "session:new"}), "")
        if "session.select" in command:
            selections += 1
            assert json.loads(command[-1]) == {"session_id": "session:new"}
            if selections < 3:
                return subprocess.CompletedProcess(command, 1, "", "There's no session on a connected host.")
        return subprocess.CompletedProcess(command, 0, "", "")

    with patch.object(module.subprocess, "run", run), patch.object(module.time, "sleep"):
        module.open_session("client:test", host, ["create-once"])
    assert calls.count(["create-once"]) == 1
    assert selections == 3
    assert sum("client.host.connect" in call for call in calls) == bool(host)

def denied(command, **options):
    return subprocess.CompletedProcess(command, 1, "", "Access denied")


with patch.object(module.subprocess, "run", denied):
    try:
        module.open_session("client:test", "Artoria (root)", ["create-once"])
        raise AssertionError("Creation failure was ignored")
    except RuntimeError as error:
        assert str(error) == "Access denied"

print("PASS: local and remote choices create once, wait for connection, and select the new session")
