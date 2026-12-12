# Rex on Windows

With Rex running, use PowerShell 7.4+:

```powershell
pwsh -File windows/setup-rex.ps1
# If multiple Windows apps are connected:
pwsh -File windows/setup-rex.ps1 -Client GILGAMESH
```

The setup preserves an existing config directory/file link when its contents match
the shared config. Otherwise, it backs up `%APPDATA%\rex\init.lua`, then replaces
it with a loader pointing to this checkout's shared `home/.config/rex/init.lua`.
Keep the checkout in place; rerun setup after moving it. macOS keeps using
the shared file through the normal dotfiles installation.

Settings are applied using Rex's client actions, not its temporary `config.ini`
format: Nushell, `D:\dev` for new sessions, MonaspiceAr Nerd Font at 14pt,
1.5 line height, ligature features, and no pane padding. Alt no longer opens
the Windows menu, leaving the Alt pane-navigation bindings available.
Your theme, palettes, remote-control and connection settings are left alone.
New tabs and splits inherit their source pane's directory.
For WSL panes, the shared Rex action reads the source pane's reported directory
and starts `wsl.exe --distribution NixOS --cd <that-directory> --exec /run/current-system/sw/bin/nu`.
Splits, tabs, and new floating shells use this same path. It does not launch Zsh
or change any shell configuration. If the pane has not reported its directory,
creation fails rather than silently starting elsewhere.

The command palette also offers **New Nushell Tab** (inherits an existing Windows directory, otherwise `D:\dev`) and
**New NixOS (WSL) Tab** (inherits the source directory, starts Nushell directly). The WSL action requires
the `NixOS` distribution and `/run/current-system/sw/bin/nu`.

The shared modes are unchanged: Ctrl+P pane, Ctrl+N resize, Ctrl+S scroll,
Ctrl+T tab, Ctrl+M move, and Ctrl+G lock/unlock. Ctrl+C interrupts the program.
On Windows, Ctrl+T, then A lists **NixOS (WSL)**, **Windows (Nushell)**,
**Artoria (zuruh)**, then **Artoria (root)**. Other saved hosts follow.
Every selection creates a fresh session and selects it. Remote connections may
take a moment; selection waits for the connection without creating duplicate sessions.
Local sessions keep Rex's generated names with a `windows-` or `wsl-` prefix.
Application/tab titles and remote session names are left alone.
Ctrl+P, then W creates a floating shell when none exists, hides visible floating
panes, or restores them without restarting their shells. Ctrl+P, then E floats
or re-embeds the current pane.
Ctrl+P, then A, then **D/R/W/N** opens the same host picker for a new pane:
down, right, floating, or automatic split. Use this from a local Rex tab;
native Artoria-hosted tabs cannot mix servers in one layout. Artoria choices
start SSH directly (using local SSH credentials), so exiting SSH closes the pane.
On macOS, the picker offers local Nushell and saved SSH hosts instead of Windows/WSL.

After editing the shared config, run `rex config reload`; no copying is needed.
**Ctrl+Shift+P → Rebuild artoria** runs `nixos-rebuild switch --flake path:/home/zuruh/vps#artoria`
via `ssh://artoria-root` in a separate **Rebuild artoria** session. The action
reveals it in the sidebar without switching away from your current tab.
Artoria must already be connected in Rex; background actions do not call
Connect Host, because that action switches the foreground session.
The fixed **Rebuild artoria** session and its tab are reused on subsequent runs.
Invoking the action while a rebuild is running reveals it in the sidebar without starting another run.
**Ctrl+Shift+P → Rebuild chaldea** uses the same workflow with its own reusable
session and tab, running `nixos-rebuild switch --flake path:/home/zuruh/vps#chaldea --target-host root@chaldea`
on Artoria. Artoria must have SSH access to `root@chaldea`.
Before rebuilding, it checks JJ status as `zuruh` in `/home/zuruh/vps`. If the
working copy is clean and its only parent is `main`, it runs `jj fetch` then
`jj new main` as `zuruh` through sudo. Otherwise it rebuilds without updating.
An update failure stops the rebuild and marks the tab failed.
JJ output is limited to colored **Current** and **Updated** commit summaries;
fetch/new details are shown only if updating fails.
The shared launcher uses Python (`pythonw.exe` on Windows, `python3` on macOS);
Windows subprocesses use `CREATE_NO_WINDOW`, including the host-list lookup.
The tab is named **Rebuild artoria - running**,
then **Rebuild artoria - done** or **Rebuild artoria - failed (exit code)**.
Check the config from the repository root:

```powershell
rex config check home/.config/rex/init.lua
```
