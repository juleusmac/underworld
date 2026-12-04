param(
    [string]$GodotPath = $(if ($env:GODOT_BIN) { $env:GODOT_BIN } else { "C:\Users\shatt\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe" }),
    [switch]$SkipTests
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$ProjectFile = Join-Path $ProjectRoot "project.godot"

Write-Host "=== 1929 GAME ST. Headless Validation ==="
Write-Host "Project Root : $ProjectRoot"
Write-Host "Godot Binary : $GodotPath"

if (-not (Test-Path $GodotPath)) {
    Write-Error "Godot executable not found at: $GodotPath"
    exit 1
}

if (-not (Test-Path $ProjectFile)) {
    Write-Error "Missing project.godot at: $ProjectFile"
    exit 1
}

$ProjectGodotFiles = Get-ChildItem -Path $ProjectRoot -Filter "project.godot" -Recurse -File
if ($ProjectGodotFiles.Count -ne 1) {
    Write-Error "Expected exactly 1 project.godot file, found $($ProjectGodotFiles.Count)"
    exit 1
}

function Invoke-GodotHeadless {
    param(
        [string[]]$Arguments,
        [string]$StepLabel,
        [switch]$AllowExpectedDriverErrors
    )

    Write-Host "`n--- $StepLabel ---"
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $raw = (& $GodotPath @Arguments 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
        $code = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $prevEap
    }
    if ($raw.Trim().Length -gt 0) {
        Write-Host $raw.TrimEnd()
    }
    if ($code -ne 0) {
        Write-Error "$StepLabel failed with exit code $code"
        exit $code
    }
    if ($raw -match "(?m)^SCRIPT ERROR:") {
        Write-Error "$StepLabel reported GDScript errors in output."
        exit 1
    }
    if (-not $AllowExpectedDriverErrors -and $raw -match "(?m)^ERROR:") {
        Write-Error "$StepLabel reported Godot errors in output."
        exit 1
    }
    return $raw
}

$versionOut = Invoke-GodotHeadless -Arguments @("--headless", "--version") -StepLabel "1. Engine Version Check"
if ($versionOut -notmatch "4\.7\.2") {
    Write-Error "Expected Godot 4.7.2, got: $versionOut"
    exit 1
}

Invoke-GodotHeadless -Arguments @("--headless", "--path", $ProjectRoot, "--import") -StepLabel "2. Headless Resource Import & Project Parse" | Out-Null

Invoke-GodotHeadless -Arguments @("--headless", "--path", $ProjectRoot, "--quit") -StepLabel "3. Headless Main Scene Boot & Quit" | Out-Null

$gdFiles = Get-ChildItem -Path $ProjectRoot -Filter "*.gd" -Recurse -File | Where-Object {
    $_.FullName -notmatch "\\(\.godot|addons)\\"
}

Write-Host "`n--- 4. GDScript Syntax Check ($($gdFiles.Count) scripts) ---"
foreach ($script in $gdFiles) {
    $rel = $script.FullName.Substring($ProjectRoot.Length + 1).Replace("\", "/")
    $resPath = "res://$rel"
    Invoke-GodotHeadless -Arguments @("--headless", "--path", $ProjectRoot, "--script", $resPath, "--check-only") -StepLabel "Check $resPath" | Out-Null
}

if (-not $SkipTests) {
    $testDir = Join-Path $ProjectRoot "tests"
    $testFiles = @()
    if (Test-Path $testDir) {
        $testFiles = Get-ChildItem -Path $testDir -Filter "test_*.gd" -File | Sort-Object Name
    }
    Write-Host "`n--- 5. Automated Headless Test Suite ($($testFiles.Count) suites) ---"
    foreach ($testScript in $testFiles) {
        $rel = $testScript.FullName.Substring($ProjectRoot.Length + 1).Replace("\", "/")
        $resPath = "res://$rel"
        Invoke-GodotHeadless -Arguments @("--headless", "--path", $ProjectRoot, "--script", $resPath) -StepLabel "Run $resPath" -AllowExpectedDriverErrors | Out-Null
    }
}

Write-Host "`nALL HEADLESS VALIDATION CHECKS PASSED."
exit 0
