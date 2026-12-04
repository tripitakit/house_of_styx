# SPEC: Quadranti Integrati della Tuta (Gauges) + Collisioni Strutturali 3D

## Obiettivo
Realizzare due miglioramenti richiesti dall'utente:

1. **Trasformare le 4 barre della tuta in quadranti analogici (`gauges`) integrati in `CockpitDashboard`:**
   - Eliminare le barre orizzontali piatte (`_draw_suit_bars` / `_draw_bar`) nella metà inferiore di `CockpitDashboard` (`320×484 px`) e sostituirle con una **griglia 2×2 di 4 quadranti circolari ad arco in ottone** (`ENERGIA`, `OSSIGENO`, `CALORE TUTA`, `USURA ACIDO`) incassati in una sotto-plancia steampunk rivettata con targa luminosa di stato del pallone in basso (`PALLONE: PRONTO / ATTIVO / O2 SCARSO`).
   - Sul quadrante `OSSIGENO`, quando il pallone è attivo (`balloon_stored_o2 > 0`), rappresentare l'ossigeno prestato al pallone come **arco dorato contiguo** oltre il livello corrente delle bombole, più tacca minima a `16%`.
2. **Implementare le collisioni 3D reali con habitat e organismi + fisica d'impatto:**
   - Aggiungere collider fisici reali (`HullBody: StaticBody3D` con `CollisionShape3D` **non scalate**, `scale == Vector3.ONE`) ai volumi strutturali di tutti e 4 gli stili di `HabitatStation` (involucri dei dirigibili, gondole, ponti, mozzo e anello del relay, vesciche e nucleo del bio-trawler, serbatoi laterali) e ai corpi/cupole/sacche di `FloatingOrganism` (`wild_floater` e `trawler`), lasciando **completamente sgombro** il volume d'approccio sopra i pad e le corone d'atterraggio.
   - Gestire gli impatti in volo in `PlayerController` + `SuitSystems` + `ProceduralAudio` + `HudController`:
     - atterraggi morbidi dentro `DockArea` (`relative_approach_speed < DOCK_MAX_SPEED`) continuano ad attraccare normalmente senza danno;
     - urti contro scafi, gondole, cupole o schianti ad alta velocità sui pad producono **rimbalzo fisico** (più elastico e attutito sulle membrane biologiche, più secco sulle strutture metalliche), **danno proporzionale alla velocità normale d'impatto** (usura strutturale tuta, perdita d'urto di O₂ ed energia), **suono sordo d'impatto nel casco** (`ProceduralAudio.trigger_impact`), messaggio HUD e **morte per cedimento strutturale (`Status.IMPACT`)** negli schianti violenti (`effective_speed >= 38 m/s`).

---

## File coinvolti

### File esistenti da modificare
- `godot_project/src/cockpit_dashboard.gd` —
  - Rimuovere `_draw_suit_bars` e `_draw_bar`; introdurre `_draw_suit_gauges(font)` e `_draw_suit_dial(...)` in una sotto-plancia steampunk incassata (`y = 292..476`) con rivetti d'ottone agli angoli e targa stato pallone in basso.
  - Aggiungere gli helper puri `suit_gauge_specs() -> Array` e `static func balloon_status_text(oxygen_pct: float, stored_o2_pct: float) -> String` per testabilità deterministica di layout, geometria non sovrapposta, colori e archi.
- `godot_project/src/habitat_station.gd` —
  - Costruire `HullBody` (`StaticBody3D`, `scale == Vector3.ONE`) con primitive `CollisionShape3D` non scalate (`CapsuleShape3D`, `CylinderShape3D`, `BoxShape3D`, `SphereShape3D`) per ciascuno dei 4 stili (`frontier_aerostat`, `bio_trawler`, `colony_relay`, `colony_aerostat`) e per il blocco serbatoi esterno al pad, lasciando libero il cilindro sopra il pad (`r <= 10.5 m, y in [-0.5, 11.0] m`).
- `godot_project/src/floating_organism.gd` —
  - Costruire `HullBody` (`StaticBody3D`, `scale == Vector3.ONE`) sotto la quota di `CrownBody` (`top <= crown_top_y - CROWN_BODY_THICKNESS`) per rendere solida la cupola/pancia dei `wild_floater` e le sacche laterali dei `trawler`.
- `godot_project/src/suit_systems.gd` —
  - Estendere `enum Status { ALIVE, OVERHEAT, HYPOXIA, IMPACT }` e `status_name()`.
  - Aggiungere `apply_impact(effective_speed_ms: float) -> Dictionary` e supporto a `Status.IMPACT` in `kill()`.
- `godot_project/src/player_controller.gd` —
  - Aggiungere `signal collided(impact_speed: float, severity: float, obstacle_name: String)`, cooldown `_impact_cooldown`, helper statico puro `compute_collision_rebound(pilot_vel: Vector3, obstacle_vel: Vector3, normal: Vector3, is_biological: bool) -> Dictionary` e gestione collisioni post-`move_and_slide()` (controllando prima l'attracco morbido su `pad_zone_station`).
- `godot_project/src/procedural_audio.gd` —
  - Aggiungere `trigger_impact(severity: float) -> void` e `is_impact_active() -> bool` per sintetizzare un colpo sordo strutturale nel casco senza clipping.
- `godot_project/src/hud_controller.gd` & `godot_project/src/main.gd` —
  - Aggiungere `"IMPACT"` in `HudController.DEATH_TEXT`.
  - Collegare `player.collided` in `Main._ready()` a `audio.trigger_impact(severity)`.
- `godot_project/tests/test_runner.gd` & `tests/python/test_godot_project.py` —
  - Aggiornare i test di `CockpitDashboard` per verificare i 4 nuovi gauges integrati (e l'assenza delle vecchie barre).
  - Aggiungere test unitari e di scena per `HullBody` (habitat e organismi, assenza di scale non uniformi, area pad libera), `compute_collision_rebound`, `SuitSystems.apply_impact` (urto lieve senza danno, urto medio con danno, schianto letale `IMPACT`, attenuazione biologica), `ProceduralAudio.trigger_impact`, e collisione reale in scena con `move_and_slide()`.

---

## Architettura & Interfacce

### 1. Quadranti Tuta Integrati (`godot_project/src/cockpit_dashboard.gd`)
`DASHBOARD_SIZE` resta `Vector2(320.0, 484.0)` (zero sovrapposizioni con `RadarMinimap` a `1280×720`, `1600×900`, `1920×1080`).
```gdscript
const SUIT_DIAL_RADIUS: float = 31.0
const SUIT_ROW1_Y: float = 332.0
const SUIT_ROW2_Y: float = 414.0
const SUIT_COL_LEFT_X: float = 84.0
const SUIT_COL_RIGHT_X: float = 236.0
const BALLOON_PLAQUE_RECT: Rect2 = Rect2(18.0, 452.0, 284.0, 20.0)
```
- `static func balloon_status_text(oxygen_pct: float, stored_o2_pct: float) -> String`:
  - se `stored_o2_pct > 0.0`: `"PALLONE: ATTIVO +%.0f%% O2" % stored_o2_pct`
  - altrimenti se `oxygen_pct >= 16.0`: `"PALLONE: PRONTO"`
  - altrimenti: `"PALLONE: O2 SCARSO"`
- `func suit_gauge_specs() -> Array`: restituisce 4 dizionari nell'ordine `["energy", "oxygen", "suit_heat", "acid_wear"]`, ciascuno con:
  - `"id"`: stringa identificativa,
  - `"label"`: `"ENERGIA"`, `"OSSIGENO"`, `"CALORE TUTA"`, `"USURA ACIDO"`,
  - `"center"`: `Vector2` (`(84, 332)`, `(236, 332)`, `(84, 414)`, `(236, 414)`),
  - `"radius"`: `SUIT_DIAL_RADIUS` (`31.0`),
  - `"ratio"`: `gauge_ratio(val, 0.0, 100.0)`,
  - `"extra_ratio"`: `clampf((oxygen + balloon_stored_o2) / 100.0, ratio, 1.0)` per `"oxygen"` quando `balloon_stored_o2 > 0.0`, altrimenti `0.0`,
  - `"tick_ratio"`: `0.16` per `"oxygen"`, `0.50` per `"suit_heat"`, `0.0` per gli altri,
  - `"color"`: colore attivo dinamico (`ENERGIA`: `ALERT_RED` `<= 10%`, `AMBER` `< 25%`, altrimenti `ENERGY_BLUE`; `OSSIGENO`: `ALERT_RED` `< 20%`, altrimenti `OXYGEN_GREEN`; `CALORE TUTA`: `ALERT_RED` `> 75%`, `AMBER` `> 50%`, altrimenti `OK_GREEN`; `USURA ACIDO`: `ALERT_RED` `> 75%`, altrimenti `ACID_YELLOW`),
  - `"zones"`: bande colorate d'arco `[start_r, end_r, color]`.
- `_draw_suit_gauges(font)`:
  - disegna una sotto-plancia incassata `Rect2(10.0, 292.0, 300.0, 184.0)` con cornice sottile in ottone scuro, filetto verticale centrale `(160, 298)..(160, 444)` e rivetti d'ottone agli angoli del cruscotto;
  - disegna i 4 quadranti ad arco di `240°` con sfondo scuro, pista graduata, arco di riempimento luminoso fino a `ratio`, eventuale arco dorato `BALLOON_GOLD` (`extra_ratio` su `OSSIGENO`), tacca bianca di soglia (`tick_ratio`), lancetta con perno centrale in ottone, valore `"%.0f%%"` ben leggibile al centro-basso e label sotto il quadrante;
  - disegna in `BALLOON_PLAQUE_RECT` la targa in ottone brunito con spia circolare colorata e `balloon_status_text(oxygen, balloon_stored_o2)`.

### 2. Collider 3D Strutturali (`habitat_station.gd` e `floating_organism.gd`)
**Regola tassativa Godot 4:** tutti gli `StaticBody3D` e `CollisionShape3D` devono avere `scale == Vector3.ONE` (dimensionare sempre le proprietà `radius`, `height`, `size` della `Shape3D`, mai `scale` sul nodo, così non vengono mai emessi warning/errori dal motore fisico).
- **`HabitatStation` (`HullBody: StaticBody3D`):**
  - Mantiene `PadBody` (`CylinderShape3D` raggio `10.0`, altezza `1.0` a `(0, -0.5, 0)`).
  - Crea `HullBody` (`StaticBody3D`) con helper `_add_hull_shape(shape: Shape3D, pos: Vector3, rot: Vector3 = Vector3.ZERO)`:
    - Blocco serbatoi laterale (comune): `BoxShape3D(Vector3(2.2, 3.6, 8.4))` a `Vector3(PAD_RADIUS + 2.2, 1.0, 0.0)`.
    - `"frontier_aerostat"`: involucro `CapsuleShape3D(r=13.0, h=52.0)` a `(-24, 26, 0)` ruotato `z = PI*0.5`; gondola `BoxShape3D(Vector3(18, 5, 8))` a `(-22, 2, 0)`; 2 gondole motori `CylinderShape3D(r=1.6, h=4.5)` a `(-18, 16, ±17.5)` ruotate `z = PI*0.5`.
    - `"bio_trawler"`: 4 vesciche `SphereShape3D` a `(-22, 22, 0)` `r=15.0`, `(-36, 18, 14)` `r=10.5`, `(-34, 20, -15)` `r=11.5`, `(-8, 24, -10)` `r=8.0`; nucleo `CapsuleShape3D(r=5.8, h=20.0)` a `(-22, 4, 0)` ruotato `z = PI*0.5`.
    - `"colony_relay"`: mozzo+cupola `CylinderShape3D(r=7.5, h=11.0)` a `(-26, 10.5, 0)`; pallone superiore `SphereShape3D(r=9.5)` a `(-26, 20.5, 0)`; anello esterno composto da 8 `BoxShape3D(Vector3(3.4, 2.4, 13.5))` disposti a `(-26 + cos(a)*17.5, 10.0, sin(a)*17.5)` con `rot = Vector3(0, -a, 0)`.
    - `"colony_aerostat"`: involucro `CapsuleShape3D(r=18.0, h=74.0)` a `(-34, 30, 0)` ruotato `z = PI*0.5`; torre ponti `CylinderShape3D(r=14.5, h=10.5)` a `(-34, 4.5, 0)`; 2 gondole poppa `CylinderShape3D(r=2.0, h=6.5)` a `(2, 24, ±10)` ruotate `z = PI*0.5`.
  - Nessuna shape di `HullBody` deve invadere il cilindro di decollo/atterraggio sopra il pad (`x^2 + z^2 <= 10.5^2` per `y in [-0.5, 11.0]`).
- **`FloatingOrganism` (`HullBody: StaticBody3D`):**
  - Mantiene `CrownBody` (`CylinderShape3D` piatto alla sommità `crown_top_y - 0.5`).
  - Crea `HullBody` (`StaticBody3D`) con forme tutte strettamente sotto `crown_top_y - CROWN_BODY_THICKNESS`:
    - fascia centrale cupola: `CylinderShape3D` con `radius = radius_m * 0.90`, `height = maxf(crown_top_y * 1.05, 0.8)`, posizionata in modo che `pos.y + height * 0.5 <= crown_top_y - CROWN_BODY_THICKNESS - 0.05`;
    - pancia inferiore cupola: `CylinderShape3D` con `radius = radius_m * 0.62`, `height = maxf(crown_top_y * 0.70, 0.6)` a `Vector3(0.0, -crown_top_y * 0.60, 0.0)`;
    - se `organism_kind == KIND_TRAWLER`: `SphereShape3D(radius = radius_m * 0.36)` per ciascuna sacca laterale (`lobes = 3 if radius_m >= 13.0 else 2`, `Vector3(cos(a) * radius_m * 0.92, -crown_top_y * 0.35, sin(a) * radius_m * 0.92)`).

### 3. Danno d'Impatto, Rimbalzo & Audio (`suit_systems.gd`, `player_controller.gd`, `procedural_audio.gd`, `hud_controller.gd`, `main.gd`)
- **`SuitSystems`:**
  - `enum Status { ALIVE, OVERHEAT, HYPOXIA, IMPACT }` (`status_name(Status.IMPACT)` -> `"IMPACT"`).
  - Costanti: `IMPACT_SAFE_SPEED_MS = 6.0`, `IMPACT_LETHAL_SPEED_MS = 38.0`, `IMPACT_WEAR_MIN = 8.0`, `IMPACT_WEAR_MAX = 55.0`, `IMPACT_O2_LOSS_MIN = 3.0`, `IMPACT_O2_LOSS_MAX = 22.0`, `IMPACT_ENERGY_LOSS_MIN = 2.0`, `IMPACT_ENERGY_LOSS_MAX = 15.0`.
  - `func apply_impact(effective_speed_ms: float) -> Dictionary`:
    - sotto `IMPACT_SAFE_SPEED_MS` (o `NaN` o non `ALIVE`): `{"damaged": false, "severity": 0.0, "lethal": false}`;
    - `>= IMPACT_LETHAL_SPEED_MS`: `acid_wear = 100.0`, `status = Status.IMPACT`, ritorna `{"damaged": true, "severity": 1.0, "lethal": true}`;
    - fascia intermedia: `sev = clampf((effective_speed_ms - 6.0) / 32.0, 0.0, 1.0)`, applica aumento `acid_wear` e cali `oxygen`/`energy` con `lerpf`; se `oxygen <= 0.0` imposta `Status.HYPOXIA`, altrimenti se `acid_wear >= 100.0 and sev >= 0.65` imposta `Status.IMPACT`.
- **`PlayerController`:**
  - `signal collided(impact_speed: float, severity: float, obstacle_name: String)`
  - Costanti: `IMPACT_COOLDOWN_S = 0.45`, `RESTITUTION_RIGID = 0.35`, `RESTITUTION_BIO = 0.52`, `TANGENT_RETENTION = 0.72`, `IMPACT_MIN_PUSH_MS = 3.5`, `IMPACT_BIO_MULT = 0.65`.
  - `static func compute_collision_rebound(pilot_vel: Vector3, obstacle_vel: Vector3, normal: Vector3, is_biological: bool) -> Dictionary`: ritorna `{"velocity": Vector3, "closing_speed": float, "effective_speed": float}` (con `effective_speed = closing_speed * (IMPACT_BIO_MULT if is_biological else 1.0)` e spinta normale minima `IMPACT_MIN_PUSH_MS`).
  - In `_process_flying(delta, alt)`:
    1. salva `pre_slide_vel := velocity`, esegue `move_and_slide()`;
    2. verifica **prima** l'attracco su `pad_zone_station` usando `relative_approach_speed(pre_slide_vel, pad_zone_station) < DOCK_MAX_SPEED`: se attracca, esce subito senza applicare danni d'urto;
    3. altrimenti, se `get_slide_collision_count() > 0`, risolve l'ostacolo col maggiore `closing_speed`, applica il rimbalzo `velocity = rebound["velocity"]`, e se `_impact_cooldown <= 0.0` e `effective_speed >= IMPACT_SAFE_SPEED_MS` invoca `suit.apply_impact(effective_speed)`, imposta `_impact_cooldown = IMPACT_COOLDOWN_S`, emette `collided` e mostra un `hud_message` ambrato/rosso.
    4. In `launch()` imposta `_impact_cooldown = 0.25` per evitare falsi contatti in stacco dal pad.
- **`ProceduralAudio`:**
  - `const IMPACT_DURATION_S: float = 0.22`, `const IMPACT_MAX_AMP: float = 0.28`.
  - `func trigger_impact(severity: float) -> void` (ignora `NaN` o `<= 0`, clampa `[0.15, 1.0]`) e `func is_impact_active() -> bool`: sintetizza un transiente grave smorzato (`90 -> 42 Hz` + rumore passa-basso `<= 300 Hz`) in `synthesize_buffer()`, sempre entro `[-1, 1]`.
- **`HudController` & `Main`:**
  - `DEATH_TEXT["IMPACT"] = "IMPATTO STRUTTURALE\nCollisione violenta: cedimento della tuta pressurizzata."`
  - `Main._ready()` connette `player.collided` -> `audio.trigger_impact(severity)`.

---

## Criteri di Accettazione
1. **Quadranti Tuta Integrati (`CockpitDashboard`):**
   - `_draw_suit_bars` e `_draw_bar` sono rimossi; `CockpitDashboard` (`320×484 px`) usa `_draw_suit_gauges` per disegnare 4 quadranti ad arco (`ENERGIA`, `OSSIGENO`, `CALORE TUTA`, `USURA ACIDO`) + targa stato pallone.
   - I 4 quadranti non si sovrappongono tra loro né con la fascia superiore/centrale né con `BALLOON_PLAQUE_RECT`, restano interamente dentro `Rect2(0, 0, 320, 484)`, mostrano l'arco dorato dell'O₂ nel pallone quando attivo e cambiano colore alle soglie di allerta.
2. **Collider Strutturali 3D senza regressioni di atterraggio (`HabitatStation`, `FloatingOrganism`):**
   - Tutti e 4 gli habitat e tutti i `FloatingOrganism` istanziati in scena possiedono `HullBody` (`StaticBody3D`) con almeno una `CollisionShape3D` valida e **tutte** con `scale == Vector3.ONE` (zero warning fisici).
   - Lo spazio sopra i pad degli habitat e sopra le corone degli organismi resta libero: spawn, `launch()`, atterraggio morbido (`dock_at` / auto-dock) funzionano senza falsi impatti.
3. **Fisica d'Impatto, Danno Tuta, Morte `IMPACT` e Audio:**
   - `compute_collision_rebound` rimbalza lungo la normale, riduce la velocità effettiva del `35%` su ostacoli biologici e gestisce `NaN`/`INF`.
   - `SuitSystems.apply_impact`: `< 6 m/s` nessun danno; `20 m/s` aumenta `acid_wear` e riduce `oxygen`/`energy` restando `ALIVE`; `>= 38 m/s` porta `status` a `Status.IMPACT` (`status_name == "IMPACT"`), mostrato correttamente da `HudController.show_game_over`.
   - Simulando in scena Godot un volo contro `HullBody` di un habitat e contro `HullBody` di un `FloatingOrganism`, `move_and_slide()` rileva la collisione, rimbalza il pilota, applica il danno (o uccide il pilota ad alta velocità) ed emette `collided` attivando `ProceduralAudio.trigger_impact`.
4. **Suite QA completamente verdi:**
   - `pytest -v tests/python/test_godot_project.py` passa al 100% (0 falliti, 0 skip).
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` termina con exit code `0`, `0 falliti`, e zero `SCRIPT ERROR` / `Parse Error` / `ERROR:` / warning di scala fisica.
