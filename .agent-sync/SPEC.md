# SPEC: Articolazione Naturale delle Ali da Uccello, Ritrazione con Pallone e Rimozione Spoiler Verticali

## Obiettivo
Migliorare anatomia e cinematica delle ali del pilota (*coureur des vents*) su quattro fronti richiesti dall'utente:

1. **Rimozione dei due spoiler verticali prima delle penne remiganti (`PlayerController`):**
   - Eliminare i due piccoli spoiler verticali in rame (`_box(Vector3(0.04, 0.42, 0.34))` con `_copper_mat()`) all'estremita' delle due ali (`Primaries`), lasciando pulite le 5 penne remiganti a ventaglio (`Feather_0..4`) e il marker `WingTipLeft`/`WingTipRight`.
2. **Ritrazione automatica con il pallone d'emergenza (`PlayerController`):**
   - Quando il pallone si apre (`balloon_active == true`), le ali si ritraggono automaticamente in chiusura completa lungo i fianchi/schiena in sincronia con l'apertura del pallone.
   - Quando il pallone si chiude (`balloon_active == false`), le ali si riaprono automaticamente verso l'assetto di volo dettato dal pitch corrente.
   - Disabilitare `_wing_collider` anche quando `balloon_active == true` (oltre che fuori da `FLYING`), cosi' le ali retratte non generano urti fantasma larghi `5.4 m`; aggiornare `_sync_wing_collider()` in `_toggle_balloon()`.
3. **Chiusura graduale legata al beccheggio (`pitch_deg`):**
   - Curva deterministica e continua `PlayerController.pitch_wing_closure(pitch_deg: float) -> float` in `[0.0, 1.0]`:
     - **`pitch_deg < 0.0` (muso verso il basso, da `0°` a `-90°`):** le ali si chiudono gradualmente verso dietro al crescere della picchiata (ramp lineare-smooth da `0.0` a `0°` fino a `1.0` a `WING_PITCH_DIVE_FULL_DEG = -75.0` e oltre fino a `-90°`). Risalendo verso `0°` e fino a `+45°`, le ali si riaprono gradualmente tornando completamente aperte.
     - **`0.0 <= pitch_deg <= 45.0`:** le ali restano aperte (`closure = 0.0`).
     - **`pitch_deg > 45.0` (oltre `45°` verso la verticale `+90°`):** avvicinandosi alla verticale con il pilota rivolto verso l'alto, le ali si chiudono gradualmente (ramp continua da `0.0` a `45°` fino a `1.0` a `WING_PITCH_CLIMB_FULL_DEG = 85.0` fino a `90°`); scendendo di nuovo sotto i `45°` verso `0°`, si riaprono gradualmente.
4. **Flessione naturale a 3 porzioni sulle giunzioni, come un uccello (`PlayerController`):**
   - Sostituire la vecchia piega piatta "a fisarmonica" (`seg.rotation = Vector3(0, -side*angle, 0)` + `Vector2`) con una **catena cinematica 3D completa** sui tre segmenti (`WingSegment_0` spalla/omero, `WingSegment_1` gomito/avambraccio, `WingSegment_2` polso/mano) + `Primaries`:
     - Ogni giunzione modula **freccia (`sy`)**, **arco/diedro verticale (`sz`)** e **torsione/inclinazione della corda (`sx`)**, concatenando ogni segmento sul vero vettore 3D dell'estremita' precedente (`pos += seg.basis * Vector3(side * span * 0.95, 0.0, 0.0)`) cosi' le tre porzioni restano sempre perfettamente congiunte senza stacchi in 3D.
     - **Aperto (`0°..45°`):** arco naturale da gabbiano/rapace (`WING_OPEN_SWEEPS = [0.12, 0.26, 0.42]`, `WING_OPEN_ARCH = [0.14, 0.02, -0.07]`) + lieve onda elastica progressiva sulle 3 giunzioni dovuta a carico aerodinamico/turbolenza e svergolamento differenziale corretto in rollio/diedro.
     - **Chiusura in picchiata o cabrata ripida (`pitch_closure -> 1`):** tutte e tre le porzioni si chiudono **gradualmente e monotonicamente verso dietro** in assetto a falco in picchiata (`WING_DIVE_SWEEPS = [1.10, 1.32, 1.48]`, `WING_DIVE_ARCH = [0.24, -0.08, -0.22]`, `WING_DIVE_TWIST = [0.12, -0.06, -0.14]`), senza mai invertire in avanti la sezione centrale.
     - **Ritrazione completa / sosta sul pad (`fold -> 1`, da pallone aperto o `STANDING`/`LANDING`):** piega anatomica compatta in 3D con gomito sollevato dorsalmente e ruotato lungo il fianco (`WING_FOLD_SWEEPS = [1.45, -1.32, 1.38]`, `WING_FOLD_ARCH = [0.20, 0.44, -0.32]`, `WING_FOLD_TWIST = [0.35, 0.55, -0.20]`) per non intersecare il motore flatpack ne' il pavimento del pad in posizione eretta.
     - **`Primaries`:** si allinea alla direzione 3D dell'ultima porzione (usando delta di freccia `sy_2 - WING_OPEN_SWEEPS[2]` piu' arco `sz_2 * 0.7` e torsione `sx_2 * 0.7`), evitando scatti o gradini tra `WingSegment_2` e le remiganti.

---

## File coinvolti

### File applicativi
- `godot_project/src/player_controller.gd` (unico file applicativo modificato; `pilot_animator.gd` e `flight_effects.gd` restano invariati a meno che servano helper compatibili).

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. Rimozione spoiler verticali (`godot_project/src/player_controller.gd`)
In `_build_wing(side: float)`:
- Rimuovere la chiamata `_add_mesh(tip, _box(Vector3(0.04, 0.42, 0.34)), _copper_mat(), Vector3(0.0, 0.18, 0.15))` e il riferimento al winglet nel commento.
- Verificare che `Primaries` contenga solo `Feather_0`..`Feather_4` e `WingTipLeft`/`WingTipRight`.

### 2. Costanti e helper pubblici statici su `PlayerController`
```gdscript
const WING_OPEN_SWEEPS: Array = [0.12, 0.26, 0.42]
const WING_OPEN_ARCH: Array = [0.14, 0.02, -0.07]
const WING_OPEN_TWIST: Array = [0.04, 0.0, -0.04]

const WING_DIVE_SWEEPS: Array = [1.10, 1.32, 1.48]
const WING_DIVE_ARCH: Array = [0.24, -0.08, -0.22]
const WING_DIVE_TWIST: Array = [0.12, -0.06, -0.14]

## Piega anatomica compatta (pallone aperto / pad): [1.45, ...] mantiene compatibile il check di seg_0 a 1.45 rad.
const WING_FOLD_SWEEPS: Array = [1.45, -1.32, 1.38]
const WING_FOLD_ARCH: Array = [0.20, 0.44, -0.32]
const WING_FOLD_TWIST: Array = [0.35, 0.55, -0.20]

const WING_PITCH_DIVE_FULL_DEG: float = -75.0
const WING_PITCH_OPEN_HIGH_DEG: float = 45.0
const WING_PITCH_CLIMB_FULL_DEG: float = 85.0
const BALLOON_WING_RETRACT_RATE: float = 2.2
const PITCH_WING_CLOSURE_RATE: float = 5.0
```
Aggiungere i campi di stato visivo su `PlayerController`:
```gdscript
var _balloon_retract: float = 0.0
var _pitch_wing_closure: float = 0.0
```
Resettarli a `0.0` in `respawn()` (e assicurare `_balloon_retract = 0.0` anche su `dock_at(..., instant=true)` / `_die()` dove opportuno, mentre su `dock_at` da volo il `LANDING` dell'animator porta comunque `fold -> 1.0`).

Funzione statica pura:
```gdscript
static func pitch_wing_closure(pitch_deg: float) -> float:
	if is_nan(pitch_deg) or is_inf(pitch_deg):
		return 0.0
	if pitch_deg < 0.0:
		var t := clampf(-pitch_deg / absf(WING_PITCH_DIVE_FULL_DEG), 0.0, 1.0)
		return lerpf(t, t * t * (3.0 - 2.0 * t), 0.45)
	if pitch_deg > WING_PITCH_OPEN_HIGH_DEG:
		var span := maxf(WING_PITCH_CLIMB_FULL_DEG - WING_PITCH_OPEN_HIGH_DEG, 1.0)
		var t := clampf((pitch_deg - WING_PITCH_OPEN_HIGH_DEG) / span, 0.0, 1.0)
		return lerpf(t, t * t * (3.0 - 2.0 * t), 0.5)
	return 0.0
```

Funzione statica pura per le pose dei 3 segmenti (facilmente testabile anche in unit test e replicabile in Python):
```gdscript
static func compute_wing_segment_rotations(side: float, fold: float, pitch_closure: float,
		speed_k: float = 0.0, flex_wave: float = 0.0) -> Array[Vector3]
```
Logica per ciascun indice `i` in `0..2`:
- `var c := clampf(pitch_closure, 0.0, 1.0)`
- `var f := clampf(fold, 0.0, 1.0)`
- Base aerodinamica in volo:
  - `sy_flight = lerpf(float(WING_OPEN_SWEEPS[i]), float(WING_DIVE_SWEEPS[i]), c) + 0.08 * clampf(speed_k, 0.0, 1.0) * (1.0 - c) * (0.4 + 0.3 * float(i))` (Nota: quando `speed_k == 0.0` e `c == 0.0`, `sy_flight` di `WingSegment_0` e' esattamente `0.12` -> preserva `_test_pilot_launch_and_landing`!).
  - `var wave_att := (1.0 - maxf(c, f))`
  - `var joint_wave := sin(flex_wave - float(i) * 0.45) * 0.05 * (0.5 + 0.5 * float(i)) * wave_att`
  - `sz_flight = lerpf(float(WING_OPEN_ARCH[i]), float(WING_DIVE_ARCH[i]), c) + joint_wave`
  - `sx_flight = lerpf(float(WING_OPEN_TWIST[i]), float(WING_DIVE_TWIST[i]), c)`
- Combinazione con `fold` (`f`, da pallone o pad):
  - `sy = lerpf(sy_flight, float(WING_FOLD_SWEEPS[i]), f)`
  - `sz = lerpf(sz_flight, float(WING_FOLD_ARCH[i]), f)`
  - `sx = lerpf(sx_flight, float(WING_FOLD_TWIST[i]), f)`
- Ritorna `Vector3(sx, -side * sy, side * sz)` per ogni segmento `i`.

Verifica segni in coordinate destrorse di Godot (`EULER_ORDER_YXZ`):
- `side = -1` (sinistra, `-X`) e `side = +1` (destra, `+X`):
  - `ry = -side * sy` con `sy > 0` piega **entrambe** le ali verso dietro (`+Z`).
  - `rz = +side * sz` con `sz > 0` solleva **entrambe** le ali verso l'alto (`+Y`).
- Nota correzione bug preesistente in `_update_visuals`:
  - Il vecchio codice usava `Vector3(-_roll_input * 0.18, -sweep, dihedral + flap)` / `Vector3(_roll_input * 0.18, sweep, -dihedral - flap)` sul nodo radice `WingLeft`/`WingRight`, che ruotava entrambe le ali in avanti e verso il basso (`-Z`, `-Y`) al crescere di velocità e diedro.
  - Con la nuova implementazione, la freccia progressiva sta nelle giunzioni (`compute_wing_segment_rotations`), mentre sulla radice `WingLeft`/`WingRight` restano solo il **rollio differenziale (`rx = side * _roll_input * 0.14`)** e il **diedro di radice corretto (`rz = side * root_dihedral`)**, entrambi attenuati da `(1.0 - maxf(effective_fold, _pitch_wing_closure * 0.7))`! (Cosi' `side * (+dihedral)` solleva simmetricamente entrambe le spalle!).

### 3. Aggiornamento `_update_visuals`, `_apply_pose`, `_apply_wing_pose` e `WingCollider`
- In `_toggle_balloon()`: dopo aver cambiato `balloon_active`, chiamare `_sync_wing_collider()`.
- In `_sync_wing_collider()`:
  `_wing_collider.disabled = (state != FlightState.FLYING) or balloon_active`.
- In `_update_visuals(delta)`:
  - `var flying := state == FlightState.FLYING`
  - Aggiornare `_balloon_retract = move_toward(_balloon_retract, 1.0 if (flying and balloon_active) else 0.0, delta * BALLOON_WING_RETRACT_RATE)` (e se `not flying`, `_balloon_retract = 0.0` cosi' a terra vale solo l'animator `LANDING`/`STANDING`).
  - Calcolare `var target_pitch_c := pitch_wing_closure(get_attitude_deg().x) if (flying and not balloon_active) else 0.0` e aggiornare `_pitch_wing_closure = move_toward(_pitch_wing_closure, target_pitch_c, delta * PITCH_WING_CLOSURE_RATE)` (se `not flying`, azzerare subito `_pitch_wing_closure = 0.0`).
  - Nota importante per test deterministici: se chiamato dopo `launch()` su suolo/orizzontale (`attitude.x ≈ 0`, `velocity ≈ 0`, `balloon_active == false`), `pitch_wing_closure == 0`, `_balloon_retract == 0`, `speed_k == 0`, quindi `WingSegment_0.rotation.y == 0.12`.
- In `_apply_pose(pose)`:
  - `var anim_fold := clampf(_finite(pose.get("wing_fold", 0.0)), 0.0, 1.0)`
  - `var effective_fold := maxf(anim_fold, _balloon_retract)`
  - Passare `effective_fold`, `flare`, `_pitch_wing_closure` (e velocità/tempo flessione) a `_apply_wing_pose(...)`.
- In `_apply_wing_pose`:
  - Accumulare `var pos := Vector3.ZERO` lungo i 3 segmenti:
    ```gdscript
    for i in range(spans.size()):
        var seg := wing.get_node_or_null("WingSegment_%d" % i) as Node3D
        if seg == null:
            continue
        seg.position = pos
        seg.rotation = seg_rots[i]
        pos += seg.basis * Vector3(side * float(spans[i]) * 0.95, 0.0, 0.0)
    ```
  - Allineare `Primaries` (`tip`):
    ```gdscript
    var tip := wing.get_node_or_null("Primaries") as Node3D
    if tip != null:
        tip.position = pos
        var last_seg := wing.get_node_or_null("WingSegment_2") as Node3D
        var tip_sy_delta := lerpf(lerpf(0.0, float(WING_DIVE_SWEEPS[2]) - float(WING_OPEN_SWEEPS[2]), _pitch_wing_closure),
            float(WING_FOLD_SWEEPS[2]) - float(WING_OPEN_SWEEPS[2]), effective_fold)
        var last_rot := seg_rots[seg_rots.size() - 1]
        tip.rotation = Vector3(last_rot.x * 0.7, -side * tip_sy_delta, last_rot.z * 0.7)
    ```
    Verifica: con `fold = 0` e `pitch = 0` (`_pitch_wing_closure = 0`), `tip_sy_delta = 0.0` (nessun gradino tra `WingSegment_2` e `Primaries`, e `WingLeft/Primaries/WingTipLeft` + `WingRight/Primaries/WingTipRight` continuano a guidare le scie!). In picchiata o chiusura ripida oltre `45°`, `Primaries` chiude ulteriormente di `(1.48 - 0.42) = 1.06 rad` allineando le penne dietro la scia.

---

## Criteri di Accettazione

1. **Rimozione spoiler verticali:**
   - Ne' `WingLeft/Primaries` ne' `WingRight/Primaries` contengono `BoxMesh` o spoiler verticali in rame: solo `Feather_0..4` (`PrismMesh`) e `WingTipLeft`/`WingTipRight`.
2. **Ritrazione automatica con il pallone + WingCollider coerente:**
   - Aprendo il pallone in volo (`balloon_active = true`), avanzando `_update_visuals`, `_balloon_retract` e il `fold` effettivo delle ali salgono automaticamente verso `1.0`, piegando i 3 segmenti e le primarie nella configurazione retratta; chiudendo il pallone (`balloon_active = false`), le ali si riaprono automaticamente verso `0.0` (o al valore richiesto dal pitch corrente).
   - Con `balloon_active == true`, `_wing_collider.disabled == true`; alla chiusura del pallone in volo, `_wing_collider.disabled == false`.
3. **Curva completa del pitch:**
   - `pitch_wing_closure(0.0) == 0.0` e `pitch_wing_closure(45.0) == 0.0` (e tutto `[0°, 45°]` resta aperto a `0.0`).
   - Per pitch negativi (`0° -> -90°`): monotona crescente verso `1.0` (`-30° > 0.25`, `-60° > 0.75`, `-75°..-90° == 1.0`), chiudendo le ali progressivamente verso dietro (`WingSegment_0..2` con `sz`/`sy` verso `+Z`, mai in avanti!), e riaprendo simmetricamente risalendo da `-90°` verso `0°` e fino a `+45°`.
   - Per pitch positivi oltre `45°` (`+45° -> +90°`): monotona crescente da `0.0` a `45°` fino a `1.0` avvicinandosi a `+90°` (`+65° ~ 0.5`, `+85°..+90° == 1.0`), riaprendo al ridiscendere sotto `45°` fino a `0°`.
   - Valori non finiti (`NaN`, `INF`, `-INF`) gestiti in sicurezza (`0.0`).
4. **Cinematica 3D naturale sulle 3 giunzioni:**
   - Verificato in scena (`test_runner.gd`) che in tutte le configurazioni (aperto, picchiata `-60°`, cabrata ripida `+80°`, pallone aperto):
     - La distanza 3D tra l'origine di `WingSegment_0..2` / `Primaries` e l'estremita' effettiva del segmento precedente (`seg_prev.position + seg_prev.basis * Vector3(side * span * 0.95, 0, 0)`) e' `< 0.001 m` (giunzioni sempre unite senza disconnessioni).
     - `WingLeft` e `WingRight` sono simmetriche su X, Y e Z.
     - Tutte e tre le porzioni mostrano flessione 3D differenziata (`rotation.z != 0` / `rotation.x != 0`, arco da uccello) anziche' restare un piano rigido `Vector2`.
5. **Suite verdi al 100%:**
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> zero fallimenti (aggiungendo unit + scene test dedicati in `test_runner.gd` per curva pitch, assenza spoiler verticali, articolazione 3D continua dei 3 segmenti, ritrazione/riapertura automatica con pallone e `WingCollider`).
   - `pytest -v tests/python/test_godot_project.py` -> zero fallimenti (aggiungendo verifiche Python su assenza spoiler in `Primaries`, `pitch_wing_closure` / `compute_wing_segment_rotations` e nuovi test headless).
