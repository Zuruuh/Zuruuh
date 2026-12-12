-- From the repository root: rex do scripts/test_rex_host_picker.lua
local live_rex, platform = rex, package.config
local function check(separator)
  local actions, bindings, queued, choice, opened = {}, {}, {}
  local fail_hosts
  local in_wsl, cwd = false, "C:\\work\\project with spaces"
  local ctx = { session_id = "session:test", block_id = "block:test", client_id = "client:test" }
  package.config = separator
  rex = {
    bind = function(key, action) bindings[key] = action end,
    unbind = function() end,
    mode = function() end,
    action = function(action) actions[action.name] = action.run end,
    call = function() error("Must not read the focused remote server's host list") end,
    json = live_rex.json,
    exec = function(command)
      assert(command[1] == "pythonw.exe" and command[2] == "-c")
      assert(command[3]:find("CREATE_NO_WINDOW", 1, true))
      local output = command[4]
      for _ = 1, 4 do table.remove(command, 1) end
      local opening = command[1] == "pythonw.exe"
      if opening then
        assert(command[2]:match("/rex/open%-session.py$") and command[3] == ctx.client_id)
        opened = command
      else
        assert(table.concat(command, "|") == "rex|hosts|list|--json")
      end
      local hosts = assert(live_rex.json.encode({
        hosts = { { host = { label = "Artoria (root)" } }, { host = { label = "Artoria (zuruh)" } } },
      }))
      local file = assert(io.open(output, "w"))
      file:write(assert(live_rex.json.encode({
        code = fail_hosts and 1 or 0, stdout = opening and "" or hosts, stderr = fail_hosts and "Hosts unavailable" or "",
      })))
      file:close()
      return { ok = true, code = 0, stderr = "" }
    end,
    invoke = function(name, args) return actions[name](ctx, args) end,
    layout = { block = function(args) return args end },
    client = { queue = function(action, args) queued[#queued + 1] = { action = action, args = args } end },
    ui = { pick = function(options)
      assert(#options.items == 4 and options.items[1].id == "wsl" and options.items[2].id == "windows")
      assert(options.items[3].title == "Artoria (zuruh)" and options.items[4].title == "Artoria (root)")
      return choice
    end },
    block = { call = function(_, method)
      if method == "process" then return { child = { name = in_wsl and "wsl.exe" or "nu.exe" } } end
      if method == "pwd" then return { pwd = cwd } end
      error("Unexpected terminal method: " .. method)
    end },
  }
  assert(loadfile("home/.config/rex/init.lua"))()
  if separator ~= "\\" then
    assert(bindings["tab/a"] == "then_normal" and not actions.new_tab_on_host)
    return
  end
  assert(bindings["tab/a"] == "new_tab_on_host")
  choice = "wsl"
  actions.new_tab_on_host(ctx)
  assert(opened[4] == "" and table.concat(opened, "|"):find("--cwd|" .. cwd, 1, true))
  assert(table.concat(opened, "|"):find("wsl.exe|--distribution|NixOS|--exec|/run/current-system/sw/bin/nu", 1, true))
  assert(queued[1].action == "client.mode.exit_all")
  in_wsl, cwd, queued = true, "/work/project with spaces", {}
  actions.new_tab_on_host(ctx)
  assert(table.concat(opened, "|"):find("--cd|" .. cwd, 1, true))
  choice, opened, queued = "host:Artoria (zuruh)", nil, {}
  ctx.server = "Artoria (root)"
  actions.new_tab_on_host(ctx)
  assert(opened[4] == "Artoria (zuruh)")
  assert(table.concat(opened, "|", 5) == "rex|-S|Artoria (zuruh)|new|--json")
  choice, opened, queued = "windows", nil, {}
  actions.new_tab_on_host(ctx)
  assert(opened[4] == "" and opened[#opened]:match("\\nu.exe$"))
  assert(table.concat(opened, "|"):find("rex|new|--json|--shell|none|--", 1, true))
  fail_hosts, queued = true, {}
  local ok, err = pcall(actions.new_tab_on_host, ctx)
  assert(not ok and tostring(err):find("Hosts unavailable", 1, true) and #queued == 0)
  fail_hosts = false
  choice, queued = nil, {}
  actions.new_tab_on_host(ctx)
  assert(#queued == 1 and queued[1].action == "client.mode.exit_all")
end
local ok, err = pcall(function() check("\\"); check("/") end)
rex, package.config = live_rex, platform
assert(ok, err)
print("PASS: picker order, fresh local/remote sessions, WSL directories, remote-to-Windows choice, cancellation")
