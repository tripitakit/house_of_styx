# SPEC: Ottimizzazione FPS Senza Pop-in (Batching Statico, Cache Materiali, Distance Fade Luci, LOD Simulazione e Shader Nuvole)

## Diagnosi Misurata (Baseline Attuale)
Profilando `scenes/main.tscn` a runtime sono emersi 5 colli di bottiglia principali introdotti dall'espansione a `18` habitat e `75` organismi:
1. **`6.887 MeshInstance3D` (`2.142` in `Habitats`, `4.370` in `Ecosystem`) con `6.871` mesh uniche e `2.901 StandardMaterial3D` duplicati:** ogni chiamata a `_brass_mat()`, `_iron_mat()`, `_opaque_organic()`, ecc. istanzia un nuovo materiale -> zero state-sorting/batching e ~6.800 draw call/frame anche per dettagli lontani 5 km.
2. **`74 Light3D` (`18` su Habitat + `53` su Ecosistema + `2` Atmosfera) sempre attive senza `distance_fade`:** in Forward+ saturano il clustering luminoso soprattutto sui 4 strati nuvolosi alpha-blended (`5600x5600 m`).
3. **`280 CollisionObject3D` (`582` shape) con `force_update_transform()` chiamato su tutte le `93` entità ad ogni frame di `_process`**, anche a `4.000 m` dal giocatore.
4. **`93` loop `_process(delta)` pesanti in GDScript ad ogni frame:** tutti i `75` organismi aggiornano `scale` di `_sacs` (ricalcolo AABB nel `RenderingServer`), articolazioni dei tentacoli (`get_meta("bend")` per frame) e interrogano `weather.sample_flow(...)` su `13` celle meteo (`975` valutazioni/frame) anche quando sono lontanissimi.
5. **Fragment shader `venus_cloud_layer.gdshader`:** esegue `10` ottave di `fbm` per pixel su `4` piani `5600x5600 m` anche fuori da `fade_distance` dove `ALPHA == 0`.

*(Nota tecnica Blender vs Procedurale: un `.glb` di Blender migliora gli FPS solo perché unisce le parti statiche in 1 mesh multi-superficie per materiale con materiali condivisi. Con **Material Caching + Static Mesh Baking via `SurfaceTool`** alla fine di `_build()` otteniamo lo stesso identico abbattimento di draw call di un `.glb` statico senza introdurre asset binari vietati dal progetto e senza alcun pop-in visivo.)*

---

## Obiettivo
Abbattere drasticamente draw call, materiali duplicati, luci attive, costo `PhysicsServer3D`, carico CPU `_process` e overdraw shader **senza alcuna transizione brusca né apparizione improvvisa di modelli (zero pop-in)**:

1. **Condivisione globale dei materiali (`< 80` materiali totali invece di `2.901`)** in `HabitatStation` e `FloatingOrganism`.
2. **Static Mesh Baking (`SurfaceTool`) dei dettagli rigidi** a fine `_build()` in `HabitatStation` e dei micro-dettagli anonimi statici in `FloatingOrganism`, riducendo i `MeshInstance3D` totali della scena da **`6.887` a `<= 2.200`** (mantenendo invariata al 100% la resa visiva a ogni distanza e tutti i nodi nominati!).
3. **Distance Fade nativo e morbido su tutte le `OmniLight3D` di stazioni e organismi** (`distance_fade_enabled = true`) + **Visibility Range con dissolvenza graduale (`VISIBILITY_RANGE_FADE_SELF`)** solo sugli accessori filiformi (`Tentacle_*`, `TrawlNet_*`) oltre `1.400..1.700 m` nella foschia, mentre scafi, cupole e habitat restano visibili fino a `8.500 m`.
4. **LOD di prossimità per Fisica e Animazione CPU (`lod_target: Node3D`):**
   - `force_update_transform()` e `collision_layer` dei corpi statici attivi solo entro `PHYSICS_ACTIVE_RADIUS_M = 280.0` dal pilota (o se `lod_target == null`, per compatibilità 100% con i test unitari isolati!).
   - Posizione di deriva degli organismi aggiornata sempre in modo fluido, ma animazioni secondarie (`_sacs` scale, tentacoli, rotori) e query meteo `weather.sample_flow` rallentate a `15 Hz` tra `450..1100 m` e sospese oltre `1100 m` (e `_spinners` degli habitat sospesi oltre `900 m`).
5. **Ottimizzazione `venus_cloud_layer.gdshader`:** early-out quando `far_fade * close_fade <= 0.001` e `fbm_detail` a `3` ottave invece di `5` per il dettaglio ad alta frequenza.

---

## File coinvolti

### File applicativi
- `godot_project/src/habitat_station.gd`
- `godot_project/src/floating_organism.gd`
- `godot_project/src/main.gd`
- `godot_project/shaders/venus_cloud_layer.gdshader`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. `HabitatStation` (`godot_project/src/habitat_station.gd`)
- **Costanti LOD e Luci:**
  ```gdscript
  const PHYSICS_ACTIVE_RADIUS_M: float = 280.0
  const ANIM_ACTIVE_RADIUS_M: float = 900.0
  const LIGHT_FADE_BEGIN_M: float = 350.0
  const LIGHT_FADE_LENGTH_M: float = 200.0
  ```
- **Campi nuovi:**
  - `var lod_target: Node3D = null` (impostato da `main.gd` al pilota; se `null`, fisica e animazioni restano sempre attive).
  - `var baked_part_count: int = 0` e `var baked_metallic_part_count: int = 0`: contano quante `MeshInstance3D` (e quante con `metallic >= 0.6` / `>= 0.8`) componevano la stazione prima del baking statico, così i test di ricchezza geometrica steampunk restano verificabili con esattezza!
  - `var _physics_sleeping: bool = false`
- **Cache statica dei materiali (`static var _material_cache: Dictionary = {}`):**
  - `_mat(color, roughness, metallic)`, `_emissive(color, energy)`, `_translucent(color)`, `_brass_mat()`, `_copper_mat()`, `_iron_mat()`, `_glass_mat()` restituiscono istanze condivise dal dizionario `_material_cache` (chiave stringa deterministica sui parametri). **Eccezione:** `_beacon_material` in `_build_beacon()` usa `StandardMaterial3D` dedicato perché la sua `emission_energy_multiplier` viene modulata nel tempo.
- **Distance Fade su `_beacon_light`:**
  - In `_build_beacon()`:
    ```gdscript
    _beacon_light.distance_fade_enabled = true
    _beacon_light.distance_fade_begin = LIGHT_FADE_BEGIN_M
    _beacon_light.distance_fade_length = LIGHT_FADE_LENGTH_M
    ```
- **Static Mesh Baking (`_bake_static_meshes()`) chiamato alla fine di `_build()`:**
  - Raccoglie tutte le `MeshInstance3D` discendenti di `self` **tranne**:
    1. Quelle che hanno un antenato in `_spinners` (devono ruotare!);
    2. La sfera del faro che usa `_beacon_material`.
  - Salva prima `baked_part_count` (totale `MeshInstance3D` della stazione prima del bake, incluse quelle degli spinner) e `baked_metallic_part_count` (numero di mesh pre-bake con materiale `metallic >= 0.6`).
  - Raggruppa le `MeshInstance3D` statiche per istanza di `Material` (`mi.material_override`). Per ciascun gruppo con almeno 2 mesh, usa `SurfaceTool`:
    ```gdscript
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for mi in group:
        var rel_xform := global_or_local_transform_relative_to_self(mi)
        for s in range(mi.mesh.get_surface_count()):
            st.append_from(mi.mesh, s, rel_xform)
    var baked := st.commit()
    ```
    Crea un nodo `MeshInstance3D` figlio di `self` (`name = "BakedMesh_%d"`), assegna `mesh = baked` e `material_override = mat`, e rimuove (`free()`) le singole micro-mesh originali (lasciando intatti i nodi contenitore `PadDetails`, `DockArea`, `PadBody`, `HullBody`!).
    *(Attenzione alle trasformazioni relative prima dell'ingresso nell'albero: calcolare la trasformazione relativa risalendo i genitori da `mi` fino a `self` tramite `xf = p.transform * xf`, così funziona sia dentro che fuori dal `SceneTree`!)*
- **LOD in `_process(delta)` e `_sync_physics_bodies()`:**
  - Se `lod_target != null and is_instance_valid(lod_target)`:
    - Calcolare `dist_sq := _base_position.distance_squared_to(lod_target.global_position)`.
    - **Fisica:** `var near_phys := dist_sq <= PHYSICS_ACTIVE_RADIUS_M * PHYSICS_ACTIVE_RADIUS_M`. Se `near_phys`: se `_physics_sleeping`, riabilitare `collision_layer = 1` su `_pad_body` e `_hull_body` e mettere `_physics_sleeping = false`; eseguire `_sync_physics_bodies()`. Se `not near_phys`: se `not _physics_sleeping`, impostare `collision_layer = 0` su `_pad_body` e `_hull_body` e `_physics_sleeping = true`, saltando `force_update_transform()`!
    - **Animazione:** eseguire la rotazione di `_spinners` e la modulazione di `_beacon_light` solo se `dist_sq <= ANIM_ACTIVE_RADIUS_M * ANIM_ACTIVE_RADIUS_M`.
  - Se `lod_target == null`: comportamento invariato (tutto attivo, `collision_layer = 1`, `_sync_physics_bodies()` eseguito).

### 2. `FloatingOrganism` (`godot_project/src/floating_organism.gd`)
- **Costanti LOD, Luci e Dissolvenza Morbida:**
  ```gdscript
  const PHYSICS_ACTIVE_RADIUS_M: float = 280.0
  const ANIM_NEAR_RADIUS_M: float = 450.0
  const ANIM_FAR_RADIUS_M: float = 1100.0
  const ANIM_MID_INTERVAL_S: float = 0.066
  const LIGHT_FADE_BEGIN_M: float = 180.0
  const LIGHT_FADE_LENGTH_M: float = 120.0
  const DETAIL_FADE_END_M: float = 1500.0
  const DETAIL_FADE_MARGIN_M: float = 250.0
  ```
- **Cache statica dei materiali (`static var _material_cache: Dictionary = {}`):**
  - `_mat(...)`, `_emissive(...)`, `_opaque_organic(...)` riusano i `StandardMaterial3D` da `_material_cache`.
- **Sostituzione di `get_meta("bend")` nel loop `_process`:**
  - Aggiungere `var _knee_bends: Array[Vector2] = []` popolato in `_build_wild_floater()` insieme a `_tentacle_knees` (pur mantenendo `knee.set_meta("bend", bend)` per retrocompatibilità).
- **Distance Fade su tutte le `OmniLight3D` (`_beacon_light`, `gondola_light`, `dive_light`):**
  - `light.distance_fade_enabled = true`
  - `light.distance_fade_begin = LIGHT_FADE_BEGIN_M`
  - `light.distance_fade_length = LIGHT_FADE_LENGTH_M`
- **Dissolvenza graduale (`VISIBILITY_RANGE_FADE_SELF`) sui micro-dettagli filiformi:**
  - Sulle `MeshInstance3D` figlie dei pivot in `_tentacles` (`Tentacle_*`, `TrawlNet_*`, incluse `Knee` e `Cage`), impostare:
    ```gdscript
    mi.visibility_range_end = DETAIL_FADE_END_M
    mi.visibility_range_end_margin = DETAIL_FADE_MARGIN_M
    mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
    ```
    Così cavi e tentacoli sottili sfumano dolcemente nella nebbia tra `1250 m` e `1500 m` senza mai sparire di colpo, mentre `Dome`, scafi, camere e lobi restano visibili fino a `8500 m`!
- **Baking dei soli dettagli statici non nominati (`_bake_anonymous_static_details()`):**
  - A fine `_build()`, raccogliere i figli diretti di `self` (e di `Gondola` / `Bathysphere` che **non** iniziano con `"Porthole_"`) che sono `MeshInstance3D`, **non** sono in `_sacs`, **non** discendono da `_tentacles` o `_rotors`, e il cui nome inizia con `@` o `MeshInstance3D` (cioè le mesh anonime: anelli d'ottone, costolature, cavi, fasce scafo, puntoni, piastre, piloni faro!).
  - Fonderle per materiale con `SurfaceTool.append_from(...)` in nodi `BakedDetails_%d` figli di `self` con lo stesso `material_override`, liberando (`free()`) le micro-mesh anonime originali.
  - **Tutti i nodi nominati** (`Dome`, `BellSkirt`, `CoreSac`, `CrownMembrane`, `CrownRing`, `HullBulge_*`, `SideLobe_*`, `Gondola`, `Porthole_*`, `TailFin`, `CopperTank_*`, `ArmoredHull`, `Bathysphere`, `Chamber_*`, `SideFin_*`, `BrigHull`, `DeflectorSail`, `Outrigger_*`, `MarginLobe_*`, `GoldCrest_*`, `CrestSac_*`, `RimLantern_*`, `Tentacle_*`, `Knee`, `TrawlNet_*`, `Cage`, `Rotor_*`, `CrownBody`, `HullBody`, `DockArea`) **restano intatti al 100%!**
- **LOD di Simulazione e Fisica (`var lod_target: Node3D = null`):**
  - In `_update_motion(delta)` e `_process(delta)`:
    - Se `lod_target != null and is_instance_valid(lod_target)` e `not has_docked_pilot`:
      - Calcolare la distanza `dist_sq` dal `lod_target.global_position`.
      - **Oltre `ANIM_FAR_RADIUS_M` (`> 1100 m`):** in `_update_motion`, saltare `_weather.sample_flow(...)` facendo decadere dolcemente `_weather_offset = _weather_offset.lerp(Vector3.ZERO, clampf(delta * WEATHER_FOLLOW_RATE, 0.0, 1.0))` e aggiornare comunque `position` ogni frame (movimento 100% liscio nel cielo!). In `_process`, saltare animazioni di `_sacs`, `_tentacles`, `_tentacle_knees`, `_rotors`, `_beacon_light`.
      - **Fascia media (`450..1100 m`):** aggiornare `position` ogni frame, ma eseguire `sample_flow` e le animazioni di `_sacs`, `_tentacles`, `_tentacle_knees` solo ogni `ANIM_MID_INTERVAL_S` (`~15 Hz`, con accumulatore sfasato deterministicamente).
      - **Fisica (`_sync_physics_bodies()`):** entro `PHYSICS_ACTIVE_RADIUS_M` (`<= 280 m`, o `has_docked_pilot`): `collision_layer = 1` su `_crown_body` e `_hull_body` ed esegue `force_update_transform()`. Oltre `280 m`: imposta una sola volta `collision_layer = 0` e salta `force_update_transform()`!
    - Se `lod_target == null` o `has_docked_pilot`: tutto attivo ad ogni frame come prima!

### 3. `Main` (`godot_project/src/main.gd`)
- In `_spawn_habitats()` / `_ready()` (dopo aver referenziato `player`): impostare `station.set("lod_target", player)` su tutte le `stations` e `org.set("lod_target", player)` su tutti gli `organisms`.

### 4. `venus_cloud_layer.gdshader` (`godot_project/shaders/venus_cloud_layer.gdshader`)
- Aggiungere una funzione `fbm_detail(vec2 p)` a **3 ottave** (invece di 5) per `detail` nel `fragment()` (`fbm(vec2 p)` a 5 ottave resta invariata per `vertex()` e per la forma base `n`!).
- All'inizio di `fragment()`:
  ```glsl
  float dist = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
  float far_fade = 1.0 - smoothstep(fade_distance * 0.6, fade_distance, dist);
  float vertical = abs(CAMERA_POSITION_WORLD.y - world_pos.y);
  float close_fade = smoothstep(0.0, near_fade, vertical);
  if (far_fade * close_fade <= 0.001) {
      ALBEDO = cloud_color.rgb;
      ALPHA = 0.0;
  } else {
      // ... calcolo fbm(p), fbm_detail(...), slope_light, cloud_color.rgb * 1.22, ecc. invariati!
  }
  ```
  *(Importante: preservare esattamente le righe di contrasto verificate da `test_cloud_shader_contrast`: `slope_light = clamp(0.45 + slope * 2.8, 0.0, 1.0);`, `cloud_color.rgb * 1.22`, `0.65 + 0.7 * crest_factor`, nessuna `texture(` o `sampler2D`!)*

---

## Criteri di Accettazione

1. **Riduzione drastica di Draw Call e Materiali senza perdere ricchezza visiva:**
   - Nella scena `Main` istanziata:
     - Totale `MeshInstance3D` in scena **`<= 2200`** (rispetto alle `6.887` attuali: riduzione **>= 68%**!).
     - Totale istanze uniche di `Material` (`material_override`) in scena **`<= 85`** (rispetto alle `2.901` attuali: riduzione **>= 97%**!).
   - Ogni `HabitatStation` espone `baked_part_count >= 60` e `baked_metallic_part_count >= 20`, mentre dopo il bake ha **`<= 25` `MeshInstance3D`** figli/discendenti! (Aggiornare `_test_new_habitat_styles` e `_test_steampunk_habitats` per verificare sia la ricchezza pre-bake tramite `baked_part_count` / vertici della mesh fusa, sia il basso numero di draw call post-bake).
2. **Zero Pop-in e Luci Ottimizzate:**
   - Nessun habitat o corpo principale di organismo viene nascosto in lontananza (`Dome`, scafi e `BakedMesh_*` degli habitat hanno `visibility_range_end == 0.0`, quindi visibili fino a `far = 8500 m`).
   - Tutte le `OmniLight3D` di `HabitatStation` e `FloatingOrganism` hanno `distance_fade_enabled == true`.
   - Le mesh dei tentacoli/reti usano `VISIBILITY_RANGE_FADE_SELF` (`visibility_range_end == 1500.0`, `visibility_range_end_margin == 250.0`).
3. **LOD Fisica & CPU trasparente:**
   - Con `lod_target` lontano (`> 1100 m`), `_pad_body`/`_hull_body`/`_crown_body` hanno `collision_layer == 0` (niente costo PhysicsServer3D), la deriva `position` continua a muoversi fluidamente ad ogni frame, e riavvicinandosi entro `280 m` `collision_layer` torna subito `1` permettendo collisioni e attracco normali!
4. **Suite verdi al 100%:**
   - Aggiungere un test dedicato `_test_scene_performance_budget` in `godot_project/tests/test_runner.gd` e i corrispondenti test statici/contratto in `tests/python/test_godot_project.py`.
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> 0 fallimenti.
   - `pytest -v tests/python/test_godot_project.py` -> 0 fallimenti.
