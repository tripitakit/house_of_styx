APPROVED

## Riepilogo QA Indipendente
- `pytest -v tests/python/test_godot_project.py`: **374 passed** in 17.35s (0 failed, 0 skipped; include `test_godot_headless_runner` e `test_godot_main_scene_runs_without_errors`).
- `godot --headless --path godot_project --script res://tests/test_runner.gd`: **6204 passati, 0 falliti** (inclusi `throttle_keys_and_boost`, `doubled_drafts`, `flight_gauges_integrated`, `drafts_doubled_in_scene`, `throttle_in_scene` e tutta la suite precedente), senza errori di script o runtime.

## Verifica Conformità `.agent-sync/SPEC.md`
1. **Controlli motore `1..9, 0` / `\` / `Shift` (`PlayerController` + `HudController`):**
   - `throttle_preset_from_key()` mappa `KEY_1..KEY_9` / `KEY_KP_1..KEY_KP_9` -> `0.1..0.9`, `KEY_0` / `KEY_KP_0` -> `1.0`, `KEY_BACKSLASH` / `unicode == 92` -> `0.0`, e `_unhandled_input()` aggiorna `throttle_preset` solo in volo e fuori pausa.
   - `effective_thrust_ratio()` applica `max(throttle_preset, boost_action)` con taglio a `0.0` senza energia; `dock_at()`, `launch()`, `respawn()`, `_die()` azzerano `throttle_preset`.
   - `HintLabel` aggiornato in `hud_controller.gd` dentro gli `884 px`.
2. **Correnti a diametro doppio (`venus_atmosphere.json` + `WeatherSystem`):**
   - Tutte e 6 le celle `updraft`/`downdraft` raddoppiate (`180, 160, 200, 220, 220, 220`) sia nel JSON sia in `DEFAULT_CELLS`, lasciando invariati i 3 `storm_vortex`; anelli 3D e radar seguono i raggi raddoppiati senza coprire alcun pad di habitat.
3. **Gauges integrati senza sfondo nero e quadranti `THRUST %` e `ACID %` (`CockpitDashboard`):**
   - Rimossi il rettangolo scuro di sotto-plancia e i dischi neri pieni dai quadranti superiori e inferiori (`_draw_arc_gauge()`, `_draw_suit_gauges()`, `_draw_suit_dial()`): tutti i 9 quadranti (`5` volo/meteo + `4` tuta) poggiano direttamente su `PANEL_BG` dentro `320x484` senza sovrapposizioni, con quadranti dedicati per `THRUST %` e `ACID %` e lettura `P %.2f bar` centrata.
