# SPEC: Orientamento Verso l'Esterno allo Spawn/Attracco sulle Piattaforme (Zero Urti al Salto)

## Obiettivo
Risolvere il problema delle collisioni al decollo/salto dalle piattaforme degli habitat:
- In ogni `HabitatStation` (tutti e 4 gli stili: `frontier_aerostat`, `colony_aerostat`, `colony_relay`, `bio_trawler`), il corpo dell'habitat si trova sul lato **`-X` locale** (`x = -22..-34`, passerella/peduncolo a `x = -11..-15`), mentre la piattaforma d'atterraggio e' centrata a `(0, 0, 0)`.
- Finora `PlayerController.dock_at()` manteneva la rotta precedente del pilota (o `-Z` allo spawn): se il pilota atterrava puntando verso l'habitat (`-X`) o rinasceva dopo aver puntato `-X`, al salto (`launch()`) veniva lanciato a `22 m/s` dritto contro `HullBody` (`t ≈ 0.05 s`). Inoltre, il rack dei 3 serbatoi in rame era posizionato proprio sul bordo `+X` opposto all'habitat (`PAD_RADIUS + 2.2, 1.0, 0.0`).
- **Soluzione:**
  1. Definire in `HabitatStation` la direzione di decollo verso l'esterno `get_dock_forward() -> Vector3` (`+X` orizzontale della stazione, lato opposto allo scafo, verso il cielo aperto).
  2. Spostare i 3 serbatoi in rame (visuali e collider `HullBody`) dal bordo `+X` al fianco laterale `-Z` (`Vector3(0.0, 1.0, -(PAD_RADIUS + 2.2))`), lasciando l'intero settore `+X` davanti al pilota completamente sgombro al decollo anche in caso di leggera picchiata.
  3. In `PlayerController.dock_at(station, instant)`: se la stazione espone `get_dock_forward()` (tutti gli habitat, sia allo spawn iniziale sia al respawn sia dopo atterraggio in volo), orientare sempre il pilota lungo `get_dock_forward()` anziche' conservare una prua diretta verso l'habitat. Sugli organismi (`FloatingOrganism`), dove la corona e' gia' il punto piu' alto e priva di ostacoli in tutte le direzioni, mantenere l'orientamento orizzontale d'arrivo.

---

## File coinvolti

### File applicativi
- `godot_project/src/habitat_station.gd`
- `godot_project/src/player_controller.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. `HabitatStation` (`godot_project/src/habitat_station.gd`)
Aggiungere il metodo pubblico:
```gdscript
## Direzione orizzontale verso l'esterno rispetto allo scafo (-X): +X locale della piattaforma.
func get_dock_forward() -> Vector3:
	var out := global_transform.basis.x if is_inside_tree() else transform.basis.x
	out.y = 0.0
	return out.normalized() if out.length_squared() > 0.0001 else Vector3.RIGHT
```
Spostare il blocco serbatoi dal bordo `+X` al fianco `-Z` (mantenendo intatti conteggi materiali/collider e distanza fuori da `PAD_CLEAR_RADIUS = 10.5`):
- In `_build_hull()`:
  Sostituire `_add_hull_shape(_box_shape(Vector3(2.2, 3.6, 8.4)), Vector3(PAD_RADIUS + 2.2, 1.0, 0.0))` con:
  `_add_hull_shape(_box_shape(Vector3(8.4, 3.6, 2.2)), Vector3(0.0, 1.0, -(PAD_RADIUS + 2.2)))`
- In `_build_pad_details()`:
  Posizionare i 3 serbatoi cilindrici lungo `X` (`tx = -3.0 + k * 3.0`) a `Vector3(tx, 1.2, -(PAD_RADIUS + 2.2))` con tubi verso `Vector3(tx * 0.6, 0.15, -(PAD_RADIUS - 1.5))` e basamento `_box(Vector3(8.0, 2.6, 1.2))` a `Vector3(0.0, -0.4, -(PAD_RADIUS + 2.2))`.

### 2. `PlayerController` (`godot_project/src/player_controller.gd`)
In `dock_at(station: Node3D, instant: bool = false) -> void`:
- Calcolare `fwd` dando priorita' a `station.call("get_dock_forward")` se presente e valido:
  ```gdscript
  var fwd := -global_transform.basis.z
  if station.has_method("get_dock_forward"):
      var df: Variant = station.call("get_dock_forward")
      if df is Vector3 and (df as Vector3).is_finite():
          fwd = df
  fwd.y = 0.0
  if fwd.length_squared() < 0.0001:
      fwd = Vector3.FORWARD
  var dir := fwd.normalized()
  var dock_pos := station.get_dock_position()
  if is_inside_tree():
      global_position = dock_pos
      look_at(dock_pos + dir, Vector3.UP)
  else:
      transform = Transform3D(Basis.looking_at(dir, Vector3.UP), dock_pos)
  ```
- Nota: in `main.gd`, `player.call("dock_at", spawn, true)` e' chiamato prima di `chase_camera.call("set_target", player)` (che esegue `snap_to_target()`), e in `respawn()` `_on_player_respawned` chiama `chase_camera.call("snap_to_target")`, quindi la camera si allinea automaticamente dietro il pilota rivolto verso `+X` (l'esterno della piattaforma, con l'habitat alle spalle).

---

## Criteri di Accettazione

1. **`HabitatStation.get_dock_forward()`:**
   - Su tutte le stazioni in scena (`Habitats`), `get_dock_forward()` restituisce un vettore unitario orizzontale (`absf(y) < 1e-5`, lunghezza ~`1.0`) che punta sul lato opposto rispetto al centro dello scafo (prodotto scalare `< -0.5` rispetto al vettore verso lo scafo `-X`).
2. **Spawn, respawn e atterraggio sugli habitat:**
   - Allo spawn iniziale (`Relais D'Aquillon`), il pilota guarda verso l'esterno (`(-player.global_transform.basis.z).dot(spawn.get_dock_forward()) > 0.99`), cioe' `+X` (`Vector3.RIGHT`).
   - Anche se il pilota si posa su qualsiasi habitat volando verso lo scafo (`fwd = (-1, 0, 0)`), dopo `dock_at(st)` e dopo `respawn()`, il muso del pilota punta sempre verso `st.get_dock_forward()` (esterno).
3. **Zero collisioni al salto/decollo su tutte e 10 le piattaforme:**
   - Test in scena su **tutti i 10 habitat**: partendo da `dock_at(st, true)` e da un attracco in volo con prua entrante verso lo scafo (`-X`), eseguendo `launch()` e simulando `120` tick di volo (`2.0 s`, sia neutro sia con lieve beccheggio verso il basso), non si verifica alcun contatto (`get_slide_collision_count() == 0`, nessuna emissione di `collided`, `suit.status == ALIVE`).
   - Verifica `_pad_clearance_hits == 0` invariata e serbatoi spostati sul fianco `-Z` (`abs(pos.z) > PAD_RADIUS`).
4. **Suite verdi al 100%:**
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> zero fallimenti (incluso nuovo test dedicato `launch_outward_from_habitats_in_scene`).
   - `pytest -v tests/python/test_godot_project.py` -> zero fallimenti (inclusa verifica statica su `get_dock_forward`, serbatoi fuori dal corridoio `+X` e uso in `dock_at`).
