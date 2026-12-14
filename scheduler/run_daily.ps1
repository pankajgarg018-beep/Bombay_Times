<#
.SYNOPSIS
    Daily run of the Bombay Times test suite: pull latest code, run headless,
    email the report. Started by the "BombayTimes Daily Test Run" scheduled task
    (see register_task.ps1); can also be run by hand.

.PARAMETER Tests
    Optional pytest target, e.g. "tests/test_bombaytimes_flow.py::test_search_flow".
    Leave empty to run the full suite.

.PARAMETER NoEmail
    Run without emailing the report (for trying the script out).

.NOTES
    The report is emailed through classic Outlook on this PC (see conftest.py
    _EMAIL_CONFIG). For Gmail instead, set EMAIL_METHOD=smtp and EMAIL_PASSWORD.
    Each run writes a log to reports\daily_logs\ (kept for 30 days).
#>
param(
    [string]$Tests = "",
    [switch]$NoEmail
)

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$logDir = Join-Path $root "reports\daily_logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir ("run_" + (Get-Date -Format "yyyy-MM-dd_HHmm") + ".log")

function Write-Log([string]$msg) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $msg"
    $line | Out-File -FilePath $log -Append -Encoding utf8
    Write-Output $line
}

Write-Log "=== Bombay Times daily test run started ==="
Write-Log "Project folder: $root"

# Pull the latest suite from GitHub; keep going with local code if that fails
$pull = git pull --ff-only origin master 2>&1 | ForEach-Object { "$_" } | Out-String
Write-Log ("git pull: " + $pull.Trim())
if ($LASTEXITCODE -ne 0) { Write-Log "WARNING: git pull failed - running the code already on this PC" }

# Scheduled tasks may start before the user's environment is fully loaded
if (-not $env:EMAIL_PASSWORD) {
    $env:EMAIL_PASSWORD = [Environment]::GetEnvironmentVariable("EMAIL_PASSWORD", "User")
}
# The report is sent through classic Outlook by default; EMAIL_PASSWORD is only
# needed when EMAIL_METHOD=smtp (Gmail)
if (-not $NoEmail -and $env:EMAIL_METHOD -eq "smtp" -and -not $env:EMAIL_PASSWORD) {
    Write-Log "WARNING: EMAIL_PASSWORD is not set - tests will run but no email will be sent"
}

# pytest prints emoji/Unicode; without this Python crashes writing to a log file
$env:PYTHONIOENCODING = "utf-8"
$env:PYTHONUTF8 = "1"

$pytestArgs = @("-m", "pytest", "--headless", "--tb=short")
if (-not $NoEmail) { $pytestArgs += "--send-email" }
if ($Tests) { $pytestArgs += $Tests }
Write-Log ("Running: python " + ($pytestArgs -join " "))

& python @pytestArgs 2>&1 | ForEach-Object { "$_" } | Out-File -FilePath $log -Append -Encoding utf8
$exitCode = $LASTEXITCODE

$summary = Select-String -Path $log -Pattern "=+ .*(passed|failed|error).* =+" | Select-Object -Last 1
if ($summary) { Write-Log ("Result: " + $summary.Line.Trim("= ")) }
Write-Log "=== Finished with exit code $exitCode (0 = all passed, 1 = some tests failed) ==="

# Keep 30 days of logs
Get-ChildItem $logDir -Filter "run_*.log" |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
    Remove-Item -Force -ErrorAction SilentlyContinue

exit $exitCode
