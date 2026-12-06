# Venus Wing-Kit — The House of Styx

> **Status: alpha, under active development.** The game is playable but incomplete:
> mechanics, balance and graphics change often, and there may be bugs.

A wingsuit flight simulator in the clouds of Venus, between 40 and 70 km of altitude.
The pilot, a *coureur des vents*, flies among floating habitats, wild floaters and trawlers.
The setting is inspired by the novel *The House of Styx* by Derek Künsken.

Graphics, audio and animations are all procedural: the project uses no external assets.

![Flying toward Causapscal-des-Vents at 61.9 km](docs/screenshots/volo_causapscal_des_vents.png)

*Flying toward Causapscal-des-Vents, the administrative aerostat at 61.5 km (alpha build screenshot).*

## Features

- **Atmosphere:** realistic profile (VIRA) with temperature, pressure, density, super-rotation wind and acid rain.
- **Flight:** physics with lift, drag, stall and limited thrust.
- **Wings:** they fold in a dive and in a steep climb; collisions damage them up to total failure, and only habitats can repair them.
- **Suit:** energy, oxygen, heat and acid wear.
- **Emergency balloon:** deploys in flight and retracts the wings.
- **World:** a 6.4 km wide corridor with 18 habitats (spires, catamarans, observatories and more), 75 organisms drifting with the wind (four trawler models, floater variants), weather cells with storms, lightning and drafts.
- **Performance:** static details are baked into one mesh per material, materials and lights fade or are shared, and far habitats and organisms stop physics and secondary animation (nothing ever pops in). Draw calls on the spawn view dropped from about 3400 to 1650 (23 to 41 FPS on the dev machine).
- **Collisions:** impacts with bounce and suit damage, plus sound, camera shake and visor flash cues.
- **Cockpit:** gauges, radar, flight instruments and pause menu.

## Requirements

- [Godot 4.6](https://godotengine.org/), with the *GL Compatibility* renderer.
- Optional, for the Python suite: Python 3 with `pytest`.

## Running

```bash
godot --path godot_project
```

Alternatively, open `godot_project/project.godot` in the Godot editor and press Play.

## Controls

| Key | Action |
|---|---|
| W / S | pitch |
| A / D | roll |
| 1 … 9 / 0 | set engine thrust (10% … 90% / 100%) |
| \\ | engine off |
| SHIFT (hold) | thrust boost to 100% |
| B | emergency balloon |
| SPACE / F | dock / take off |
| V | first / third person view |
| TAB | next target |
| R | respawn |
| ESC | pause |

## Tests

```bash
# Godot suite (unit + scene), headless
godot --headless --path godot_project --script res://tests/test_runner.gd

# Python suite (replicated calculations and source checks)
python3 -m pytest -q tests/python/test_godot_project.py
```

## Roadmap

Features planned for upcoming versions (details in [ROADMAP.md](ROADMAP.md)):

**Quality 3D models**
- `.glb` models generated in Blender via Python scripts: pilot with wing-kit, habitats, floaters and trawlers.
- The current procedural meshes stay as a fallback when a model is missing.

**Gameplay loop: contracts and progression**
- Contracts taken at habitats: biological samples from floaters, harvests from trawlers, urgent deliveries, scans at the edge of storms.
- Field interaction (`E` key while perched):
  - sample collection;
  - beacons on lone floaters, which then stay visible on the radar.
- Cargo weight affects flight: climbing out of the deeps becomes a tactical choice.
- Economy tied to the colonial debt of the D'Aquillon family.
- Suit and wing-kit upgrades: heat shield, anti-acid coating, battery and O₂, radar range.
- Save games.

**Living world**
- The Anomaly of the Deeps (~43–44.5 km): a story goal in the lethal heat zone.
- Air traffic: cargo airships of *La Colonie* and other *coureurs des vents* with navigation lights.
- Storms that move with the wind and electric glows from below.
