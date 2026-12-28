# SearXNG Idle Stop - opreste backend-ul dupa inactivitate.
# Rulat de task-ul planificat "SearXNG Idle Stop" la fiecare 2 min, prin wscript.exe + idle-stop-hidden.vbs (fara fereastra).
# Activitate = stamp-ul atins de search.ps1 / start.ps1 la fiecare cautare/pornire,
# plus protectie la conexiuni TCP stabile pe portul 8888.
param([int]$IdleMinutes = 5)  # 5 min: fereastra de inactivitate ceruta de utilizator (RAM eliberat dupa 5+ min)
$root = Split-Path $PSScriptRoot -Parent  # radacina instalarii = parintele directorului scripts\
if (-not (Get-NetTCPConnection -LocalPort 8888 -State Listen -EA SilentlyContinue)) { exit 0 }
if (Get-NetTCPConnection -LocalPort 8888 -State Established -EA SilentlyContinue) { exit 0 }
$stampPath = Join-Path $root "searxng-last-use.txt"
$stamp = Get-Item $stampPath -EA SilentlyContinue
if (-not $stamp) {
    # backend proaspat fara stamp (cale veche/manuala): da-i 5 min gratie in loc sa-l omori imediat
    (Get-Date).ToString("s") | Set-Content -LiteralPath $stampPath -EA SilentlyContinue
    exit 0
}
if (((Get-Date) - $stamp.LastWriteTime).TotalMinutes -ge $IdleMinutes) {
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$root\scripts\stop.ps1" -Root $root | Out-Null
}
