# SPEC: Venus Wing-Kit Flight Simulator (*The House of Styx* PoC — Godot 4)

## Obiettivo
Realizzare un **Proof of Concept giocabile in 3D con Godot 4.3+ (GDScript)** ispirato al romanzo hard sci-fi ***The House of Styx*** di Derek Künsken. Il giocatore controlla in **terza persona** un *coureur des vents* dotato di tuta pressurizzata, **wing-kit motorizzato** e **pallone di sicurezza** nell'atmosfera stratificata di Venere (`40 km – 70 km`), partendo da un habitat fluttuante per volare verso altri habitat a diverse quote dove posarsi e fare rifornimento di **energia**, **ossigeno** e **gas del pallone di sicurezza**.

Il simulatore deve riflettere con fedeltà scientifica e letteraria le dinamiche atmosferiche venusiane descritte nel romanzo (modello VIRA + lore di *The House of Styx*):
- **Troppo in basso (`< 44 km`, `> 117 °C`, `> 2.2 bar`):** il carico termico supera la capacità di dissipazione della tuta pressurizzata → morte per surriscaldamento (`OVERHEAT`).
- **Troppo in alto (`> 63–65 km`, densità `< 0.25 kg/m³`):** la rarefazione atmosferica fa crollare portanza alare e spinta del propulsore intubato → stallo aerodinamico e perdita di quota (`RAREFACTION_STALL`).
- **Fascia intermedia (`46–62 km`):** stratificazione tra *Le Profondità* (bio-trawler della famiglia D'Aquillon tra piogge di acido solforico, turbolenza e calore elevato) e *La Colonie* (aerostati artificiali in quota tra forti venti di super-rotazione).
- **Sopravvivenza & Gestione Risorse:** consumo continuo di ossigeno, consumo elettrico del motore del wing-kit e del raffreddamento attivo, dispiegamento d'emergenza del pallone di sicurezza a spinta aerostatica (*buoyancy* verso la fascia di equilibrio sicuro), atterraggio/attracco sugli habitat per rifornimento completo.

---

## File coinvolti
Tutti gli asset 3D, materiali e shader devono essere **100% procedurali in Godot 4** (nessun file binario esterno richiesto, progetto pronto all'avvio immediato in Godot 4.3+ con renderer `gl_compatibility` per massima compatibilità hardware).

### Progetto Godot (`godot_project/`)
- `godot_project/project.godot` — Configurazione progetto Godot 4.3+, input map (`pitch_up`, `pitch_down`, `roll_left`, `roll_right`, `thrust`, `toggle_balloon`, `dock_or_launch`, `restart`), scena principale `res://scenes/main.tscn`.
- `godot_project/data/venus_atmosphere.json` — Tabella atmosferica VIRA (`40..70 km`) + metadati dei 4 habitat fluttuanti e costanti fisiche/termiche condivise.
- `godot_project/src/atmosphere_model.gd` — `class_name AtmosphereModel` (estende `RefCounted`): interpolazione lineare di temperatura (`°C`), pressione (`bar`), densità (`kg/m³`), vento zonale di super-rotazione (`m/s`), intensità acido solforico (`0..1`), palette visiva e conversione `world_y <-> altitude_km`.
- `godot_project/src/suit_systems.gd` — `class_name SuitSystems` (estende `RefCounted`): modello deterministico di risorse (`energy`, `oxygen`, `balloon_gas`), bilancio termico (`suit_heat`), integrità anti-acido, logica di rifornimento e condizioni di morte (`ALIVE`, `OVERHEAT`, `HYPOXIA`).
- `godot_project/src/flight_physics.gd` — `class_name FlightPhysics` (estende `RefCounted`): aerodinamica dipendente dalla densità `rho` (portanza, resistenza, efficienza propulsore, stallo da rarefazione, spinta del pallone di sicurezza, vento di super-rotazione e turbolenza).
- `godot_project/src/player_controller.gd` — `class_name PlayerController` (estende `CharacterBody3D`): gestione input, integrazione `AtmosphereModel` + `FlightPhysics` + `SuitSystems`, mesh procedurale pilota + wing-kit articolato + pallone di sicurezza animato, stato `DOCKED` / `FLYING` / `DEAD`, segnali verso HUD e telecamera.
- `godot_project/src/chase_camera.gd` — `class_name ChaseCamera` (estende `Camera3D`): telecamera 3rd-person fluida con offset elastico, FOV dinamico in funzione della velocità, micro-shake da turbolenza/surriscaldamento.
- `godot_project/src/habitat_station.gd` — `class_name HabitatStation` (estende `Node3D`): costruzione procedurale differenziata tra aerostato artificiale (*La Colonie*) e bio-trawler organico (*Causapscal-des-Profondeurs*), pad di atterraggio con `Area3D` di attracco, beacon luminoso, lieve oscillazione aerostatica.
- `godot_project/src/atmosphere_visuals.gd` — `class_name AtmosphereVisuals` (estende `Node3D`): aggiornamento dinamico di `WorldEnvironment` (sky, fog color/density, luce direzionale solare) in base alla quota del pilota, strati nuvolosi procedurali con shader animato dal vento, particelle di pioggia acida e scie di vento.
- `godot_project/src/hud_controller.gd` — `class_name HudController` (estende `CanvasLayer`): telemetria atmosferica, barre risorse/calore, allarmi contestuali (`STALLO RAREFAZIONE`, `SURRISCALDAMENTO`, `PIOGGIA ACIDA`, `PALLONE ATTIVO`, `ATTRACCATO`), marker/bussola 3D→2D verso tutti gli habitat, schermata Game Over + restart (`R`).
- `godot_project/src/main.gd` — Orchestratore di scena: carica `venus_atmosphere.json`, istanzia i 4 habitat, posiziona il pilota sul pad di `Relais D'Aquillon` (`52.0 km`), collega segnali a `AtmosphereVisuals` e `HudController`.
- `godot_project/shaders/venus_cloud_layer.gdshader` — Shader spaziale procedurale per i banchi nuvolosi stratificati animati dal vento di super-rotazione.
- `godot_project/scenes/main.tscn` — Scena principale assemblata e avviabile direttamente in Godot 4.

### Suite di Test (`godot_project/tests/` e `tests/`)
- `godot_project/tests/test_runner.gd` — Runner headless in GDScript (`extends SceneTree`) che testa `AtmosphereModel`, `SuitSystems` e `FlightPhysics` quando Godot CLI è presente (`godot --headless --path godot_project --script res://tests/test_runner.gd`).
- `tests/python/test_godot_project.py` — Suite `pytest` eseguibile senza binari Godot (e che invoca anche `godot --headless` se rilevato nel `PATH`): verifica integrità di `project.godot`, `venus_atmosphere.json`, sintassi/struttura `.tscn` e `.gd`, coerenza dei path `res://`, e replica/verifica numerica completa del modello fisico-atmosferico, termico, rarefazione e rifornimento.

---

## Architettura & Interfacce

### 1. Riferimenti *The House of Styx* & Dati Atmosferici (`godot_project/data/venus_atmosphere.json`)

Scala verticale compressa per giocabilità 3D mantenendo telemetria reale in km:
- `altitude_min_km = 40.0`, `altitude_max_km = 70.0`
- `world_y_per_km = 40.0` → `world_y = (alt_km - 40.0) * 40.0` (range `Y ∈ [0.0, 1200.0]`)

Profilo atmosferico VIRA (`layers` ordinati per `alt_km`):
| `alt_km` | `temp_c` | `pressure_bar` | `density_kg_m3` | `wind_speed_ms` | `acid_intensity` | `fog_color_hex` | `fog_density` |
|---:|---:|---:|---:|---:|---:|---|---:|
| 40.0 | 143.0 | 3.55 | 4.45 | 45.0 | 0.30 | `#7a220c` | 0.0140 |
| 45.0 | 110.0 | 2.01 | 2.73 | 55.0 | 0.75 | `#9e4414` | 0.0105 |
| 50.0 | 75.0 | 1.08 | 1.62 | 65.0 | 0.95 | `#c97e24` | 0.0075 |
| 55.0 | 27.0 | 0.53 | 0.94 | 75.0 | 0.65 | `#dfc05a` | 0.0048 |
| 60.0 | -10.0 | 0.24 | 0.47 | 90.0 | 0.30 | `#ece09a` | 0.0028 |
| 65.0 | -30.0 | 0.10 | 0.21 | 100.0 | 0.10 | `#f4f0cc` | 0.0014 |
| 70.0 | -43.0 | 0.04 | 0.085 | 108.0 | 0.02 | `#fbfbe8` | 0.0006 |

Habitat fluttuanti (`habitats` in `venus_atmosphere.json`):
1. `relais_daquillon` — **"Relais D'Aquillon"** (`alt_km: 52.0`, `pos_xz: [0, 0]`, `style: "frontier_aerostat"`, `is_spawn: true`): avamposto familiare dei *coureurs des vents* nella fascia temperata ~1 bar.
2. `causapscal_profondeurs` — **"Causapscal-des-Profondeurs"** (`alt_km: 46.0`, `pos_xz: [320, -240]`, `style: "bio_trawler"`): aerostato biologico organico-fluttuante della famiglia D'Aquillon nelle profondità calde e acide.
3. `poste_saint_laurent` — **"Poste Saint-Laurent"** (`alt_km: 56.0`, `pos_xz: [-360, -280]`, `style: "colony_relay"`): stazione eolica/solare intermedia de *La Colonie*.
4. `causapscal_vents` — **"Causapscal-des-Vents"** (`alt_km: 61.5`, `pos_xz: [120, -620]`, `style: "colony_aerostat"`): grande aerostato amministrativo superiore vicino al limite di rarefazione.

### 2. Interfacce e Firme dei Moduli Core

#### `AtmosphereModel` (`godot_project/src/atmosphere_model.gd`)
```gdscript
class_name AtmosphereModel
extends RefCounted

const ALTITUDE_MIN_KM: float = 40.0
const ALTITUDE_MAX_KM: float = 70.0
const WORLD_Y_PER_KM: float = 40.0

func load_from_dict(data: Dictionary) -> void
func load_from_file(path: String = "res://data/venus_atmosphere.json") -> Error
func world_y_to_altitude_km(world_y: float) -> float
func altitude_km_to_world_y(alt_km: float) -> float
func sample(alt_km: float) -> Dictionary
# Ritorna Dictionary con chiavi:
# {
#   "alt_km": float,
#   "temp_c": float,
#   "pressure_bar": float,
#   "density_kg_m3": float,
#   "wind_speed_ms": float,
#   "acid_intensity": float,
#   "fog_color": Color,
#   "fog_density": float,
#   "zone_name": String  # "LETHAL_HEAT" (<44), "DEEPS" (44..50), "TEMPERATE" (50..56), "HIGH_COLONY" (56..63), "RAREFACTION" (>63)
# }
```

#### `SuitSystems` (`godot_project/src/suit_systems.gd`)
```gdscript
class_name SuitSystems
extends RefCounted

enum Status { ALIVE, OVERHEAT, HYPOXIA }

var energy: float = 100.0          # [0.0, 100.0] batteria motore wing-kit + raffreddamento
var oxygen: float = 100.0          # [0.0, 100.0] ossigeno tuta pressurizzata
var balloon_gas: float = 100.0     # [0.0, 100.0] riserva gas pallone di sicurezza
var suit_heat: float = 0.0         # [0.0, 100.0] accumulo termico (>= 100 -> Status.OVERHEAT)
var acid_wear: float = 0.0         # [0.0, 100.0] usura corrosiva da H2SO4 (riduce efficienza dissipazione termica)
var status: int = Status.ALIVE

func reset() -> void
func step(dt: float, atmo: Dictionary, thrust_ratio: float, balloon_active: bool, is_docked: bool) -> int
func refuel(dt: float, rate_multiplier: float = 1.0) -> void
func can_use_thrust() -> bool
func can_deploy_balloon() -> bool
func is_overheating_warning() -> bool
```
**Dinamica termica & risorse (edge case obbligatori):**
- **Soglia surriscaldamento:** se `temp_c > 80.0` (circa `< 49.3 km`), il flusso termico entrante cresce linearmente con `(temp_c - 80.0)` e accelera fortemente sotto `44 km` (`temp_c > 117 °C`). Il raffreddamento attivo consuma energia (`energy > 0`) e riesce a compensare il calore fino a ~`105–110 °C` (`~45.5 km`); sotto `44 km` (`> 117 °C`) il carico termico supera sempre il raffreddamento attivo, portando `suit_heat` a `100.0` in ~`10–18 s` → `Status.OVERHEAT`.
- **Senza energia:** il raffreddamento attivo si spegne (dissipazione passiva ridotta), rendendo pericolosa anche la fascia `46–49 km`, e `can_use_thrust()` ritorna `false`.
- **Ossigeno:** consumo base continuo (~`0.45 %/s` in volo, ~`0.0` quando `is_docked == true`), leggero incremento (+35%) se `suit_heat > 50.0`. Quando `oxygen <= 0.0` → `Status.HYPOXIA`.
- **Pallone di sicurezza:** attivabile se `balloon_gas > 5.0` (`can_deploy_balloon()`). Finché attivo consuma `balloon_gas` (~`4.5 %/s`) e si disattiva automaticamente quando `balloon_gas <= 0.0`.
- **Rifornimento (`is_docked == true`):** `refuel(dt)` rigenera `energy`, `oxygen`, `balloon_gas` fino a `100.0` (es. `35 %/s`), riduce `suit_heat` e `acid_wear` fino a `0.0` (`50 %/s`), senza mai superare i limiti `[0, 100]`.

#### `FlightPhysics` (`godot_project/src/flight_physics.gd`)
```gdscript
class_name FlightPhysics
extends RefCounted

const VENUS_GRAVITY: float = 8.87               # m/s^2 (0.904 g)
const REF_DENSITY_KG_M3: float = 1.225          # densità di riferimento ~1 bar
const RAREFACTION_DENSITY_THRESHOLD: float = 0.25 # ~63.8 km: sotto questa soglia scatta lo stallo da rarefazione
const BALLOON_EQUILIBRIUM_ALT_KM: float = 53.0  # quota neutra di galleggiamento del pallone di sicurezza

func compute_step(
    velocity: Vector3,
    basis: Basis,
    atmo: Dictionary,
    thrust_input: float,       # [0.0, 1.0]
    balloon_active: bool,
    dt: float
) -> Dictionary
# Ritorna Dictionary:
# {
#   "velocity": Vector3,
#   "lift_force": float,
#   "thrust_force": float,
#   "buoyancy_force": float,
#   "is_stalled_rarefaction": bool,
#   "airspeed": float
# }
```
**Dinamica aerodinamica (edge case obbligatori):**
- **Portanza e spinta dipendenti da `rho` (`density_kg_m3`):**
  - `density_factor = clamp(rho / REF_DENSITY_KG_M3, 0.04, 2.2)`
  - La portanza alare è proporzionale a `rho * forward_speed^2` (con clamp anti-instabilità numerica) e spinge lungo `basis.y`.
  - La spinta del motore intubato del wing-kit scala con `clamp(rho / 0.55, 0.08, 1.15)`: sopra `~63.8 km` (`rho < 0.25 kg/m³`) né la portanza né il propulsore riescono a compensare `VENUS_GRAVITY` (`8.87 m/s²`) → `is_stalled_rarefaction = true` e il pilota non può guadagnare ulteriormente quota, ricadendo verso strati più densi.
- **Vento di super-rotazione:** il vento zonale (`wind_speed_ms`, lungo `+X`) è applicato in scala giocabile (`WIND_DRIFT_SCALE = 0.12`, così non rende ingiocabile il volo ma si sente chiaramente la deriva in quota che aumenta salendo verso i 62 km).
- **Pallone di sicurezza (`balloon_active == true`):** applica forte drag verticale/orizzontale (frena picchiate ad alta velocità) e spinta aerostatica proporzionale a `(BALLOON_EQUILIBRIUM_ALT_KM - alt_km)` e `rho`: sotto i 53 km solleva energicamente il pilota fuori dalla zona termica letale; oltre i 53 km la spinta si annulla/inverte dolcemente stabilizzandolo in fascia sicura.
- **Clamping di sicurezza:** `dt` clamped a `[0.0, 0.1]` per evitare esplosioni fisiche su frame lag; `velocity` limitata a `MAX_SPEED = 75.0` m/s; altitudine clampata al pavimento di sicurezza `39.5 km` (`world_y = -20.0`) con morte immediata per surriscaldamento.

### 3. Edge Case da Gestire
- Caricamento di `venus_atmosphere.json` fuori range (`alt_km < 40` o `> 70`): clamping pulito agli estremi senza crash o `NaN`.
- Divisione per zero se `velocity == Vector3.ZERO` o `dt <= 0.0`.
- Premere `thrust` con `energy == 0.0`: forza di spinta = `0.0`, nessun valore negativo.
- Premere `toggle_balloon` con `balloon_gas <= 5.0`: rifiutato con feedback HUD.
- Atterraggio sul pad di qualsiasi habitat: se il pilota entra nell'`Area3D` di attracco di un habitat con velocità `< 18.0 m/s` (oppure preme `F` / `dock_or_launch` dentro la zona pad), si aggancia al pad (`DOCKED`), avvia il rifornimento e azzera la velocità; premere `Space` / `F` da `DOCKED` sgancia e lancia in volo (`FLYING`).
- Stato `DEAD` (`OVERHEAT` o `HYPOXIA`): blocca i comandi di volo, mostra causa esatta della morte nell'HUD e consente il respawn immediato con `R` sull'ultimo habitat visitato con risorse al 100%.

---

## Criteri di Accettazione
1. **Struttura Godot 4 valida:** `godot_project/project.godot` e `godot_project/scenes/main.tscn` sono ben formati, referenziano solo file `res://` esistenti, e non dipendono da asset binari esterni (tutto 3D procedurale).
2. **Fedeltà a *The House of Styx* & VIRA:**
   - `AtmosphereModel.sample(50.0)` restituisce `~75 °C`, `~1.08 bar`, `~1.62 kg/m³`; `sample(40.0)` `~143 °C`, `~3.55 bar`; `sample(65.0)` `~-30 °C`, `~0.10 bar`, `~0.21 kg/m³`.
   - Tutti e 4 gli habitat (`Relais D'Aquillon`, `Causapscal-des-Profondeurs`, `Poste Saint-Laurent`, `Causapscal-des-Vents`) sono definiti in `venus_atmosphere.json` e istanziati nella scena principale con stili visivi distinti (aerostato artificiale vs bio-trawler organico).
3. **Morte per surriscaldamento in basso:** simulando il volo a `42.0 km` (`~130 °C`) con tuta al 100%, `SuitSystems` porta `suit_heat` a `100.0` e `status` a `OVERHEAT` entro `25 s` di simulazione anche con raffreddamento attivo.
4. **Impossibilità di volo per rarefazione in alto:** simulando il volo a `66.0 km` (`rho < 0.20 kg/m³`) anche con `thrust_input = 1.0`, `FlightPhysics.compute_step` segnala `is_stalled_rarefaction == true` e la componente verticale risultante non sostiene la salita (`velocity.y` decresce sotto gravità).
5. **Pallone di sicurezza funzionante:** attivando il pallone a `45.0 km`, `buoyancy_force > VENUS_GRAVITY` (genera accelerazione positiva verso l'alto) e `balloon_gas` decresce; una volta raggiunta/superata la quota neutra (`> 54 km`) la spinta ascensionale si attenua/stabilizza; con `balloon_gas == 0` il pallone si disattiva.
6. **Gestione risorse e rifornimento agli habitat:**
   - In volo con motore acceso, `energy` e `oxygen` decrescono; con `oxygen == 0` lo stato diventa `HYPOXIA`.
   - In stato `DOCKED`, `refuel(dt)` riporta `energy`, `oxygen` e `balloon_gas` a `100.0` e `suit_heat` / `acid_wear` a `0.0`.
7. **Visualizzazione 3rd-person e HUD completi:** `PlayerController` ha mesh procedurale (pilota, ali, motore, pallone di sicurezza scalabile), `ChaseCamera` segue in 3ª persona, `AtmosphereVisuals` aggiorna cielo/nebbia/luce/nubi/pioggia acida per quota, `HudController` mostra telemetria, barre risorse, allarmi e marker degli habitat.
8. **Test automatizzati verdi:**
   - `pytest tests/python/test_godot_project.py` passa al 100% senza errori (verifica statica del progetto Godot, coerenza `.tscn`/`.gd`/`res://`, validazione schema JSON e verifica numerica di tutte le leggi fisiche/termiche/risorse).
   - Se `godot` / `godot4` è presente nel sistema, anche `godot --headless --path godot_project --script res://tests/test_runner.gd` termina con exit code `0`.
