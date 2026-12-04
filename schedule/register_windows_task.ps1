# register_windows_task.ps1 - registers the nightly 02:00 reporting refresh as a Windows scheduled task.
# Runs the refresh, then the health check, appending both outputs to logs\refresh.log (git-ignored).
#
#   powershell -ExecutionPolicy Bypass -File schedule\register_windows_task.ps1
#
# Remove it again with:  Unregister-ScheduledTask -TaskName 'HealthTech reporting refresh' -Confirm:$false

$repo = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force (Join-Path $repo 'logs') | Out-Null

$refresh = 'docker compose exec -T db psql -U healthtech -d healthtech -v ON_ERROR_STOP=1 -f reporting/02_refresh.sql'
$check   = 'docker compose exec -T db psql -U healthtech -d healthtech -v ON_ERROR_STOP=1 -f reporting/03_health_check.sql'
$command = "cd /d `"$repo`" && $refresh >> logs\refresh.log 2>&1 && $check >> logs\refresh.log 2>&1"

$action  = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c $command"
$trigger = New-ScheduledTaskTrigger -Daily -At '02:00'
Register-ScheduledTask -TaskName 'HealthTech reporting refresh' -Action $action -Trigger $trigger `
    -Description 'Nightly rebuild of the reporting schema, then the trust check (see README, Refresh schedule).' -Force
