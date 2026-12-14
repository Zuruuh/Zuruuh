-- Rex init.lua, shared by the macOS and Windows servers.
-- Keybindings and actions live here. Appearance is a Rex app setting
-- (Settings UI, or `rex do client.setting.<name> value=...`).

-- Both old terminals bound Ctrl+V to paste.
rex.bind("ctrl+v", "pane.paste")
rex.bind("ctrl+c", "pane.send_key", { key = "ctrl+c" })
rex.bind("ctrl+shift+c", "pane.copy")
if package.config:sub(1, 1) ~= "\\" then rex.unbind("cmd+/") end
if package.config:sub(1, 1) == "\\" then rex.unbind("ctrl+d") end -- Let the shell handle EOF.
rex.bind("ctrl+e", "client.sidebar.toggle")
rex.bind("ctrl+shift+p", "client.palette.toggle")

local function exec_quiet(command)
  -- pythonw has no console streams; return captured output through a temporary file.
  local output = os.tmpname()
  local launcher = {
    package.config:sub(1, 1) == "\\" and "pythonw.exe" or "python3", "-c",
    [[import json, os, subprocess, sys
if sys.platform == "darwin":
    os.environ["PATH"] = "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS:" + os.environ.get("PATH", "")
try:
    process = subprocess.run(sys.argv[2:], capture_output=True, text=True, encoding="utf-8", errors="replace", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    result = dict(code=process.returncode, stdout=process.stdout, stderr=process.stderr)
except OSError as error:
    result = dict(code=1, stdout="", stderr=str(error))
with open(sys.argv[1], "w", encoding="utf-8") as file:
    json.dump(result, file)
]], output,
  }
  for _, arg in ipairs(command) do launcher[#launcher + 1] = arg end
  local started, err = rex.exec(launcher)
  local file = assert(io.open(output, "r"))
  local text = file:read("*a")
  file:close()
  os.remove(output)
  assert(started, err)
  assert(started.ok, started.stderr ~= "" and started.stderr or "Python launcher failed")
  local result = assert(rex.json.decode(text))
  assert(result.code == 0, result.stderr ~= "" and result.stderr or "Command failed (exit " .. result.code .. ")")
  return result
end

local function open_session(ctx, host, command)
  local windows = package.config:sub(1, 1) == "\\"
  local config = windows and os.getenv("APPDATA")
    or (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config")
  local launcher = {
    windows and "pythonw.exe" or "python3", config .. "/rex/open-session.py", ctx.client_id, host or "",
  }
  for _, arg in ipairs(command) do launcher[#launcher + 1] = arg end
  exec_quiet(launcher)
end

for _, rebuild in ipairs({
  { host = "artoria" },
  { host = "chaldea", target = "root@chaldea" },
}) do
local title = "Rebuild " .. rebuild.host
rex.action{
  name = "rebuild_" .. rebuild.host,
  title = title,
  run = function(ctx)
    local function remote(args)
      local command = { "rex", "-S", "ssh://artoria-root" }
      for _, arg in ipairs(args) do command[#command + 1] = arg end
      return exec_quiet(command)
    end
    local session_id, previous_window
    local sessions = assert(rex.json.decode(remote({ "api", "call", "session.list" }).stdout)).sessions
    for _, session in ipairs(sessions or {}) do
      if session.label == title then session_id = session.session_id; break end
    end
    if session_id then
      local view = assert(rex.json.decode(remote({ "api", "call", "-s", session_id, "session.view" }).stdout))
      for _, window in ipairs(view.windows or {}) do
        if window.label:sub(1, #title + 3) == title .. " - " then
          previous_window = window.window_id
          local block_id = window.focused_block_id
          local process = assert(rex.json.decode(remote({
            "block", "call", "-s", session_id, "-b", block_id, "process",
          }).stdout))
          if process.child and not process.last_exit then
            open_session(ctx, "ssh://artoria-root", { "--background", session_id })
            if window.label == title .. " - running" then return end
            remote({ "api", "call", "-s", session_id, "session.set_window_label",
              assert(rex.json.encode({ window_id = window.window_id, label = title .. " - running" })) })
            remote({ "block", "call", "-s", session_id, "-b", block_id, "write",
              assert(rex.json.encode({ data = "\n" })) })
            return
          end
          break
        end
      end
    end
    local command = session_id
      and { "window", "new", "-s", session_id, title .. " - running", "--focus=false" }
      or { "new", title, "--window", title .. " - running" }
    for _, arg in ipairs({ "--json", "--keep-open", "--shell", "none", "--", "/bin/sh", "-c", [[
rex_cli=$(command -v rex || printf '%s/.local/bin/rex' "$HOME")
rebuild_title=$1
target_host=$3
while :; do
printf '\n\033[1;36m────────────────────────────────────────\n'
date '+%Y-%m-%d %H:%M:%S %Z'
printf '\033[0m'
(
  cd /home/zuruh/vps || exit
  user_jj() { sudo -H -u zuruh -- jj --no-pager --color never "$@"; }
  show_commit() {
    printf '\033[1;33m%s\033[0m ' "$1"
    user_jj log --no-graph -r "${2:-@}" -T 'commit_id.short(12) ++ " " ++ coalesce(description.first_line(), "(no description)") ++ "\n"'
  }
  show_commit "Current:" @- || exit
  eligible=$(user_jj log --no-graph -r '(@ & empty() & children(main)) ~ merges()' -T commit_id) || exit
  if [ -n "$eligible" ]; then
    update_log=$(user_jj fetch 2>&1 && user_jj new main 2>&1) || {
      printf '\033[1;31mUpdate failed:\033[0m\n%s\n' "$update_log"
      exit 1
    }
    show_commit "Updated:" @- || exit
  fi
  printf '\033[1;36mRebuilding %s…\033[0m\n' "$2"
  set -- switch --flake "path:/home/zuruh/vps#$2"
  if [ -n "$target_host" ]; then set -- "$@" --target-host "$target_host"; fi
  nixos-rebuild "$@"
)
status=$?
if [ "$status" -eq 0 ]; then
  title="$rebuild_title - done"
  printf '\n\033[1;32m%s — done\033[0m\n' "$rebuild_title"
else
  title="$rebuild_title - failed ($status)"
  printf '\n\033[1;31m%s — failed (%s)\033[0m\n' "$rebuild_title" "$status"
fi
"$rex_cli" window rename "$title"
IFS= read -r trigger || exit
"$rex_cli" window rename "$rebuild_title - running"
done
]], "rex-rebuild", title, rebuild.host, rebuild.target or "",
    }) do command[#command + 1] = arg end
    local created = assert(rex.json.decode(remote(command).stdout))
    session_id = session_id or created.session_id
    if previous_window then
      remote({ "api", "call", "-s", session_id, "session.close_window",
        assert(rex.json.encode({ window_id = previous_window })) })
    end
    open_session(ctx, "ssh://artoria-root", { "--background", session_id })
  end,
}
end

local wsl_layout
local function new_tab(ctx, options)
  local window = assert(rex.session.new_window(options))
  rex.client.queue("session.select", { session_id = ctx.session_id, window_id = window.window_id })
  return window
end

local function pick_host(title)
  local windows = package.config:sub(1, 1) == "\\"
  local items = windows and {
    { id = "wsl", title = "NixOS (WSL)" },
    { id = "windows", title = "Windows (Nushell)" },
  } or { { id = "local", title = "Local (Nushell)" } }
  -- Read this device's home, not the focused session's remote server.
  local result = exec_quiet({ "rex", "hosts", "list", "--json" })
  local hosts = assert(rex.json.decode(result.stdout)).hosts or {}
  local order = { ["Artoria (zuruh)"] = 1, ["Artoria (root)"] = 2 }
  table.sort(hosts, function(a, b)
    local ar, br = order[a.host.label] or 3, order[b.host.label] or 3
    if ar ~= br then return ar < br end
    return a.host.label < b.host.label
  end)
  local targets = {}
  for _, entry in ipairs(hosts) do
    local id = "host:" .. entry.host.label
    items[#items + 1] = { id = id, title = entry.host.label }
    targets[id] = entry.host
  end
  local choice = rex.ui.pick{ title = title, items = items }
  return choice, choice and targets[choice]
end

local function terminal_cwd(ctx)
  local cwd = assert(rex.block.call("com.superlogical.terminal", "pwd", { block_id = ctx.block_id })).pwd
  if cwd and cwd:match("^file://") then
    cwd = cwd:match("^file://[^/]*(/.*)$")
    if cwd then cwd = cwd:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end) end
  end
  return cwd
end

local function windows_options(ctx)
  local cwd
  if not ctx.server then
    cwd = terminal_cwd(ctx)
    if cwd then cwd = cwd:gsub("^/(%a:)", "%1") end
    if cwd and not (cwd:match("^%a:[/\\]") or cwd:sub(1, 2) == "\\\\") then cwd = nil end
  end
  return {
    shell = "none", command = { os.getenv("USERPROFILE") .. "\\.cargo\\bin\\nu.exe" },
    cwd = cwd or "D:\\dev",
  }
end

-- macOS needs no action: Nushell is the login shell, so every new terminal is nu.
if package.config:sub(1, 1) == "\\" then
  local function new_local_session(ctx, options)
    local command = { "rex", "new", "--json", "--shell", "none" }
    if options.cwd then
      command[#command + 1], command[#command + 2] = "--cwd", options.cwd
    end
    command[#command + 1] = "--"
    for _, arg in ipairs(options.command) do command[#command + 1] = arg end
    open_session(ctx, nil, command)
    return true
  end

  rex.action{
    name = "new_nu_tab",
    title = "New Nushell Tab",
    run = function(ctx)
      return new_local_session(ctx, windows_options(ctx))
    end,
  }

  rex.action{
    name = "new_wsl_tab",
    title = "New NixOS (WSL) Tab",
    run = function(ctx)
      return new_local_session(ctx, wsl_layout(ctx, true).block.options)
    end,
  }

  rex.action{
    name = "new_tab_on_host",
    title = "New Tab on Host",
    run = function(ctx)
      local choice = pick_host("New tab on…")
      if choice == "wsl" then
        assert(rex.invoke("new_wsl_tab"))
      elseif choice == "windows" then
        assert(rex.invoke("new_nu_tab"))
      elseif choice then
        local host = choice:sub(6)
        open_session(ctx, host, { "rex", "-S", host, "new", "--json" })
      end
      rex.client.queue("client.mode.exit_all")
    end,
  }
end

-- Keys translated from zellij's config.kdl. zellij's normal mode is Rex with
-- no mode active; its other modes are the Rex modes below.

wsl_layout = function(ctx, force)
  if package.config:sub(1, 1) ~= "\\" then return end
  if ctx.server and force then
    return rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = { shell = "none", command = {
        "wsl.exe", "--distribution", "NixOS", "--exec", "/run/current-system/sw/bin/nu",
      } },
    }
  end
  local process = assert(rex.block.call("com.superlogical.terminal", "process", {
    block_id = ctx.block_id,
  }))
  local child, foreground = process.child or {}, process.foreground or {}
  local in_wsl = child.name == "wsl.exe" or foreground.name == "wsl.exe"
  if not in_wsl and not force then return end
  local cwd = terminal_cwd(ctx)
  local command = { "wsl.exe", "--distribution", "NixOS" }
  if in_wsl then
    -- SSH can overwrite OSC 7; read this pane's local Nushell cwd instead.
    local result = exec_quiet({
      "wsl.exe", "--distribution", "NixOS", "--exec", "/bin/sh", "-c",
      [[for p in /proc/[0-9]*; do
  [ "$(cat "$p/comm" 2>/dev/null)" = nu ] || continue
  tr '\0' '\n' < "$p/environ" 2>/dev/null | grep -Fxq "REX_BLOCK=$1" || continue
  readlink "$p/cwd" && exit 0
done
echo "Cannot find this pane's WSL Nushell directory" >&2
exit 1]], "rex-wsl-cwd", ctx.block_id,
    })
    cwd = result.stdout:gsub("[\r\n]+$", "")
    assert(cwd and cwd:sub(1, 1) == "/", "The WSL pane has not reported its current directory yet")
    command[#command + 1], command[#command + 2] = "--cd", cwd
  else
    if cwd then cwd = cwd:gsub("^/(%a:)", "%1") end
    if not (cwd and (cwd:match("^%a:[/\\]") or cwd:sub(1, 2) == "\\\\")) then
      cwd = foreground.cwd or child.cwd
    end
    assert(cwd and (cwd:match("^%a:[/\\]") or cwd:sub(1, 2) == "\\\\"), "The source pane has not reported its Windows directory")
  end
  command[#command + 1], command[#command + 2] = "--exec", "/run/current-system/sw/bin/nu"
  -- shortcut: this setup has one configured WSL distro; select per-pane if more are added.
  return rex.layout.block{
    flavor = "com.superlogical.terminal.shell",
    options = {
      shell = "none",
      cwd = not in_wsl and cwd or nil,
      command = command,
    },
  }
end

local function place_shell(ctx, args, layout)
  if args.kind == "tab" then
    new_tab(ctx, { layout = layout })
  elseif args.kind == "floating" then
    assert(rex.session.new_layer{ layout = layout, bounds = { 0.1, 0.1, 0.8, 0.8 }, focus = true })
  else
    local direction = args.direction or "auto"
    if direction == "auto" then
      local size = assert(rex.block.call("com.superlogical.terminal", "size", { block_id = ctx.block_id }))
      direction = size.columns >= size.rows * 2 and "right" or "down"
    end
    assert(direction == "right" or direction == "down", "Invalid shell split direction")
    assert(rex.session.new_split{
      anchor_id = ctx.block_id, layout = layout, focus = true,
      direction = direction == "down" and "vertical" or "horizontal", side = "after",
    })
  end
end

rex.action{
  name = "new_pane_on_host",
  title = "New Pane on Host",
  args = { kind = "string", direction = "string?" },
  run = function(ctx, args)
    assert(not ctx.server, "Host-selected panes require a local Rex tab, not an Artoria-hosted tab")
    assert(args.kind == "split" or args.kind == "floating", "Invalid pane placement")
    local choice, host = pick_host("New pane on…")
    if choice then
      local layout
      if choice == "wsl" then
        layout = wsl_layout(ctx, true)
      else
        local options
        if choice == "windows" then
          options = windows_options(ctx)
        elseif choice == "local" then
          options = { shell = "none", command = { "nu" }, cwd = terminal_cwd(ctx) }
        else
          local target
          for _, endpoint in ipairs(host.endpoints or {}) do
            target = endpoint:match("^(ssh://[^/]+)")
            if target then break end
          end
          assert(target, "This host has no SSH endpoint")
          options = { shell = "none", command = { "ssh", "-t", target } }
        end
        layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = options }
      end
      layout.block.options.exit = { on_completion = true }
      layout.block.label = host and host.label or choice
      place_shell(ctx, args, layout)
    end
    rex.client.queue("client.mode.exit_all")
  end,
}

-- Only WSL needs an explicit command: native split otherwise launches its login shell.
rex.action{
  name = "new_shell",
  title = "New Shell",
  args = { kind = "string", direction = "string?", normal = "boolean?" },
  run = function(ctx, args)
    assert(args.kind == "split" or args.kind == "tab" or args.kind == "floating", "Invalid shell placement")
    local layout = wsl_layout(ctx)
    if layout then
      place_shell(ctx, args, layout)
    elseif args.kind == "split" then
      if not args.direction or args.direction == "auto" then
        rex.client.queue("pane.split.auto")
      else
        rex.client.queue("pane.split", { direction = args.direction })
      end
    else
      rex.client.queue(args.kind == "tab" and "client.tab.new" or "pane.new_floating")
    end
    if args.normal then rex.client.queue("client.mode.exit_all") end
    return true
  end,
}

-- Rex has create/minimize actions, but no create-or-show/hide toggle.
rex.action{
  name = "toggle_floating",
  title = "Toggle Floating Shells",
  run = function(ctx)
    local view = assert(rex.session.view{})
    local window, focused_window
    for _, candidate in ipairs(view.windows or {}) do
      if candidate.window_id == view.active_window_id then window = candidate end
      for _, layer in ipairs(candidate.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          if block.block_id == ctx.block_id then focused_window = candidate end
        end
      end
    end
    window = assert(focused_window or window, "No active Rex tab")
    local floating, visible = {}, false
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "floating" then
        floating[#floating + 1] = layer
        visible = visible or layer.state ~= "minimized"
      end
    end
    if #floating == 0 then
      assert(rex.invoke("new_shell", { kind = "floating" }))
    else
      for index, layer in ipairs(floating) do
        assert(rex.session.set_layer_state{
          layer_id = layer.layer_id,
          state = visible and "minimized" or "normal",
          focus = not visible and index == #floating,
        })
      end
    end
    rex.client.queue("client.mode.exit_all")
  end,
}

-- A zellij binding that acts, then returns to normal mode.
rex.action{
  name  = "then_normal",
  title = "Run an action and return to normal mode",
  args  = { action = "string", args = "object?" },
  run   = function(ctx, args)
    rex.client.queue(args.action, args.args or {})
    rex.client.queue("client.mode.exit_all")
  end,
}

-- Rex modes stack, so switching modes leaves them all first.
-- scroll mode is Rex's copy mode with zellij's keys on top.
rex.action{
  name  = "to_mode",
  title = "Switch key mode",
  args  = { name = "string", copy = "boolean?" },
  run   = function(ctx, args)
    rex.client.queue("pane.copy_mode.exit")
    rex.client.queue("client.mode.exit_all")
    if args.copy then
      rex.client.queue("pane.copy_mode.enter")
    end
    rex.client.queue("client.mode.enter", { name = args.name })
  end,
}

-- Ctrl+C must reach the running program, even in an exclusive Rex key mode.
rex.action{
  name  = "interrupt_normal",
  title = "Interrupt program and return to normal mode",
  run   = function(ctx)
    rex.client.queue("pane.send_key", { key = "ctrl+c" })
    rex.client.queue("client.mode.exit_all")
  end,
}

-- Scroll mode holds terminal input in copy mode, so leave it before sending Ctrl+C.
rex.action{
  name  = "interrupt_scroll",
  title = "Interrupt program from scroll mode",
  run   = function(ctx)
    rex.client.queue("pane.copy_mode.exit")
    rex.client.queue("pane.send_key", { key = "ctrl+c" })
    rex.client.queue("client.mode.exit_all")
  end,
}

-- shared_except "locked": these keys work in every mode but locked.
local alt = {
  { "alt+n", "new_shell", { kind = "split", direction = "auto" } },
  { "alt+h", "pane.focus", { direction = "left" } },
  { "alt+left", "pane.focus", { direction = "left" } },
  { "alt+l", "pane.focus", { direction = "right" } },
  { "alt+right", "pane.focus", { direction = "right" } },
  { "alt+j", "pane.focus", { direction = "down" } },
  { "alt+down", "pane.focus", { direction = "down" } },
  { "alt+k", "pane.focus", { direction = "up" } },
  { "alt+up", "pane.focus", { direction = "up" } },
}
local enter = {
  pane = "ctrl+p",
  resize = "ctrl+n",
  scroll = "ctrl+s",
  tab = "ctrl+t",
  move = "ctrl+m",
}

rex.bind("ctrl+g", "client.mode.enter", { name = "locked" })

for _, b in ipairs(alt) do
  rex.bind(b[1], b[2], b[3])
  -- locked lets a program receive these keys instead of Rex acting on them
  rex.bind("locked/" .. b[1], "pane.send_key", { key = b[1] })
end
for name, key in pairs(enter) do
  if name == "scroll" then
    rex.bind(key, "to_mode", { name = name, copy = true })
  else
    rex.bind(key, "client.mode.enter", { name = name })
  end
  rex.bind("locked/" .. key, "pane.send_key", { key = key })
end
rex.bind("locked/ctrl+c", "pane.send_key", { key = "ctrl+c" })
-- Esc would otherwise leave locked mode; in zellij's locked mode it reaches the program.
rex.bind("locked/esc", "pane.send_key", { key = "esc" })
rex.bind("locked/ctrl+g", "client.mode.exit_all")

for name, key in pairs(enter) do
  rex.mode(name, { exclusive = true })
  -- shared_except "normal" "locked": Enter and Esc return to normal.
  -- Leaving scroll mode also leaves copy mode, which scrolls back to the bottom.
  local leave = name == "scroll" and { "then_normal", { action = "pane.copy_mode.exit" } }
    or { "client.mode.exit_all" }
  rex.bind(name .. "/enter", leave[1], leave[2])
  rex.bind(name .. "/esc", leave[1], leave[2])
  rex.bind(name .. "/" .. key, leave[1], leave[2])
  rex.bind(name .. "/ctrl+c", name == "scroll" and "interrupt_scroll" or "interrupt_normal")
  rex.bind(name .. "/ctrl+g", "to_mode", { name = "locked" })
  for _, b in ipairs(alt) do
    rex.bind(name .. "/" .. b[1], b[2], b[3])
  end
  for other, okey in pairs(enter) do
    if other ~= name then
      rex.bind(name .. "/" .. okey, "to_mode", { name = other, copy = other == "scroll" })
    end
  end
end

-- resize
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/down", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/right", "pane.resize", { direction = "right" })

-- pane
rex.bind("pane/h", "pane.focus", { direction = "left", wrap = false })
rex.bind("pane/left", "pane.focus", { direction = "left", wrap = false })
rex.bind("pane/l", "pane.focus", { direction = "right", wrap = false })
rex.bind("pane/right", "pane.focus", { direction = "right", wrap = false })
rex.bind("pane/j", "pane.focus", { direction = "down", wrap = false })
rex.bind("pane/down", "pane.focus", { direction = "down", wrap = false })
rex.bind("pane/k", "pane.focus", { direction = "up", wrap = false })
rex.bind("pane/up", "pane.focus", { direction = "up", wrap = false })
rex.bind("pane/n", "new_shell", { kind = "split", direction = "auto", normal = true })
rex.bind("pane/d", "new_shell", { kind = "split", direction = "down", normal = true })
rex.bind("pane/r", "new_shell", { kind = "split", direction = "right", normal = true })
rex.bind("pane/x", "then_normal", { action = "pane.close" })
rex.bind("pane/f", "then_normal", { action = "pane.zoom" })
rex.bind("pane/w", "toggle_floating")
rex.bind("pane/e", "then_normal", { action = "pane.float" })
rex.bind("pane/c", "then_normal", { action = "pane.rename" })
rex.bind("pane/a", "to_mode", { name = "pane_host" })
rex.mode("pane_host", { exclusive = true })
rex.bind("pane_host/d", "new_pane_on_host", { kind = "split", direction = "down" })
rex.bind("pane_host/r", "new_pane_on_host", { kind = "split", direction = "right" })
rex.bind("pane_host/n", "new_pane_on_host", { kind = "split", direction = "auto" })
rex.bind("pane_host/w", "new_pane_on_host", { kind = "floating" })
rex.bind("pane_host/esc", "client.mode.exit_all")
rex.bind("pane_host/enter", "client.mode.exit_all")
rex.bind("pane_host/ctrl+p", "to_mode", { name = "pane" })
rex.bind("pane_host/ctrl+c", "interrupt_normal")
rex.bind("pane_host/ctrl+g", "to_mode", { name = "locked" })

-- move
rex.bind("move/h", "pane.move", { direction = "left" })
rex.bind("move/left", "pane.move", { direction = "left" })
rex.bind("move/j", "pane.move", { direction = "down" })
rex.bind("move/down", "pane.move", { direction = "down" })
rex.bind("move/k", "pane.move", { direction = "up" })
rex.bind("move/up", "pane.move", { direction = "up" })
rex.bind("move/l", "pane.move", { direction = "right" })
rex.bind("move/right", "pane.move", { direction = "right" })

-- tab
rex.bind("tab/r", "then_normal", { action = "client.tab.rename" })
for _, key in ipairs({ "h", "left", "up", "k" }) do
  rex.bind("tab/" .. key, "client.tab.previous")
end
for _, key in ipairs({ "l", "right", "down", "j" }) do
  rex.bind("tab/" .. key, "client.tab.next")
end
rex.bind("tab/n", "new_shell", { kind = "tab", normal = true })
rex.bind("tab/x", "then_normal", { action = "client.tab.close" })
rex.bind("tab/b", "then_normal", { action = "pane.move_to_new_tab" })
for index = 1, 9 do
  rex.bind("tab/" .. index, "then_normal", { action = "client.tab.goto", args = { index = index } })
end
-- Let Rex create and select remote sessions; session IDs are server-local.
if package.config:sub(1, 1) == "\\" then
  rex.bind("tab/a", "new_tab_on_host")
else
  rex.bind("tab/a", "then_normal", { action = "session.new.on_host" })
end

-- scroll
rex.bind("scroll/s", "then_normal", {
  action = "pane.copy_mode.search",
  args = { direction = "forward" },
})
local scroll_to = {
  j = "scroll_down", down = "scroll_down",
  k = "scroll_up", up = "scroll_up",
  ["ctrl+f"] = "page_down", pagedown = "page_down", right = "page_down", l = "page_down",
  ["ctrl+b"] = "page_up", pageup = "page_up", left = "page_up", h = "page_up",
  d = "half_page_down",
  u = "half_page_up",
}
for key, to in pairs(scroll_to) do
  rex.bind("scroll/" .. key, "pane.copy_mode.move", { to = to })
end
