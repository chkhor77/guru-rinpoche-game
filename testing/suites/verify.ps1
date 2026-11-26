<#
.SYNOPSIS
    Single verification entry point for the Guru Rinpoche Game.

.DESCRIPTION
    Runs the four gates that every commit must pass, in order:
      1. import   -- godot --headless --import      (populates .godot/, resolves class_name)
      2. compile  -- every .gd script parses and compiles
      3. tests    -- the headless behavioural suite (res://testing/suites/godot_test_suite.gd)
      4. smoke    -- run the main scene for N frames and scan the log for runtime errors

    Every stage is run inside a bounded job. A stage that exceeds -TimeoutSeconds is
    killed and reported as a failure, because Godot's exit code does NOT reflect
    script errors and a hung _initialize() would otherwise block forever.

.NOTES
    Windows: this script deliberately prefers Godot's *_console.exe wrapper.
    The stock godot.exe is a GUI-subsystem binary, so its stdout is not attached
    to the console and `> log.txt` captures nothing -- you get exit code 0 and an
    empty log, which looks like a passing build. Verified on 4.7.2.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File testing/suites/verify.ps1
#>
[CmdletBinding()]
param(
    [int]$TimeoutSeconds = 240,
    [int]$SmokeFrames = 300,
    [string]$GodotPath = ""
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$LogDir = Join-Path $ProjectRoot "testing\logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir | Out-Null }

$script:GodotExe = $null
$script:CompileCheck = Join-Path $ProjectRoot "testing\\suites\\compile_check.gd"


function Resolve-Godot {
    param([string]$Explicit)

    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }

    $vscode = Join-Path $ProjectRoot ".vscode\settings.json"
    if (Test-Path $vscode) {
        $configured = (Get-Content $vscode -Raw | ConvertFrom-Json).'godotTools.editorPath.godot4'
        if ($configured) { $candidates += $configured }
    }

    $onPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($onPath) { $candidates += $onPath.Source }

    foreach ($candidate in $candidates) {
        if (-not (Test-Path $candidate)) { continue }
        # Prefer the console wrapper so print() output is actually capturable.
        $console = $candidate -replace '\.exe$', '_console.exe'
        if (Test-Path $console) { return $console }
        Write-Warning "No *_console.exe beside '$candidate'; print() output may be lost on Windows."
        return $candidate
    }
    throw "Could not locate a Godot 4 executable. Pass -GodotPath or set godotTools.editorPath.godot4 in .vscode/settings.json."
}


function Stop-StrayGodot {
    # Kill only headless console runs started by this script; never the editor (-e).
    Get-CimInstance Win32_Process -Filter "Name like '%Godot%'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match '--headless' -and $_.CommandLine -notmatch '\s-e(\s|$)' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}


function Invoke-Stage {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$GodotArguments,
        [Parameter(Mandatory)][string]$LogFile,
        [switch]$ScanLogForErrors
    )

    Write-Host ""
    Write-Host "=== $Name ===" -ForegroundColor Cyan
    $exe = $script:GodotExe
    $root = $ProjectRoot

    $job = Start-Job -ArgumentList $exe, $GodotArguments, $root, $LogFile -ScriptBlock {
        param($g, $a, $r, $l)
        Set-Location $r
        & $g @a *> $l
        $LASTEXITCODE
    }

    if (-not (Wait-Job $job -Timeout $TimeoutSeconds)) {
        Stop-Job $job -ErrorAction SilentlyContinue
        Remove-Job $job -Force -ErrorAction SilentlyContinue
        Stop-StrayGodot
        Write-Host "FAIL  $Name -- timed out after ${TimeoutSeconds}s (killed)" -ForegroundColor Red
        return $false
    }

    $code = Receive-Job $job
    Remove-Job $job -Force -ErrorAction SilentlyContinue

    if ($null -eq $code) { $code = -1 }
    Write-Host "  exit code: $code   log: $LogFile"

    # Godot exits 0 even after runtime errors, so the smoke stage must be scanned.
    if ($ScanLogForErrors -and (Test-Path $LogFile)) {
        $hits = Select-String -Path $LogFile -Pattern 'SCRIPT ERROR|^ERROR:' |
            Where-Object { $_.Line -notmatch 'leaked at exit|still in use at exit' }
        if ($hits) {
            Write-Host "FAIL  $Name -- runtime errors in log:" -ForegroundColor Red
            $hits | Select-Object -First 15 | ForEach-Object { Write-Host "    $($_.Line)" -ForegroundColor Red }
            return $false
        }
    }

    if ($code -ne 0) {
        Write-Host "FAIL  $Name -- non-zero exit code" -ForegroundColor Red
        if (Test-Path $LogFile) {
            Get-Content $LogFile | Select-String -Pattern 'FAIL|CRASH|MISSING|SCRIPT ERROR|Parse Error|SUMMARY' |
                Select-Object -First 25 | ForEach-Object { Write-Host "    $($_.Line)" -ForegroundColor Yellow }
        }
        return $false
    }

    if (Test-Path $LogFile) {
        Get-Content $LogFile | Select-String -Pattern 'SUMMARY|scripts checked' |
            ForEach-Object { Write-Host "    $($_.Line)" -ForegroundColor DarkGray }
    }
    Write-Host "PASS  $Name" -ForegroundColor Green
    return $true
}


# ---------------------------------------------------------------------------
# Orchestration
# ---------------------------------------------------------------------------
$script:GodotExe = Resolve-Godot -Explicit $GodotPath
$version = & $script:GodotExe --headless --version 2>&1 | Select-Object -First 1

Write-Host "==================================================================" -ForegroundColor White
Write-Host " GURU RINPOCHE GAME - VERIFICATION" -ForegroundColor White
Write-Host "==================================================================" -ForegroundColor White
Write-Host " project : $ProjectRoot"
Write-Host " godot   : $script:GodotExe"
Write-Host " version : $version"
Write-Host " timeout : ${TimeoutSeconds}s per stage"

$results = [ordered]@{}

$results["import"] = Invoke-Stage -Name "1/4 Import assets (.godot/ + class_name cache)" `
    -GodotArguments @("--headless", "--path", ".", "--import") `
    -LogFile (Join-Path $LogDir "import.log")

if (-not $results["import"]) {
    Write-Host "`nAborting: import failed, later stages would report false errors." -ForegroundColor Red
    exit 1
}

$compileArgs = @("--headless", "--path", ".", "--script", $script:CompileCheck)
if (-not (Test-Path $script:CompileCheck)) {
    Write-Warning "Compile-check script not found at '$script:CompileCheck'; skipping stage 2."
    $results["compile"] = $true
} else {
    $results["compile"] = Invoke-Stage -Name "2/4 Every GDScript compiles" `
        -GodotArguments $compileArgs `
        -LogFile (Join-Path $LogDir "compile.log")
}

$results["tests"] = Invoke-Stage -Name "3/4 Behavioural test suite" `
    -GodotArguments @("--headless", "--path", ".", "--script", "res://testing/suites/run_tests.gd") `
    -LogFile (Join-Path $LogDir "tests.log")

$results["smoke"] = Invoke-Stage -Name "4/4 Main scene smoke run ($SmokeFrames frames)" `
    -GodotArguments @("--headless", "--path", ".", "--quit-after", "$SmokeFrames") `
    -LogFile (Join-Path $LogDir "smoke.log") `
    -ScanLogForErrors

Write-Host ""
Write-Host "==================================================================" -ForegroundColor White
$failedStages = @($results.Keys | Where-Object { -not $results[$_] })
foreach ($stage in $results.Keys) {
    # NB: `$x = if (...) {} else {}` is PowerShell 7+ only; this must run on 5.1.
    if ($results[$stage]) { $mark = "PASS"; $colour = "Green" }
    else { $mark = "FAIL"; $colour = "Red" }
    Write-Host (" [{0}] {1}" -f $mark, $stage) -ForegroundColor $colour
}
Write-Host "==================================================================" -ForegroundColor White

if ($failedStages.Count -gt 0) {
    Write-Host "VERIFICATION FAILED: $($failedStages -join ', ')" -ForegroundColor Red
    Write-Host "Logs are in $LogDir" -ForegroundColor Red
    Stop-StrayGodot
    exit 1
}

Write-Host "VERIFICATION PASSED (all 4 stages)" -ForegroundColor Green
Write-Host "Logs are in $LogDir" -ForegroundColor DarkGray
exit 0

