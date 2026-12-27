# Abre dos ventanas en este PC, anfitrión e invitado, para probar el duelo. Uso: .\tools\duelo_local.ps1 -Lag 80
param([int]$Lag = 80)
$godot = "$env:LOCALAPPDATA\Programs\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
$game = Split-Path $PSScriptRoot -Parent
Start-Process $godot -ArgumentList "--path `"$game`" --position 40,60 -- --host --lag=$Lag"
Start-Sleep -Seconds 2
Start-Process $godot -ArgumentList "--path `"$game`" --position 620,320 -- --join=127.0.0.1 --lag=$Lag"
