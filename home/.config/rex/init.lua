-- Rex init.lua, shared by the macOS and Windows servers.
-- Keybindings and actions live here. Appearance is a Rex app setting
-- (Settings UI, or `rex do client.setting.<name> value=...`).

-- Both old terminals bound Ctrl+V to paste.
rex.bind("ctrl+v", "pane.paste")
rex.bind("ctrl+c", "pane.send_key", { key = "ctrl+c" })
rex.bind("ctrl+shift+c", "pane.copy")
rex.unbind("cmd+/")
rex.unbind("ctrl+d") -- Let the shell handle EOF instead of Rex's Windows split shortcut.
rex.bind("ctrl+e", "client.sidebar.toggle")

-- macOS needs no action: Nushell is the login shell, so every new terminal is nu.
if package.config:sub(1, 1) == "\\" then
  -- alacritty started every shell in D:\dev with nu.
  rex.action{
    name = "new_nu_tab",
    title = "New Nushell Tab",
    run = function(ctx)
      return rex.session.new_window{
        layout = rex.layout.block{
          flavor = "com.superlogical.terminal.shell",
          options = { shell = "C:\\Users\\zuruh\\.cargo\\bin\\nu.exe", cwd = "D:\\dev" },
        },
      }
    end,
  }

  -- the command wezterm.lua used to start NixOS (WSL)
  rex.action{
    name = "new_wsl_tab",
    title = "New NixOS (WSL) Tab",
    run = function(ctx)
      return rex.session.new_window{
        layout = rex.layout.block{
          flavor = "com.superlogical.terminal.shell",
          options = {
            command = {
              "wsl.exe", "--distribution", "NixOS", "--cd", "/home/zuruh",
              "--", "/run/current-system/sw/bin/nu", "--login",
            },
            shell = "none",
          },
        },
      }
    end,
  }
end

-- Keys translated from zellij's config.kdl. zellij's normal mode is Rex with
-- no mode active; its other modes are the Rex modes below.

local function wsl_layout(ctx)
  if package.config:sub(1, 1) ~= "\\" then return end
  local process = assert(rex.block.call("com.superlogical.terminal", "process", {
    block_id = ctx.block_id,
  }))
  local child, foreground = process.child or {}, process.foreground or {}
  if child.name ~= "wsl.exe" and foreground.name ~= "wsl.exe" then return end
  local cwd = assert(rex.block.call("com.superlogical.terminal", "pwd", {
    block_id = ctx.block_id,
  })).pwd
  if cwd and cwd:match("^file://") then
    cwd = cwd:match("^file://[^/]*(/.*)$")
    if cwd then cwd = cwd:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end) end
  end
  assert(cwd and cwd:sub(1, 1) == "/", "The WSL pane has not reported its current directory yet")
  -- shortcut: this setup has one configured WSL distro; select per-pane if more are added.
  return rex.layout.block{
    flavor = "com.superlogical.terminal.shell",
    options = {
      shell = "none",
      command = { "wsl.exe", "--distribution", "NixOS", "--cd", cwd,
        "--exec", "/run/current-system/sw/bin/nu" },
    },
  }
end

-- Only WSL needs an explicit command: native split otherwise launches its login shell.
rex.action{
  name = "new_shell",
  title = "New Shell",
  args = { kind = "string", direction = "string?", normal = "boolean?" },
  run = function(ctx, args)
    assert(args.kind == "split" or args.kind == "tab" or args.kind == "floating", "Invalid shell placement")
    local layout = wsl_layout(ctx)
    if layout then
      if args.kind == "tab" then
        assert(rex.session.new_window{ layout = layout })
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
rex.bind("tab/a", "then_normal", { action = "session.new.on_host" })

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
