#requires -Version 7.4
param([string]$Client)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$source = (Resolve-Path "$PSScriptRoot/../home/.config/rex/init.lua").Path
$clients = (rex --autostart=false client ls --json | ConvertFrom-Json).clients
$apps = @($clients | Where-Object { $_.info.kind -eq 'app' -and $_.info.platform -eq 'windows' })
if ($Client) {
    $apps = @($apps | Where-Object { $_.client_id -eq $Client -or $_.info.label -eq $Client })
}
if ($apps.Count -ne 1) {
    throw 'Open Rex for Windows, then select one connected Windows app with -Client LABEL.'
}
$Client = $apps[0].client_id
$actions = (rex -C $Client actions --json | ConvertFrom-Json).actions

# These are client settings, not rex.set keys. Keep the existing theme and palettes.
$settings = [ordered]@{
    default_shell = "$HOME\.cargo\bin\nu.exe"
    'terminal.new_sessions.default_folder' = 'D:\dev'
    font_family = 'MonaspiceAr Nerd Font'
    font_size = 14
    line_height = 1.5
    font_features = 'calt, ss01, ss02, ss03, ss04, ss05, ss06, ss07, ss08, ss09, liga'
    pane_padding_x = 0
    pane_padding_y = 0
    open_menu_with_alt = $false
}
foreach ($path in @($settings.default_shell, $settings['terminal.new_sessions.default_folder'])) {
    if (-not (Test-Path -LiteralPath $path)) { throw "Required path is missing: $path" }
}
foreach ($key in $settings.Keys) {
    if ("client.setting.$key" -notin $actions.name) {
        throw "This Rex client does not support setting: $key"
    }
}

rex config check $source
# A forwarding file needs no administrator privileges or symlink support.
$target = Join-Path $env:APPDATA 'rex/init.lua'
$luaPath = $source.Replace('\', '/').Replace("'", "\'")
$loader = "-- Load the shared dotfiles config; edit that file, not this one.`nreturn dofile('$luaPath')`n"
$directory = Get-Item -LiteralPath (Split-Path $target) -ErrorAction SilentlyContinue
$file = Get-Item -LiteralPath $target -ErrorAction SilentlyContinue
if ($directory.LinkType -or $file.LinkType) {
    # Never write a loader through an existing link: it may overwrite its own source.
    if (-not $file -or (Get-FileHash $target).Hash -ne (Get-FileHash $source).Hash) {
        throw "Existing Rex link does not match the shared config; inspect $target before continuing."
    }
    Write-Host "Keeping the existing Rex config link: $target"
} else {
    if ($file -and (Get-Content -Raw -LiteralPath $target) -ne $loader) {
        Copy-Item -LiteralPath $target -Destination "$target.$(Get-Date -Format yyyyMMddHHmmssfff).bak"
    }
    New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
    Copy-Item -LiteralPath (Join-Path (Split-Path $source) 'open-session.py') -Destination (Split-Path $target) -Force
    Set-Content -LiteralPath $target -Value $loader -NoNewline -Encoding utf8
}
rex config check $target
rex config reload
foreach ($key in $settings.Keys) {
    $json = @{ value = $settings[$key] } | ConvertTo-Json -Compress
    rex -C $Client do "client.setting.$key" --args $json
}
Write-Host "Rex now loads $source. New sessions start in D:\dev; tabs and splits inherit their pane's folder."
