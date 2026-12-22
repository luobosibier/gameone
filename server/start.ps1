param(
    [string]$BindAddress = "127.0.0.1",
    [ValidateRange(1,65535)][int]$Port = 1789,
    [string]$Godot = $env:GODOT_EXE
)
$ErrorActionPreference = "Stop"
if (-not $Godot) {
    $localEngine = "D:\Program Files\Godot_v4.7.2-stable_win64.exe"
    $Godot = if (Test-Path -LiteralPath $localEngine) { $localEngine } else { "godot" }
}
$project = Split-Path -Path $PSScriptRoot -Parent
& $Godot --headless --path $project --script res://server/main.gd -- --bind $BindAddress --port $Port | Out-Host
exit $LASTEXITCODE
