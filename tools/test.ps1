$ErrorActionPreference = 'Stop'
if (-not $env:GODOT_BIN) { throw 'Set GODOT_BIN to a Godot 4.x Standard console executable.' }
$project = Join-Path (Split-Path $PSScriptRoot -Parent) 'game'
& $env:GODOT_BIN --headless --path $project --editor --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $env:GODOT_BIN --headless --path $project --quit-after 5
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $env:GODOT_BIN --headless --path $project --script res://tests/smoke_test.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $env:GODOT_BIN --headless --path $project --script res://tests/character_state_test.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $env:GODOT_BIN --headless --path $project --script res://tests/persona_build_test.gd
exit $LASTEXITCODE
