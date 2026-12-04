param(
    [string]$GodotPath = ""
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "lib_underworld_procs.ps1")

$GodotBin = Get-UnderworldGodotBinary -GodotPath $GodotPath
$ValidateScript = Join-Path $PSScriptRoot "validate_headless.ps1"

function Invoke-Stage3Suite {
    param(
        [string]$ScriptResPath,
        [string]$Label
    )
    Write-Host "`n=== Running $Label ($ScriptResPath) ==="
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $raw = (& $GodotBin --headless --path $ProjectRoot --script $ScriptResPath 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
        $code = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $prevEap
    }
    Write-Host $raw.TrimEnd()
    if ($code -ne 0) {
        throw "$Label failed with exit code $code"
    }
    if ($raw -match "(?m)^(SCRIPT ERROR:|ERROR:)") {
        throw "$Label reported Godot errors in output."
    }
}

$beforeGodotPids = @((Get-Process -Name "Godot*" -ErrorAction SilentlyContinue) | Select-Object -ExpandProperty Id)

try {
    Write-Host "=========================================================="
    Write-Host "1929 GAME ST. — Full Phase 2 Stage 3 Integration Runner"
    Write-Host "=========================================================="

    # 1. Full headless syntax checks & all unit/contract/TCP test suites
    powershell -ExecutionPolicy Bypass -File $ValidateScript -GodotPath $GodotBin
    if ($LASTEXITCODE -ne 0) {
        throw "validate_headless.ps1 failed with exit code $LASTEXITCODE"
    }

    # 2. Real OS multi-process Gateway + Oakland + Chicago E2E & crash-recovery suite
    Invoke-Stage3Suite -ScriptResPath "res://tests/suite_multiprocess_integration.gd" -Label "Multi-Process OS Integration Suite"

    # 3. Controlled capacity enforcement & 10-client live OS burst + 100-session benchmark
    Invoke-Stage3Suite -ScriptResPath "res://tests/suite_shard_capacity_validation.gd" -Label "Shard Capacity & Latency Validation Suite"

    # 4. Compatibility renderer startup sanity check
    Write-Host "`n=== Compatibility Renderer Runtime Check (--path --quit) ==="
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $rtOut = (& $GodotBin --path $ProjectRoot --quit 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
    $rtCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    Write-Host $rtOut.TrimEnd()
    if ($rtCode -ne 0) {
        throw "Compatibility runtime check failed with exit code $rtCode"
    }

    Write-Host "`nALL STAGE 3 INTEGRATION, MULTI-PROCESS, AND CAPACITY CHECKS PASSED."
}
finally {
    # Ensure zero test-spawned child Godot processes survive if interrupted or on error
    $afterGodotPids = @((Get-Process -Name "Godot*" -ErrorAction SilentlyContinue) | Select-Object -ExpandProperty Id)
    $orphanCount = 0
    foreach ($gpid in $afterGodotPids) {
        if ($gpid -notin $beforeGodotPids) {
            $orphanCount++
            Write-Warning "Cleaning up lingering test Godot child PID $gpid"
            Stop-Process -Id $gpid -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host "ChildProcessCleanup: lingering_new_godot_pids=$orphanCount"
}
