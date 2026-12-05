# SPEC: Spazio Esplorabile Espanso, Nuovi Habitat d'Alta Quota Multi-Modello, Nuovi Trawlers di Altri Coureurs e Floater Sparsi

## Obiettivo
Ampliare in modo significativo la scala e la varietà del mondo esplorabile di Venere:

1. **Spazio esplorabile più grande:**
   - Raddoppiare quasi il corridoio di deriva dell'ecosistema in `EcosystemModel` da `[-1700, 1700]` (`3400 m`) a **`[-3200.0, 3200.0]`** (`CORRIDOR_SPAN_M = 6400.0`), estendendo anche la distribuzione Z nell'intervallo `[-2500, +2500] m`.
   - Ampliare l'orizzonte visivo di `AtmosphereVisuals` (`CLOUD_PLANE_SIZE = 5600.0`, `CLOUD_SNAP_STEP_M = 87.5`, `BILLOW_SPAN_M = 1800.0`, `BILLOW_CLUSTER_COUNT = 36`, `BILLOW_LOWER_COUNT = 22`), `ChaseCamera.far = 8500.0`, e la portata del radar `RadarMinimap.RADAR_RANGE_M = 1400.0`.
   - Aggiungere **4 nuove celle meteo** (`weather_cells` in JSON e `WeatherSystem.DEFAULT_CELLS`) nei quadranti esterni senza mai coprire il pad di alcun habitat.
2. **Molti nuovi habitat della colonia di alta quota con modelli 3D diversi:**
   - Aggiungere **3 nuovi stili architettonici** in `HabitatStation`:
     - **`colony_spire`** (Guglia Solare Stratosferica verticalizzata: involucro lenticolare + torre reticolare + 3 eliche rotanti + 4 grandi ali solari radiali),
     - **`colony_catamaran`** (Catamarano Aerostatico Twin-Hull: due scafi gemelli paralleli in z = `±17 m`, ponte/gondola centrale con oblò, traverse in ottone e doppie eliche),
     - **`colony_observatory`** (Osservatorio Geodetico Giroscopico: cupola vetrata con anelli giroscopici rotanti, grande telescopio in ottone e cisterne inferiori),
     tutti con `HullBody` rigorosamente fuori da `PAD_CLEAR_RADIUS = 10.5` sopra il pad.
   - Aggiungere in `venus_atmosphere.json` **8 nuovi habitat della colonia di alta quota** (`58.6 .. 62.6 km`), distanziati `>= 500 m` tra loro nei nuovi settori esterni (`18` habitat totali, `14` ad alta quota `>= 58 km`, preservando invariati gli ID/posizioni/stili dei `10` habitat esistenti).
3. **Nuovi trawlers di profondità di altri coureurs distanziati tra loro con modelli diversi:**
   - Aggiungere il campo `"variant"` ai gruppi di `EcosystemModel` e a `FloatingOrganism`.
   - Implementare in `FloatingOrganism` **4 modelli 3D opachi e ben riconoscibili di trawler**:
     - `"standard"` (modello storico verde-ardesia *D'Aquillon / Saint-Laurent* invariato),
     - `"bathyscaphe"` (draga-batiscafo corazzata blu-petrolio con batisfera inferiore vetrata/illuminata, doppie eliche laterali e gabbie pesanti),
     - `"siphonophore"` (convoglio bio-ingegnerizzato allungato multi-campana con 4 camere assiali e pinne membranose laterali opache),
     - `"dredge_brig"` (brigantino draga con vela-deflettore dorsale e grandi sacche-bilanciere outrigger distanziate su tralicci).
   - Aggiungere in `venus_atmosphere.json` **5 nuove mandrie di profondità di altri coureurs** (*Tremblay*, *Maréchal*, *Bouchard*, *Desrosiers*, *Vaillancourt*, quote `45.6 .. 47.0 km`, distanziate tra loro e dalle esistenti usando i nuovi modelli `"bathyscaphe"`, `"siphonophore"`, `"dredge_brig"` -> `10` mandrie / `31` trawlers totali).
4. **Altri floater sparsi (solitari e branchi) nel nuovo spazio:**
   - Aggiungere **8 nuovi `solo_floaters`** sparsi a quote e quadranti diversi (`15` solitari totali) e **2 nuovi `floater_flocks`** (`7` branchi / `29` membri totali), con variante visiva opzionale opaca (`"standard"`, `"crowned"`, `"lantern"`) compatibile con `CrownBody` / `HullBody`.
   - Totale organismi nel mondo espanso: **`75`** (`44 + 15 + 8 + 8`).

---

## File coinvolti

### File applicativi
- `godot_project/data/venus_atmosphere.json`
- `godot_project/src/ecosystem_model.gd`
- `godot_project/src/weather_system.gd`
- `godot_project/src/habitat_station.gd`
- `godot_project/src/floating_organism.gd`
- `godot_project/src/atmosphere_visuals.gd`
- `godot_project/src/chase_camera.gd`
- `godot_project/src/radar_minimap.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. Corridoio, Camera, Radar e Nuvole
- `EcosystemModel`:
  - `CORRIDOR_X_MIN = -3200.0`, `CORRIDOR_X_MAX = 3200.0`, `CORRIDOR_SPAN_M = 6400.0`.
- `ChaseCamera` (`godot_project/src/chase_camera.gd`): `far = 8500.0`.
- `RadarMinimap` (`godot_project/src/radar_minimap.gd`): `RADAR_RANGE_M = 1400.0`.
- `AtmosphereVisuals` (`godot_project/src/atmosphere_visuals.gd`):
  - `CLOUD_PLANE_SIZE = 5600.0`, `CLOUD_SNAP_STEP_M = 87.5`, `CLOUD_SUBDIVISIONS = 64` (`CLOUD_MESH_SIZE_M = 87.5 * 65`).
  - `BILLOW_SPAN_M = 1800.0`, `BILLOW_CLUSTER_COUNT = 36`, `BILLOW_LOWER_COUNT = 22`.

### 2. Nuovi Stili di `HabitatStation` (`godot_project/src/habitat_station.gd`)
In `_build()` ed `_build_hull()` supportare, oltre a `"bio_trawler"`, `"colony_relay"`, `"colony_aerostat"`, `"frontier_aerostat"`:

- **`"colony_spire"`:**
  - `beacon_color = Color(0.55, 0.95, 0.85)`.
  - Visual: guscio lenticolare avorio/ottone a `Vector3(-28.0, 34.0, 0.0)` scala `(24.0, 10.0, 24.0)`, alta torre reticolare in ferro/ottone (`x = -28.0`), 4 ali solari radiali blu-indaco, 3 eliche controrotanti (`_add_propeller`), passerella verso il pad (`x = -12.0`).
  - Collider `_build_hull()`:
    - `_cylinder_shape(14.0, 10.0)` a `Vector3(-28.0, 34.0, 0.0)` (calotta lenticolare, distanza minima da origine XZ >= `28 - 14 = 14 > 10.5`),
    - `_cylinder_shape(5.5, 28.0)` a `Vector3(-28.0, 15.0, 0.0)` (torre centrale),
    - `_box_shape(Vector3(10.0, 4.0, 10.0))` a `Vector3(-28.0, 2.0, 0.0)` (piattaforma/serbatoi alla base della torre).
- **`"colony_catamaran"`:**
  - `beacon_color = Color(1.0, 0.82, 0.45)`.
  - Visual: due scafi dirigibili paralleli in tela crema-perla (`z = -17.0` e `z = +17.0`, `Vector3(-30.0, 26.0, ±17.0)`, scala `(32.0, 11.0, 11.0)`), tre ponti-trave trasversali in ferro/ottone, gondola centrale sospesa a `Vector3(-28.0, 3.0, 0.0)` con `_add_portholes`, doppie eliche poppiere (`_add_propeller`), passerella verso il pad.
  - Collider `_build_hull()`:
    - Per `z in [-17.0, 17.0]`: `_capsule_shape(10.5, 62.0)` a `Vector3(-30.0, 26.0, z)` ruotato su Z (`r90`),
    - `_box_shape(Vector3(16.0, 5.0, 12.0))` a `Vector3(-28.0, 3.0, 0.0)` (gondola centrale; distanza da origine XZ `28 - 8 = 20 > 10.5`).
    - Nota sicurezza `PAD_CLEAR_RADIUS`: le due capsule a `y = 26, r = 10.5` arrivano min a `y = 15.5` (quindi sempre sopra `y = 11.0`), e la gondola e' a `x <= -20.0`!
- **`"colony_observatory"`:**
  - `beacon_color = Color(0.75, 0.72, 1.0)`.
  - Visual: cupola geodetica superiore vetrata e dorata a `Vector3(-30.0, 24.0, 0.0)` (`radius = 12.0`), corpo cilindrico in ferro/ottone (`y = 9.0`), due grandi anelli giroscopici rotanti concentrici (`_add_spinner` + torus d'ottone), grande telescopio tubolare in ottone inclinato, passerella e cisterne inferiori in rame.
  - Collider `_build_hull()`:
    - `_sphere_shape(12.5)` a `Vector3(-30.0, 24.0, 0.0)`,
    - `_cylinder_shape(7.5, 16.0)` a `Vector3(-30.0, 9.0, 0.0)` (distanza minima da `(0,0)` in XZ = `30 - 12.5 = 17.5 > 10.5`).

### 3. Varianti di `EcosystemModel` e Nuovi Modelli di Trawlers / Floaters (`ecosystem_model.gd`, `floating_organism.gd`)
In `EcosystemModel._make(...)`:
- Aggiungere `"variant": str(src.get("variant", "standard"))` (usabile per gruppi trawler, solo floaters e branchi).
In `FloatingOrganism`:
- Nuovo campo `var variant: String = "standard"` letto in `configure()` con `variant = str(spec.get("variant", "standard"))`.
- In `_build_trawler()`:
  - Disporre in base a `variant`:
    - `"bathyscaphe"` -> `_build_trawler_bathyscaphe()`
    - `"siphonophore"` -> `_build_trawler_siphonophore()`
    - `"dredge_brig"` -> `_build_trawler_dredge_brig()`
    - `"standard"` (o default) -> `_build_trawler_standard()` (mantiene integralmente le attuali mesh verde-ardesia, lobi, gondola, cisterne rame, tailfin e gabbie per retrocompatibilità!).
  - Costanti colore dedicate (rigorosamente **opache**, `_opaque_organic`, zero `TRANSPARENCY_ALPHA`):
    - `TRAWLER_BATHY_SKIN = Color(0.16, 0.27, 0.34)` (blu-ardesia corazzato da abisso)
    - `TRAWLER_SIPHON_SKIN = Color(0.32, 0.36, 0.20)` / sacche `Color(0.58, 0.44, 0.22)` (bio-convoglio ocra-bronzo)
    - `TRAWLER_BRIG_SKIN = Color(0.20, 0.32, 0.26)` (brigantino verde abissale con vela-deflettore d'ottone)
  - Tutti i modelli costruiscono sempre `_add_dome(...)` centrato a `y = 0 .. crown_top_y` + `CrownRing` + faro e reti in `_tentacles` + eventuale rotore se animato, così `CrownBody`, `DockArea` e `_build_hull()` restano coerenti al 100%!
  - Per `_build_hull()` in `FloatingOrganism`: per `"dredge_brig"` o `"siphonophore"` usare comunque primitive rigorosamente sotto `top_limit := crown_top_y - CROWN_BODY_THICKNESS - 0.05` (mantenendo `test_organism_hull_below_crown_replica` sempre valido!).
- In `_build_wild_floater()`:
  - Mantiene tutto il nucleo esistente (`Dome`, `BellSkirt`, `MarginLobe_*`, `CoreSac`, `CrownMembrane`, `Tentacle_*` con `Knee`) e aggiunge dettagli opachi opzionali se `variant == "crowned"` (creste radiali dorate in rilievo + seconda corona di sacche) o `variant == "lantern"` (sfere bioluminescenti extra lungo il bordo + nucleo costolato), preservando `CrownBody` e tutti i nomi nodi attesi dai test.

### 4. Nuovi Dati in `godot_project/data/venus_atmosphere.json` (e `DEFAULT_CELLS` in `weather_system.gd`)
1. **8 nuovi `habitats`** (tutti di alta quota `>= 58.6 km`, ben distanziati tra loro >= 500 m e da tutti i 10 esistenti):
   - `fleche_val_dor` (`"Fleche Val-d'Or"`, `alt_km: 58.6`, `pos_xz: [2150.0, -720.0]`, `style: "colony_spire"`)
   - `catamaran_lac_st_jean` (`"Catamaran Lac-Saint-Jean"`, `alt_km: 60.2`, `pos_xz: [-2250.0, -580.0]`, `style: "colony_catamaran"`)
   - `observatoire_charlevoix` (`"Observatoire Charlevoix"`, `alt_km: 62.4`, `pos_xz: [1650.0, -1850.0]`, `style: "colony_observatory"`)
   - `aiguille_saguenay` (`"Aiguille du Saguenay"`, `alt_km: 59.8`, `pos_xz: [-1550.0, -2100.0]`, `style: "colony_spire"`)
   - `catamaran_rimouski` (`"Catamaran Rimouski"`, `alt_km: 61.0`, `pos_xz: [2480.0, 1280.0]`, `style: "colony_catamaran"`)
   - `observatoire_tadoussac` (`"Observatoire Tadoussac"`, `alt_km: 62.6`, `pos_xz: [-1880.0, 1620.0]`, `style: "colony_observatory"`)
   - `tour_magog` (`"Tour de Magog"`, `alt_km: 58.9`, `pos_xz: [640.0, 1980.0]`, `style: "colony_spire"`)
   - `catamaran_ungava` (`"Catamaran Ungava"`, `alt_km: 61.8`, `pos_xz: [-2680.0, 320.0]`, `style: "colony_catamaran"`)
2. **5 nuovi `trawler_groups` di altri coureurs** (profondità `45.6 .. 47.0 km`, distanziati > 700 m tra loro):
   - `herd_tremblay_abysse` (`"Tremblay Abyssal Rig"`, `alt_km: 45.6`, `center_xz: [-1480.0, -1420.0]`, `variant: "dredge_brig"`, 3 membri)
   - `herd_marechal_fosse` (`"Marechal Bathyscaphe Fleet"`, `alt_km: 46.2`, `center_xz: [1820.0, 1460.0]`, `variant: "bathyscaphe"`, 3 membri)
   - `herd_bouchard_derive` (`"Bouchard Siphonophore Convoy"`, `alt_km: 47.0`, `center_xz: [-2360.0, 1340.0]`, `variant: "siphonophore"`, 3 membri)
   - `herd_desrosiers_soufre` (`"Desrosiers Sulphur Dredgers"`, `alt_km: 45.8`, `center_xz: [2320.0, -1380.0]`, `variant: "dredge_brig"`, 3 membri)
   - `herd_vaillancourt_styx` (`"Vaillancourt Deep Watch"`, `alt_km: 46.8`, `center_xz: [480.0, -2180.0]`, `variant: "bathyscaphe"`, 3 membri)
3. **8 nuovi `solo_floaters` + 2 nuovi `floater_flocks`** nei settori esterni (`alt_km` 49.6 .. 61.2 km, tutti i centri nel corridoio `[-3200, 3200)` e Z in `[-2500, 2500]`).
4. **4 nuove `weather_cells`** (sia in `venus_atmosphere.json` sia in `WeatherSystem.DEFAULT_CELLS`, verificando che NESSUNA cella copra il pad di alcun habitat entro `radius_m + 20 m`):
   - `colonne_thermique_extreme_est` (`updraft`, `[2040.0, -1120.0]`, `alt_km: 54.0`, `radius_m: 240.0`, `height_km: 8.0`, `vertical_ms: 11.5`, `swirl_ms: 2.0`, `lightning_rate: 0.0`)
   - `colonne_thermique_extreme_ouest` (`updraft`, `[-2060.0, -960.0]`, `alt_km: 55.0`, `radius_m: 240.0`, `height_km: 8.0`, `vertical_ms: 11.5`, `swirl_ms: 2.0`, `lightning_rate: 0.0`)
   - `maelstrom_sud_est` (`storm_vortex`, `[1260.0, 1780.0]`, `alt_km: 46.5`, `radius_m: 180.0`, `height_km: 6.0`, `vertical_ms: 6.5`, `swirl_ms: 14.0`, `lightning_rate: 0.40`)
   - `abime_sud_ouest` (`downdraft`, `[-1860.0, 1120.0]`, `alt_km: 49.0`, `radius_m: 220.0`, `height_km: 5.0`, `vertical_ms: -10.0`, `swirl_ms: 4.0`, `lightning_rate: 0.12`)
   - Nota verifica geometrica sui nuovi habitat: tutti gli 8 nuovi habitat stanno a `alt_km >= 58.6 km`, quindi oltre `>= 58.0 km` (sopra `alt_km + height_km/2 = 59.0` per `colonne_thermique_extreme_ouest` ma distante in XZ da `-2250, -580` / `-1550, -2100`, > `420 m` comunque!). Verificare comunque nel test automatico `test_weather_cells_do_not_swallow_habitat_pads`!

---

## Criteri di Accettazione

1. **Spazio espanso e visuali coerenti:**
   - `EcosystemModel.CORRIDOR_X_MIN == -3200.0`, `CORRIDOR_X_MAX == 3200.0`, `CORRIDOR_SPAN_M == 6400.0`.
   - `ChaseCamera.far >= 8500.0`, `RadarMinimap.RADAR_RANGE_M == 1400.0`, `AtmosphereVisuals.CLOUD_PLANE_SIZE == 5600.0`, `BILLOW_SPAN_M == 1800.0`.
   - Tutti i `75` organismi ricadono dentro `[-3200.0, 3200.0)`.
2. **Molti habitat della colonia di alta quota con modelli diversi:**
   - `18` habitat in totale (`14` ad alta quota `>= 58 km`, max `62.8 km`), i 4 storici invariati.
   - `HabitatStation` costruisce tutti i `7` stili (`frontier_aerostat`, `bio_trawler`, `colony_relay`, `colony_aerostat`, `colony_spire`, `colony_catamaran`, `colony_observatory`), ciascuno con geometria distinta, `DockArea` libera (`PAD_CLEAR_RADIUS = 10.5` non invaso da `HullBody`) e materiali metallici/steempunk.
3. **Nuovi trawlers di profondità e altri floater sparsi:**
   - `10` gruppi di trawler (`31` unità), `7` branchi (`29` unità) e `15` wild floaters solitari = `75` organismi totali, con separazione spaziale netta tra gruppi nuovi e tra habitat.
   - `FloatingOrganism` costruisce i 4 modelli distinti di trawler (`standard`, `bathyscaphe`, `siphonophore`, `dredge_brig`) tutti rigorosamente opachi (`TRANSPARENCY_ALPHA` assente) e con `HullBody` sotto `CrownBody`.
4. **Suite verdi al 100%:**
   - Aggiornare i conteggi/contratti nei test esistenti e aggiungere i test per i nuovi stili `HabitatStation` (inclusa verifica `PAD_CLEAR_RADIUS`), le nuove varianti di trawler/floater, e i nuovi dati in `godot_project/tests/test_runner.gd` e `tests/python/test_godot_project.py`.
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> 0 fallimenti.
   - `pytest -v tests/python/test_godot_project.py` -> 0 fallimenti.
