# Venus Wing-Kit — The House of Styx

> **Stato: versione alpha, in sviluppo attivo.** Il gioco è giocabile ma incompleto:
> meccaniche, bilanciamento e grafica cambiano spesso, e possono esserci bug.

Simulatore di volo in tuta alare nelle nubi di Venere, tra 40 e 70 km di quota.
Il pilota, un *coureur des vents*, vola tra habitat fluttuanti, wild floaters e trawlers.
L'ambientazione si ispira al romanzo *The House of Styx*.

Grafica, audio e animazioni sono tutti procedurali: il progetto non usa asset esterni.

![In volo verso Causapscal-des-Vents, a 61.8 km di quota](docs/screenshots/volo_causapscal_des_vents.png)

*In volo verso Causapscal-des-Vents, l'aerostato amministrativo a 61.5 km (screenshot della versione alpha).*

## Cosa c'è

- **Atmosfera:** profilo realistico (VIRA) con temperatura, pressione, densità, vento di super-rotazione e pioggia acida.
- **Volo:** fisica con portanza, resistenza, stallo e spinta limitata.
- **Ali:** si chiudono in picchiata e in cabrata ripida.
- **Tuta:** energia, ossigeno, calore e usura da acido.
- **Pallone d'emergenza:** si apre in volo e ritrae le ali.
- **Mondo:** 10 habitat, 44 organismi alla deriva nel vento, celle meteo con tempeste, fulmini e correnti.
- **Collisioni:** urti con rimbalzo e danni alla tuta, più segnali di suono, scossa della camera e flash sul visore.
- **Cockpit:** quadranti, radar, strumenti di volo e menu di pausa.

## Requisiti

- [Godot 4.6](https://godotengine.org/), con il renderer *GL Compatibility*.
- Facoltativo, per la suite Python: Python 3 con `pytest`.

## Avvio

```bash
godot --path godot_project
```

In alternativa, apri `godot_project/project.godot` nell'editor di Godot e premi Play.

## Comandi

| Tasto | Azione |
|---|---|
| W / S | beccheggio |
| A / D | rollio |
| SHIFT | spinta |
| B | pallone d'emergenza |
| SPAZIO / F | attracco / decollo |
| TAB | bersaglio successivo |
| R | rinascita |
| ESC | pausa |

## Test

```bash
# Suite Godot (unit + scena), headless
godot --headless --path godot_project --script res://tests/test_runner.gd

# Suite Python (repliche dei calcoli e controlli sul sorgente)
python3 -m pytest -q tests/python/test_godot_project.py
```

## Sviluppo

Il progetto nasce da un flusso multi-agente: un agente fa da architetto e revisore, un altro implementa e scrive i test.
I due si coordinano tramite i file in `.agent-sync/`. I dettagli sono in [README_SETUP.md](README_SETUP.md).

Le prossime fasi sono descritte in [ROADMAP.md](ROADMAP.md).
