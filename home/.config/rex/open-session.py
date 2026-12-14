import json
import os
import subprocess
import sys
import time


def open_session(client, host, command):
    if os.name == "nt" and not host and "--cwd" in command:
        index = command.index("--cwd") + 1
        if not os.path.isdir(command[index]):
            command = command.copy()
            command[index] = r"D:\dev"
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

    background = command[0] == "--background"
    if background:
        session = {"session_id": command[1]}
    else:
        session = json.loads(checked(command))
        if not host:
            view = json.loads(checked(["rex", "api", "call", "-s", session["session_id"], "session.view"]))
            prefix = "wsl" if "wsl.exe" in command else "windows"
            checked(["rex", "session", "rename", session["session_id"], f"{prefix}-{view['label']}"])
    # Connect Host also selects a session, even when already connected.
    if host and not background:
        checked(["rex", "-C", client, "do", "client.host.connect", f"host={host}"])
    if background:
        checked(["rex", "-C", client, "do", "session.refresh"])
    selection = json.dumps({key: session[key] for key in ("session_id", "window_id") if key in session})
    deadline = time.monotonic() + 15
    while True:
        result = run(["rex", "-C", client, "do",
                      "session.expand" if background else "session.select", "--args", selection])
        if not result.returncode:
            return
        if background and '"Expand Session" isn\'t available here right now' in result.stderr:
            return
        # Rex connects asynchronously; retry the UI action, never session creation.
        if "on a connected host" not in result.stderr or time.monotonic() >= deadline:
            raise RuntimeError(result.stderr or result.stdout)
        time.sleep(0.15)


if __name__ == "__main__":
    open_session(sys.argv[1], sys.argv[2], sys.argv[3:])
