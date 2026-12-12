-- From the repository root: rex do scripts/test_rex_rebuild.lua (does not run a rebuild).
local live_rex, platform = rex, package.config
local actions, bindings, fail = {}, {}
rex = {
  bind = function(key, action) bindings[key] = action end,
  unbind = function() end,
  mode = function() end,
  action = function(action) actions[action.name] = action end,
  json = live_rex.json,
  exec = function(command)
    assert(command[1] == (package.config == "\\" and "pythonw.exe" or "python3"))
    assert(command[2] == "-c" and command[3]:find("CREATE_NO_WINDOW", 1, true))
    local file = assert(io.open(command[4], "w"))
    file:write(assert(live_rex.json.encode({
      code = fail and 7 or 0, stdout = "", stderr = fail and "Cannot reach Artoria" or "",
    })))
    file:close()
    for _ = 1, 4 do table.remove(command, 1) end
    assert(#command == 14)
    assert(table.concat(command, "|", 1, 13) ==
      "rex|-S|ssh://artoria-root|new|Rebuild artoria|--keep-open|--window|Rebuild artoria - running|--shell|none|--|/bin/sh|-c")
    assert(command[14]:find("nixos-rebuild switch --flake path:/home/zuruh/vps#artoria", 1, true))
    assert(command[14]:find('failed ($status)', 1, true) and command[14]:find('exit "$status"', 1, true))
    return { ok = true, code = 0, stderr = "" }
  end,
}
local ok, err = pcall(function()
  assert(loadfile("home/.config/rex/init.lua"))()
  assert(bindings["ctrl+shift+p"] == "client.palette.toggle")
  assert(actions.rebuild_artoria.title == "Rebuild artoria")
  for _, separator in ipairs({ "\\", "/" }) do
    package.config, fail = separator, false
    actions.rebuild_artoria.run({})
    fail = true
    local succeeded, failure = pcall(actions.rebuild_artoria.run, {})
    assert(not succeeded and tostring(failure):find("Cannot reach Artoria", 1, true))
  end
end)
rex, package.config = live_rex, platform
assert(ok, err)
print("PASS: hidden Windows launcher, rebuild command, tab status, palette binding, startup errors")
