# Guida Rapida: Collaborazione Multi-Agente in VS Code (Antigravity + Claude Code)

Questo pacchetto coordina due estensioni ufficiali di **VS Code** sullo stesso repository tramite file di stato condivisi in `.agent-sync/`:

- **Antigravity (Gemini)** — *Principal Software Architect, QA Gatekeeper & Final Code Reviewer* (`PLANNING`, `REVIEWING`)
- **Claude Code** — *Senior Core Developer & Test Engineer* (`IMPLEMENTING`)

---

## Struttura del Pacchetto (isolamento ruoli senza conflitti)

Ogni estensione legge **solo** il proprio file di istruzioni:

```text
.
├── GEMINI.md                     # Caricato solo da Antigravity (Gemini)
├── .claude/
│   └── CLAUDE.md                 # Caricato solo da Claude Code
├── init-sync.sh                  # Inizializza .agent-sync/ (versionato nel repo)
├── agent-watcher.sh              # Watcher di notifica nel terminale di VS Code (no tmux)
└── README_SETUP.md
```

> **Nota su `AGENTS.md`:** non mettere regole specifiche di un singolo ruolo in `AGENTS.md`, perché viene caricato da più estensioni. Usalo eventualmente solo per convenzioni *condivise* del progetto.

---

## Flusso degli Stati

```text
IDLE -> PLANNING (Antigravity / Gemini)
          │
          ▼
     IMPLEMENTING (Claude Code: codice + test + verifica locale) ◄──┐
          │                                                         │
          ▼                                                         │ (Fail / Fix richiesti, ITERATION +1)
      REVIEWING (Antigravity / Gemini: QA indipendente + Review) ───┘
          │ (APPROVED)
          ▼
        DONE   (oppure BLOCKED se ITERATION > 6)
```

---

## Setup nel Repository Target

1. Copia nella root del tuo progetto:
   - `GEMINI.md`
   - `.claude/`
   - `init-sync.sh` e `agent-watcher.sh`
2. Inizializza la cartella di sincronizzazione:
   ```bash
   chmod +x init-sync.sh agent-watcher.sh
   ./init-sync.sh
   ```
3. Apri il repository in **VS Code** con i pannelli di **Antigravity** e **Claude Code**.
4. Nel terminale integrato di VS Code avvia il watcher di notifica:
   ```bash
   ./scripts/agent-watcher.sh
   ```
   *(Puoi disattivare notifiche desktop o campanella con `ENABLE_DESKTOP_NOTIFY=0` / `ENABLE_BELL=0`.)*
5. Innesca il ciclo scrivendo l'obiettivo iniziale in `.agent-sync/SPEC.md` e impostando lo stato:
   ```bash
   echo "PLANNING" > .agent-sync/STATE
   ```
6. Ad ogni cambio di stato, il watcher ti avvisa quale estensione VS Code attivare. Incolla nel relativo pannello chat:
   ```text
   Controlla .agent-sync/STATE ed esegui il tuo turno.
   ```
