# AGENTS.md — instructions for AI agents

This repository is the Windows toolkit for [SearXNG](https://github.com/searxng/searxng): it downloads the upstream Python app into `searxng\`, applies Windows patches and provides the launch/care scripts in `scripts\`. If you are an AI agent installing this system or using its search, follow these rules — the goal is that a human never has to do anything manually.

## Install (one-shot)

1. Run the top-level installer from the repository root: `install-searxng-windows.cmd` (wraps `install-searxng-windows.ps1`). It downloads SearXNG, builds the venv and applies the patches.
2. Register the idle-stop watchdog so the backend frees RAM automatically when unused:
   `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\register-idle-stop-task.ps1`
3. Optional autostart at logon: `scripts\register-startup-task.ps1 -Root <install root>`.

After installation the whole system is: backend on port 8888 + single search entry point + idle stop every 5 minutes + zero terminal popups (all hidden launches go through `wscript.exe`).

## Search rule (mandatory)

Use the single entry point; never query the backend directly:

```
powershell -NoProfile -ExecutionPolicy Bypass -File <root>\scripts\search.ps1 -Query "<query>"
```

- `search.ps1` starts the backend hidden if it is not answering on 8888 (fast path: `wscript fast-start.vbs` → `cmd` → `run.ps1 -BrokerMode Disabled`; ~2–3 s to ready, first cold search total ~4–5 s), writes the activity stamp before and after, then prints `Rezultate: N` plus `- title | url | snippet` lines (UTF-8); exit 0 on success, 1 with a clear error.
- **Never call `Invoke-RestMethod` or any HTTP client directly against port 8888.** Without an activity stamp the watchdog stops the backend mid-search.
- The script only returns result lists; reading pages stays with your own crawler/fetch tooling.

## Idle-stop semantics

- Activity = `searxng-last-use.txt` touched by `search.ps1` / `start.ps1`, plus live TCP connections on 8888 (`Established` blocks a stop).
- The scheduled task „SearXNG Idle Stop" ticks every 2 minutes and stops the backend when the stamp is 5+ minutes old → real stop happens between 5 and 7 minutes after last use.
- Missing stamp = 5-minute grace (the script writes one), never an immediate stop. Do not run the watchdog manually.

## Updating

`update.ps1` re-runs the installer in update mode and overwrites packaged files under `scripts\` (including `start.ps1`). If you work from a fork with local fixes, pull the fork's branch instead of upstream `main`, and after any update re-check: activity stamp in `start.ps1`, `search.ps1` entry point, `fast-start.*` path, idle-stop scripts.
