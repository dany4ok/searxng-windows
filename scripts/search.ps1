# SearXNG local search - punct unic de intrare: porneste backendul la nevoie, marcheaza activitatea, cauta, marcheaza din nou.
# Folosit de regula din AGENTS.md: powershell -NoProfile -ExecutionPolicy Bypass -File search.ps1 -Query "<query>"
param(
    [Parameter(Mandatory = $true)][string]$Query,
    [string]$Root = ""
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
# fara -Root explicit: radacina instalarii = parintele directorului scripts\ (functioneaza pe orice masina)
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
$Stamp = Join-Path $Root "searxng-last-use.txt"
$Url = "http://127.0.0.1:8888"

function Set-Activity {
    # stamp = singura dovada de activitate vazuta de watchdog; fara el backendul e oprit la urmatorul tick
    try { (Get-Date).ToString("s") | Set-Content -LiteralPath $Stamp -ErrorAction Stop } catch { }
}

function Test-Backend {
    # TCP scurt intai: pe portul inchis esueaza in milisecunde (HttpWebRequest astepta 1,5 s degeaba)
    try {
        $Client = New-Object Net.Sockets.TcpClient
        try {
            $Async = $Client.BeginConnect("127.0.0.1", 8888, $null, $null)
            if (-not $Async.AsyncWaitHandle.WaitOne(150)) { return $false }
            $Client.EndConnect($Async)
        } finally { $Client.Close() }
    } catch { return $false }
    try {
        $Request = [Net.HttpWebRequest]::Create("$Url/")
        $Request.Proxy = $null
        $Request.Timeout = 1500
        $Reply = $Request.GetResponse()
        $Reply.Dispose()
        return $true
    } catch { return $false }
}

function Protect-Logs {
    # aceeasi redactare ca Protect-LogFile din start.ps1: query-urile din URL-urile motoarelor nu raman in loguri
    $Pattern = '(?i)(?<path>(?:https?://|/)[^\s?"]+)\?[^\s"]*'
    foreach ($Name in @("searxng-run.log", "searxng-run.err.log", "searxng-run.log.1", "searxng-run.log.2", "searxng-run.log.3", "searxng-run.err.log.1", "searxng-run.err.log.2", "searxng-run.err.log.3")) {
        $Path = Join-Path $Root $Name
        if (-not [IO.File]::Exists($Path)) { continue }
        try {
            $Content = [IO.File]::ReadAllText($Path)
            $Redacted = [regex]::Replace($Content, $Pattern, '$1?[REDACTED]')
            if ($Redacted -ne $Content) { [IO.File]::WriteAllText($Path, $Redacted, [Text.UTF8Encoding]::new($false)) }
        } catch { }
    }
}

function Rotate-Logs {
    # la rece nu scrie nimeni in loguri; pastreaza 3 backup-uri ca start.ps1
    foreach ($Name in @("searxng-run.log", "searxng-run.err.log")) {
        $Path = Join-Path $Root $Name
        for ($i = 3; $i -ge 1; $i--) {
            $Src = if ($i -eq 1) { $Path } else { "$Path.$($i - 1)" }
            $Dst = "$Path.$i"
            if (Test-Path -LiteralPath $Dst) { Remove-Item -LiteralPath $Dst -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $Src) { Move-Item -LiteralPath $Src -Destination $Dst -Force -ErrorAction SilentlyContinue }
        }
    }
}

function Test-ManagedStart {
    # API Pool activat cu provideri configurati => pornirea administrata (start.ps1), care porneste si brokerul
    $Helper = Join-Path $Root "scripts\api-pool.ps1"
    if (-not [IO.File]::Exists($Helper)) { return $false }
    . $Helper
    if (-not (Test-ApiPoolEnabled -Root $Root)) { return $false }
    $EnvFile = Resolve-ApiPoolEnvFile -Root $Root -EnvFile ""
    return ((Get-ApiPoolProviderState -Root $Root -EnvFile $EnvFile) -eq "Configured")
}

function Start-Backend {
    # mutex numit: doua cautari simultane la rece nu mai lanseaza doua procese python
    $Mutex = New-Object System.Threading.Mutex($false, "Global\SearxngFastStart")
    $Locked = $false
    try {
        try { $Locked = $Mutex.WaitOne(45000) } catch [System.Threading.AbandonedMutexException] { $Locked = $true }
        if (-not $Locked) { throw "Alta pornire SearXNG este in curs; reincearca." }
        if (Test-Backend) { return }
        # stamp inainte de pornire: daca tick-ul watchdog-ului pica intre bind si primul raspuns, stamp-ul e deja proaspat
        Set-Activity
        Protect-Logs
        Rotate-Logs
        $Launcher = if (Test-ManagedStart) { "start-hidden.vbs" } else { "fast-start.vbs" }
        # cale rapida: wscript -> cmd -> run.ps1 -> python, ascuns si non-blocking (fara start.ps1: ~1,3 s mai putin).
        # run.ps1 ramane parintele python-ului, deci stop.ps1/watchdog-ul recunosc procesul ca fiind al instalarii.
        Start-Process -FilePath "wscript.exe" -ArgumentList ('"' + (Join-Path $Root "scripts\$Launcher") + '"') | Out-Null
        $Deadline = (Get-Date).AddSeconds(45)
        while (-not (Test-Backend)) {
            if ((Get-Date) -ge $Deadline) {
                throw "Backendul SearXNG nu a pornit in 45 s. Vezi $Root\searxng-run.err.log"
            }
            Start-Sleep -Milliseconds 75
        }
    } finally {
        if ($Locked) { $Mutex.ReleaseMutex() }
        $Mutex.Dispose()
    }
}

try {
    if (-not (Test-Backend)) { Start-Backend }
    Set-Activity
    $Response = Invoke-RestMethod ("$Url/search?q=" + [uri]::EscapeDataString($Query) + "&format=json") -TimeoutSec 30
    Set-Activity
    $Results = @($Response.results)
    "Rezultate: $($Results.Count)"
    foreach ($Item in $Results) {
        $Line = "- {0} | {1}" -f $Item.title, $Item.url
        if ($Item.content) {
            $Snippet = ([string]$Item.content -replace '\s+', ' ').Trim()
            if ($Snippet.Length -gt 240) { $Snippet = $Snippet.Substring(0, 240) + "..." }
            $Line += " | $Snippet"
        }
        $Line
    }
    exit 0
} catch {
    Set-Activity
    Write-Host ("Eroare cautare SearXNG: " + $_.Exception.Message)
    exit 1
}
