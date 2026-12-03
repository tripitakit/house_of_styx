# Guida Rapida: Collaborazione Multi-Agente in VS Code (Antigravity + Claude Code + Kilo Code)

Questo pacchetto coordina tre estensioni ufficiali di **VS Code** sullo stesso repository Git tramite file di stato condivisi in `.agent-sync/`:

- **Antigravity (Gemini)** — *Principal Software Architect & Final Code Reviewer* (`PLANNING`, `REVIEWING`)
- **Claude Code** — *Senior Core Developer* (`IMPLEMENTING`)
- **Kilo Code (Qwen)** — *QA Automation, Test Engineer & Linter Gatekeeper* (`TESTING`)

---

## Struttura del Pacchetto (isolamento ruoli senza conflitti)

Ogni estensione legge **solo** il proprio file di istruzioni, evitando contaminazioni tra ruoli:

```text
.
├── GEMINI.md                     # Caricato solo da Antigravity (Gemini)
├── .claude/
│   └── CLAUDE.md                 # Caricato solo da Claude Code (evita il fallback di Kilo su CLAUDE.md in root)
├── .kilo/
│   └── rules/
│       └── qa-engineer.md        # Caricato solo da Kilo Code (Qwen)
├── kilo.jsonc                    # Dichiara esplicitamente ".kilo/rules/*.md" per Kilo Code
├── init-sync.sh                  # Inizializza .agent-sync/ e .gitignore
├── agent-watcher.sh              # Watcher di notifica nel terminale di VS Code (no tmux)
└── README_SETUP.md
```

> **Nota su `AGENTS.md`:** non mettere mai regole specifiche di un singolo ruolo in `AGENTS.md`, perché viene caricato sia da Antigravity che da Kilo Code. Usalo eventualmente solo per convenzioni *condivise* del progetto (stack, comandi di build/test).
>
> **Nota su Kilo Code:** le versioni recenti usano `.kilo/rules/` + `kilo.jsonc`. Per verificare che Kilo stia caricando correttamente la regola, apri in Kilo: *Settings → Agent Behaviour → Rules* (o chiedi a Kilo *"Qual è il tuo ruolo in questo progetto?"*).

---

## Flusso degli Stati

```text
IDLE -> PLANNING (Antigravity)
          │
          ▼
     IMPLEMENTING (Claude Code) ◄──────────────────┐
          │                                        │
          ▼                                        │ (Fail / Fix richiesti, ITERATION +1)
       TESTING (Kilo Code / Qwen) ─────────────────┤
          │ (PASS)                                 │
          ▼                                        │
      REVIEWING (Antigravity) ─────────────────────┘
          │ (APPROVED)
          ▼
        DONE   (oppure BLOCKED se ITERATION > 6)
```

---

## Setup nel Repository Target

1. Copia nella root del tuo progetto:
   - `GEMINI.md`
   - `.claude/`
   - `.kilo/` e `kilo.jsonc`
   - `init-sync.sh` e `agent-watcher.sh`
2. Inizializza la cartella di sincronizzazione:
   ```bash
   chmod +x init-sync.sh agent-watcher.sh
   ./init-sync.sh
   ```
3. Apri il repository in **VS Code** con i pannelli delle tre estensioni (**Antigravity**, **Claude Code**, **Kilo Code** configurato su Qwen).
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
