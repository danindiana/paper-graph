# PaperGraph — Project Status

Last updated: 2026-11-30 (release `0.7.0`, plus unreleased work below).

## Current state: healthy

- CI (`.github/workflows/lint.yml`): Pytest, Python ruff (pinned `0.17.6`), and Rust clippy
  all green on `main` as of commit `83ee79f`.
- Production pipeline (`paper_proc_smrtevict.py`) running continuously against
  `/mnt/raid0/monolithic_folderv4`; Neo4j sync timeout and paper-identity-collision bugs from
  `0.6.2` are fixed and have not recurred.

## Shipped since `0.7.0` (pending next version bump)

- One-line Linux install (`curl -fsSL .../install.sh | bash`).
- `setup_paper_processor.sh` gaps fixed: creates/uses a `.venv`, installs `neo4j` dependency,
  installs Ollama if missing, points at the repo's own Neo4j `docker-compose.yml`.
- `paper-wizard` (Rust TUI) detects pipeline instances running outside the TUI itself
  (`nohup`'d or otherwise externally launched), not just its own child process.
- `paper-wizard` gained three new tabs — **Graphs** (Neo4j node/edge counts per container,
  pipeline disk usage, CosmosGL status), **Networking** (live listening ports via
  `sudo ss -tlnp` against known-service labels), **Docker** (all containers, running or not).
- `paper-wizard` Run tab: full multi-instance process control — select any detected instance
  (own-launched or external) and stop/force-kill/pause/resume/restart it, plus a shortcut into
  Config to retarget `papers_dir`. Fixed a pre-existing bug where quit/kill always sent
  `SIGKILL`, bypassing every pipeline script's own cooperative shutdown handler.
- Two bugs found via live smoke-testing (not just code review) and fixed: a stale layout index
  in `draw_run()` causing panel overlap, and `j`/`k` keys stealing characters out of free-text
  Config fields.
- `docs/screenshots/wizard-*.png` refreshed for all 8 tabs (was 5); README's TUI section moved
  to just under the intro.
- `paper-wizard` Graphs tab: Neo4j backup & restore for any detected container (`B`/`R`,
  confirm-gated), listing snapshots per container with size/age. **Caught and fixed a real
  incident during its own verification**: an initial `docker stop`/`--volumes-from` approach
  raced `paper-processor-neo4j`'s systemd-supervised restart policy and crashed the live
  database (no data lost, recovered via `systemctl restart`). Fixed by routing stop/start
  through `systemctl` for systemd-managed containers and bind-mounting the resolved host data
  path instead of depending on the named container's continued existence. See `CHANGELOG.md`
  `[Unreleased]` → Fixed for the full account.

Full detail for all of the above: `CHANGELOG.md` → `[Unreleased]`.

## Known follow-ups (not yet fixed)

- 945 `paper_hash` values still span more than one Neo4j `Paper` node (pre-existing data from
  renaming a PDF after its first name-keyed sync, before the `0.6.2` identity fix). A `UNIQUE`
  constraint can't be installed over that data as-is — needs a backfill/merge pass before it can
  be tightened. See `CHANGELOG.md` `[0.6.2]`.

## Where to look

- Architecture / Neo4j sync design: `docs/ARCHITECTURE.md`
- Troubleshooting: `docs/TROUBLESHOOTING.md`
- Full history: `CHANGELOG.md`
- Non-technical overview: `docs/OVERVIEW.md`
