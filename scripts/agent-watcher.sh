#!/usr/bin/env bash
set -euo pipefail

# Watcher di notifica per workflow multi-agente in VS Code:
# Antigravity (Gemini) + Claude Code + Kilo Code (Qwen)

SYNC_DIR="${SYNC_DIR:-.agent-sync}"
STATE_FILE="$SYNC_DIR/STATE"
ITERATION_FILE="$SYNC_DIR/ITERATION"
LOCK_DIR="$SYNC_DIR/.watcher.lock"

MAX_ITERATIONS="${MAX_ITERATIONS:-6}"
POLL_INTERVAL="${POLL_INTERVAL:-2}"
ENABLE_DESKTOP_NOTIFY="${ENABLE_DESKTOP_NOTIFY:-1}"
ENABLE_BELL="${ENABLE_BELL:-1}"
TRIGGER_PROMPT='Controlla .agent-sync/STATE ed esegui il tuo turno.'

# Colori ANSI (disattivati se non è un TTY)
if [[ -t 1 ]]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_BLUE='\033[1;34m'
  C_MAGENTA='\033[1;35m'
  C_CYAN='\033[1;36m'
  C_GREEN='\033[1;32m'
  C_RED='\033[1;31m'
  C_YELLOW='\033[1;33m'
else
  C_RESET='' C_BOLD='' C_BLUE='' C_MAGENTA='' C_CYAN='' C_GREEN='' C_RED='' C_YELLOW=''
fi

if [[ ! -f "$STATE_FILE" ]]; then
  echo "[watcher] Errore: file '$STATE_FILE' non trovato. Esegui prima ./init-sync.sh" >&2
  exit 1
fi

# Evita due istanze concorrenti dello stesso watcher
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  echo "[watcher] Errore: un'altra istanza del watcher è già attiva ($LOCK_DIR)." >&2
  exit 1
fi
trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT

read_state() {
  tr -d '[:space:]' < "$STATE_FILE" 2>/dev/null || true
}

read_iteration() {
  if [[ -f "$ITERATION_FILE" ]]; then
    tr -d '[:space:]' < "$ITERATION_FILE" 2>/dev/null || echo "1"
  else
    echo "1"
  fi
}

send_desktop_notify() {
  local title="$1"
  local body="$2"
  local urgency="${3:-normal}"

  if [[ "$ENABLE_DESKTOP_NOTIFY" == "1" ]] && command -v notify-send >/dev/null 2>&1; then
    notify-send -u "$urgency" "$title" "$body" 2>/dev/null || true
  fi
  if [[ "$ENABLE_BELL" == "1" ]]; then
    printf '\a'
  fi
}

print_handoff() {
  local color="$1"
  local state="$2"
  local iter="$3"
  local agent="$4"
  local details="$5"

  printf '\n%b============================================================%b\n' "$color" "$C_RESET"
  printf '%b[%s] STATO: %s (Iterazione %s/%s)%b\n' "$color" "$(date '+%H:%M:%S')" "$state" "$iter" "$MAX_ITERATIONS" "$C_RESET"
  printf '%bProssima estensione VS Code:%b %s\n' "$C_BOLD" "$C_RESET" "$agent"
  printf '%s\n' "$details"
  printf '%bPrompt trigger:%b %s\n' "$C_BOLD" "$C_RESET" "$TRIGGER_PROMPT"
  printf '%b============================================================%b\n' "$color" "$C_RESET"

  send_desktop_notify "Multi-Agent: $state -> $agent" "$details — $TRIGGER_PROMPT"
}

last_key=""

echo "[watcher] Avviato su '$STATE_FILE' (MAX_ITERATIONS=$MAX_ITERATIONS, POLL=${POLL_INTERVAL}s)"
echo "[watcher] Modalità VS Code Extensions (Antigravity / Claude Code / Kilo Code)."
echo "[watcher] Premi Ctrl+C per fermare il watcher."

while true; do
  current_state="$(read_state)"
  current_iter="$(read_iteration)"

  # Controllo sicurezza sul numero di iterazioni (coerente con Loop Guard > 6 nei prompt)
  if [[ "$current_iter" =~ ^[0-9]+$ ]] && (( current_iter > MAX_ITERATIONS )); then
    if [[ "$current_state" != "BLOCKED" && "$current_state" != "DONE" ]]; then
      echo "BLOCKED" > "$STATE_FILE"
      current_state="BLOCKED"
    fi
  fi

  current_key="${current_state}:${current_iter}"

  if [[ -n "$current_state" && "$current_key" != "$last_key" ]]; then
    case "$current_state" in
      PLANNING)
        print_handoff "$C_BLUE" "$current_state" "$current_iter" \
          "Antigravity (Gemini)" \
          "Analizza il repo e scrivi le specifiche in .agent-sync/SPEC.md."
        ;;
      IMPLEMENTING)
        print_handoff "$C_MAGENTA" "$current_state" "$current_iter" \
          "Claude Code" \
          "Implementa SPEC.md / risolvi QA_REPORT.md o REVIEW.md."
        ;;
      TESTING)
        print_handoff "$C_CYAN" "$current_state" "$current_iter" \
          "Kilo Code (Qwen)" \
          "Scrivi/esegui test, type-check e linter; aggiorna .agent-sync/QA_REPORT.md."
        ;;
      REVIEWING)
        print_handoff "$C_BLUE" "$current_state" "$current_iter" \
          "Antigravity (Gemini)" \
          "Verifica git diff e QA_REPORT.md rispetto a SPEC.md; approva o richiedi fix."
        ;;
      DONE)
        printf '\n%b[%s] COMPLETATO (STATE=DONE, Iterazione %s/%s).%b\n' \
          "$C_GREEN" "$(date '+%H:%M:%S')" "$current_iter" "$MAX_ITERATIONS" "$C_RESET"
        send_desktop_notify "Multi-Agent: DONE" "Workflow completato e approvato da Antigravity (Gemini)." "normal"
        last_key="$current_key"
        break
        ;;
      BLOCKED)
        printf '\n%b[%s] BLOCCATO (STATE=BLOCKED, Iterazione %s/%s). Controlla .agent-sync/REVIEW.md e .agent-sync/QA_REPORT.md.%b\n' \
          "$C_RED" "$(date '+%H:%M:%S')" "$current_iter" "$MAX_ITERATIONS" "$C_RESET"
        send_desktop_notify "Multi-Agent: BLOCKED" "Intervento umano richiesto. Controlla REVIEW.md e QA_REPORT.md." "critical"
        last_key="$current_key"
        break
        ;;
      IDLE)
        printf '%b[%s] Stato IDLE. Scrivi la richiesta in .agent-sync/SPEC.md e imposta PLANNING.%b\n' \
          "$C_YELLOW" "$(date '+%H:%M:%S')" "$C_RESET"
        ;;
      *)
        printf '%b[%s] Stato sconosciuto '\''%s'\'' (ignorato).%b\n' \
          "$C_YELLOW" "$(date '+%H:%M:%S')" "$current_state" "$C_RESET"
        ;;
    esac
    last_key="$current_key"
  fi

  sleep "$POLL_INTERVAL"
done
