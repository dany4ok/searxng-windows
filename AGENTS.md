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

## Search engines (keyless only)

- `config\settings.example.yml` ships the engine pool used by every new install: **DuckDuckGo no-JS and 360search enabled; Bing, Brave and Google CSE disabled** (no API keys).
  Tested 2026-12-28 from a local Windows IP: Brave and Google CSE answer HTTP 429 without keys; Bing serves decoy results to scrapers; DuckDuckGo returns relevant results without keys; 360search returns first-hand Chinese/tech results (CSDN etc.).
- For an existing installation, `config\settings.yml` is per-install (untracked, gitignored) and is only generated when missing: apply the same `engines:` block there, or re-create the file from `settings.example.yml`.
- Do not re-enable `bing`, `brave` or `google cse` without credentials — they only add 429 noise and decoy results. `api pool` stays disabled unless real provider keys are set in `config\api-pool.env`.
- Pages are still fetched by the agent's own crawler (`crawl4ai_crawl_markdown`); `crawl4ai_web_search` remains the fallback when the engine pool rate-limits.

### Keyless engine survey (2026-12-28, local Windows IP)

- **Working, enabled by default:** `duckduckgo` (upstream no-JS engine: 10 relevant results on all test queries).
- **Working, enabled by default per user decision 2026-12-28 ("sa caute si in chineza"):** `360search` (so.com; upstream parser reads the current SERP and yields real URLs, no `so.com/link` redirects; adds first-hand Chinese/tech results, e.g. CSDN tutorials on Qwen3 + OpenCode). Known costs, accepted by the user: +2-5 s latency per search and SEO-spam mixing on Romanian local queries (e.g. Microsoft Support pages for "cele mai bune restaurante Bucuresti"). Disable it (`disabled: true`) if latency matters more than Chinese coverage.
- **Dead / blocked from this IP without keys (do not re-enable):** `bing` (serves decoy results to scrapers: curl "nvidia nemotron benchmark" -> unrelated news site, "nemotron" -> Google links), `brave` (HTTP 429 even after the 180 s suspension window), `google cse` (HTTP 429 "unusual traffic"; third-party CSE id), `mojeek` (403), `startpage` (challenge), `yahoo`/`ecosia` (empty/firewall), `baidu` and `sogou` (CAPTCHA wall: 3-4 KB verification page), `google` scraping (captcha), `reddit` (403 robots even via crawl4ai).
- **No account = out of scope:** `braveapi`, `google_cse`, `exaapi`, `yandex_api`, `youtube_api`, `wolframalpha_api`, `kagi`, `azure`, `api_pool` (only with real keys in `config\api-pool.env`).
- **Existing engines, untested here (leave `disabled`/inactive as upstream):** specialised IT/science/reference engines (`hackernews`, `stackexchange`, `arxiv`, `pubmed`, `openalex`, `semantic_scholar`, `crossref`, `wikipedia`, `wikidata`, etc. — they only fire for their own categories/bangs, not for default general web search), alternative general scrapers (`qwant`, `yep`, `sepiasearch`, `swisscows`, `marginalia`, `luxxle`, ...), torrent/onion engines (out of scope). Documented as existing, not evaluated.

## Updating

`update.ps1` re-runs the installer in update mode and overwrites packaged files under `scripts\` and `patches\` (including `start.ps1`, `apply-windows-patch.ps1`); `config\settings.yml` and `config\api-pool.env` are preserved once they exist. `apply-windows-patch.ps1` also installs `patches\version_frozen.py` (faster cold start, no git calls). If you work from a fork with local fixes, pull the fork's branch instead of upstream `main`, and after any update re-check: activity stamp in `start.ps1`, `search.ps1` entry point, `fast-start.*` path, idle-stop scripts, the engines block in `config\settings.yml`, and `searxng\searx\version_frozen.py`.
