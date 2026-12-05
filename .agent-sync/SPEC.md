# SPEC: Nuovo POV in Prima Persona del Volo con Riflessi sul Visore dell'Elmetto

## Obiettivo
Implementare una visuale completa in **prima persona (`FIRST_PERSON`)** attivabile/disattivabile durante gioco e volo con **`V`** (azione `toggle_camera`, predefinito in `THIRD_PERSON`), completa di:

1. **Camera in Prima Persona (`ChaseCamera` + `PlayerController`):**
   - Modalita' `CameraMode.THIRD_PERSON` (`0`, default) e `CameraMode.FIRST_PERSON` (`1`), commutabili con **`V`** (`toggle_camera`).
   - In `FIRST_PERSON`, la camera si ancora al punto di vista del casco (`PlayerController.get_first_person_transform()`), ruotando solidalmente con l'assetto 3D reale del pilota (beccheggio completo fino a `±90°` senza blocchi da `Vector3.UP`, rollio completo durante le virate), piu' micro-scossa angolare proporzionale a turbolenza e urti (`_shake_strength + _impact_shake`), e FOV dinamico piu' ampio (`first_person_base_fov = 76.0`, `first_person_max_fov = 98.0`).
   - Passando in `FIRST_PERSON`, il nodo `_helmet_root` (`Helmet`) viene nascosto (`visible = false` tramite `PlayerController.set_first_person_view(true)`) per evitare ogni occlusione del guscio opaco davanti alla camera, lasciando collare/spallacci dietro al piano `near = 0.2`. Tornando in `THIRD_PERSON`, `_helmet_root` torna visibile e la camera effettua lo snap dietro al pilota.
   - Funziona in modo continuo in tutti gli stati (`DOCKED`/in piedi, `LAUNCHING`, `FLYING` e `LANDING`) perche' `Helmet` contro-ruota automaticamente con `PilotAnimator`.
2. **Riflessi e cornice ottica sul visore dell'elmetto (`VisorOverlay` + `visor_effects.gdshader`):**
   - Estendere `shaders/visor_effects.gdshader` (100% procedurale, senza `sampler2D`/`texture`) e `VisorOverlay` con il livello del **visore dell'elmetto in 1a persona** (`helmet_visor = 1.0` solo quando attivo `FIRST_PERSON`, `0.0` in 3a persona cosi' l'estetica e i test in 3a persona restano invariati):
     - Sottile **cornice perimetrale del casco** in ferro/ottone brunito ai margini estremi (`r > 0.94`), lasciando il centro dello schermo completamente nitido e sgombro per il volo.
     - **Velo Fresnel di vetro curvo** ai bordi.
     - **Riflessi speculari dinamici** (archi di luce solare dorata/avorio nella calotta superiore e riflesso caldo diffuso inferiore delle nubi venusiane) che scorrono fluidamente sul vetro al variare di beccheggio, rollio (`helmet_pitch_rad`, `helmet_roll_rad`) e intensita' luminosa in quota (`sun_glint`), combinandosi con vignetta termica, acido, ipossia e lampi/urti esistenti.
3. **Mappatura input e cablaggio HUD (`project.godot`, `main.gd`, `hud_controller.gd`):**
   - Aggiungere l'azione `toggle_camera` sul tasto **`V`** (`KEY_V = 86`) in `project.godot` e in `Main.DEFAULT_INPUTS`.
   - Collegare `chase_camera.mode_changed` in `HudController.setup()` a `visor_overlay.set_first_person_mode(...)` in modo automatico; aggiornare `HintLabel` includendo `V view` entro gli `884 px`.

---

## File coinvolti

### File applicativi
- `godot_project/project.godot`
- `godot_project/src/main.gd`
- `godot_project/src/player_controller.gd`
- `godot_project/src/chase_camera.gd`
- `godot_project/src/visor_overlay.gd`
- `godot_project/shaders/visor_effects.gdshader`
- `godot_project/src/hud_controller.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. Input `toggle_camera` (`godot_project/project.godot` + `godot_project/src/main.gd`)
- Aggiungere in `project.godot` (sezione `[input]`) l'azione `toggle_camera` associata a `physical_keycode = 86` (`KEY_V`).
- Aggiungere `"toggle_camera": [KEY_V]` in `Main.DEFAULT_INPUTS`.

### 2. Ancora OCCHI e visibilita' casco (`godot_project/src/player_controller.gd`)
Costante e stato su `PlayerController`:
```gdscript
const FIRST_PERSON_EYE_LOCAL: Vector3 = Vector3(0.0, 0.04, -0.22)
var is_first_person_active: bool = false
```
Metodi pubblici su `PlayerController`:
```gdscript
func get_first_person_transform() -> Transform3D:
	if _helmet_root != null and is_instance_valid(_helmet_root):
		var xform := _helmet_root.global_transform if _helmet_root.is_inside_tree() else _helmet_root.transform
		var origin := xform * FIRST_PERSON_EYE_LOCAL
		var basis := xform.basis.orthonormalized()
		if origin.is_finite() and basis.is_finite():
			return Transform3D(basis, origin)
	return global_transform if is_inside_tree() else transform


func set_first_person_view(enabled: bool) -> void:
	is_first_person_active = enabled
	if _helmet_root != null and is_instance_valid(_helmet_root):
		_helmet_root.visible = not enabled
```

### 3. `ChaseCamera` con commutazione POV (`godot_project/src/chase_camera.gd`)
Aggiungere:
```gdscript
enum CameraMode { THIRD_PERSON, FIRST_PERSON }
signal mode_changed(new_mode: int)

const FIRST_PERSON_SHAKE_ANGLE: float = 0.014

@export var first_person_base_fov: float = 76.0
@export var first_person_max_fov: float = 98.0

var camera_mode: int = CameraMode.THIRD_PERSON
```
Metodi pubblici:
```gdscript
func is_first_person() -> bool:
	return camera_mode == CameraMode.FIRST_PERSON

func set_camera_mode(mode: int) -> void:
	camera_mode = CameraMode.FIRST_PERSON if mode == CameraMode.FIRST_PERSON else CameraMode.THIRD_PERSON
	if target != null and is_instance_valid(target) and target.has_method("set_first_person_view"):
		target.call("set_first_person_view", is_first_person())
	if target != null and is_instance_valid(target):
		snap_to_target()
	mode_changed.emit(camera_mode)

func toggle_camera_mode() -> int:
	set_camera_mode(CameraMode.FIRST_PERSON if camera_mode == CameraMode.THIRD_PERSON else CameraMode.THIRD_PERSON)
	return camera_mode
```
Input e aggiornamento:
- `_unhandled_input(event)`: ignorare se in pausa (`is_inside_tree() and get_tree().paused`); se premuto non-echo `toggle_camera` (oppure `KEY_V` come fallback), chiamare `toggle_camera_mode()` e `if is_inside_tree(): get_viewport().set_input_as_handled()`.
- In `set_target(node)`: applicare `node.call("set_first_person_view", is_first_person())` se presente, quindi `snap_to_target()`.
- Helper puro statico per rotazione scossa in 1a persona:
  `static func first_person_basis(eye_basis: Basis, shake_amp: float, sx: float, sy: float) -> Basis`
  (compone `eye_basis.orthonormalized() * Basis(Vector3.UP, sx * shake_amp) * Basis(Vector3.RIGHT, sy * shake_amp)` ortonormalizzato, con protezione `not finite` -> fallback ortonormale).
- In `snap_to_target()` e `_process(delta)`:
  - Se `is_first_person()`:
    - Leggere `fp = target.call("get_first_person_transform")` (o fallback `target.global_transform`).
    - Posizione `global_position = fp.origin`.
    - In `_process(delta)`: applicare micro-scossa rotazionale con `FIRST_PERSON_SHAKE_ANGLE * (_shake_strength + _impact_shake)`. In `snap_to_target()`: `global_transform.basis = fp.basis.orthonormalized()`.
    - FOV target tra `first_person_base_fov` e `first_person_max_fov`.
  - Se `THIRD_PERSON`: comportamento classico di inseguimento invariato (`base_fov..max_fov`).

### 4. Visore dell'elmetto e riflessi (`visor_overlay.gd` + `visor_effects.gdshader`)
In `visor_effects.gdshader` (mantenendo intatti i 4 uniform esistenti e `time_s`, senza `sampler2D`/`texture`):
```glsl
uniform float helmet_visor : hint_range(0.0, 1.0) = 0.0;
uniform float helmet_pitch_rad = 0.0;
uniform float helmet_roll_rad = 0.0;
uniform float sun_glint : hint_range(0.0, 1.0) = 0.0;
```
Quando `helmet_visor > 0.001`:
- Calcolare distanza ellittica perimetrale `r_visor = length(p * vec2(0.92, 1.05))`.
- **Cornice perimetrale del casco + guarnizione/ottone:** solo sul bordo esterno (`smoothstep(0.94, 1.07, r_visor)` ferro scuro con tenue bordo d'ottone attorno a `exp(-pow((r_visor - 0.955) / 0.018, 2.0))`), lasciando `r_visor < 0.88` completamente libero dalla cornice!
- **Riflesso Fresnel vetro curvo:** alone traslucido chiaro ai margini (`smoothstep(0.45, 0.98, r_visor)`).
- **Riflessi dinamici sul visore in base ad assetto (`helmet_pitch_rad`, `helmet_roll_rad`, `sun_glint`):**
  - Ruotare le coordinate schermo con `-helmet_roll_rad` e spostare verticalmente con `-clamp(helmet_pitch_rad, -1.2, 1.2) * 0.28`:
    - Arco di riflesso superiore (luce del cielo / sole venusiano sulla cupola superiore curva del visore, modulato da `0.45 + 0.55 * sun_glint`, bianco-dorato tenue `alpha <= 0.22`).
    - Contro-riflesso secondario diffuso ambrato/ocra dalle nubi sottostanti (`alpha <= 0.14`) sul lato opposto curvo.
    - Micro-banda speculare diagonale leggera sul vetro ai lati (`abs` curva traslucida, mai opaca sul mirino centrale!).
  - Comporre sotto o insieme a `heat` / `acid` / `hypoxia` / `flash` tramite `over()`.

In `godot_project/src/visor_overlay.gd`:
- Non cambiare le chiavi ritornate da `compute_visor_state(data, time_s)`!
- Aggiungere helper puro:
  ```gdscript
  static func compute_sun_glint(pitch_deg: float, alt_km: float) -> float:
      var p := _num(pitch_deg, 0.0)
      var a := _num(alt_km, 52.0)
      var alt_k := clampf((a - 44.0) / 18.0, 0.2, 1.0)
      var look_k := clampf(0.45 + sin(deg_to_rad(clampf(p, -60.0, 75.0))) * 0.55, 0.15, 1.0)
      return clampf(alt_k * look_k, 0.0, 1.0)
  ```
- Campi e API:
  ```gdscript
  var first_person_mode: bool = false
  var helmet_pitch_rad: float = 0.0
  var helmet_roll_rad: float = 0.0
  var sun_glint: float = 0.5

  func set_first_person_mode(enabled: bool) -> void:
      first_person_mode = enabled
      _apply_state()
  ```
- In `update_from_telemetry(data, delta)`: aggiornare `helmet_pitch_rad`, `helmet_roll_rad` e `sun_glint = compute_sun_glint(...)` prima di `_apply_state()`.
- In `_apply_state()`: impostare `helmet_visor` (`1.0 if first_person_mode else 0.0`), `helmet_pitch_rad`, `helmet_roll_rad`, `sun_glint`; impostare `overlay_rect.visible = active` dove `active` include `first_person_mode` (cosi' in 3a persona con telemetria calma `overlay_rect.visible` rimane `false`, preservando `_test_visor_state()`).

### 5. `HudController` (`godot_project/src/hud_controller.gd`)
- In `setup()`: connettere `camera.mode_changed` a `_on_camera_mode_changed(mode: int)` e sincronizzare subito `_on_camera_mode_changed(int(camera.get("camera_mode")))` se disponibile; `_on_camera_mode_changed` invoca `visor_overlay.set_first_person_mode(mode == 1)`.
- In `_build()`: aggiornare `_hint_label.text` aggiungendo `V view` senza superare `884 px`:
  `"W/S pitch  A/D roll  1-0/\\ thrust (SHIFT 100%)  B balloon  SPACE/F dock/take off  V view  R respawn  TAB target  ESC pause\nBelow 44 km = overheating | Above ~64 km = rarefaction stall"`

---

## Criteri di Accettazione

1. **Commutazione `V` (`THIRD_PERSON <-> FIRST_PERSON`) e nessuna occlusione casco:**
   - Default all'avvio: `THIRD_PERSON` (`camera_mode == 0`), `Helmet.visible == true`, `visor_overlay.first_person_mode == false`.
   - Premendo `V` (`toggle_camera` o `KEY_V`): passa in `FIRST_PERSON` (`camera_mode == 1`), `Helmet.visible == false`, `visor_overlay.first_person_mode == true`, `overlay_rect.visible == true`, FOV target `76..98`. Ripremendo `V` torna in `THIRD_PERSON` ripristinando `Helmet.visible == true` e camera esterna dietro al pilota.
2. **Tracciamento continuo 1a persona su tutto l'arco di volo (incl. `±90°` e rollio):**
   - Posizione camera ancorata a `PlayerController.get_first_person_transform()` (in piedi sul pad a `~1.80 m` guardando `+X`, prono in volo davanti a `Helmet`).
   - A `pitch = ±90°` o rollio `±90°..180°`, `ChaseCamera.global_transform.basis` resta ortonormale, senza `NaN` ne' capovolgimenti/blocchi da gimbal lock, allineata con la vista del pilota.
   - `player.collided` applica comunque scossa angolare della camera e flash sul visore anche in 1a persona.
3. **Visore dell'elmetto e riflessi procedurali:**
   - `visor_effects.gdshader` resta 100% procedurale (`no sampler2D/texture`), conserva tutti gli uniform precedenti, aggiunge `helmet_visor`, `helmet_pitch_rad`, `helmet_roll_rad`, `sun_glint`.
   - `VisorOverlay.compute_visor_state()` mantiene invariate le 4 chiavi e la logica precedente; `compute_sun_glint()` e' deterministica, in `[0, 1]` e sicura su `NaN`/`INF`.
4. **Suite verdi al 100%:**
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> zero fallimenti (inclusi unit + scene test dedicati per 1a persona, commutazione `V`, assetti estremi `±90°`, occlusione casco e visore/riflessi).
   - `pytest -v tests/python/test_godot_project.py` -> zero fallimenti (inclusa azione `toggle_camera`, shader visore e replica `compute_sun_glint` / `first_person_basis`).
