# CI memory check (Linux)

Quality gap: the byte budgets in `ui/image_budget`, `ui/sticker_player`,
`ui/paragraph_cache`, `ui/wallpaper_cache` and `ui/inline_players` bound what
Quill's own caches hold, but nothing in CI ever measured what the process
actually shows. A change that grows the idle resident set could merge
unnoticed.

## What changed

- Budgets halved (image cache active 48 -> 24 MB and idle 8 -> 4 MB, sticker
  engine 96 -> 48 MB, paragraph layouts 64 -> 32 MB, wallpaper 64 -> 32 MB,
  inline decode 64 -> 32 MB). The caches keep the same shape; they just keep
  less, and the idle trim returns the rest through `free_heap::release`.
- `scripts/ci-memory-check.py` (std-only Python, reads `/proc/<pid>/statm`)
  samples the resident set over a window and fails above `--max-rss-mb`.
- `scripts/ci-memory-smoke.sh` opens the real window under Xvfb with Mesa
  lavapipe (the same setup as `ci-launch-smoke.sh`), waits for the ready
  marker, idles, and runs the check. Wired into `ci.yml` on pushes only, with
  `MEMORY_MAX_RSS_MB` (default 400), so the required PR check is unchanged.

## Not done

- No absolute 50 MB claim: the launch footprint is a third of Telegram
  Desktop's on macOS (README), and the hosted Linux runner with software
  Vulkan is not comparable. The gate is a ceiling, not a target.
- macOS/Windows memory checks (the macOS `footprint` numbers in
  `docs/decisions/sweep-r3-browse-memory.md` stay the reference).

## How verified

`ci-memory-check.py` was run against a live process locally; the full smoke
runs on the first push to this branch.
