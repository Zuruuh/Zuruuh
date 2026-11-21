-- Migrated from wezterm/wezterm.lua and alacritty/alacritty.toml.
-- Keybindings and actions live here. Appearance is a Rex app setting
-- (Settings UI, or `rex do client.setting.<name> value=...`).

-- Both old terminals bound Ctrl+V to paste.
rex.bind("ctrl+v", "pane.paste")

-- zellij runs inside the WSL shell, so its keys must reach it.
-- On Windows Rex puts its defaults on super, which is Ctrl here.
rex.unbind("ctrl+p") -- was: go to anything
rex.unbind("ctrl+n") -- was: new window
rex.unbind("ctrl+g") -- was: go to favorite
rex.unbind("ctrl+f") -- was: find (still in the palette)
rex.unbind("ctrl+d") -- was: split a Rex pane; now EOF reaches the shell

-- alacritty started every shell in D:\dev with nu.
rex.action{
  name = "dev_tab",
  title = "New Tab in D:\\dev",
  description = "Open a nu shell in D:\\dev",
  run = function(ctx)
    return rex.session.new_window{
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        options = {
          shell = "C:\\Users\\zuruh\\.cargo\\bin\\nu.exe",
          cwd = "D:\\dev",
        },
      },
    }
  end,
}
