#!/usr/bin/env bash
# Watcher per QA agent: notifica quando STATE diventa TESTING
STATE_FILE=".agent-sync/STATE"

echo "[QA Watcher] Avvio monitoraggio di $STATE_FILE..."
echo "[QA Watcher] Quando STATE diventa 'TESTING', esegui manualmente:"
echo "             'kilo prompt' o invia un messaggio a Kilo Code QA agent"
echo ""

inotifywait -m -e modify -q "$STATE_FILE" 2>/dev/null | while read dir event file; do
    current_state=$(cat "$STATE_FILE" 2>/dev/null | tr -d '[:space:]')
    if [ "$current_state" = "TESTING" ]; then
        echo ""
        echo "[QA Watcher] *** STATE cambiato a TESTING ***"
        echo "[QA Watcher] >>> Esegui il turno QA ora <<<"
        echo ""
    else
        echo "[QA Watcher] STATE = $current_state"
    fi
done
