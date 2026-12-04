# Shared PowerShell process management helpers for 1929 GAME ST. Stage 3 Gateway & City processes.

function Get-UnderworldGodotBinary {
    param([string]$GodotPath = "")
    if (-not [string]::IsNullOrWhiteSpace($GodotPath)) {
        return $GodotPath
    }
    if (-not [string]::IsNullOrWhiteSpace($env:GODOT_BIN)) {
        return $env:GODOT_BIN
    }
    return "C:\Users\shatt\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe"
}

function New-UnderworldTempRunDir {
    param([string]$Prefix = "underworld_run")
    $base = Join-Path $env:LOCALAPPDATA "UnderworldTempRuns"
    if (-not (Test-Path $base)) {
        New-Item -ItemType Directory -Path $base -Force | Out-Null
    }
    $stamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $dir = Join-Path $base ("{0}_{1}_{2}" -f $Prefix, $stamp, $PID)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $dir "db") -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $dir "logs") -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $dir "ctrl") -Force | Out-Null
    return $dir
}

function Start-UnderworldGatewayProcess {
    param(
        [string]$ProjectRoot,
        [string]$GodotBinary,
        [string]$DbDir,
        [string]$LogPath,
        [string]$ShutdownFile,
        [string]$HostIp = "127.0.0.1",
        [int]$Port = 7100,
        [string]$SecretFile = "",
        [string[]]$ExtraArgs = @()
    )
    if (Test-Path $ShutdownFile) { Remove-Item $ShutdownFile -Force }
    $argList = @(
        "--headless",
        "--log-file", $LogPath,
        "--path", $ProjectRoot,
        "--script", "res://scripts/server/gateway/gateway_main.gd",
        "--",
        "--gateway-db-dir=$DbDir",
        "--gateway-host=$HostIp",
        "--gateway-port=$Port",
        "--shutdown-file=$ShutdownFile"
    )
    if (-not [string]::IsNullOrWhiteSpace($SecretFile)) {
        $argList += "--gateway-secret-file=$SecretFile"
    }
    foreach ($a in $ExtraArgs) { $argList += $a }

    $proc = Start-Process -FilePath $GodotBinary -ArgumentList $argList -PassThru -WindowStyle Hidden
    return [pscustomobject]@{
        Name = "gateway"
        Pid = $proc.Id
        Process = $proc
        Host = $HostIp
        Port = $Port
        LogPath = $LogPath
        ShutdownFile = $ShutdownFile
    }
}

function Start-UnderworldCityProcess {
    param(
        [string]$ProjectRoot,
        [string]$GodotBinary,
        [string]$ShardId,
        [string]$CityId,
        [string]$LogPath,
        [string]$ShutdownFile,
        [string]$CityHost = "127.0.0.1",
        [int]$CityPort = 7110,
        [string]$GatewayHost = "127.0.0.1",
        [int]$GatewayPort = 7100,
        [string]$SecretFile = "",
        [string[]]$ExtraArgs = @()
    )
    if (Test-Path $ShutdownFile) { Remove-Item $ShutdownFile -Force }
    $argList = @(
        "--headless",
        "--log-file", $LogPath,
        "--path", $ProjectRoot,
        "--script", "res://scripts/server/city/city_main.gd",
        "--",
        "--shard-id=$ShardId",
        "--city-id=$CityId",
        "--city-host=$CityHost",
        "--city-port=$CityPort",
        "--gateway-host=$GatewayHost",
        "--gateway-port=$GatewayPort",
        "--shutdown-file=$ShutdownFile"
    )
    if (-not [string]::IsNullOrWhiteSpace($SecretFile)) {
        $argList += "--city-secret-file=$SecretFile"
    }
    foreach ($a in $ExtraArgs) { $argList += $a }

    $proc = Start-Process -FilePath $GodotBinary -ArgumentList $argList -PassThru -WindowStyle Hidden
    return [pscustomobject]@{
        Name = "$ShardId/$CityId"
        Pid = $proc.Id
        Process = $proc
        Host = $CityHost
        Port = $CityPort
        LogPath = $LogPath
        ShutdownFile = $ShutdownFile
    }
}

function Wait-UnderworldTcpReady {
    param(
        $ProcInfo,
        [int]$TimeoutSec = 12
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if ($ProcInfo.Process.HasExited) {
            return $false
        }
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient
            $ar = $tcp.BeginConnect($ProcInfo.Host, $ProcInfo.Port, $null, $null)
            if ($ar.AsyncWaitHandle.WaitOne(150, $false) -and $tcp.Connected) {
                $tcp.EndConnect($ar)
                $tcp.Close()
                return $true
            }
            $tcp.Close()
        }
        catch {
        }
        Start-Sleep -Milliseconds 100
    }
    return $false
}

function Stop-UnderworldProcessGraceful {
    param(
        $ProcInfo,
        [int]$TimeoutSec = 8
    )
    if ($null -eq $ProcInfo -or $null -eq $ProcInfo.Process) { return 0 }
    if ($ProcInfo.Process.HasExited) { return $ProcInfo.Process.ExitCode }

    Set-Content -Path $ProcInfo.ShutdownFile -Value "stop" -Encoding ASCII
    if ($ProcInfo.Process.WaitForExit($TimeoutSec * 1000)) {
        return $ProcInfo.Process.ExitCode
    }
    Stop-UnderworldProcessForce -ProcInfo $ProcInfo
    return -1
}

function Stop-UnderworldProcessForce {
    param($ProcInfo)
    if ($null -eq $ProcInfo -or $null -eq $ProcInfo.Process) { return }
    if (-not $ProcInfo.Process.HasExited) {
        Stop-Process -Id $ProcInfo.Pid -Force -ErrorAction SilentlyContinue
        $ProcInfo.Process.WaitForExit(3000) | Out-Null
    }
}

function Clear-UnderworldTrackedProcesses {
    param([System.Collections.IList]$Tracked)
    if ($null -eq $Tracked) { return }
    for ($i = $Tracked.Count - 1; $i -ge 0; $i--) {
        $p = $Tracked[$i]
        try {
            if ($null -ne $p -and $null -ne $p.Process -and -not $p.Process.HasExited) {
                Stop-UnderworldProcessGraceful -ProcInfo $p -TimeoutSec 3 | Out-Null
                if (-not $p.Process.HasExited) {
                    Stop-UnderworldProcessForce -ProcInfo $p
                }
            }
        }
        catch {
        }
    }
}
