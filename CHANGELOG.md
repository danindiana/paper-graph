# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

---

## [Unreleased]

### Added
- **README: production graph screenshots** — `webgl.html` and CosmosGL rendering live production data, placed under the `paper-wizard` section.

### Fixed
- **`webgl.html` didn't render at all** — three.js's `3d-force-graph` (loaded unpinned from unpkg, so it drifted to whatever's newest) threw two separate uncaught errors that silently aborted the WebGL scene before anything appeared: (1) `ReferenceError: process is not defined`, thrown from inside the library's Web Worker (which has its own isolated global scope — a `window.process` shim on the main thread doesn't reach it), fixed by wrapping the `Worker` constructor to prepend a `self.process` polyfill into worker source before it runs; (2) `.backgroundColor('transparent')` — `"transparent"` isn't a value `THREE.Color` can parse (it's a CSS alpha keyword, not a color), fixed by simply not calling `.backgroundColor()` at all, which leaves the canvas transparent by default.
- **`webgl.html`/`worker_webgl.js`: the Max Nodes slider didn't limit anything** — `worker_webgl.js`'s Cypher query (`MATCH (n) OPTIONAL MATCH (n)-[r]->(m) RETURN n, r, m`) had no `LIMIT` at all; "Max Nodes" was purely a client-side post-filter applied after the fact, so every "Initialize Dashboard" streamed the *entire* graph (374k+ nodes in production) over Bolt regardless of the slider. Now threads the slider's value through to the worker as `maxNodes` and adds `WITH n LIMIT $limit` before the relationship expansion. Caveat found during testing: this caps the *seed* node set, not the total result — `OPTIONAL MATCH (n)-[r]->(m)` still expands to every neighbor of those seed nodes uncapped, so total node/edge counts can still exceed the slider value when seed nodes have high degree. A real, much smaller remaining gap (seconds instead of streaming the whole DB), left as a known follow-up rather than restructured into a two-phase query right now.

---

## [0.8.0] — 2026-11-30

### Added
- **One-line Linux install**: new root-level `install.sh` (the `curl -fsSL .../install.sh | bash` entry point) — clones the repo if not already checked out, then hands off to `setup_paper_processor.sh`.
- **`paper-wizard` screenshots**: the Rust TUI's 5 tabs (Overview, Scan, Config, Run, Help) now have fresh screenshots and a dedicated README section — previously `wizard-*.png` existed in `docs/screenshots/` but were orphaned (never referenced anywhere) and dated from May 2026, well before this repo's rename/rebrand. Captured via `tmux capture-pane -e` → `aha` (ANSI→HTML) → headless Chrome screenshot, since the box-drawing-heavy frame didn't survive a couple of ANSI-aware terminal-to-image tools tried first.
- **`paper-wizard` detects externally-running pipelines**: `RunState.child` only ever tracked a process this TUI itself launched, so a pipeline started via `nohup ... &` from a plain shell (or any other session) was invisible — the Overview tab showed clean environment stats with no explanation for live GPU load, and the Run tab showed `IDLE` even mid-run. Added a `pgrep -f`-based scan across every known pipeline entry point (`paper_processor.py`, `paper_proc_smrtevict.py`, `paper_processor_dir.py`, `vram_resident_processor.py`, `paper_proc_live.py`), surfaced as a new "Pipeline process (system-wide)" block on Overview and a third `EXTERNAL (PID n)` status badge on Run (distinct from `RUNNING`, which still means "this TUI's own child").
- **`paper-wizard`: Graphs, Networking, and Docker tabs** — three new read-only tabs (self-probing on first visit, re-probed with `F5`): **Graphs** shows every Neo4j container detected on the host (node/edge counts via Neo4j's HTTP Cypher endpoint, data dir size/location), this project's own SQLite data size + disk usage, and CosmosGL's systemd/port status; **Networking** shows every project-relevant port's live bind state via `sudo ss -tlnp` (the `-n` flag so a sudo regression fails fast instead of hanging the UI), including ports that are documented but not actually listening right now, plus any other listening port not in the known list; **Docker** lists every container (running or stopped) live from `docker ps -a`, never a fixed expected set.
- **`paper-wizard`: full process control on the Run tab** — the Run tab now shows every detected pipeline instance (this TUI's own launch, plus every externally-detected one) in a selectable list (`←`/`→`), with **stop** (`S`: graceful `SIGTERM`, escalating to `SIGKILL` on a second press or after a 20s grace period), **force-kill** (`X`: immediate `SIGKILL`), **pause**/**resume** (`P`/`R`: raw `SIGSTOP`/`SIGCONT`, no Python-side cooperation needed), **restart** (`Enter`: graceful stop, then relaunch using the Run tab's *current* Config — not a replay of however an external process originally started), and a direct jump to the Config tab's `papers_dir` field (`D`). Also fixes a real bug found along the way: `kill_running()` and the quit path both called `Child::kill()` unconditionally (hardcoded `SIGKILL`), bypassing every pipeline script's own cooperative `_install_signal_handlers()` shutdown entirely — the quit path now sends a fire-and-forget `SIGTERM` instead.
- **`STATUS.md`**: new root-level project-status doc (current CI state, what shipped since the last tagged release, known follow-ups) — a companion to `CHANGELOG.md`'s full history, for a quick "where do things stand" read.
- **`paper-wizard` screenshots refreshed for all 8 tabs** (previously only 5 existed): Overview/Scan/Config/Run recaptured plus new Graphs/Networking/Docker shots, using the same `tmux capture-pane -e` → `aha` → headless Chrome pipeline as before. README's TUI section moved from the bottom of "Getting Started" to just under the intro, since it's the feature most worth seeing first.
- **`paper-wizard`: Neo4j backup & restore from the Graphs tab** — select any detected container (`←`/`→`) and press `B` to take a native `neo4j-admin database dump` snapshot (confirm required — briefly stops the container) or `R` to restore from a prior snapshot (confirm required — overwrites the container's current data). Snapshots are listed per-container (`backups/neo4j_snapshots/<container>_<timestamp>.dump`) with size and age; a background job streams stop/dump-or-load/restart progress into a log panel without blocking the UI. Supersedes the standalone `snapshot_db.sh` for interactive use (that script still works for scripted/cron use, and is unchanged) by supporting any detected container, not just `paper-processor-neo4j`, and adding restore.

### Fixed
- **`paper-wizard` backup stopped the real `paper-processor-neo4j` container via a raw `docker stop`/`docker start` pair plus `--volumes-from` for the dump — this crashed the live database during testing.** `paper-processor-neo4j` (like `cosmos-dashboard`) runs under a systemd unit executing `docker compose up` in the foreground; `docker stop`-ing its container makes that foreground process exit, which the unit's own restart policy immediately reacts to by recreating the container via `docker compose up` again — racing the backup job's own subsequent `docker run --volumes-from` dump step for the same `database_lock` file. One real occurrence during this feature's own verification: the Neo4j database failed to start (`FileLockException`) until manually recovered with `systemctl restart paper-processor-neo4j.service`; no data was lost (node/edge counts verified identical before and after), but the design was unsafe as shipped-in-progress. Fixed by detecting a same-named systemd unit (`systemd_unit_for`, matching this project's existing `<name>.service` convention) and routing stop/start through `systemctl stop`/`systemctl start` instead of `docker stop`/`docker start` for those containers — which also disables the restart policy for the duration, rather than racing it. Also switched the dump/load mount from `--volumes-from <container>` (which requires the named container to still exist — not guaranteed once compose has torn it down) to a direct bind-mount of the container's already-resolved host data path. Re-verified against a disposable systemd+compose service replicating the exact setup: backup and restore both completed cleanly with no lock error, and a throwaway test node survived a delete-then-restore round-trip.
- **`paper-wizard` Config tab ate 'j'/'k' out of typed text**: `handle_config_key` bound `j`/`k` to field-navigation unconditionally, even while a free-text field (`papers_dir`, `--model`, `--code-model`, `--paper`) was focused — so typing a path or model name containing either letter (e.g. "smoke" or "jina-embeddings") silently lost that character and derailed every keystroke after it onto a different field. Found while smoke-testing the new directory-edit shortcut. Now only intercepted when the current field isn't one of the free-text ones; arrow keys (which never appear in typed text) still navigate unconditionally.
- **`setup_paper_processor.sh` gaps**: it installed Python dependencies via `pip install --break-system-packages pymupdf requests` directly against the system interpreter — a hardcoded, incomplete list that silently omitted `neo4j`, even though the pipeline's Neo4j sync depends on it. Now creates/uses a `.venv` and installs from `requirements.txt`, matching how the project actually runs. Also added: install Ollama automatically if missing (previously only checked reachability), and a Neo4j startup hint pointing at the repo's own `neo4j_viz/docker-compose.yml` (previously no Neo4j guidance at all in this script).
- **CI lint reproducibility**: `.github/workflows/lint.yml`'s `pip install ruff` was unpinned, so it silently tracked whatever was newest at CI-run time — ruff 0.17.6's much larger default rule set found 462 issues in this codebase that ruff 0.15.14 (used for an earlier local check) did not. Pinned to `ruff==0.17.6` and added `pyproject.toml` so the rule set stops drifting between runs. Fixed all 462: auto-fixes (typing modernization, import sorting, stale noqa), `subprocess.run(..., check=False)` made explicit everywhere (preserving current behavior — every call site already either inspects `.returncode` itself or is a best-effort fire-and-forget in its own except block), `chmod +x` on 9 shebang'd-but-not-executable modules, a few small dead-code/annotation cleanups, and a documented project-level ignore for `BLE001`/`S110` (catch-broad-and-log-or-continue is this pipeline's deliberate, verified-consistent resilience pattern for an hours-long unattended run over untrusted PDFs and flaky local services — narrowing ~126 call sites to specific exception types would risk reintroducing the hard-crash-on-edge-case failure mode the pattern exists to prevent). Also ran `ruff format` repo-wide (pure whitespace/line-wrap, no logic changes).

---

## [0.7.0] — 2026-11-29

### Changed
- **Project renamed: Lobster Graph → PaperGraph.** GitHub repository renamed `lobster-graph` → `paper-graph`; all in-repo cross-references, installer banners, dashboard titles, snapshot filename templates, and diagram labels updated accordingly. New hand-authored SVG logo (abstract graph-node mark + wordmark, matching the house neon-on-black Graphviz style) replaces the previous AI-generated placeholder image (which was also a JPEG mislabeled with a `.png` extension — now a real PNG).
- **CITATION.cff reconciled.** `version`/`date-released` were stale (`1.0.0`, 2026-06-04) while `CHANGELOG.md` had already moved to `0.6.x`; now tracks this release.

### Added
- Three new README badges: a dynamic GitHub release badge, and static Rust/clippy and Neo4j-via-Docker badges (the repo's Rust TUI and Docker-based Neo4j service previously had CI coverage but no corresponding badge).

---

## [0.6.2] — 2026-11-29

### Fixed
- **Neo4j Sync Timeout (every cycle, not intermittent)**: `neo4j_importer.py` was sharing one 120s `subprocess.run` timeout between the fast per-paper node MERGE and the unindexed, corpus-wide relationship-inference pass (`MENTIONS`/`REFERS_TO`/`IMPLEMENTS`). At the corpus's current size (~42k papers / ~100k concepts), the relationship pass alone measured 141s for a 129-paper batch — already past budget — so every sync attempt was failing, logged misleadingly as "(stale connection?)". Decoupled into `--mode nodes` (90s timeout, 5-min cadence) and `--mode relationships` (900s timeout, 30-min cadence), linked by a new `Paper.relationships_synced` flag. See `docs/ARCHITECTURE.md` → "Neo4j Sync".
- **Neo4j Paper Node Identity Collision**: `MERGE (p:Paper {name: $name})` merged on filename, so distinct papers sharing a generic scraped name (`document.pdf`, `main.pdf`, `thesis.pdf`, …) collapsed onto one node, each sync overwriting the previous paper's data — found in 100 filenames (231 of 32,115 papers, ~0.7%; `document.pdf` alone spanned 10 distinct papers). Now merges on `paper_hash` (the SQLite content-hash identity) instead; self-healing on the next sync, no backfill needed. A related pre-existing issue (945 `paper_hash` values already spanning >1 node, from renaming a PDF after its first name-keyed sync) is documented as a known follow-up, not yet fixed — a `UNIQUE` constraint can't be installed over that data as-is.

### Added
- Two new architecture diagrams (`docs/diagrams/13_neo4j_sync_decoupling.*`, `14_paper_identity_hash_vs_name.*`) and a new `docs/TROUBLESHOOTING.md` entry ("Neo4j sync times out") documenting both fixes.

---

## [0.6.1] — 2026-06-05

### Added
- **OCR Fallback**: Implemented a fully local Tesseract OCR fallback for scanned/image-only PDFs via `pymupdf`, configured dynamically with `--ocr-min-chars`, and an on-disk `.ocr_cache/` that is immune to `neo4j` sync interference.
- **JSON-Sidecar Extraction**: Updated LLM prompts to output structured `json` blocks for logic/cpp extraction. Implemented opportunistic JSON parsing in `neo4j_importer.py` to bypass brittle markdown scraping.
- **Full CI Test Suite**: Added `tests/` directory with `test_ocr_fallback.py`, `test_importer_parsers.py`, and `test_diagram_parser.py`. Integrated full dependency mocking in CI `pytest` via `.github/workflows/lint.yml`.
- **Layperson Documentation**: Created `docs/OVERVIEW.md` explaining the hardware floor, features, and honest limitations for evaluating researchers.

### Fixed
- **Path-Traversal Security Hole**: Fixed an arbitrary path-traversal sibling vulnerability in the Python dashboard server (`server.py`) using `os.path.commonpath`.
- **Zero-Swap Route Correction**: Changed the default Ollama port on `vram_resident_processor.py` for the C++ code model to `11435` so it actually engages dual-GPU zero-swap concurrency as originally intended.
- **Portability Paths**: Removed multiple hardcoded paths inside Python and Rust components to rely on relative expansions and `sys.argv`.
- **Neo4j Algorithm Parsing Bug**: Fixed a bug where `- **Invariant**:` was being erroneously matched and spun off as its own isolated algorithm node by implementing negative regex lookaheads.

---

## [0.6.0] — 2026-06-04

### Added
- **Interactive Visualization FX**: Engineered four new visualization toggles: Focus Mode (egocentric highlighting), Hubs Mode (degree centrality sizing), Tree Layout (hierarchical top-down sorting), and Radar Mode (bottom-right minimap overlay).
- **Physics Tuning Sliders**: Integrated real-time parameter tuning for the underlying ForceAtlas2 physics engine. Added dynamic HTML sliders to control Gravity, Repulsion, and Integration Speed directly from the control panel.
- **Orbit Mode & Spread Controls**: Built a rigid-body rotation algorithm that pivots nodes around the network's geometric center of mass without drift. Added an 'Orbit Spread' slider to allow users to visually expand or compress the orbital radius.
- **Graph State Portability (Save/Load)**: Added "Save State" and "Load State" capabilities to the web dashboard. Captures `(x, y)` physics layout positions into `.json` so offline users can load the graph exactly as it was laid out without needing the Neo4j database.
- **Interactive Physics Controls**: Added dedicated "Physics: ON" and "Stabilize: OFF" toggles to the web dashboard. Users can disable gravity on the fly or toggle the stabilization phase to watch the gravitational engine layout papers in real-time.
- **Native Database Snapshots**: Built `snapshot_db.sh` to safely pause Neo4j, dump the raw binary data (`neo4j-admin database dump`), and instantly restart it. Added support for this to the `vram_wizard.py` control center.
- **Cross-Platform Deployments**: Engineered completely automated `installers/` stack for Linux (NVIDIA/apt), macOS (Homebrew), and Windows (Winget), seamlessly handling system deps, Python venvs, and Ollama installation.
- **Dark/Light Mode Toggle**: Added a seamless theme toggle to the graph dashboard, dynamically re-rendering node/edge colors and UI panels without requiring a page reload.
- **Automated Graph Synchronization**: Integrated a 5-minute periodic background worker in `vram_resident_processor.py` to seamlessly sync newly processed papers into Neo4j.
- **Repository Migration**: Promoted the graph processing visualization into a dedicated standalone repository (`danindiana/lobster-graph`) with comprehensive documentation and badges.

### Fixed
- **Light Mode Visual Contrast**: Fixed an issue where the canvas neon border colors became unreadable against white backgrounds. Implemented an automatic ~20% color darkening algorithm and adaptive drop shadows for Light Mode nodes.
- **Canvas CSS Variable Resolution**: Replaced CSS variables (`var(--color-concept)`) with hardcoded Hex values in `vis-network` configurations. This fixed a silent failure where the HTML5 Canvas could not parse CSS variables, resulting in broken/default node colors.
- **Background Sync Database Drop**: Replaced a full database wipe (`MATCH (n) DETACH DELETE n`) with idempotent `MERGE` queries in `neo4j_importer.py`. This fixed a critical issue where the dashboard would randomly go blank while the background sync was reconstructing the graph.
- **Graphviz SVG Visibility**: Added a CSS `invert(1) hue-rotate(180deg)` filter to embedded `.dot` SVG diagrams to make black text readable on dark mode backgrounds, while correctly disabling the filter in light mode.
- **Auto-Connect Modal**: Modified the connection overlay to automatically initialize the dashboard connection by default, preventing users from landing on a static connection screen.
- **UI Button Overflow**: Restructured the control panel grid into three horizontal rows to prevent overflowing buttons from being cut off.

---

## [0.5.1] — 2026-05-25

### Fixed
- wizard: `draw_model_picker` showed border/title but no entries. Root cause: `Paragraph`
  silently discards any line wider than the widget's inner width when `.wrap()` is not set —
  it does not truncate, it drops the entire line. The format string produced ~91-char lines
  in an 88-char inner area. Fix: replaced with `List` + `render_stateful_widget` +
  `ListState`, the same pattern used by the working Scan tab. Selection highlight and
  keyboard navigation are unchanged.

---

## [0.5.0] — 2026-05-25

### Added
- `pp.py` standalone launcher: shows model pickers for both main and C++ models in
  sequence, then `os.execv`s into `paper_processor.py`. Works from any directory.
- Interactive main model selector (`-s` / `--select-model`): numbered menu of
  `KNOWN_GOOD_MODELS` at startup; TTY-guarded so batch runs are unaffected.
- Interactive code model selector (`-c` / `--select-code-model`): independent picker
  for the C++ section model (`KNOWN_GOOD_CODE_MODELS`); `--code-model` for direct override.
- `LESSONS_LEARNED.md`: running log of non-obvious findings and design decisions.
- Session docs under `docs/sessions/`.

### Changed
- `xl_quality` default model: `gemma4:31b-it-q4_K_M` (multimodal, vision unused) →
  `nemotron-3-nano-30b-small:latest` (text-only SSM/attention hybrid, reclaims ~6 GB VRAM).
- `prompt_model_selection()` generalised to accept any model list; reused for both pickers.
- `Pipeline.__init__` gains `forced_code_model` param; priority chain:
  `forced_code_model → forced_model → CODE_MODEL`.

### Fixed
- `.gitignore`: added `backups/`, `fork_*/`, `.claude/` patterns.

---

## [0.4.0] — 2026-05-23

### Added
- Seven shields.io badges to README (license, Python, Rust, Linux, CUDA, status, local-only).
- `requirements.txt` pinning `pymupdf` and `requests`.
- `docs/TROUBLESHOOTING.md` covering common failure modes.

---

## [0.3.0] — 2026-05-15

### Fixed
- Stop passing `flash_attention` and `kv_cache_type` as per-request Ollama API options;
  they are model-load-time settings and newer Ollama versions reject them with a 400 error.
  (`49b1c20`)
- Survive transient `ConnectionError` during Ollama service restart; the pipeline now retries
  automatically rather than aborting the run. (`6927bc9`)
- Purge stale diagram slugs before writing fresh ones on reprocess, preventing orphaned
  files from previous runs. (`b3687cf`)

### Added
- RTX 5080 + RTX 3080 performance optimization fork (`fork_gptOSS_textonly`) with:
  - `gpt-oss:20b` replacing `gemma4` as the primary model.
  - Dual-GPU model residency and pinning for zero-swap inference.
  - Token budget caps scaled linearly with page count (10 K analysis / 20 K code).
  - Parallel section processing with a keep-alive heartbeat.
  - Per-paper section timing written to `metadata.json`.
  - GPU routing: code sections → RTX 5080, reasoning → RTX 3080.
- `FUTURE_DIRECTIONS.md` with a ranked improvement backlog.
- Session docs covering GPU thermal management, power capping, and dual-GPU residency.

---

## [0.2.0] — 2026-05-01

### Added
- Graceful shutdown on SIGINT/SIGTERM with per-section checkpointing.
- `--override` flag for aggressive Ollama GPU provisioning.
- Neon-on-black Graphviz architecture diagrams in README.
- Operator notes section in README.

### Changed
- Default workers raised to 2.
- Ollama calls streamed instead of blocking.
- Local-model gate added — pipeline refuses to start if required models are absent.

### Fixed
- DOT diagram render failures; diagram stage now retries with the reasoning model on empty parse.
- Retry logic with exponential back-off on Ollama timeouts.

---

## [0.1.0] — 2026-04-15

### Added
- Initial release: `paper_processor.py` pipeline + Ratatui `paper-wizard` TUI.
- Python pipeline producing per-paper: summary, formal-logic refactor, C++20/23
  implementations, six neon Graphviz diagrams, and a critical-analysis doc.
- Resumable runs via `metadata.json` stage markers.
- `setup_paper_processor.sh` for system dependency and venv setup.
- MIT License.
