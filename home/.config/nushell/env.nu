source ~/.config/nushell/dotenv.nu
use std *

$env.PROMPT_INDICATOR_VI_INSERT = {|| ": " }
$env.PROMPT_INDICATOR_VI_NORMAL = {|| "> " }
$env.PROMPT_MULTILINE_INDICATOR = {|| "::: " }

if not ('HOME' in $env) {
    $env.HOME = $"C:($env.HOMEPATH)"
}

if $nu.os-info.name == 'windows' {
    path add 'D:\Bin'
    path add $"($env.HOME)\\AppData\\bin"
    path add $"($env.HOME)\\scoop\\apps\\perl\\current\\perl\\bin"
    path add $"($env.HOME)\\scoop\\apps\\starship\\current"
    $env.XDG_DATA_HOME = $env.APPDATA
    $env.XDG_STATE_HOME = $env.LOCALAPPDATA
    $env.PWSH = "C:\\Users\\zuruh\\scoop\\shims\\pwsh.exe"

    # # android
    # $env.ANDROID_HOME = 'D:\\Android'
    # $env.NDK_HOME = (ls $"($env.ANDROID_HOME)\\ndk" | get 0.name)
    # path add 'D:\\Android\\platform-tools'

    # csharp
    path add $"($env.HOME)\\.dotnet\\tools"
    $env.BASH = $"($env.HOME)\\scoop\\shims\\bash.exe"
    path add ($env.BASH | path dirname)
}

if $nu.os-info.name == 'linux' and ('/run/current-system/etc/set-environment' | path exists) {
    load-sh-env /run/current-system/etc/set-environment
}

if $nu.os-info.name == 'macos' and ('/run/current-system/etc/bashrc' | path exists) {
    load-sh-env /run/current-system/etc/bashrc
}

if $nu.os-info.name in ['linux', 'macos'] {
    path add --append $"($env.HOME)/.local/bin"
}

if $nu.os-info.name == 'macos' {
    path add '/opt/homebrew/bin'
    path add '/opt/homebrew/sbin'
    path add '/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS'
    path add $"($env.HOME)/.orbstack/bin"
}

# Cargo
path add $"($env.HOME)/.cargo/bin"

# Bun
if not ('BUN_INSTALL' in $env) {
    if ($"($env.HOME)/.bun" | path exists) {
        $env.BUN_INSTALL = $"($env.HOME)/.bun"
    } else if ($"($env.HOME)/.cache/.bun" | path exists) {
        $env.BUN_INSTALL = $"($env.HOME)/.cache/.bun"
    }

    if 'BUN_INSTALL' in $env {
        path add $"($env.BUN_INSTALL)/bin"
    }
}

# Python
$env.VIRTUAL_ENV_DISABLE_PROMPT = true

if ('XDG_DATA_HOME' in $env | not $in) {
    $env.XDG_DATA_HOME = $"($env.HOME)/.local/share"
}

# PHP
$env.COMPOSER_HOME = $"($env.XDG_DATA_HOME)/composer"
$env.APP_ENV = 'dev'

# pnpm
$env.PNPM_HOME = $"($env.home)/.local/share/pnpm"
$env.PATH = ($env.PATH | split row (char esep) | prepend $env.PNPM_HOME)
$env.PATH = ($env.PATH | split row (char esep) | prepend ($env.PNPM_HOME | path join "bin") )
# pnpm end

# telemetry and ads
$env.DO_NOT_TRACK = 1
$env.ADBLOCK = 1
$env.STORYBOOK_DISABLE_TELEMETRY = 1
$env.DISABLE_OPENCOLLECTIVE = 1

# random stuff
$env.COLORTERM = 'truecolor'

if not ('EDITOR' in $env) {
    $env.EDITOR = (which nvim | get path.0)
}

$env.VISUAL = $env.EDITOR

if not ('PAGER' in $env) {
    let tspin = which tspin;
    $env.PAGER = (
        if ($tspin | is-empty) {
            (which less | get path.0)
        } else {
            ($tspin | get path.0)
        }
    )
}

$env.AWS_DEFAULT_REGION = 'eu-west-3'
$env.STARSHIP_LOG = 'error'
$env.TERM = 'xterm-256color'

#================================ PLUGINS ========================================#
# if $nu.os-info.name != 'windows' {
#     # These operations are painfully slow on windows (+250ms)
#     # So it's better if it's done manually and periodically
#     let now = date now | format date '%Y-%m-%d';
#     let should_refresh_plugins = try {
#         let plugins_refreshed_at = open -r ~/.config/nushell/plugins_refreshed_at.txt
#         $plugins_refreshed_at != $now
#     } catch { true }
#
#     if $should_refresh_plugins {
#         let _ = [
#             { || $now | save -f ~/.config/nushell/plugins/plugins_refreshed_at.txt }
#             # { || zoxide init nushell | save -f ~/.config/nushell/plugins/zoxide.nu }
#             # { || starship init nu | save -f ~/.config/nushell/plugins/starship.nu }
#             # Disable atuin for now since it uses deprecated nushell syntax
#             # { || atuin init nu --disable-up-arrow | save -f ~/.config/nushell/plugins/atuin.nu }
#         ] | par-each {|callback| do $callback}
#     }
# }
