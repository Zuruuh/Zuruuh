import json
import os
import subprocess
import sys
import time


def open_session(client, host, command):
    env = {key: value for key, value in os.environ.items()
           if key not in ("REX_SERVER", "REX_CLIENT", "REX_BLOCK")}

    def run(args):
        return subprocess.run(args, capture_output=True, text=True, encoding="utf-8",
                              errors="replace", env=env,
                              creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))

    def checked(args):
        result = run(args)
        if result.returncode:
            raise RuntimeError(result.stderr or result.stdout)
        return result.stdout

    session = json.loads(checked(command))
    if host:
        checked(["rex", "-C", client, "do", "client.host.connect", f"host={host}"])
    selection = json.dumps({"session_id": session["session_id"]})
    deadline = time.monotonic() + 15
    while True:
        result = run(["rex", "-C", client, "do", "session.select", "--args", selection])
        if not result.returncode:
            return
        # Rex connects asynchronously; retry selection, never session creation.
        if "on a connected host" not in result.stderr or time.monotonic() >= deadline:
            raise RuntimeError(result.stderr or result.stdout)
        time.sleep(0.15)


if __name__ == "__main__":
    open_session(sys.argv[1], sys.argv[2], sys.argv[3:])
