# ROADMAP: Venus Wing-Kit (*The House of Styx* — Godot 4)

Overview of the game's development lines. Each phase is meant to be delivered in incremental, backward-compatible iterations through the `.agent-sync/` workflow.

---

## Current State (Baseline Completed)

- [x] **VIRA atmosphere (40–70 km) & *The House of Styx* lore:** layered profile (temperature, pressure, density, zonal super-rotation wind, sulfuric acid rain), procedural cloud decks, 4 floating habitats (*Relais D'Aquillon*, *Causapscal-des-Profondeurs*, *Poste Saint-Laurent*, *Causapscal-des-Vents*).
- [x] **Suit survival & safety balloon:** energy, oxygen and balloon gas consumption/resupply; death by overheating `< 44 km` and hypoxia; acid wear; emergency balloon buoyancy toward ~53 km.
- [x] **Believable flight physics:** $C_L(\alpha)$/$C_D(\alpha)$ polar with lift orthogonal to `v_air` (energy conservation), sub-gravitational thrust (`T/W < 1`), aerodynamic stall at high AoA, rarefaction stall `> 63.8 km`, engine-off gliding and density-dependent terminal velocity.
- [x] **Weather, audio & instruments:** electric storms with 3D lightning and delayed thunder, vortices and updrafts/downdrafts, 100% procedural audio (`AudioStreamGenerator`), brass *heading-up* radar minimap.
- [x] **Steampunk restyling & pilot animations:** steampunk falcon wings, `FlatpackEngine` motor, reflective `SilverVisor`, articulated rig with upright stance on the pad, pad jump (`LAUNCHING`) and landing with flare/crouch (`LANDING`).
- [ ] *(In progress)* **Venus ecosystem:** *wild floaters* (solo, from small to colossal, plus flocks) and groups of bio-engineered *trawlers* with top docking, wind drift and differentiated resupply.

---

## Phase 1 (Next Iteration) — Immersion, Flight Feel & QoL

Goal: improve the sense of 3D flight in the Venusian haze, suit sensory feedback and tactical navigation.

1. **Wing trails & engine effects:**
   - Translucent ribbons (*wingtip trails*) from the falcon wing tips in turns and at high speed.
   - Puffs of steam/hot exhaust from the `FlatpackEngine` nozzles.
   - Decontamination steam on the pad while the suit clears `acid_wear` when docked at habitats.
2. **Visor effects (HUD overlay / light shader):**
   - Pulsing red-orange heat vignette when `suit_heat > 50%` (strong below 44 km).
   - Sulfuric acid drops/condensation on the visor edges during `ACID RAIN`.
   - Peripheral blur from hypoxia when `oxygen < 20%`, and a visor flash on nearby lightning.
3. **Navigation & flight instruments:**
   - Cyclic target selection (`Tab`) among habitats, trawler herds and large floaters, highlighted on compass, radar and 3D marker.
   - Minimal attitude indicator / artificial horizon + visual variometer (best climb angle to avoid AoA stall).
4. **Pause menu (`Esc`) & audio controls:**
   - Light pause panel with controls summary, procedural audio volume slider (`ProceduralAudio.master_volume`), quick mute and session statistics (min/max altitude reached, distance flown, landings).

---

## Phase 2 — Blender 3D Model Pipeline (`.glb`) Generated from Code (`bpy`)

Goal: progressively replace Godot's procedural meshes with high-quality 3D models **generated automatically in Blender via Python scripts (`bpy`)** (no manual sculpting), exported as **glTF 2.0 (`.glb`)**, while keeping the project reproducible, testable in `godot --headless` and with a clean procedural fallback.

### Automated pipeline architecture (`tools/blender/` → `godot_project/assets/models/`)
- **Versioned generator scripts:** `tools/blender/` (`build_pilot.py`, `build_habitats.py`, `build_ecosystem.py`, `common_materials.py`) + a `scripts/build-assets.sh` script that runs `blender --background --python ...` to regenerate all `.glb` files deterministically.
- **Better visual quality than Godot primitives:** `bmesh`, *Subdivision Surface*, *Bevel*, *Solidify*, Bézier curves for copper piping and organic tentacles, *Smooth Shading*, procedural UVs and PBR materials (`Principled BSDF` → `StandardMaterial3D` in Godot 4).
- **Visual check in code review:** each `bpy` script can also save PNG previews (¾, side and top views) to a temporary preview folder, to inspect silhouette, proportions and materials before approval.
- **Output directory:** `godot_project/assets/models/` (`pilot/`, `habitats/`, `ecosystem/`).
- **QA policy update:** evolve `test_no_external_binary_assets` to allow `.glb`/`.gltf` only inside `godot_project/assets/models/`, with automatic checks for integrity, polygon/file-size budget and no broken dependencies (still no binary audio files while `ProceduralAudio` is used).
- **`ModelLoader` pattern with procedural fallback:** each entity (`PlayerController`, `HabitatStation`, `FloatingOrganism`) checks `ResourceLoader.exists("res://assets/models/...")`; if the `.glb` exists it is instanced, keeping colliders, `DockArea` and animation hooks intact; otherwise the current procedural geometry is used.
- **Blender → Godot 4 export standard:**
  - Format: `.glb` (glTF 2.0 binary), `+Y Up`, scale `1 Blender unit = 1 Godot meter`, facing `-Z` (consistent with `Vector3.FORWARD`).
  - PBR materials: burnished brass, oxidized copper, riveted iron, dark leather, silver visor (`Metallic 0.95`, `Roughness 0.08`), translucent organic membranes with emission/rim.
  - Detected environment: Blender installed at `/snap/bin/blender` (runnable headless with `--background --python`, or through Blender MCP in VS Code).

### Model replacement priority
1. **Pilot + steampunk wing-kit + helmet with silver visor** *(highest impact: always at the center of the third-person camera)*:
   - Blender armature/rig compatible with `PilotAnimator` (bones/pivots for torso, head, shoulders/arms, hips/knees/ankles, wing hinges) or a dedicated `AnimationPlayer` for `STANDING`, `LAUNCHING`, `FLYING`, `LANDING`.
2. **4 steampunk floating habitats:**
   - Dedicated models for *Relais D'Aquillon*, *Causapscal-des-Profondeurs* (harnessed bio-trawler), *Poste Saint-Laurent* and *Causapscal-des-Vents*, with the origin at the center of the landing pad (`PAD_RADIUS = 10 m`, `DOCK_HEIGHT = 1.4 m`) and separate nodes for rotating propellers/gears.
3. **Wild floaters & trawlers:**
   - 2–3 sculpted organic variants (small, medium, leviathan) + a bio-industrial trawler model with brass harness, top docking ring and tentacles animated by vertex shader/armature.

---

## Phase 3 — Core Gameplay Loop: Contracts, Gathering & Progression

Goal: turn the simulator into a complete gameplay loop, true to the economic survival of the D'Aquillon family.

1. **Habitat contracts:**
   - Quick mission board while docked (biological samples from *wild floaters* below 49 km, harvests from *trawlers*, urgent deliveries to *Causapscal-des-Vents*, scans at the edge of electric vortices).
2. **Field interaction (`E` key while perched):**
   - Collecting biological/mineral samples from floaters and trawlers.
   - Placing **radio beacons** on lone *wild floaters* to map them permanently on the radar and earn credits.
3. **Cargo mass:**
   - Collected cargo adds weight in `FlightPhysics`, making the climb out of the Deeps tactical and giving value to updrafts.
4. **Economy, upgrades & saving:**
   - Gradual repayment of the colonial debt + suit/wing-kit upgrades (heat shield for lower altitudes, anti-acid coating, battery/O₂, radar range, flatpack efficiency at altitude).
   - Light persistent save in `user://save.json`.

---

## Phase 4 — Living World & Mysteries of *The House of Styx*

1. **The Anomaly of the Deeps (`~43–44.5 km`):** high-risk story goal in the lethal heat zone (scanning dive + emergency escape with the safety balloon).
2. **NPC air traffic:** cargo airships of *La Colonie* and other *coureurs des vents* visible in flight with navigation lights in the haze.
3. **Moving storms & dynamic lighting:** slow drift of storm cells with the zonal wind and electric glows from below the cloud decks.
