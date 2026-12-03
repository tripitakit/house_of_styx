#!/usr/bin/env bash
set -euo pipefail

# Script di inizializzazione rapida per la collaborazione in VS Code:
# Antigravity (Gemini) + Claude Code + Kilo Code (Qwen)

mkdir -p .agent-sync scripts

echo "IDLE" > .agent-sync/STATE
echo "1" > .agent-sync/ITERATION
touch .agent-sync/SPEC.md .agent-sync/QA_REPORT.md .agent-sync/REVIEW.md

if [[ -f "agent-watcher.sh" ]]; then
  chmod +x agent-watcher.sh
  if [[ ! -f "scripts/agent-watcher.sh" ]]; then
    cp agent-watcher.sh scripts/agent-watcher.sh
  fi
fi

if [[ -f "scripts/agent-watcher.sh" ]]; then
  chmod +x scripts/agent-watcher.sh
fi

if [[ -f ".gitignore" ]]; then
  if ! grep -qxF ".agent-sync/" .gitignore; then
    echo ".agent-sync/" >> .gitignore
    echo "[init] Aggiunto .agent-sync/ a .gitignore"
  fi
else
  echo "[init] Nota: nessun .gitignore trovato. Ricorda di ignorare .agent-sync/ nel tuo repository."
fi

echo "[init] Struttura .agent-sync/ inizializzata correttamente (STATE=IDLE, ITERATION=1)."
echo "[init] Per iniziare:"
echo "  1. Avvia il watcher nel terminale di VS Code: ./scripts/agent-watcher.sh"
echo "  2. Scrivi la richiesta iniziale in .agent-sync/SPEC.md"
echo "  3. Imposta lo stato: echo 'PLANNING' > .agent-sync/STATE"
