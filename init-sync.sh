#!/usr/bin/env bash
set -euo pipefail

# Script di inizializzazione rapida per la collaborazione in VS Code (2 agenti):
# Antigravity (Gemini) + Claude Code

mkdir -p .agent-sync scripts

echo "IDLE" > .agent-sync/STATE
echo "1" > .agent-sync/ITERATION
touch .agent-sync/SPEC.md .agent-sync/REVIEW.md

if [[ -f "agent-watcher.sh" ]]; then
  chmod +x agent-watcher.sh
  cp agent-watcher.sh scripts/agent-watcher.sh
fi

if [[ -f "scripts/agent-watcher.sh" ]]; then
  chmod +x scripts/agent-watcher.sh
fi

# .agent-sync/ resta versionato nel repository (non va in .gitignore).

echo "[init] Struttura .agent-sync/ inizializzata correttamente (STATE=IDLE, ITERATION=1)."
echo "[init] Per iniziare:"
echo "  1. Avvia il watcher nel terminale di VS Code: ./scripts/agent-watcher.sh"
echo "  2. Scrivi la richiesta iniziale in .agent-sync/SPEC.md"
echo "  3. Imposta lo stato: echo 'PLANNING' > .agent-sync/STATE"
