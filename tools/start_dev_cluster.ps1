param(
    [string]$GodotPath = "",
    [string]$ShardId = "shard_01",
    [string]$GatewayHost = "127.0.0.1",
    [int]$GatewayPort = 7100,
    [int]$OaklandPort = 7110,
    [int]$ChicagoPort = 7120,
    [string]$DbDir = $(Join-Path $env:APPDATA "Godot\app_userdata\1929 GAME ST\gateway_data"),
    [string]$SecretEnvVar = "UNDERWORLD_GATEWAY_SECRET"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "lib_underworld_procs.ps1")

$GodotBin = Get-UnderworldGodotBinary -GodotPath $GodotPath
$secretVal = [Environment]::GetEnvironmentVariable($SecretEnvVar)
if ([string]::IsNullOrWhiteSpace($secretVal)) {
    $rngBytes = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rngBytes)
    $secretVal = [BitConverter]::ToString($rngBytes).Replace("-", "").ToLowerInvariant()
    Write-Host "Generated ephemeral dev session secret in process environment ($SecretEnvVar)."
}

$ctrlDir = Join-Path $env:LOCALAPPDATA "UnderworldDevCtrl"
$logsDir = Join-Path $ctrlDir "logs"
New-Item -ItemType Directory -Path $ctrlDir -Force | Out-Null
New-Item -ItemType Directory -Path $logsDir -Force | Out-Null

$tempSecretFile = Join-Path $ctrlDir "dev_session.secret"
Set-Content -Path $tempSecretFile -Value $secretVal -NoNewline -Encoding ASCII

$tracked = New-Object System.Collections.ArrayList

try {
    Write-Host "=== Starting 1929 GAME ST. Local Dev Cluster ($ShardId) ==="
    Write-Host "Database Dir : $DbDir"
    Write-Host "Logs Dir     : $logsDir"

    $gw = Start-UnderworldGatewayProcess -ProjectRoot $ProjectRoot -GodotBinary $GodotBin `
        -DbDir $DbDir -LogPath (Join-Path $logsDir "gateway.log") `
        -ShutdownFile (Join-Path $ctrlDir "gw.stop") -HostIp $GatewayHost -Port $GatewayPort `
        -SecretFile $tempSecretFile
    [void]$tracked.Add($gw)
    if (-not (Wait-UnderworldTcpReady -ProcInfo $gw -TimeoutSec 15)) {
        throw "Gateway failed becoming ready on ${GatewayHost}:${GatewayPort}. Inspect $($gw.LogPath)"
    }
    Write-Host "Gateway ONLINE (PID $($gw.Pid)) on ${GatewayHost}:${GatewayPort}"

    $oak = Start-UnderworldCityProcess -ProjectRoot $ProjectRoot -GodotBinary $GodotBin `
        -ShardId $ShardId -CityId "oakland" -LogPath (Join-Path $logsDir "${ShardId}_oakland.log") `
        -ShutdownFile (Join-Path $ctrlDir "oakland.stop") -CityPort $OaklandPort `
        -GatewayHost $GatewayHost -GatewayPort $GatewayPort -SecretFile $tempSecretFile
    [void]$tracked.Add($oak)
    if (-not (Wait-UnderworldTcpReady -ProcInfo $oak -TimeoutSec 15)) {
        throw "Oakland failed becoming ready on port $OaklandPort. Inspect $($oak.LogPath)"
    }
    Write-Host "Oakland ONLINE (PID $($oak.Pid)) on 127.0.0.1:$OaklandPort"

    $chi = Start-UnderworldCityProcess -ProjectRoot $ProjectRoot -GodotBinary $GodotBin `
        -ShardId $ShardId -CityId "chicago" -LogPath (Join-Path $logsDir "${ShardId}_chicago.log") `
        -ShutdownFile (Join-Path $ctrlDir "chicago.stop") -CityPort $ChicagoPort `
        -GatewayHost $GatewayHost -GatewayPort $GatewayPort -SecretFile $tempSecretFile
    [void]$tracked.Add($chi)
    if (-not (Wait-UnderworldTcpReady -ProcInfo $chi -TimeoutSec 15)) {
        throw "Chicago failed becoming ready on port $ChicagoPort. Inspect $($chi.LogPath)"
    }
    Write-Host "Chicago ONLINE (PID $($chi.Pid)) on 127.0.0.1:$ChicagoPort"

    Write-Host "`nAll 3 processes running cleanly. Press Enter to shut down gracefully..."
    [void](Read-Host)
}
finally {
    Write-Host "Shutting down dev cluster gracefully..."
    Clear-UnderworldTrackedProcesses -Tracked $tracked
    if (Test-Path $tempSecretFile) { Remove-Item $tempSecretFile -Force -ErrorAction SilentlyContinue }
    Write-Host "Dev cluster stopped."
}
