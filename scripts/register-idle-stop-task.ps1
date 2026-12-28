param(
    [string]$Root = "",
    [string]$TaskName = "SearXNG Idle Stop"
)

$ErrorActionPreference = "Stop"

# fara -Root explicit: radacina instalarii = parintele directorului scripts\ (functioneaza pe orice masina)
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }

$Vbs = Join-Path $Root "scripts\idle-stop-hidden.vbs"
if (!(Test-Path $Vbs)) {
    Write-Host "idle-stop-hidden.vbs not found: $Vbs"
    exit 1
}

$User = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$Action = New-ScheduledTaskAction -Execute "wscript.exe" -Argument ('"' + $Vbs + '"')
# tick la fiecare 2 min; watchdog-ul decide cand stamp-ul are 5+ min (oprirea reala cade intre 5 si 7 min).
# scheduler-ul respinge durate infinite prin cmdlet (P99999999D -> out of range); 3650 zile = practic infinit
$Trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 2) -RepetitionDuration (New-TimeSpan -Days 3650)
$Settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 0)
$Principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Principal $Principal -Description "Stop local SearXNG backend after 5 minutes of inactivity; checked every 2 minutes via a hidden wscript launch." -Force | Out-Null
Get-ScheduledTask -TaskName $TaskName | Select-Object TaskName,State,TaskPath
