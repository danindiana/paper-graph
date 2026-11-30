#!/usr/bin/env bash
# install.sh
# ─────────────────────────────────────────────────────────────────────────────
# One-line bootstrap installer for PaperGraph (Linux).
#
#   curl -fsSL https://raw.githubusercontent.com/danindiana/paper-graph/main/install.sh | bash
#
# If run from outside an existing checkout, clones the repo and hands off to
# setup_paper_processor.sh for the real environment setup (system packages,
# Python venv, Ollama, Neo4j, GPU check, Rust wizard build). If run from
# inside an existing checkout, just re-runs that setup in place.
#
# Override the clone destination with PAPERGRAPH_DIR, e.g.:
#   PAPERGRAPH_DIR=/opt/paper-graph bash install.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

BOLD="\033[1m"
GREEN="\033[0;32m"
CYAN="\033[0;36m"
RED="\033[0;31m"
RESET="\033[0m"

log()  { echo -e "${CYAN}▶  $*${RESET}"; }
ok()   { echo -e "${GREEN}✓  $*${RESET}"; }
fail() { echo -e "${RED}✗  $*${RESET}"; exit 1; }

REPO_URL="https://github.com/danindiana/paper-graph.git"
TARGET_DIR="${PAPERGRAPH_DIR:-$HOME/paper-graph}"

echo -e "\n${BOLD}PaperGraph — Bootstrap Install${RESET}\n"

if [[ -f "./setup_paper_processor.sh" && -f "./paper_processor.py" ]]; then
    log "Existing PaperGraph checkout detected in $(pwd) — running setup in place."
    exec bash ./setup_paper_processor.sh
fi

command -v git &>/dev/null || fail "git is required but not found. Install git, then re-run."

if [[ -d "${TARGET_DIR}/.git" ]]; then
    log "PaperGraph already cloned at ${TARGET_DIR} — pulling latest …"
    git -C "${TARGET_DIR}" pull --ff-only
else
    log "Cloning PaperGraph into ${TARGET_DIR} …"
    git clone "${REPO_URL}" "${TARGET_DIR}"
fi
ok "Repository ready at ${TARGET_DIR}"

cd "${TARGET_DIR}"
exec bash ./setup_paper_processor.sh
