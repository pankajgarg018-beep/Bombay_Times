<#
.SYNOPSIS
    Creates (or updates) the Windows scheduled task that runs the Bombay Times
    test suite every day and emails the report.

.EXAMPLE
    .\scheduler\register_task.ps1                  # every day at 11:30
    .\scheduler\register_task.ps1 -Weekdays        # Monday-Friday at 11:30
    .\scheduler\register_task.ps1 -Time 09:30      # different time

.NOTES
    Remove the task:  Unregister-ScheduledTask -TaskName "BombayTimes Daily Test Run"
    Run it now:       Start-ScheduledTask -TaskName "BombayTimes Daily Test Run"
#>
param(
    [string]$Time = "11:30",
    [switch]$Weekdays
)

$taskName = "BombayTimes Daily Test Run"
$script   = Join-Path $PSScriptRoot "run_daily.ps1"
$project  = Split-Path -Parent $PSScriptRoot

$action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`"" `
    -WorkingDirectory $project

if ($Weekdays) {
    $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At $Time
} else {
    $trigger = New-ScheduledTaskTrigger -Daily -At $Time
}

# StartWhenAvailable: if the PC was off/asleep at the scheduled time, run as soon as it is back.
$settings = New-ScheduledTaskSettingsSet `
    -StartWhenAvailable `
    -WakeToRun `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Hours 1) `
    -MultipleInstances IgnoreNew

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
    -Description "Runs the Bombay Times Playwright suite headless and emails the report." -Force | Out-Null

$info = Get-ScheduledTaskInfo -TaskName $taskName
Write-Output "Scheduled task '$taskName' is set up."
Write-Output ("Schedule : " + $(if ($Weekdays) { "Monday-Friday" } else { "Every day" }) + " at $Time")
Write-Output "Next run : $($info.NextRunTime)"
